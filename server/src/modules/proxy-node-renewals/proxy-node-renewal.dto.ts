import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import { IsIn, IsInt, IsOptional, IsString, IsUUID, Matches, Max, MaxLength, Min } from 'class-validator'

import {
  PROXY_NODE_RENEWAL_REASON_MAX_LENGTH,
  PROXY_NODE_RENEWAL_STATUS_FILTER_VALUES,
  PROXY_NODE_RENEWAL_STATUS_VALUES,
  type ProxyNodeRenewalStatusFilterValue,
  type ProxyNodeRenewalStatusValue,
} from './proxy-node-renewal.contract'

const AMOUNT_PATTERN = /^(?:0|[1-9]\d{0,27})(?:\.\d{1,2})?$/u
const NON_BLANK_PATTERN = /\S/u

export class ProxyNodeRenewalIdDto {
  @ApiProperty({ format: 'uuid' }) @IsUUID('4') id!: string
}

/** 运营新增申请只选择本人节点；节点快照与状态由服务端读取节点后写入。 */
export class CreateProxyNodeRenewalDto {
  @ApiProperty({ format: 'uuid', description: '本人绑定的静态节点 id；不传金额、时长或备注。' })
  @IsUUID('4') proxyNodeId!: string
}

export class ProxyNodeRenewalVersionDto {
  @ApiProperty({ type: 'integer', minimum: 1, description: '客户端读到的申请版本号。' })
  @Type(() => Number) @IsInt() @Min(1) expectedVersion!: number
}

export class RejectProxyNodeRenewalDto extends ProxyNodeRenewalVersionDto {
  @ApiProperty({ maxLength: PROXY_NODE_RENEWAL_REASON_MAX_LENGTH, description: '驳回原因，必填。' })
  @IsString() @Matches(NON_BLANK_PATTERN) @MaxLength(PROXY_NODE_RENEWAL_REASON_MAX_LENGTH) reason!: string
}

export class VoidProxyNodeRenewalDto extends ProxyNodeRenewalVersionDto {
  @ApiProperty({ maxLength: PROXY_NODE_RENEWAL_REASON_MAX_LENGTH, description: '作废原因，必填；资金批次按原金额整单冲正。' })
  @IsString() @Matches(NON_BLANK_PATTERN) @MaxLength(PROXY_NODE_RENEWAL_REASON_MAX_LENGTH) reason!: string
}

/**
 * IPFoxy 节点补收款码：管理员上传收款码后申请转入待付款并触发申请事件。
 * 收款码只允许回填一次，重复提交由服务端按 409 拒绝。
 */
export class SupplementProxyNodeRenewalPaymentCodeDto extends ProxyNodeRenewalVersionDto {
  @ApiProperty({ format: 'uuid', description: '管理员补传的收款码媒体资产 id。' })
  @IsUUID('4') paymentQrMediaAssetId!: string
}

export class PayProxyNodeRenewalDto extends ProxyNodeRenewalVersionDto {
  @ApiProperty({
    type: 'string',
    pattern: '^(?:0|[1-9]\\d{0,27})(?:\\.\\d{1,2})?$',
    example: '3680.00',
    description: '财务回填的实际续费花费金额（CNY），按该金额与申请人分成比例分摊到个人与公司账户。',
  })
  @IsString() @Matches(AMOUNT_PATTERN) renewalCostCny!: string

  @ApiProperty({ format: 'uuid', description: '财务上传并预览后的付款截图媒体资产 id。' })
  @IsUUID('4') paymentProofMediaAssetId!: string
}

export class ProxyNodeRenewalListQueryDto {
  @ApiPropertyOptional({ default: 1 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) page?: number
  @ApiPropertyOptional({ default: 20, maximum: 100 })
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) pageSize?: number
  @ApiPropertyOptional({ enum: PROXY_NODE_RENEWAL_STATUS_FILTER_VALUES, default: 'ALL' })
  @IsOptional() @IsIn(PROXY_NODE_RENEWAL_STATUS_FILTER_VALUES) status?: ProxyNodeRenewalStatusFilterValue
  @ApiPropertyOptional({ maxLength: 128, description: '按单号、节点地址或地区查询；财务列表还可按申请人姓名查询。' })
  @IsOptional() @IsString() @MaxLength(128) keyword?: string
}

export class ProxyNodeRenewalMediaDto {
  @ApiProperty({ format: 'uuid' }) mediaAssetId!: string
  @ApiProperty({ description: '上传时的展示文件名。' }) fileName!: string
  @ApiProperty({ type: 'string', description: '上传时间，ISO 8601。' }) uploadedAt!: string
}

export class ProxyNodeRenewalPersonDto {
  @ApiProperty({ format: 'uuid' }) id!: string
  @ApiProperty() name!: string
  @ApiPropertyOptional({ type: 'string', nullable: true }) avatarUrl!: string | null
}

