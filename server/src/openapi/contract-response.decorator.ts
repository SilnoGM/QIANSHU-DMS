import {
  ApiResponse,
  type ApiResponseOptions,
} from '@nestjs/swagger'

import { REQUEST_ID_HEADER } from '../app.constants'

const HTTP_NO_CONTENT = 204

/**
 * 未显式提供 description 时的统一中文响应描述。
 * 错误响应在每个操作上高度重复，集中生成可避免逐条手写造成文案漂移或遗漏。
 */
const DEFAULT_RESPONSE_DESCRIPTIONS: Readonly<Record<string, string>> = {
  '200': '请求成功',
  '201': '创建成功',
  '202': '请求已接受',
  '204': '无响应内容',
  '206': '部分内容响应',
  '304': '资源未修改',
  '400': '请求格式错误',
  '401': '未登录或登录已失效',
  '403': '没有权限执行此操作',
  '404': '请求的资源不存在',
  '409': '请求与当前资源状态冲突',
  '413': '请求体过大',
  '415': '不支持的媒体类型',
  '416': '请求范围无法满足',
  '422': '请求参数校验失败',
  '429': '请求过于频繁',
  '500': '服务器内部错误',
  '503': '服务暂不可用',
}

function hasOwnProperty(
  value: object,
  property: PropertyKey,
): boolean {
  return Object.prototype.hasOwnProperty.call(value, property)
}

/**
 * 按状态码解析默认响应描述；显式非空 description 始终优先。
 * 该函数只处理文档元数据，不影响运行时响应状态或响应体。
 */
export function defaultResponseDescription(
  status: number | string | undefined,
): string {
  if (status === undefined) {
    return '响应结果'
  }
  return DEFAULT_RESPONSE_DESCRIPTIONS[String(status)] ?? '响应结果'
}

function resolveResponseDescription(options: ApiResponseOptions): string {
  const description = (options as { description?: unknown }).description
  if (typeof description === 'string' && description.trim().length > 0) {
    return description
  }
  return defaultResponseDescription(options.status)
}

/**
 * 为已声明响应统一补充 Request ID Header 与中文描述，同时在定义阶段拒绝带 body 的 204。
 * 该约束靠 decorator 集中执行，避免不同 Controller 各自复制 Header 或误写空响应。
 */
export function ApiContractResponse(
  options: ApiResponseOptions,
): MethodDecorator {
  if (
    options.status === HTTP_NO_CONTENT &&
    (hasOwnProperty(options, 'type') ||
      hasOwnProperty(options, 'schema') ||
      hasOwnProperty(options, 'content'))
  ) {
    throw new Error('OpenAPI 204 response cannot declare a body')
  }

  return ApiResponse({
    ...options,
    description: resolveResponseDescription(options),
    headers: {
      ...options.headers,
      [REQUEST_ID_HEADER]: {
        description: '服务端生成、用于关联请求日志的请求 ID。',
        schema: { type: 'string' },
      },
    },
  })
}
