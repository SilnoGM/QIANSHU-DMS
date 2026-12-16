import type { Readable } from 'node:stream'
import { Readable as NodeReadable } from 'node:stream'

import { HttpStatus, Injectable } from '@nestjs/common'

import type { Prisma } from '../../generated/prisma/client'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { ApiException } from '../../infrastructure/http/api.exception'
import { MediaAssetLifecycleError, MediaAssetService } from '../media/media-asset.service'
import { MediaContentDeliveryService } from '../media/media-content-delivery.service'
import { MediaAssetRetentionService } from '../media/media-retention.service'
import { requireMediaObjectKeyNamespace } from '../media/media-storage'
import {
  SalesOrderDocumentMultipartParser,
  type SalesOrderDocumentMultipartRequest,
} from '../sales-orders/documents/sales-order-document-multipart.parser'
import { resolveMachineViewingViewer } from './machine-viewing-query.service'
import {
  MACHINE_VIEWING_PHOTO_MAX_BYTES,
  MACHINE_VIEWING_PHOTO_MIME_TYPES,
  MACHINE_VIEWING_PHOTO_POOL,
  MACHINE_VIEWING_PHOTO_RENDERED_UPLOAD_PURPOSE,
  MACHINE_VIEWING_PHOTO_SOURCE_UPLOAD_PURPOSE,
} from './machine-viewing.contract'
import type { MachineViewingPhotoUploadDto } from './machine-viewing.dto'
import {
  MachineViewingPhotoStampError,
  renderMachineViewingPhotoStamp,
} from './machine-viewing-photo-stamp'

const UUID_V4_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/iu

const SOURCE_ASSET_SELECT = {
  id: true,
  createdByUserId: true,
  uploadPurpose: true,
  mediaType: true,
  mimeType: true,
  sizeBytes: true,
  status: true,
  deletedAt: true,
  uploadExpiresAt: true,
  objectKey: true,
  checksumSha256: true,
  originalFilename: true,
} satisfies Prisma.MediaAssetSelect

export type MachineViewingSourceAsset = Prisma.MediaAssetGetPayload<{ select: typeof SOURCE_ASSET_SELECT }>

export interface MachineViewingPhotoContent {
  readonly headers: Record<string, string>
  stream?: Readable
}

export interface PreparedMachineViewingPhoto {
  readonly sourceMediaAssetId: string
  readonly renderedMediaAssetId: string
  readonly canTestRun: boolean
  readonly sortOrder: number
}

type MediaAssetReader = Pick<Prisma.TransactionClient, 'mediaAsset' | 'machineViewingPhoto'>

function photoFailure(code: string, message: string, status = HttpStatus.UNPROCESSABLE_ENTITY): never {
  throw new ApiException(status, code, message)
}

function isAllowedMimeType(value: string | null): value is (typeof MACHINE_VIEWING_PHOTO_MIME_TYPES)[number] {
  return value !== null && MACHINE_VIEWING_PHOTO_MIME_TYPES.includes(value as typeof MACHINE_VIEWING_PHOTO_MIME_TYPES[number])
}

function contentDispositionFilename(originalFilename: string): string {
  return originalFilename.replace(/[^A-Za-z0-9._ -]/gu, '_').slice(0, 180) || 'machine-viewing-photo.jpg'
}

function isAssetShapeValid(asset: MachineViewingSourceAsset): boolean {
  return asset.deletedAt === null
    && asset.mediaType === 'IMAGE'
    && isAllowedMimeType(asset.mimeType)
    && asset.objectKey !== null
    && asset.checksumSha256 !== null
    && asset.sizeBytes !== null
    && asset.sizeBytes > 0n
    && asset.sizeBytes <= MACHINE_VIEWING_PHOTO_MAX_BYTES
}

/**
 * 看机预约照片的上传、标签合成与读取。
 *
 * 上传只保存源图；创建/编辑保存时按最终开关从源图合成带标签展示图，展示图是唯一
 * 对前端和通知附件可见的资产。切换开关时重新合成新展示图，旧展示图由引用关系决定保留或回收。
 */