export class ProxyNodeRenewalNodeDto {
  @ApiProperty({ format: 'uuid' }) id!: string
  @ApiProperty({ enum: ['IPFOXY', 'MANUAL'], description: '节点来源：IPFOXY 或手动维护 MANUAL。' }) source!: 'IPFOXY' | 'MANUAL'
  @ApiProperty() providerProxyId!: string
  @ApiProperty() host!: string
  @ApiProperty({ type: 'integer' }) port!: number
  @ApiProperty({ enum: ['SOCKS5', 'HTTP', 'SSH', 'VLESS'] }) protocol!: string
  @ApiPropertyOptional({ type: 'string', nullable: true }) countryCode!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) countryName!: string | null
  @ApiProperty() ipType!: string
  @ApiProperty() ipVersion!: string
  @ApiProperty({ type: 'string', format: 'date-time', description: '提交续费申请时的节点到期时间快照。' }) expiresAt!: string
}

export class ProxyNodeRenewalPaymentDto {
  @ApiProperty({ type: 'string', description: '财务回填的续费花费金额（CNY）。' }) renewalCostCny!: string
  @ApiProperty({ type: ProxyNodeRenewalMediaDto }) proof!: ProxyNodeRenewalMediaDto
  @ApiProperty({ type: 'string', description: '付款时间，ISO 8601。' }) paidAt!: string
  @ApiProperty({ type: ProxyNodeRenewalPersonDto }) paidBy!: ProxyNodeRenewalPersonDto
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '资金批次号。' }) fundPostingBatchNo!: string | null
}

export class ProxyNodeRenewalRejectDto {
  @ApiProperty({ type: 'string' }) reviewedAt!: string
  @ApiProperty({ type: ProxyNodeRenewalPersonDto }) reviewedBy!: ProxyNodeRenewalPersonDto
  @ApiProperty() reason!: string
}

export class ProxyNodeRenewalVoidDto {
  @ApiProperty({ type: 'string' }) voidedAt!: string
  @ApiProperty({ type: ProxyNodeRenewalPersonDto }) voidedBy!: ProxyNodeRenewalPersonDto
  @ApiProperty() reason!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '冲正资金批次号。' }) reversalBatchNo!: string | null
}

export class ProxyNodeRenewalDto {
  @ApiProperty({ format: 'uuid' }) id!: string
  @ApiProperty({ type: 'integer', description: '乐观锁版本号；所有写操作必须回传。' }) version!: number
  @ApiProperty() renewalNo!: string
  @ApiProperty({ enum: PROXY_NODE_RENEWAL_STATUS_VALUES }) status!: ProxyNodeRenewalStatusValue
  @ApiProperty({ type: ProxyNodeRenewalNodeDto }) node!: ProxyNodeRenewalNodeDto
  @ApiProperty({ type: ProxyNodeRenewalPersonDto }) applicant!: ProxyNodeRenewalPersonDto
  @ApiProperty({ type: 'string', description: '提交时间，ISO 8601。' }) submittedAt!: string
  @ApiPropertyOptional({ type: ProxyNodeRenewalMediaDto, nullable: true }) paymentQr!: ProxyNodeRenewalMediaDto | null
  @ApiPropertyOptional({ type: ProxyNodeRenewalPaymentDto, nullable: true }) payment!: ProxyNodeRenewalPaymentDto | null
  @ApiPropertyOptional({ type: ProxyNodeRenewalRejectDto, nullable: true }) reject!: ProxyNodeRenewalRejectDto | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) withdrawnAt!: string | null
  @ApiPropertyOptional({ type: ProxyNodeRenewalVoidDto, nullable: true }) void!: ProxyNodeRenewalVoidDto | null
}

/** 运营可选节点摘要：只暴露续费所需字段，不返回密码或专用链接。 */
export class EligibleProxyNodeDto {
  @ApiProperty({ format: 'uuid' }) id!: string
  @ApiProperty({ enum: ['IPFOXY', 'MANUAL'] }) source!: 'IPFOXY' | 'MANUAL'
  @ApiProperty() providerProxyId!: string
  @ApiProperty() host!: string
  @ApiProperty({ type: 'integer' }) port!: number
  @ApiProperty({ enum: ['SOCKS5', 'HTTP', 'SSH', 'VLESS'] }) protocol!: string
  @ApiPropertyOptional({ type: 'string', nullable: true }) countryCode!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) countryName!: string | null
  @ApiProperty() ipType!: string
  @ApiProperty() ipVersion!: string
  @ApiProperty({ type: 'string', format: 'date-time' }) expiresAt!: string
}

export class ProxyNodeRenewalStatusCountDto {
  @ApiProperty({ enum: PROXY_NODE_RENEWAL_STATUS_VALUES }) status!: ProxyNodeRenewalStatusValue
  @ApiProperty({ type: 'integer', minimum: 0 }) count!: number
}

export class ProxyNodeRenewalPageDto {
  @ApiProperty({ type: [ProxyNodeRenewalDto] }) items!: ProxyNodeRenewalDto[]
  @ApiProperty() total!: number
  @ApiProperty() page!: number
  @ApiProperty() pageSize!: number
  @ApiProperty({
    type: [ProxyNodeRenewalStatusCountDto],
    description: '同一数据范围下的各状态数量；与当前分页、状态筛选相互独立',
  }) statusCounts!: ProxyNodeRenewalStatusCountDto[]
}

export class ProxyNodeRenewalMediaUploadDto {
  @ApiProperty({ format: 'uuid' }) mediaAssetId!: string
  @ApiProperty({ description: '自动生成的展示文件名。' }) fileName!: string
}
