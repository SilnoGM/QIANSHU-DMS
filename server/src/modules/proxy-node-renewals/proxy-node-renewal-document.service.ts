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
  PROXY_NODE_RENEWAL_EXTENSION_BY_MIME,
  PROXY_NODE_RENEWAL_MEDIA_MAX_BYTES,
  PROXY_NODE_RENEWAL_MEDIA_MIME_TYPES,
  PROXY_NODE_RENEWAL_PROOF_POOL,
  PROXY_NODE_RENEWAL_PROOF_UPLOAD_PURPOSE,
  PROXY_NODE_RENEWAL_QR_POOL,
  PROXY_NODE_RENEWAL_QR_UPLOAD_PURPOSE,
} from './proxy-node-renewal.contract'
import {
  PROXY_NODE_RENEWAL_ERROR_CODES,
  proxyNodeRenewalFailure,
} from './proxy-node-renewal.errors'
import {
  buildProxyNodeRenewalProofFilename,
  buildProxyNodeRenewalQrFilename,
} from './proxy-node-renewal.logic'

export interface ProxyNodeRenewalMediaUpload {
  readonly fileName: string
  readonly mediaAssetId: string
}

export interface ProxyNodeRenewalMediaContent {
  headers: Record<string, string>
  stream?: Readable
}

export interface ProxyNodeRenewalMediaAsset {
  readonly checksumSha256: string | null
  readonly mimeType: string | null
  readonly objectKey: string | null
  readonly originalFilename: string
  readonly sizeBytes: bigint | null
}

function buildContentFilename(originalFilename: string): string {
  return originalFilename.replace(/[^A-Za-z0-9._ -]/gu, '_').slice(0, 180) || 'proxy-node-renewal.jpg'
}

function requireSupportedImage(declaredMimeType: string | null, code: string, message: string): string {
  if (
    declaredMimeType === null
    || !PROXY_NODE_RENEWAL_MEDIA_MIME_TYPES.includes(declaredMimeType as (typeof PROXY_NODE_RENEWAL_MEDIA_MIME_TYPES)[number])
  ) {
    proxyNodeRenewalFailure(code, message)
  }
  const extension = PROXY_NODE_RENEWAL_EXTENSION_BY_MIME[declaredMimeType]
  if (extension === undefined) {
    proxyNodeRenewalFailure(code, message)
  }
  return extension
}

function mapUploadError(error: unknown, labels: { invalid: string, tooLarge: string, unavailable: string }): never {
  if (error instanceof MediaAssetLifecycleError) {
    if (error.code === 'MEDIA_ASSET_CONTENT_TOO_LARGE') {
      proxyNodeRenewalFailure(labels.tooLarge, '图片不能超过 10 MiB')
    }
    if (['MEDIA_ASSET_STORAGE_FAILED', 'MEDIA_ASSET_VALIDATOR_UNAVAILABLE', 'MEDIA_ASSET_PERSISTENCE_FAILED'].includes(error.code)) {
      proxyNodeRenewalFailure('MEDIA_STORAGE_UNAVAILABLE', '图片存储暂时不可用', 503)
    }
    proxyNodeRenewalFailure(labels.invalid, '图片内容无效，请重新选择后上传')
  }
  if (error instanceof ApiException) {
    if (error.code === 'SALES_ORDER_DOCUMENT_CONTENT_TOO_LARGE') {
      proxyNodeRenewalFailure(labels.tooLarge, '图片不能超过 10 MiB')
    }
    if (error.code === 'SALES_ORDER_DOCUMENT_MULTIPART_INVALID') {
      proxyNodeRenewalFailure(labels.invalid, '每次只能上传一张图片')
    }
    throw error
  }
  proxyNodeRenewalFailure('MEDIA_STORAGE_UNAVAILABLE', `${labels.unavailable}存储暂时不可用`, 503)
}

/**
 * 静态续费的两处图片证据：管理员补传的收款码（补码前暂存）与财务付款截图（付款时暂存）。
 * 两者用途独立，提交事务内认领并激活，避免任意临时上传被业务引用。
 */
@Injectable()
export class ProxyNodeRenewalDocumentService {
  private readonly multipart = new SalesOrderDocumentMultipartParser()

  constructor(
    private readonly prisma: PrismaService,
    private readonly media: MediaAssetService,
    private readonly delivery: MediaContentDeliveryService,
  ) {}