@Injectable()
export class MachineViewingPhotoService {
  private readonly multipart = new SalesOrderDocumentMultipartParser()

  constructor(
    private readonly prisma: PrismaService,
    private readonly media: MediaAssetService,
    private readonly delivery: MediaContentDeliveryService,
    private readonly mediaRetention: MediaAssetRetentionService,
  ) {}

  async upload(actorUserId: string, request: SalesOrderDocumentMultipartRequest): Promise<MachineViewingPhotoUploadDto> {
    try {
      return await this.multipart.parse(request, async (input) => {
        if (input.mediaType !== 'IMAGE' || input.declaredMimeType === null || !isAllowedMimeType(input.declaredMimeType)) {
          photoFailure('MACHINE_VIEWING_PHOTO_INVALID', '仅支持 JPEG、PNG、WebP 图片')
        }
        const asset = await this.media.prepare({
          actorUserId,
          allowedTypes: ['IMAGE'],
          requestedType: 'IMAGE',
          declaredMimeType: input.declaredMimeType,
          originalFilename: input.originalFilename,
          pool: MACHINE_VIEWING_PHOTO_POOL,
          stream: input.stream,
        })
        if (asset.trustedMetadata.sizeBytes > MACHINE_VIEWING_PHOTO_MAX_BYTES) {
          await this.media.fail(asset.id, 'MEDIA_ASSET_CONTENT_TOO_LARGE')
          photoFailure('MACHINE_VIEWING_PHOTO_TOO_LARGE', '图片不能超过 10 MiB')
        }
        const marked = await this.prisma.mediaAsset.updateMany({
          where: {
            id: asset.id,
            status: 'UPLOADING',
            createdByUserId: actorUserId,
            uploadPurpose: null,
          },
          data: { uploadPurpose: MACHINE_VIEWING_PHOTO_SOURCE_UPLOAD_PURPOSE },
        })
        if (marked.count !== 1) {
          photoFailure('MACHINE_VIEWING_PHOTO_UNAVAILABLE', '图片上传状态已变化，请重新上传', HttpStatus.CONFLICT)
        }
        return {
          sourceMediaAssetId: asset.id,
          fileName: input.originalFilename,
        }
      })
    }
    catch (error) {
      if (error instanceof MediaAssetLifecycleError) {
        if (error.code === 'MEDIA_ASSET_CONTENT_TOO_LARGE') {
          photoFailure('MACHINE_VIEWING_PHOTO_TOO_LARGE', '图片不能超过 10 MiB')
        }
        if ([
          'MEDIA_ASSET_STORAGE_FAILED',
          'MEDIA_ASSET_VALIDATOR_UNAVAILABLE',
          'MEDIA_ASSET_PERSISTENCE_FAILED',
        ].includes(error.code)) {
          photoFailure('MEDIA_STORAGE_UNAVAILABLE', '图片存储暂时不可用，请稍后重试', HttpStatus.SERVICE_UNAVAILABLE)
        }
        photoFailure('MACHINE_VIEWING_PHOTO_INVALID', '图片内容无效，请重新选择')
      }
      if (error instanceof ApiException) {
        if (error.code === 'SALES_ORDER_DOCUMENT_CONTENT_TOO_LARGE') {
          photoFailure('MACHINE_VIEWING_PHOTO_TOO_LARGE', '图片不能超过 10 MiB')
        }
        if (error.code === 'SALES_ORDER_DOCUMENT_MULTIPART_INVALID') {
          photoFailure('MACHINE_VIEWING_PHOTO_INVALID', '每次只能上传一张完整图片')
        }
        throw error
      }
      photoFailure('MEDIA_STORAGE_UNAVAILABLE', '图片存储暂时不可用，请稍后重试', HttpStatus.SERVICE_UNAVAILABLE)
    }
  }

