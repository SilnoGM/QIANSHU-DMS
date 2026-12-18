import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { ArrayMaxSize, ArrayMinSize, IsArray, IsInt, IsOptional, IsString, IsUUID, Matches, Max, Min } from 'class-validator'

import { ShipmentLoadGroupStatus } from '../../../generated/prisma/enums'
import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'
import { MAX_LOAD_GROUP_MEMBERS, MIN_LOAD_GROUP_MEMBERS } from './shipment-load-group.logic'

const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/iu

export class CreateShipmentLoadGroupDto {
  @ApiProperty({ type: [String], format: 'uuid', minItems: MIN_LOAD_GROUP_MEMBERS, maxItems: MAX_LOAD_GROUP_MEMBERS, description: '货件标识列表。', example: ["00000000-0000-4000-8000-000000000001"] })
  @IsArray()
  @ArrayMinSize(MIN_LOAD_GROUP_MEMBERS)
  @ArrayMaxSize(MAX_LOAD_GROUP_MEMBERS)
  @IsUUID('4', { each: true })
  shipmentIds!: string[]

  @ApiProperty({ type: 'string', format: 'uuid', description: '组主货件；装柜行只关联该货件', example: '00000000-0000-4000-8000-000000000001' })
  @Matches(UUID_PATTERN)
  primaryShipmentId!: string

  @ApiProperty({ type: 'string', format: 'uuid', description: '唯一请求标识；重试必须复用相同载荷', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  requestKey!: string
}

export class ReleaseShipmentLoadGroupDto {
  @ApiProperty({ minimum: 1, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 })
  @IsInt()
  @Min(1)
  @Max(2_147_483_647)
  expectedVersion!: number

  @ApiPropertyOptional({ type: 'string', maxLength: 500, nullable: true, description: '原因说明。', example: '示例原因' })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(0, 500)
  reason?: string | null
}

export class ShipmentLoadGroupIdParamDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '分组标识。', example: '00000000-0000-4000-8000-000000000001' })
  @Matches(UUID_PATTERN)
  groupId!: string
}

export class ShipmentLoadGroupMemberDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '货件唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly shipmentId!: string
  @ApiProperty({ type: 'string', nullable: true, maxLength: 64, description: '货件编号。', example: 'SH/20261201-0001' }) readonly shipmentNo!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '唛头文字。', example: 'EXAMPLE-001' }) readonly shippingMarkText!: string | null
  @ApiProperty({ type: 'boolean', description: '是否主要。', example: true }) readonly isPrimary!: boolean
}

export class ShipmentLoadGroupDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', format: 'uuid', description: '采购订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly purchaseOrderId!: string
  @ApiProperty({ type: 'string', format: 'uuid', description: '归属人销售订单标识。', example: '00000000-0000-4000-8000-000000000001' }) readonly ownerSalesOrderId!: string
  @ApiProperty({ type: 'string', format: 'uuid', description: '主要货件标识。', example: '00000000-0000-4000-8000-000000000001' }) readonly primaryShipmentId!: string
  @ApiProperty({ enum: ShipmentLoadGroupStatus , description: '当前状态。可选值：ACTIVE=生效；RELEASED=已放行；ARCHIVED=已归档。', example: 'ACTIVE' }) readonly status!: ShipmentLoadGroupStatus
  @ApiProperty({ minimum: 1 , description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) readonly version!: number
  @ApiProperty({ type: () => [ShipmentLoadGroupMemberDto], description: '成员。' }) readonly members!: readonly ShipmentLoadGroupMemberDto[]
}