  /** 管理员补码前上传收款码：此时申请单可能还不存在，因此只校验上传人与图片形状。 */
  async stageQr(actorUserId: string, request: SalesOrderDocumentMultipartRequest): Promise<ProxyNodeRenewalMediaUpload> {
    const uploader = await this.prisma.user.findUnique({
      where: { id: actorUserId },
      select: { displayName: true },
    })
    if (uploader === null) {
      proxyNodeRenewalFailure(PROXY_NODE_RENEWAL_ERROR_CODES.NOT_FOUND, '上传人不存在', 404)
    }
    try {
      return await this.multipart.parse(request, async (input) => {
        if (input.mediaType !== 'IMAGE') {
          proxyNodeRenewalFailure(
            PROXY_NODE_RENEWAL_ERROR_CODES.QR_INVALID,
            '请上传 jpg、png 或 webp 格式的收款码',
          )
        }
        const extension = requireSupportedImage(
          input.declaredMimeType,
          PROXY_NODE_RENEWAL_ERROR_CODES.QR_INVALID,
          '请上传 jpg、png 或 webp 格式的收款码',
        )
        const fileName = buildProxyNodeRenewalQrFilename({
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
          pool: PROXY_NODE_RENEWAL_QR_POOL,
          stream: input.stream,
        })
        const marked = await this.prisma.mediaAsset.updateMany({
          where: { id: asset.id, status: 'UPLOADING', createdByUserId: actorUserId, uploadPurpose: null },
          data: { uploadPurpose: PROXY_NODE_RENEWAL_QR_UPLOAD_PURPOSE },
        })
        if (marked.count !== 1) {
          proxyNodeRenewalFailure(
            PROXY_NODE_RENEWAL_ERROR_CODES.QR_UNAVAILABLE,
            '上传状态已变化，请重新上传',
            409,
          )
        }
        return { mediaAssetId: asset.id, fileName }
      })
    }
    catch (error) {
      return mapUploadError(error, {
        invalid: PROXY_NODE_RENEWAL_ERROR_CODES.QR_INVALID,
        tooLarge: PROXY_NODE_RENEWAL_ERROR_CODES.QR_TOO_LARGE,
        unavailable: '收款码',
      })
    }
  }

  /** 财务上传付款截图：只允许待付款申请，且上传人就是认领人。 */
  async stageProof(actorUserId: string, id: string, request: SalesOrderDocumentMultipartRequest): Promise<ProxyNodeRenewalMediaUpload> {
    const row = await this.prisma.proxyNodeRenewalRequest.findUnique({
      where: { id },
      select: { status: true, applicant: { select: { displayName: true } } },
    })
    if (row === null) {
      proxyNodeRenewalFailure(PROXY_NODE_RENEWAL_ERROR_CODES.NOT_FOUND, '静态续费申请不存在', 404)
    }
    if (row.status !== 'PENDING') {
      proxyNodeRenewalFailure(
        PROXY_NODE_RENEWAL_ERROR_CODES.STATUS_NOT_ALLOWED,
        '只有待付款的申请可以上传付款截图',
        409,
      )
    }
    try {
      return await this.multipart.parse(request, async (input) => {
        if (input.mediaType !== 'IMAGE') {
          proxyNodeRenewalFailure(
            PROXY_NODE_RENEWAL_ERROR_CODES.PROOF_INVALID,
            '请上传 jpg、png 或 webp 格式的付款截图',
          )
        }
        const extension = requireSupportedImage(
          input.declaredMimeType,
          PROXY_NODE_RENEWAL_ERROR_CODES.PROOF_INVALID,
          '请上传 jpg、png 或 webp 格式的付款截图',
        )
        const fileName = buildProxyNodeRenewalProofFilename({
          displayName: row.applicant.displayName,
          extension,
          uploadedAt: new Date(),
        })
        const asset = await this.media.prepare({
          actorUserId,
          allowedTypes: ['IMAGE'],
          requestedType: 'IMAGE',
          declaredMimeType: input.declaredMimeType,
          originalFilename: fileName,
          pool: PROXY_NODE_RENEWAL_PROOF_POOL,
          stream: input.stream,
        })
        const marked = await this.prisma.mediaAsset.updateMany({
          where: { id: asset.id, status: 'UPLOADING', createdByUserId: actorUserId, uploadPurpose: null },
          data: { uploadPurpose: PROXY_NODE_RENEWAL_PROOF_UPLOAD_PURPOSE },
        })
        if (marked.count !== 1) {
          proxyNodeRenewalFailure(
            PROXY_NODE_RENEWAL_ERROR_CODES.PROOF_UNAVAILABLE,
            '上传状态已变化，请重新上传',
            409,
          )
        }
        return { mediaAssetId: asset.id, fileName }
      })
    }
    catch (error) {
      return mapUploadError(error, {
        invalid: PROXY_NODE_RENEWAL_ERROR_CODES.PROOF_INVALID,
        tooLarge: PROXY_NODE_RENEWAL_ERROR_CODES.PROOF_TOO_LARGE,
        unavailable: '付款截图',
      })
    }
  }