  /** 新上传的源图必须属于当前操作者、用途正确且仍在暂存有效期内。 */
  async requireUploadedSource(
    reader: MediaAssetReader,
    actorUserId: string,
    rawSourceMediaAssetId: string,
  ): Promise<MachineViewingSourceAsset> {
    const sourceMediaAssetId = rawSourceMediaAssetId.toLowerCase()
    if (!UUID_V4_PATTERN.test(sourceMediaAssetId)) {
      photoFailure('MACHINE_VIEWING_PHOTO_UNAVAILABLE', '所选照片当前不可用，请重新上传', HttpStatus.CONFLICT)
    }
    const asset = await reader.mediaAsset.findUnique({
      where: { id: sourceMediaAssetId },
      select: SOURCE_ASSET_SELECT,
    })
    const now = Date.now()
    if (
      asset === null
      || !isAssetShapeValid(asset)
      || asset.createdByUserId !== actorUserId
      || asset.uploadPurpose !== MACHINE_VIEWING_PHOTO_SOURCE_UPLOAD_PURPOSE
      || asset.status !== 'UPLOADING'
      || asset.uploadExpiresAt === null
      || asset.uploadExpiresAt.getTime() <= now
    ) {
      photoFailure('MACHINE_VIEWING_PHOTO_UNAVAILABLE', '所选照片当前不可用，请重新上传', HttpStatus.CONFLICT)
    }
    const referenced = await reader.machineViewingPhoto.findUnique({
      where: { sourceMediaAssetId },
      select: { id: true },
    })
    if (referenced !== null) {
      photoFailure('MACHINE_VIEWING_PHOTO_UNAVAILABLE', '所选照片已被其它预约使用，请重新上传', HttpStatus.CONFLICT)
    }
    return asset
  }

  /** 已绑定照片的源图用于切换开关重新合成；它不再校验上传者与暂存有效期。 */
  async requireExistingSource(
    reader: Pick<Prisma.TransactionClient, 'mediaAsset'>,
    sourceMediaAssetId: string,
  ): Promise<MachineViewingSourceAsset> {
    const asset = await reader.mediaAsset.findUnique({
      where: { id: sourceMediaAssetId },
      select: SOURCE_ASSET_SELECT,
    })
    if (
      asset === null
      || !isAssetShapeValid(asset)
      || asset.uploadPurpose !== MACHINE_VIEWING_PHOTO_SOURCE_UPLOAD_PURPOSE
      || asset.status !== 'READY'
    ) {
      photoFailure('MACHINE_VIEWING_PHOTO_UNAVAILABLE', '已有照片源图不可用，请移除后重新上传', HttpStatus.CONFLICT)
    }
    return asset
  }

