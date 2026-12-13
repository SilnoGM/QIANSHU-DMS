import type { Readable } from 'node:stream'

import { HttpStatus, Injectable } from '@nestjs/common'

import { PrismaService } from '../../infrastructure/database/prisma.service'
import { ApiException } from '../../infrastructure/http/api.exception'
import { AccessControlService } from '../access-control/access-control.service'
import { COMMUNITY_PERMISSION_CODES } from '../access-control/permission.constants'
import { MediaAssetLifecycleError, MediaAssetService } from '../media/media-asset.service'
import { MediaContentDeliveryService } from '../media/media-content-delivery.service'
import { requireMediaObjectKeyNamespace } from '../media/media-storage'
import type { SalesOrderDocumentMultipartRequest } from '../sales-orders/documents/sales-order-document-multipart.parser'
import { SalesOrderDocumentMultipartParser } from '../sales-orders/documents/sales-order-document-multipart.parser'
import {
  COMMUNITY_POST_IMAGE_MAX_BYTES,
  COMMUNITY_POST_IMAGE_MIME_TYPES,
} from './community-content'
import type { CommunityPostImageUploadDto } from './community.dto'

const COMMUNITY_MANAGE_PERMISSION = COMMUNITY_PERMISSION_CODES[0]
const COMMUNITY_IMAGE_POOL = 'community'
const COMMUNITY_POST_IMAGE_PURPOSE = 'COMMUNITY_POST_IMAGE'

export interface CommunityPostImageContent {
  readonly headers: Record<string, string>
  stream?: Readable
}

function imageFailure(code: string, message: string, status = HttpStatus.UNPROCESSABLE_ENTITY): never {
  throw new ApiException(status, code, message)
}

function contentDispositionFilename(originalFilename: string): string {
  return originalFilename.replace(/[^A-Za-z0-9._ -]/gu, '_').slice(0, 180) || 'community-post-image.jpg'
}

@Injectable()
export class CommunityPostImageService {
  private readonly multipart = new SalesOrderDocumentMultipartParser()

  constructor(
    private readonly prisma: PrismaService,
    private readonly media: MediaAssetService,
    private readonly delivery: MediaContentDeliveryService,
    private readonly access: AccessControlService,
  ) {}

  async upload(actorUserId: string, request: SalesOrderDocumentMultipartRequest): Promise<CommunityPostImageUploadDto> {
    try {
      return await this.multipart.parse(request, async (input) => {
        if (
          input.mediaType !== 'IMAGE'
          || input.declaredMimeType === null
          || !COMMUNITY_POST_IMAGE_MIME_TYPES.includes(
            input.declaredMimeType as typeof COMMUNITY_POST_IMAGE_MIME_TYPES[number],
          )
        ) {
          imageFailure('COMMUNITY_POST_IMAGE_INVALID', '仅支持 JPEG、PNG、WebP 图片')
        }
        const asset = await this.media.prepare({
          actorUserId,
          allowedTypes: ['IMAGE'],
          requestedType: 'IMAGE',
          declaredMimeType: input.declaredMimeType,
          originalFilename: input.originalFilename,
          pool: COMMUNITY_IMAGE_POOL,
          stream: input.stream,
        })
        if (asset.trustedMetadata.sizeBytes > COMMUNITY_POST_IMAGE_MAX_BYTES) {
          await this.media.fail(asset.id, 'MEDIA_ASSET_CONTENT_TOO_LARGE')
          imageFailure('COMMUNITY_POST_IMAGE_TOO_LARGE', '正文图片不得超过 5 MiB')
        }
        const marked = await this.prisma.mediaAsset.updateMany({
          where: {
            id: asset.id,
            status: 'UPLOADING',
            createdByUserId: actorUserId,
            uploadPurpose: null,
          },
          data: { uploadPurpose: COMMUNITY_POST_IMAGE_PURPOSE },
        })
        if (marked.count !== 1) {
          imageFailure('COMMUNITY_POST_IMAGE_UNAVAILABLE', '图片上传状态已变化，请重新上传', HttpStatus.CONFLICT)
        }
        return {
          mediaAssetId: asset.id,
          fileName: input.originalFilename,
        }
      })
    }
    catch (error) {
      if (error instanceof MediaAssetLifecycleError) {
        if (error.code === 'MEDIA_ASSET_CONTENT_TOO_LARGE') {
          imageFailure('COMMUNITY_POST_IMAGE_TOO_LARGE', '正文图片不得超过 5 MiB')
        }
        if ([
          'MEDIA_ASSET_STORAGE_FAILED',
          'MEDIA_ASSET_VALIDATOR_UNAVAILABLE',
          'MEDIA_ASSET_PERSISTENCE_FAILED',
        ].includes(error.code)) {
          imageFailure('MEDIA_STORAGE_UNAVAILABLE', '图片存储暂时不可用，请稍后重试', HttpStatus.SERVICE_UNAVAILABLE)
        }
        imageFailure('COMMUNITY_POST_IMAGE_INVALID', '图片内容无效，请重新选择')
      }
      if (error instanceof ApiException) {
        if (error.code === 'SALES_ORDER_DOCUMENT_CONTENT_TOO_LARGE') {
          imageFailure('COMMUNITY_POST_IMAGE_TOO_LARGE', '正文图片不得超过 5 MiB')
        }
        if (error.code === 'SALES_ORDER_DOCUMENT_MULTIPART_INVALID') {
          imageFailure('COMMUNITY_POST_IMAGE_INVALID', '每次只能上传一张完整图片')
        }
        throw error
      }
      imageFailure('MEDIA_STORAGE_UNAVAILABLE', '图片存储暂时不可用，请稍后重试', HttpStatus.SERVICE_UNAVAILABLE)
    }
  }