  /**
   * 补码/付款事务内认领图片：锁媒体行、校验归属/用途/形状/对象字节，必要时激活。
   * 任何一步失败整体回滚，申请保持原状态，暂存媒体可在有效期内容重试。
   */
  async attach(
    transaction: Prisma.TransactionClient,
    input: {
      readonly actorUserId: string
      readonly mediaAssetId: string
      readonly purpose: typeof PROXY_NODE_RENEWAL_QR_UPLOAD_PURPOSE | typeof PROXY_NODE_RENEWAL_PROOF_UPLOAD_PURPOSE
      readonly unavailableCode: string
      readonly label: string
    },
  ): Promise<void> {
    const locks = await transaction.$queryRaw<Array<{ readonly id: string }>>(Prisma.sql`
      SELECT id FROM media_assets WHERE id = CAST(${input.mediaAssetId} AS uuid) FOR UPDATE
    `)
    if (locks.length !== 1) {
      proxyNodeRenewalFailure(input.unavailableCode, `所选${input.label}当前不可用`, 409)
    }
    const asset = await transaction.mediaAsset.findUnique({ where: { id: input.mediaAssetId } })
    if (
      asset === null
      || asset.createdByUserId !== input.actorUserId
      || asset.deletedAt !== null
      || asset.uploadPurpose !== input.purpose
      || asset.mediaType !== 'IMAGE'
      || asset.mimeType === null
      || !PROXY_NODE_RENEWAL_MEDIA_MIME_TYPES.includes(asset.mimeType as (typeof PROXY_NODE_RENEWAL_MEDIA_MIME_TYPES)[number])
      || asset.objectKey === null
      || asset.checksumSha256 === null
      || !/^[a-f0-9]{64}$/u.test(asset.checksumSha256)
      || asset.sizeBytes === null
      || asset.sizeBytes <= 0n
      || asset.sizeBytes > PROXY_NODE_RENEWAL_MEDIA_MAX_BYTES
      || (asset.status !== 'READY' && asset.status !== 'UPLOADING')
      || (asset.status === 'UPLOADING'
        && (asset.uploadExpiresAt === null || asset.uploadExpiresAt.getTime() <= Date.now()))
    ) {
      proxyNodeRenewalFailure(input.unavailableCode, `所选${input.label}当前不可用`, 409)
    }

    try {
      const key = requireMediaObjectKeyNamespace(asset.objectKey, 'assets')
      const stat = await this.delivery.stat(key)
      if (stat === null || stat.sizeBytes !== asset.sizeBytes) {
        proxyNodeRenewalFailure(input.unavailableCode, `所选${input.label}当前不可用`, 409)
      }
      const stored = await this.delivery.open(key)
      const hash = createHash('sha256')
      let size = 0n
      try {
        for await (const chunk of stored.stream) {
          const bytes = Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk as Uint8Array)
          size += BigInt(bytes.length)
          if (size > asset.sizeBytes) {
            proxyNodeRenewalFailure(input.unavailableCode, `所选${input.label}当前不可用`, 409)
          }
          hash.update(bytes)
        }
      }
      finally {
        stored.stream.destroy()
      }
      if (size !== asset.sizeBytes || hash.digest('hex') !== asset.checksumSha256) {
        proxyNodeRenewalFailure(input.unavailableCode, `所选${input.label}当前不可用`, 409)
      }
    }
    catch (error) {
      if (error instanceof ApiException) throw error
      proxyNodeRenewalFailure('MEDIA_STORAGE_UNAVAILABLE', `${input.label}存储暂时不可用，请稍后重试`, 503)
    }

    if (asset.status === 'UPLOADING') {
      await this.media.activate(transaction, asset.id)
    }
  }

  async content(
    asset: ProxyNodeRenewalMediaAsset,
    method: 'GET' | 'HEAD',
    unavailableCode: string,
  ): Promise<ProxyNodeRenewalMediaContent> {
    if (
      asset.objectKey === null
      || asset.sizeBytes === null
      || asset.mimeType === null
      || !PROXY_NODE_RENEWAL_MEDIA_MIME_TYPES.includes(asset.mimeType as (typeof PROXY_NODE_RENEWAL_MEDIA_MIME_TYPES)[number])
    ) {
      proxyNodeRenewalFailure(unavailableCode, '这条申请还没有可读取的图片', 404)
    }
    try {
      const key = requireMediaObjectKeyNamespace(asset.objectKey, 'assets')
      const stat = await this.delivery.stat(key)
      if (stat === null || stat.sizeBytes !== asset.sizeBytes) {
        proxyNodeRenewalFailure('MEDIA_STORAGE_UNAVAILABLE', '图片暂时无法读取', 503)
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
      proxyNodeRenewalFailure('MEDIA_STORAGE_UNAVAILABLE', '图片暂时无法读取', 503)
    }
  }
}
