import { applyDecorators, HttpStatus } from '@nestjs/common'
import { ApiHeader, ApiQuery, type ApiResponseOptions } from '@nestjs/swagger'

import { ApiApplicationContract } from '../../../openapi/api-contract.decorator'
import { ApiContractResponse } from '../../../openapi/contract-response.decorator'
import {
  MEDIA_VARIANT_CACHE_CONTROL,
  MEDIA_VARIANT_NAMES,
} from '../../media/media-variant.service'
import { PRIVATE_NO_STORE_CACHE_CONTROL } from '../../../infrastructure/http/private-no-store.interceptor'

const PRODUCT_MEDIA_CONTENT_RESPONSE_HEADERS: NonNullable<
  ApiResponseOptions['headers']
> = {
  'Accept-Ranges': {
    description: '字节范围能力由所选私有交付模式实现；派生变体仅返回完整内容。',
    schema: { type: 'string', enum: ['bytes', 'none'] },
  },
  // 原件路由的默认策略仍是 no-store，商品主路由按不可变内容放宽为长期私有缓存；
  // 派生变体由不可变原件确定性生成，任何路由上都返回长期私有缓存。
  'Cache-Control': {
    description: '按路由元数据与表示类型选择的私有缓存策略。',
    schema: {
      type: 'string',
      enum: [PRIVATE_NO_STORE_CACHE_CONTROL, MEDIA_VARIANT_CACHE_CONTROL],
    },
  },
  'Content-Disposition': {
    description: '使用清理后的 ASCII 文件名内联展示。',
    schema: { type: 'string' },
  },
  'Content-Length': {
    description: '实际交付表示的长度。',
    schema: { type: 'string', pattern: '^\\d+$' },
  },
  'Content-Range': {
    description: '已选或不满足的字节范围，用于内容交付。',
    schema: { type: 'string', pattern: '^bytes ' },
  },
  'Content-Type': {
    description: '由已校验的持久化元数据推导的可信媒体类型。',
    schema: {
      type: 'string',
      enum: [
        'image/jpeg',
        'image/png',
        'image/webp',
        'video/mp4',
        'video/quicktime',
        'video/webm',
        'video/x-m4v',
      ],
    },
  },
  ETag: {
    description: '条件请求使用的强 ETag。',
    schema: { type: 'string' },
  },
  'X-Accel-Redirect': {
    description: '授权后可选的受保护内部代理位置。',
    schema: { type: 'string' },
  },
  'X-Content-Type-Options': {
    schema: { type: 'string', enum: ['nosniff'] },
  },
}

const PRODUCT_MEDIA_CONTENT = {
  'image/jpeg': { schema: { type: 'string', format: 'binary' } },
  'image/png': { schema: { type: 'string', format: 'binary' } },
  'image/webp': { schema: { type: 'string', format: 'binary' } },
  'video/mp4': { schema: { type: 'string', format: 'binary' } },
  'video/quicktime': { schema: { type: 'string', format: 'binary' } },
  'video/webm': { schema: { type: 'string', format: 'binary' } },
  'video/x-m4v': { schema: { type: 'string', format: 'binary' } },
} as const

/**
 * GET 与 HEAD 共享同一授权、条件请求及私有交付契约；仅 GET 声明 binary body。
 * application 模式由 Nest 返回完整或单区间内容，internal_redirect 模式继续交给 Nginx。
 */
export interface ProductMediaContentContractOptions {
  readonly operationId?: string
  /** 面向调用方的操作摘要，未提供时按 GET/HEAD 使用默认文案。 */
  readonly summary?: string
  /** 面向调用方的操作说明，与成功响应描述相互独立。 */
  readonly operationDescription?: string
  readonly notFoundCode?: string
  /** 200/206 成功响应描述，未提供时使用中文默认文案。 */
  readonly description?: string
}

