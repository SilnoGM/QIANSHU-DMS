import type { Readable } from 'node:stream'

import { Injectable } from '@nestjs/common'

import { Prisma } from '../../generated/prisma/client'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { ApiException } from '../../infrastructure/http/api.exception'
import { MediaAssetLifecycleError, MediaAssetService } from '../media/media-asset.service'
import { MediaContentDeliveryService } from '../media/media-content-delivery.service'
import { requireMediaObjectKeyNamespace } from '../media/media-storage'
import { SalesOrderDocumentMultipartParser, type SalesOrderDocumentMultipartRequest } from '../sales-orders/documents/sales-order-document-multipart.parser'
import type { TechnicianImageUploadDto } from './technician.dto'

const TECHNICIAN_IMAGE_MIME_TYPES = ['image/jpeg', 'image/png', 'image/webp']
const TECHNICIAN_IMAGE_MAX_BYTES = 10n * 1024n * 1024n
const TECHNICIAN_IMAGE_POOL = 'technician'
export const TECHNICIAN_PROFILE_IMAGE_UPLOAD_PURPOSE = 'TECHNICIAN_PROFILE_IMAGE'

export interface TechnicianImageContent {
  readonly headers: Record<string, string>
  stream?: Readable
}

function imageFailure(code: string, message: string, status = 422): never {
  throw new ApiException(status, code, message)
}

function editFilename(originalFilename: string): string {
  return originalFilename.replace(/[^A-Za-z0-9._ -]/gu, '_').slice(0, 180) || 'technician-profile.jpg'
}

/**
 * 师傅名片/GoogleMap 截图只有一张，先以 UPLOADING 资产暂存；创建或修改师傅时在同一事务内
 * 校验归属、用途和对象存在性，再激活资产并写入 technician_contacts。
 */
@Injectable()
export class TechnicianImageService {
  private readonly multipart = new SalesOrderDocumentMultipartParser()

  constructor(
    private readonly prisma: PrismaService,
    private readonly media: MediaAssetService,
    private readonly delivery: MediaContentDeliveryService,
  ) {}

  async upload(actorUserId: string, request: SalesOrderDocumentMultipartRequest): Promise<TechnicianImageUploadDto> {
    try {
      return await this.multipart.parse(request, async (input) => {
        if (
          input.mediaType !== 'IMAGE'
          || input.declaredMimeType === null
          || !TECHNICIAN_IMAGE_MIME_TYPES.includes(input.declaredMimeType)
        ) {
          imageFailure('TECHNICIAN_IMAGE_INVALID', '请上传 jpg、png 或 webp 格式的图片')
        }
        const asset = await this.media.prepare({
          actorUserId,
          allowedTypes: ['IMAGE'],
          requestedType: 'IMAGE',
          declaredMimeType: input.declaredMimeType,
          originalFilename: input.originalFilename,
          pool: TECHNICIAN_IMAGE_POOL,
          stream: input.stream,
        })
        const marked = await this.prisma.mediaAsset.updateMany({
          where: {
            id: asset.id,
            status: 'UPLOADING',
            createdByUserId: actorUserId,
            uploadPurpose: null,
          },
          data: { uploadPurpose: TECHNICIAN_PROFILE_IMAGE_UPLOAD_PURPOSE },
        })
        if (marked.count !== 1) {
          imageFailure('TECHNICIAN_IMAGE_UNAVAILABLE', '图片上传状态已变化，请重新上传', 409)
        }
        return { mediaAssetId: asset.id, fileName: input.originalFilename }
      })
    }
    catch (error) {
      if (error instanceof MediaAssetLifecycleError) {
        if (error.code === 'MEDIA_ASSET_CONTENT_TOO_LARGE') {
          imageFailure('TECHNICIAN_IMAGE_TOO_LARGE', '图片不能超过 10 MiB')
        }
        if (['MEDIA_ASSET_STORAGE_FAILED', 'MEDIA_ASSET_VALIDATOR_UNAVAILABLE', 'MEDIA_ASSET_PERSISTENCE_FAILED'].includes(error.code)) {
          imageFailure('MEDIA_STORAGE_UNAVAILABLE', '图片存储暂时不可用', 503)
        }
        imageFailure('TECHNICIAN_IMAGE_INVALID', '图片内容无效，请重新选择后上传')
      }
      if (error instanceof ApiException) {
        if (error.code === 'SALES_ORDER_DOCUMENT_CONTENT_TOO_LARGE') {
          imageFailure('TECHNICIAN_IMAGE_TOO_LARGE', '图片不能超过 10 MiB')
        }
        if (error.code === 'SALES_ORDER_DOCUMENT_MULTIPART_INVALID') {
          imageFailure('TECHNICIAN_IMAGE_INVALID', '每次只能上传一张图片')
        }
        throw error
      }
      imageFailure('MEDIA_STORAGE_UNAVAILABLE', '图片存储暂时不可用', 503)
    }
  }

