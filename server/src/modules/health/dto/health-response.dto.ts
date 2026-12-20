import {
  ApiProperty,
  type ApiPropertyOptions,
} from '@nestjs/swagger'

export type HealthIndicatorMap = Record<
  string,
  { status: string; [key: string]: unknown }
>

const HEALTH_INDICATOR_MAP_PROPERTY = {
  type: 'object',
  additionalProperties: {
    type: 'object',
    properties: {
      status: { type: 'string', description: '探针状态。', example: 'up' },
    },
    required: ['status'],
    additionalProperties: true,
  },
} satisfies ApiPropertyOptions

export class HealthSuccessResponseDto {
  @ApiProperty({ type: 'string', enum: ['ok'], description: '健康状态：ok 表示服务正常。', example: 'ok' })
  status!: 'ok'

  @ApiProperty({ ...HEALTH_INDICATOR_MAP_PROPERTY, description: '各健康探针的详细信息映射。' })
  info!: HealthIndicatorMap

  @ApiProperty({ ...HEALTH_INDICATOR_MAP_PROPERTY, description: '各健康探针的错误信息映射。' })
  error!: HealthIndicatorMap

  @ApiProperty({ ...HEALTH_INDICATOR_MAP_PROPERTY, description: '各健康探针的附加详情映射。' })
  details!: HealthIndicatorMap
}

export class HealthFailureResponseDto {
  @ApiProperty({ type: 'string', enum: ['error'], description: '健康状态：error 表示服务异常。', example: 'error' })
  status!: 'error'

  @ApiProperty({ ...HEALTH_INDICATOR_MAP_PROPERTY, description: '各健康探针的详细信息映射。' })
  info!: HealthIndicatorMap

  @ApiProperty({ ...HEALTH_INDICATOR_MAP_PROPERTY, description: '各健康探针的错误信息映射。' })
  error!: HealthIndicatorMap

  @ApiProperty({ ...HEALTH_INDICATOR_MAP_PROPERTY, description: '各健康探针的附加详情映射。' })
  details!: HealthIndicatorMap
}