  /** 从源图合成带标签展示图并登记为新的 UPLOADING 媒体资产；调用方在事务内建立引用后激活。 */
  async prepareRenderedAsset(
    actorUserId: string,
    sourceAsset: MachineViewingSourceAsset,
    canTestRun: boolean,
  ): Promise<string> {
    const bytes = await this.readSourceBytes(sourceAsset)
    let rendered: { readonly bytes: Buffer; readonly mimeType: string }
    try {
      rendered = await renderMachineViewingPhotoStamp({
        bytes,
        mimeType: sourceAsset.mimeType ?? '',
        canTestRun,
      })
    }
    catch (error) {
      if (error instanceof MachineViewingPhotoStampError) {
        if (error.code === 'TOO_LARGE') {
          photoFailure('MACHINE_VIEWING_PHOTO_TOO_LARGE', '图片合成标签后超过 10 MiB，请压缩后重试')
        }
        if (error.code === 'UNAVAILABLE') {
          photoFailure('MEDIA_STORAGE_UNAVAILABLE', '图片处理服务暂时不可用，请稍后重试', HttpStatus.SERVICE_UNAVAILABLE)
        }
        photoFailure('MACHINE_VIEWING_PHOTO_INVALID', '图片内容无效，请重新选择')
      }
      photoFailure('MACHINE_VIEWING_PHOTO_INVALID', '图片内容无效，请重新选择')
    }

    let preparedId: string
    try {
      const prepared = await this.media.prepare({
        actorUserId,
        allowedTypes: ['IMAGE'],
        requestedType: 'IMAGE',
        declaredMimeType: rendered.mimeType,
        originalFilename: sourceAsset.originalFilename,
        pool: MACHINE_VIEWING_PHOTO_POOL,
        stream: NodeReadable.from(rendered.bytes),
      })
      preparedId = prepared.id
    }
    catch (error) {
      if (error instanceof MediaAssetLifecycleError) {
        if (error.code === 'MEDIA_ASSET_CONTENT_TOO_LARGE') {
          photoFailure('MACHINE_VIEWING_PHOTO_TOO_LARGE', '图片合成标签后超过 10 MiB，请压缩后重试')
        }
        if ([
          'MEDIA_ASSET_STORAGE_FAILED',
          'MEDIA_ASSET_VALIDATOR_UNAVAILABLE',
          'MEDIA_ASSET_PERSISTENCE_FAILED',
        ].includes(error.code)) {
          photoFailure('MEDIA_STORAGE_UNAVAILABLE', '图片存储暂时不可用，请稍后重试', HttpStatus.SERVICE_UNAVAILABLE)
        }
      }
      photoFailure('MEDIA_STORAGE_UNAVAILABLE', '图片存储暂时不可用，请稍后重试', HttpStatus.SERVICE_UNAVAILABLE)
    }

    const marked = await this.prisma.mediaAsset.updateMany({
      where: {
        id: preparedId,
        status: 'UPLOADING',
        createdByUserId: actorUserId,
        uploadPurpose: null,
      },
      data: { uploadPurpose: MACHINE_VIEWING_PHOTO_RENDERED_UPLOAD_PURPOSE },
    })
    if (marked.count !== 1) {
      await this.media.fail(preparedId, 'MEDIA_ASSET_STATE_CONFLICT').catch(() => undefined)
      photoFailure('MACHINE_VIEWING_PHOTO_UNAVAILABLE', '图片处理状态已变化，请重试', HttpStatus.CONFLICT)
    }
    return preparedId
  }

  async failPrepared(renderedAssetIds: readonly string[]): Promise<void> {
    for (const assetId of renderedAssetIds) {
      await this.media.fail(assetId, 'MEDIA_ASSET_DOMAIN_TRANSACTION_FAILED').catch(() => undefined)
    }
  }

  async activateAssets(transaction: Prisma.TransactionClient, assetIds: readonly string[]): Promise<void> {
    for (const assetId of assetIds) {
      try {
        await this.media.activate(transaction, assetId)
      }
      catch {
        photoFailure('MACHINE_VIEWING_PHOTO_UNAVAILABLE', '照片状态已变化，请重新上传', HttpStatus.CONFLICT)
      }
    }
  }

  async releaseUnreferenced(transaction: Prisma.TransactionClient, assetIds: readonly string[]): Promise<void> {
    for (const assetId of assetIds) {
      await this.mediaRetention.markUnreferencedForTrash(transaction, assetId)
    }
  }

