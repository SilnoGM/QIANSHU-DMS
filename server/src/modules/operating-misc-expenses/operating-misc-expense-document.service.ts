import { createHash } from 'node:crypto'
import { Readable } from 'node:stream'

import { Injectable } from '@nestjs/common'

import { Prisma } from '../../generated/prisma/client'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { ApiException } from '../../infrastructure/http/api.exception'
import { MediaAssetLifecycleError, MediaAssetService } from '../media/media-asset.service'
import { MediaContentDeliveryService } from '../media/media-content-delivery.service'
import { requireMediaObjectKeyNamespace } from '../media/media-storage'
import type { SalesOrderDocumentMultipartRequest } from '../sales-orders/documents/sales-order-document-multipart.parser'
import { SalesOrderDocumentMultipartParser } from '../sales-orders/documents/sales-order-document-multipart.parser'
import {
  OPERATING_MISC_EXPENSE_EXTENSION_BY_MIME,
  OPERATING_MISC_EXPENSE_MEDIA_MAX_BYTES,
  OPERATING_MISC_EXPENSE_MEDIA_MIME_TYPES,
  OPERATING_MISC_EXPENSE_PROOF_POOL,
  OPERATING_MISC_EXPENSE_PROOF_UPLOAD_PURPOSE,
} from './operating-misc-expense.contract'
import {
  OPERATING_MISC_EXPENSE_ERROR_CODES,
  operatingMiscExpenseFailure,
} from './operating-misc-expense.errors'
import { buildOperatingMiscExpenseProofFilename } from './operating-misc-expense.logic'

export interface OperatingMiscExpenseMediaUpload {
  readonly fileName: string
  readonly mediaAssetId: string
}

export interface OperatingMiscExpenseMediaContent {
  headers: Record<string, string>
  stream?: Readable
}

export interface OperatingMiscExpenseMediaAsset {
  readonly checksumSha256: string | null
  readonly mimeType: string | null
  readonly objectKey: string | null
  readonly originalFilename: string
  readonly sizeBytes: bigint | null
}

function buildContentFilename(originalFilename: string): string {
  return originalFilename.replace(/[^A-Za-z0-9._ -]/gu, '_').slice(0, 180) || 'operating-misc-expense.jpg'
}

function requireSupportedImage(declaredMimeType: string | null): string {
  if (
    declaredMimeType === null
    || !OPERATING_MISC_EXPENSE_MEDIA_MIME_TYPES.includes(declaredMimeType as (typeof OPERATING_MISC_EXPENSE_MEDIA_MIME_TYPES)[number])
  ) {
    operatingMiscExpenseFailure(OPERATING_MISC_EXPENSE_ERROR_CODES.PROOF_INVALID, '请上传 jpg、png 或 webp 格式的付款截图')
  }
  const extension = OPERATING_MISC_EXPENSE_EXTENSION_BY_MIME[declaredMimeType]
  if (extension === undefined) {
    operatingMiscExpenseFailure(OPERATING_MISC_EXPENSE_ERROR_CODES.PROOF_INVALID, '请上传 jpg、png 或 webp 格式的付款截图')
  }
  return extension
}

function mapUploadError(error: unknown): never {
  if (error instanceof MediaAssetLifecycleError) {
    if (error.code === 'MEDIA_ASSET_CONTENT_TOO_LARGE') {
      operatingMiscExpenseFailure(OPERATING_MISC_EXPENSE_ERROR_CODES.PROOF_TOO_LARGE, '付款截图不能超过 10 MiB')
    }
    if (['MEDIA_ASSET_STORAGE_FAILED', 'MEDIA_ASSET_VALIDATOR_UNAVAILABLE', 'MEDIA_ASSET_PERSISTENCE_FAILED'].includes(error.code)) {
      operatingMiscExpenseFailure('MEDIA_STORAGE_UNAVAILABLE', '图片存储暂时不可用', 503)
    }
    operatingMiscExpenseFailure(OPERATING_MISC_EXPENSE_ERROR_CODES.PROOF_INVALID, '付款截图内容无效，请重新选择后上传')
  }
  if (error instanceof ApiException) {
    if (error.code === 'SALES_ORDER_DOCUMENT_CONTENT_TOO_LARGE') {
      operatingMiscExpenseFailure(OPERATING_MISC_EXPENSE_ERROR_CODES.PROOF_TOO_LARGE, '付款截图不能超过 10 MiB')
    }
    if (error.code === 'SALES_ORDER_DOCUMENT_MULTIPART_INVALID') {
      operatingMiscExpenseFailure(OPERATING_MISC_EXPENSE_ERROR_CODES.PROOF_INVALID, '每次只能上传一张付款截图')
    }
    throw error
  }
  operatingMiscExpenseFailure('MEDIA_STORAGE_UNAVAILABLE', '付款截图存储暂时不可用', 503)
}

