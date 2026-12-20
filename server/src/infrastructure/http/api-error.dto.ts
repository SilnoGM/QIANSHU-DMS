import {
  ApiProperty,
  ApiPropertyOptional,
} from '@nestjs/swagger'

export type ApiFieldErrors = Record<string, string[]>

/**
 * 业务校验的结构化定位信息，供客户端精确跳转到出错项。
 * 通用字段保持可选，避免把某个业务域的模型耦合进公共错误契约。
 */
export class ApiErrorIssue {
  @ApiProperty({ description: '问题码。', example: 'CHANNEL_CONTENT_INVALID' })
  code!: string

  @ApiProperty({ description: '问题说明。', example: '渠道内容不合法' })
  message!: string

  @ApiPropertyOptional({ description: '出错字段路径，例如 content 或 cover.mediaAssetId', example: 'content' })
  field?: string

  @ApiPropertyOptional({ description: '出错项在所属集合中的 0-based 序号', example: 0 })
  itemIndex?: number

  @ApiPropertyOptional({ description: '业务渠道标识，例如 IN_APP 或 WECOM', example: 'IN_APP' })
  channel?: string
}

export class ApiError {
  @ApiProperty({ description: '错误码。', example: 'INTERNAL_ERROR' })
  code!: string

  @ApiProperty({ description: '公开错误信息。', example: '服务器内部错误' })
  message!: string

  @ApiPropertyOptional({
    description: '字段校验错误映射。',
    type: 'object',
    additionalProperties: {
      type: 'array',
      items: { type: 'string' },
    },
  })
  fieldErrors?: ApiFieldErrors

  @ApiPropertyOptional({
    type: () => [ApiErrorIssue],
    description: '结构化业务校验问题；客户端可据此定位渠道、消息项与字段',
  })
  issues?: ApiErrorIssue[]

  @ApiProperty({ description: '服务端生成的请求 ID。', example: 'req_00000000-0000-4000-8000-000000000001' })
  requestId!: string
}