  /** 创建/修改事务内绑定图片；READY 或未过期 UPLOADING 都允许，激活后由延迟触发器复核。 */
  async attach(
    transaction: Prisma.TransactionClient,
    actorUserId: string,
    mediaAssetId: string,
  ): Promise<void> {
    const locks = await transaction.$queryRaw<Array<{ readonly id: string }>>(Prisma.sql`
      SELECT id FROM media_assets WHERE id = CAST(${mediaAssetId} AS uuid) FOR UPDATE
    `)
    if (locks.length !== 1) {
      imageFailure('TECHNICIAN_IMAGE_UNAVAILABLE', '所选图片当前不可用', 409)
    }
    const asset = await transaction.mediaAsset.findUnique({ where: { id: mediaAssetId } })
    if (
      asset === null
      || asset.createdByUserId !== actorUserId
      || asset.deletedAt !== null
      || asset.uploadPurpose !== TECHNICIAN_PROFILE_IMAGE_UPLOAD_PURPOSE
      || asset.mediaType !== 'IMAGE'
      || asset.mimeType === null
      || !TECHNICIAN_IMAGE_MIME_TYPES.includes(asset.mimeType)
      || asset.objectKey === null
      || asset.sizeBytes === null
      || asset.sizeBytes <= 0n
      || asset.sizeBytes > TECHNICIAN_IMAGE_MAX_BYTES
      || (asset.status !== 'READY' && asset.status !== 'UPLOADING')
      || (asset.status === 'UPLOADING'
        && (asset.uploadExpiresAt === null || asset.uploadExpiresAt.getTime() <= Date.now()))
    ) {
      imageFailure('TECHNICIAN_IMAGE_UNAVAILABLE', '所选图片当前不可用', 409)
    }

    try {
      const key = requireMediaObjectKeyNamespace(asset.objectKey, 'assets')
      const stat = await this.delivery.stat(key)
      if (stat === null || stat.sizeBytes !== asset.sizeBytes) {
        imageFailure('TECHNICIAN_IMAGE_UNAVAILABLE', '所选图片当前不可用', 409)
      }
    }
    catch (error) {
      if (error instanceof ApiException) {
        throw error
      }
      imageFailure('MEDIA_STORAGE_UNAVAILABLE', '图片存储暂时不可用，请稍后重试', 503)
    }

    if (asset.status === 'UPLOADING') {
      await this.media.activate(transaction, asset.id)
    }
  }

  async content(technicianId: string, method: 'GET' | 'HEAD'): Promise<TechnicianImageContent> {
    const row = await this.prisma.technicianContact.findUnique({
      where: { id: technicianId },
      select: { profileImageMediaAssetId: true },
    })
    if (row === null || row.profileImageMediaAssetId === null) {
      imageFailure('TECHNICIAN_IMAGE_NOT_FOUND', '这条师傅记录还没有上传图片', 404)
    }
    const asset = await this.prisma.mediaAsset.findUnique({
      where: { id: row.profileImageMediaAssetId },
    })
    if (
      asset === null
      || asset.deletedAt !== null
      || asset.status !== 'READY'
      || asset.uploadPurpose !== TECHNICIAN_PROFILE_IMAGE_UPLOAD_PURPOSE
      || asset.mediaType !== 'IMAGE'
      || asset.mimeType === null
      || !TECHNICIAN_IMAGE_MIME_TYPES.includes(asset.mimeType)
      || asset.objectKey === null
      || asset.sizeBytes === null
      || asset.sizeBytes <= 0n
      || asset.sizeBytes > TECHNICIAN_IMAGE_MAX_BYTES
    ) {
      imageFailure('TECHNICIAN_IMAGE_NOT_FOUND', '这条师傅记录还没有可查看的图片', 404)
    }

    try {
      const key = requireMediaObjectKeyNamespace(asset.objectKey, 'assets')
      const stat = await this.delivery.stat(key)
      if (stat === null || stat.sizeBytes !== asset.sizeBytes) {
        imageFailure('MEDIA_STORAGE_UNAVAILABLE', '图片暂时无法读取', 503)
      }
      const headers: Record<string, string> = {
        'Content-Type': asset.mimeType,
        'Content-Length': stat.sizeBytes.toString(),
        'Content-Disposition': `inline; filename="${editFilename(asset.originalFilename)}"`,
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
      if (error instanceof ApiException) {
        throw error
      }
      imageFailure('MEDIA_STORAGE_UNAVAILABLE', '图片暂时无法读取', 503)
    }
  }
}