/**
 * 运营杂费付款截图：财务录入前先暂存到专用用途，创建事务内认领并激活。
 * 临时上传不允许被其它业务域消费，提交失败时媒体保持暂存可在有效期内重试。
 */
@Injectable()
export class OperatingMiscExpenseDocumentService {
  private readonly multipart = new SalesOrderDocumentMultipartParser()

  constructor(
    private readonly prisma: PrismaService,
    private readonly media: MediaAssetService,
    private readonly delivery: MediaContentDeliveryService,
  ) {}

  async stageProof(actorUserId: string, request: SalesOrderDocumentMultipartRequest): Promise<OperatingMiscExpenseMediaUpload> {
    const uploader = await this.prisma.user.findUnique({
      where: { id: actorUserId },
      select: { displayName: true },
    })
    if (uploader === null) {
      operatingMiscExpenseFailure(OPERATING_MISC_EXPENSE_ERROR_CODES.NOT_FOUND, '上传人不存在', 404)
    }
    try {
      return await this.multipart.parse(request, async (input) => {
        if (input.mediaType !== 'IMAGE') {
          operatingMiscExpenseFailure(
            OPERATING_MISC_EXPENSE_ERROR_CODES.PROOF_INVALID,
            '请上传 jpg、png 或 webp 格式的付款截图',
          )
        }
        const extension = requireSupportedImage(input.declaredMimeType)
        const fileName = buildOperatingMiscExpenseProofFilename({
          displayName: uploader.displayName,
          extension,
          uploadedAt: new Date(),
        })
        const asset = await this.media.prepare({
          actorUserId,
          allowedTypes: ['IMAGE'],
          requestedType: 'IMAGE',
          declaredMimeType: input.declaredMimeType,
          originalFilename: fileName,
          pool: OPERATING_MISC_EXPENSE_PROOF_POOL,
          stream: input.stream,
        })
        const marked = await this.prisma.mediaAsset.updateMany({
          where: { id: asset.id, status: 'UPLOADING', createdByUserId: actorUserId, uploadPurpose: null },
          data: { uploadPurpose: OPERATING_MISC_EXPENSE_PROOF_UPLOAD_PURPOSE },
        })
        if (marked.count !== 1) {
          operatingMiscExpenseFailure(
            OPERATING_MISC_EXPENSE_ERROR_CODES.PROOF_UNAVAILABLE,
            '上传状态已变化，请重新上传',
            409,
          )
        }
        return { mediaAssetId: asset.id, fileName }
      })
    }
    catch (error) {
      return mapUploadError(error)
    }
  }

