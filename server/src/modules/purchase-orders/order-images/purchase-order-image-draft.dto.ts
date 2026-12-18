import { ApiProperty } from '@nestjs/swagger'
import { IsBoolean, IsInt, IsUUID, Max, Min, ValidateIf } from 'class-validator'

import { PurchaseOrderIdParamDto } from '../dto/purchase-order-query.dto'

export class PurchaseOrderGenerateImageDraftRequestDto {
  @ApiProperty({ type: 'integer', minimum: 1, maximum: Number.MAX_SAFE_INTEGER, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 })
  @IsInt()
  @Min(1)
  @Max(Number.MAX_SAFE_INTEGER)
  expectedVersion!: number

  @ApiProperty({ type: 'boolean', required: false, default: false, description: '主动重新生成；默认复用同一订单版本的有效图片。', example: true })
  @ValidateIf((_object, value: unknown) => value !== undefined)
  @IsBoolean()
  regenerate?: boolean
}

export class PurchaseOrderImageDraftIdParamDto extends PurchaseOrderIdParamDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '草稿标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  draftId!: string
}

export class PurchaseOrderImageGeneratedByDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '展示名称。', example: '示例名称' }) readonly displayName!: string
  @ApiProperty({ type: 'string', nullable: true, description: '头像访问地址。', example: '/api/example/avatar' }) readonly avatarUrl!: string | null
}

export class PurchaseOrderImageDraftDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', format: 'uuid', description: '采购订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly purchaseOrderId!: string
  @ApiProperty({ type: 'integer', minimum: 1, description: '订单版本。', example: 1 }) readonly orderVersion!: number
  @ApiProperty({ type: 'string', description: '模板版本。', example: '示例文本' }) readonly templateVersion!: string
  @ApiProperty({ type: 'string', format: 'date-time', description: '已生成时间。', example: '2026-12-01T08:00:00.000Z' }) readonly generatedAt!: string
  @ApiProperty({ type: PurchaseOrderImageGeneratedByDto }) readonly generatedBy!: PurchaseOrderImageGeneratedByDto
  @ApiProperty({ type: 'string', description: '仅当前登录会话可读取的采购单图片内容地址。', example: '/api/example/content' }) readonly contentUrl!: string
  @ApiProperty({ type: 'boolean', description: '图片与当前订单版本及内容一致，可以用于审核。', example: true }) readonly isCurrent!: boolean
}

export class PurchaseOrderImageDraftResponseDto {
  @ApiProperty({ type: PurchaseOrderImageDraftDto, nullable: true , description: '草稿。' }) readonly draft!: PurchaseOrderImageDraftDto | null
}