  async content(actorUserId: string, rawAssetId: string, method: 'GET' | 'HEAD'): Promise<MachineViewingPhotoContent> {
    const assetId = rawAssetId.toLowerCase()
    if (!UUID_V4_PATTERN.test(assetId)) {
      photoFailure('MACHINE_VIEWING_PHOTO_NOT_FOUND', '照片不存在或当前不可访问', HttpStatus.NOT_FOUND)
    }
    const photo = await this.prisma.machineViewingPhoto.findUnique({
      where: { renderedMediaAssetId: assetId },
      select: {
        appointment: { select: { createdByUserId: true } },
        renderedMediaAsset: { select: SOURCE_ASSET_SELECT },
      },
    })
    const missing = (): never => photoFailure(
      'MACHINE_VIEWING_PHOTO_NOT_FOUND',
      '照片不存在或当前不可访问',
      HttpStatus.NOT_FOUND,
    )
    if (photo === null) return missing()
    if (photo.appointment.createdByUserId !== actorUserId) {
      const viewer = await resolveMachineViewingViewer(this.prisma, actorUserId)
      if (!viewer.canViewAll) return missing()
    }
    const asset = photo.renderedMediaAsset
    if (
      !isAssetShapeValid(asset)
      || asset.status !== 'READY'
      || asset.uploadPurpose !== MACHINE_VIEWING_PHOTO_RENDERED_UPLOAD_PURPOSE
      || asset.mimeType === null
    ) {
      return missing()
    }
    const mimeType = asset.mimeType
    const objectKey = asset.objectKey
    const sizeBytes = asset.sizeBytes
    const originalFilename = asset.originalFilename
    if (objectKey === null || sizeBytes === null) return missing()

    try {
      const key = requireMediaObjectKeyNamespace(objectKey, 'assets')
      const stat = await this.delivery.stat(key)
      if (stat === null || stat.sizeBytes !== sizeBytes) return missing()
      const headers: Record<string, string> = {
        'Content-Type': mimeType,
        'Content-Length': stat.sizeBytes.toString(),
        'Content-Disposition': `inline; filename="${contentDispositionFilename(originalFilename)}"`,
        'Cache-Control': 'private, no-store',
        'X-Content-Type-Options': 'nosniff',
        'Accept-Ranges': 'none',
      }
      if (this.delivery.mode === 'internal_redirect') {
        headers['X-Accel-Redirect'] = `/_qianshu_internal_media/${key.split('/').map(encodeURIComponent).join('/')}`
        return { headers }
      }
      return method === 'HEAD'
        ? { headers }
        : { headers, stream: (await this.delivery.open(key)).stream }
    }
    catch (error) {
      if (error instanceof ApiException) throw error
      photoFailure('MEDIA_STORAGE_UNAVAILABLE', '图片暂时无法读取', HttpStatus.SERVICE_UNAVAILABLE)
    }
  }

  private async readSourceBytes(asset: MachineViewingSourceAsset): Promise<Buffer> {
    if (asset.objectKey === null || asset.sizeBytes === null || asset.sizeBytes <= 0n || asset.sizeBytes > MACHINE_VIEWING_PHOTO_MAX_BYTES) {
      photoFailure('MACHINE_VIEWING_PHOTO_UNAVAILABLE', '所选照片文件不存在，请重新上传', HttpStatus.CONFLICT)
    }
    try {
      const key = requireMediaObjectKeyNamespace(asset.objectKey, 'assets')
      const stat = await this.delivery.stat(key)
      if (stat === null || stat.sizeBytes !== asset.sizeBytes) {
        photoFailure('MACHINE_VIEWING_PHOTO_UNAVAILABLE', '所选照片文件不存在，请重新上传', HttpStatus.CONFLICT)
      }
      const stored = await this.delivery.open(key)
      const chunks: Buffer[] = []
      let size = 0n
      try {
        for await (const raw of stored.stream) {
          const chunk: unknown = raw
          if (!Buffer.isBuffer(chunk)) {
            photoFailure('MACHINE_VIEWING_PHOTO_UNAVAILABLE', '所选照片文件不可用，请重新上传', HttpStatus.CONFLICT)
          }
          size += BigInt(chunk.length)
          if (size > MACHINE_VIEWING_PHOTO_MAX_BYTES) {
            photoFailure('MACHINE_VIEWING_PHOTO_TOO_LARGE', '图片不能超过 10 MiB')
          }
          chunks.push(chunk)
        }
      }
      finally {
        stored.stream.destroy()
      }
      if (size !== asset.sizeBytes) {
        photoFailure('MACHINE_VIEWING_PHOTO_UNAVAILABLE', '所选照片文件不可用，请重新上传', HttpStatus.CONFLICT)
      }
      return Buffer.concat(chunks)
    }
    catch (error) {
      if (error instanceof ApiException) throw error
      photoFailure('MEDIA_STORAGE_UNAVAILABLE', '图片存储暂时不可用，请稍后重试', HttpStatus.SERVICE_UNAVAILABLE)
    }
  }
}