export function ApiProductMediaContentContract(
  method: 'GET' | 'HEAD',
  options: ProductMediaContentContractOptions = {},
): MethodDecorator {
  const defaultSummary = method === 'GET'
    ? '读取产品媒体内容'
    : '读取产品媒体内容响应头'
  const defaultOperationDescription = method === 'GET'
    ? '读取授权范围内的产品媒体二进制内容；支持变体、条件请求与字节范围。'
    : '读取授权范围内产品媒体内容的响应头信息，不返回响应体。'
  return applyDecorators(
    ApiQuery({
      name: 'variant',
      required: false,
      description:
        '派生展示变体：thumb（仅图片）或 poster（仅视频）；按需生成并私有缓存于浏览器。',
      schema: {
        type: 'string',
        enum: [...MEDIA_VARIANT_NAMES],
        example: 'thumb',
      },
    }),
    ApiHeader({
      name: 'If-None-Match',
      required: false,
      description: '条件请求 ETag；匹配时返回 304。',
      schema: { type: 'string', example: 'W/"example-etag"' },
    }),
    ApiHeader({
      name: 'Range',
      required: false,
      description: '单区间字节范围请求。',
      schema: { type: 'string', pattern: '^bytes=', example: 'bytes=0-1023' },
    }),
    ApiContractResponse({
      status: HttpStatus.OK,
      description: options.description ?? '授权访问的私有产品媒体内容。',
      headers: PRODUCT_MEDIA_CONTENT_RESPONSE_HEADERS,
      ...(method === 'GET' ? { content: PRODUCT_MEDIA_CONTENT } : {}),
    }),
    ApiContractResponse({
      status: HttpStatus.PARTIAL_CONTENT,
      description: options.description ?? '授权访问的私有产品媒体字节范围内容。',
      headers: PRODUCT_MEDIA_CONTENT_RESPONSE_HEADERS,
      ...(method === 'GET' ? { content: PRODUCT_MEDIA_CONTENT } : {}),
    }),
    ApiContractResponse({
      status: HttpStatus.NOT_MODIFIED,
      description: '当前资源的 ETag 与 If-None-Match 一致，内容未修改。',
      headers: {
        'Accept-Ranges': PRODUCT_MEDIA_CONTENT_RESPONSE_HEADERS['Accept-Ranges'],
        'Cache-Control': PRODUCT_MEDIA_CONTENT_RESPONSE_HEADERS['Cache-Control'],
        ETag: PRODUCT_MEDIA_CONTENT_RESPONSE_HEADERS.ETag,
        'X-Content-Type-Options':
          PRODUCT_MEDIA_CONTENT_RESPONSE_HEADERS['X-Content-Type-Options'],
      },
    }),
    ApiContractResponse({
      status: HttpStatus.REQUESTED_RANGE_NOT_SATISFIABLE,
      description: '请求的字节范围无效或无法满足。',
      headers: {
        'Accept-Ranges': PRODUCT_MEDIA_CONTENT_RESPONSE_HEADERS['Accept-Ranges'],
        'Cache-Control': PRODUCT_MEDIA_CONTENT_RESPONSE_HEADERS['Cache-Control'],
        'Content-Range': PRODUCT_MEDIA_CONTENT_RESPONSE_HEADERS['Content-Range'],
        ETag: PRODUCT_MEDIA_CONTENT_RESPONSE_HEADERS.ETag,
        'X-Content-Type-Options':
          PRODUCT_MEDIA_CONTENT_RESPONSE_HEADERS['X-Content-Type-Options'],
      },
    }),
    ApiApplicationContract({
      operationId: options.operationId ?? (method === 'GET'
        ? 'products_get_media_content'
        : 'products_head_media_content'),
      summary: options.summary ?? defaultSummary,
      description: options.operationDescription ?? defaultOperationDescription,
      session: 'required',
      authorization: true,
      badRequest: true,
      resourceLocator: true,
      validation: true,
      // 不设置 privateNoStore：缓存策略按「路由元数据 + 表示种类」在两档之间选择，
      // 由上方响应头里的 Cache-Control 枚举如实声明；错误响应仍由异常过滤器固定 no-store。
      errors: [
        {
          status: 403,
          codes: ['FORBIDDEN', 'PASSWORD_CHANGE_REQUIRED'],
        },
        { status: 404, codes: [options.notFoundCode ?? 'PRODUCT_MEDIA_NOT_FOUND'] },
        { status: 422, codes: ['VALIDATION_FAILED'] },
        { status: 503, codes: ['MEDIA_STORAGE_UNAVAILABLE'] },
      ],
    }),
  )
}