  /**
   * 创建事务内认领图片：锁媒体行、校验归属/用途/形状/对象字节，必要时激活。
   * 任何一步失败整体回滚，记录不会落库，暂存媒体可在有效期内容重试。
   */
  async attach(
    transaction: Prisma.TransactionClient,
    input: {
      readonly actorUserId: string
      readonly mediaAssetId: string
    },
  ): Promise<void> {
    const code = OPERATING_MISC_EXPENSE_ERROR_CODES.PROOF_UNAVAILABLE
    const label = '付款截图'
    const locks = await transaction.$queryRaw<Array<{ readonly id: string }>>(Prisma.sql`
      SELECT id FROM media_assets WHERE id = CAST(${input.mediaAssetId} AS uuid) FOR UPDATE
    `)
    if (locks.length !== 1) {
      operatingMiscExpenseFailure(code, `所选${label}当前不可用`, 409)
    }
    const asset = await transaction.mediaAsset.findUnique({ where: { id: input.mediaAssetId } })
    if (
      asset === null
      || asset.createdByUserId !== input.actorUserId
      || asset.deletedAt !== null
      || asset.uploadPurpose !== OPERATING_MISC_EXPENSE_PROOF_UPLOAD_PURPOSE
      || asset.mediaType !== 'IMAGE'
      || asset.mimeType === null
      || !OPERATING_MISC_EXPENSE_MEDIA_MIME_TYPES.includes(asset.mimeType as (typeof OPERATING_MISC_EXPENSE_MEDIA_MIME_TYPES)[number])
      || asset.objectKey === null
      || asset.checksumSha256 === null
      || !/^[a-f0-9]{64}$/u.test(asset.checksumSha256)
      || asset.sizeBytes === null
      || asset.sizeBytes <= 0n
      || asset.sizeBytes > OPERATING_MISC_EXPENSE_MEDIA_MAX_BYTES
      || (asset.status !== 'READY' && asset.status !== 'UPLOADING')
      || (asset.status === 'UPLOADING'
        && (asset.uploadExpiresAt === null || asset.uploadExpiresAt.getTime() <= Date.now()))
    ) {
      operatingMiscExpenseFailure(code, `所选${label}当前不可用`, 409)
    }

    try {
      const key = requireMediaObjectKeyNamespace(asset.objectKey, 'assets')
      const stat = await this.delivery.stat(key)
      if (stat === null || stat.sizeBytes !== asset.sizeBytes) {
        operatingMiscExpenseFailure(code, `所选${label}当前不可用`, 409)
      }
      const stored = await this.delivery.open(key)
      const hash = createHash('sha256')
      let size = 0n
      try {
        for await (const chunk of stored.stream) {
          const bytes = Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk as Uint8Array)
          size += BigInt(bytes.length)
          if (size > asset.sizeBytes) {
            operatingMiscExpenseFailure(code, `所选${label}当前不可用`, 409)
          }
          hash.update(bytes)
        }
      }
      finally {
        stored.stream.destroy()
      }
      if (size !== asset.sizeBytes || hash.digest('hex') !== asset.checksumSha256) {
        operatingMiscExpenseFailure(code, `所选${label}当前不可用`, 409)
      }
    }
    catch (error) {
      if (error instanceof ApiException) throw error
      operatingMiscExpenseFailure('MEDIA_STORAGE_UNAVAILABLE', `${label}存储暂时不可用，请稍后重试`, 503)
    }

    if (asset.status === 'UPLOADING') {
      await this.media.activate(transaction, asset.id)
    }
  }

  async content(
    asset: OperatingMiscExpenseMediaAsset,
    method: 'GET' | 'HEAD',
  ): Promise<OperatingMiscExpenseMediaContent> {
    if (
      asset.objectKey === null
      || asset.sizeBytes === null
      || asset.mimeType === null
      || !OPERATING_MISC_EXPENSE_MEDIA_MIME_TYPES.includes(asset.mimeType as (typeof OPERATING_MISC_EXPENSE_MEDIA_MIME_TYPES)[number])
    ) {
      operatingMiscExpenseFailure(OPERATING_MISC_EXPENSE_ERROR_CODES.PROOF_UNAVAILABLE, '这条运营杂费没有可读取的付款截图', 404)
    }
    try {
      const key = requireMediaObjectKeyNamespace(asset.objectKey, 'assets')
      const stat = await this.delivery.stat(key)
      if (stat === null || stat.sizeBytes !== asset.sizeBytes) {
        operatingMiscExpenseFailure('MEDIA_STORAGE_UNAVAILABLE', '图片暂时无法读取', 503)
      }
      const headers: Record<string, string> = {
        'Content-Type': asset.mimeType,
        'Content-Length': stat.sizeBytes.toString(),
        'Content-Disposition': ['inline; filename="', buildContentFilename(asset.originalFilename), '"'].join(''),
        'Cache-Control': 'private, no-store',
        'X-Content-Type-Options': 'nosniff',
        'Accept-Ranges': 'none',
      }
      if (this.delivery.mode === 'internal_redirect') {
        headers['X-Accel-Redirect'] = ['/_qianshu_internal_media/', key.split('/').map(encodeURIComponent).join('/')].join('')
        return { headers }
      }
      return method === 'HEAD'
        ? { headers }
        : { headers, stream: (await this.delivery.open(key)).stream }
    }
    catch (error) {
      if (error instanceof ApiException) throw error
      operatingMiscExpenseFailure('MEDIA_STORAGE_UNAVAILABLE', '图片暂时无法读取', 503)
    }
  }
}