  async content(actorUserId: string, assetId: string, method: 'GET' | 'HEAD'): Promise<CommunityPostImageContent> {
    const asset = await this.prisma.mediaAsset.findUnique({
      where: { id: assetId },
      select: {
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
        communityPostImages: {
          select: {
            post: {
              select: { status: true },
            },
          },
        },
      },
    })
    const missing = (): never => imageFailure(
      'COMMUNITY_POST_IMAGE_NOT_FOUND',
      '图片不存在或当前不可访问',
      HttpStatus.NOT_FOUND,
    )
    if (
      asset === null
      || asset.deletedAt !== null
      || asset.uploadPurpose !== COMMUNITY_POST_IMAGE_PURPOSE
      || asset.mediaType !== 'IMAGE'
      || asset.mimeType === null
      || !COMMUNITY_POST_IMAGE_MIME_TYPES.includes(asset.mimeType as typeof COMMUNITY_POST_IMAGE_MIME_TYPES[number])
      || asset.sizeBytes === null
      || asset.sizeBytes <= 0n
      || asset.sizeBytes > COMMUNITY_POST_IMAGE_MAX_BYTES
      || asset.objectKey === null
      || asset.checksumSha256 === null
    ) {
      return missing()
    }
    const mimeType = asset.mimeType
    const objectKey = asset.objectKey
    const sizeBytes = asset.sizeBytes
    const originalFilename = asset.originalFilename

    if (asset.status === 'UPLOADING') {
      if (
        asset.createdByUserId !== actorUserId
        || asset.uploadExpiresAt === null
        || asset.uploadExpiresAt.getTime() <= Date.now()
      ) {
        return missing()
      }
    }
    else if (asset.status === 'READY') {
      const reference = asset.communityPostImages[0]
      if (reference === undefined) {
        return missing()
      }
      if (reference.post.status !== 'PUBLISHED') {
        const permissions = await this.access.getPermissionCodes(actorUserId)
        if (!permissions.includes(COMMUNITY_MANAGE_PERMISSION)) {
          return missing()
        }
      }
    }
    else {
      return missing()
    }

    try {
      const key = requireMediaObjectKeyNamespace(objectKey, 'assets')
      const stat = await this.delivery.stat(key)
      if (stat === null || stat.sizeBytes !== sizeBytes) {
        return missing()
      }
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
      if (error instanceof ApiException) {
        throw error
      }
      imageFailure('MEDIA_STORAGE_UNAVAILABLE', '图片暂时无法读取', HttpStatus.SERVICE_UNAVAILABLE)
    }
  }
}
