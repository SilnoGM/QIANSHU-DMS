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
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') id!: string
}

/** 运营新增申请只选择本人节点；节点快照与状态由服务端读取节点后写入。 */
export class CreateProxyNodeRenewalDto {
  @ApiProperty({ format: 'uuid', description: '本人绑定的静态节点 id；不传金额、时长或备注。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4') proxyNodeId!: string
}

export class ProxyNodeRenewalVersionDto {
  @ApiProperty({ type: 'integer', minimum: 1, description: '客户端读到的申请版本号。', example: 1 })
  @Type(() => Number) @IsInt() @Min(1) expectedVersion!: number
}

export class RejectProxyNodeRenewalDto extends ProxyNodeRenewalVersionDto {
  @ApiProperty({ maxLength: PROXY_NODE_RENEWAL_REASON_MAX_LENGTH, description: '驳回原因，必填。', example: '示例原因' })
  @IsString() @Matches(NON_BLANK_PATTERN) @MaxLength(PROXY_NODE_RENEWAL_REASON_MAX_LENGTH) reason!: string
}

export class VoidProxyNodeRenewalDto extends ProxyNodeRenewalVersionDto {
  @ApiProperty({ maxLength: PROXY_NODE_RENEWAL_REASON_MAX_LENGTH, description: '作废原因，必填；资金批次按原金额整单冲正。', example: '示例原因' })
  @IsString() @Matches(NON_BLANK_PATTERN) @MaxLength(PROXY_NODE_RENEWAL_REASON_MAX_LENGTH) reason!: string
}

/**
 * IPFoxy 节点补收款码：管理员上传收款码后申请转入待付款并触发申请事件。
 * 收款码只允许回填一次，重复提交由服务端按 409 拒绝。
 */
export class SupplementProxyNodeRenewalPaymentCodeDto extends ProxyNodeRenewalVersionDto {
  @ApiProperty({ format: 'uuid', description: '管理员补传的收款码媒体资产 id。', example: '00000000-0000-4000-8000-000000000001' })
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

  @ApiProperty({ format: 'uuid', description: '财务上传并预览后的付款截图媒体资产 id。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4') paymentProofMediaAssetId!: string
}

export class ProxyNodeRenewalListQueryDto {
  @ApiPropertyOptional({ default: 1, description: '页码，从 1 开始。', example: 1 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) page?: number
  @ApiPropertyOptional({ default: 20, maximum: 100, description: '每页返回条数。', example: 20 })
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) pageSize?: number
  @ApiPropertyOptional({ enum: PROXY_NODE_RENEWAL_STATUS_FILTER_VALUES, default: 'ALL', description: '当前状态。可选值：ACTIVE=生效；DISABLED=已停用。', example: 'ACTIVE' })
  @IsOptional() @IsIn(PROXY_NODE_RENEWAL_STATUS_FILTER_VALUES) status?: ProxyNodeRenewalStatusFilterValue
  @ApiPropertyOptional({ maxLength: 128, description: '按单号、节点地址或地区查询；财务列表还可按申请人姓名查询。', example: '示例文本' })
  @IsOptional() @IsString() @MaxLength(128) keyword?: string
}

export class ProxyNodeRenewalMediaDto {
  @ApiProperty({ format: 'uuid', description: '媒体资产唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) mediaAssetId!: string
  @ApiProperty({ description: '上传时的展示文件名。', example: 'example.png' }) fileName!: string
  @ApiProperty({ type: 'string', description: '上传时间，ISO 8601。', example: '2026-12-01T08:00:00.000Z' }) uploadedAt!: string
}

export class ProxyNodeRenewalPersonDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ description: '名称。', example: '示例名称' }) name!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '头像访问地址。', example: '/api/example/avatar' }) avatarUrl!: string | null
}

export class ProxyNodeRenewalNodeDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ enum: ['IPFOXY', 'MANUAL'], description: '节点来源：IPFOXY 或手动维护 MANUAL。', example: 'IPFOXY' }) source!: 'IPFOXY' | 'MANUAL'
  @ApiProperty({ description: '供应商代理标识。', example: '00000000-0000-4000-8000-000000000001' }) providerProxyId!: string
  @ApiProperty({ description: '主机。', example: '示例文本' }) host!: string
  @ApiProperty({ type: 'integer', description: '端口。', example: 1 }) port!: number
  @ApiProperty({ enum: ['SOCKS5', 'HTTP', 'SSH', 'VLESS'], description: '协议。可选值：SOCKS5=SOCKS5；HTTP=HTTP；SSH=SSH；VLESS=VLESS。', example: 'SOCKS5' }) protocol!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '国家编码。', example: '示例地区' }) countryCode!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '国家名称。', example: '示例地区' }) countryName!: string | null
  @ApiProperty({ description: 'IP类型。', example: '示例文本' }) ipType!: string
  @ApiProperty({ description: 'IP版本。', example: '示例文本' }) ipVersion!: string
  @ApiProperty({ type: 'string', format: 'date-time', description: '提交续费申请时的节点到期时间快照。', example: '2026-12-01T08:00:00.000Z' }) expiresAt!: string
}

export class ProxyNodeRenewalPaymentDto {
  @ApiProperty({ type: 'string', description: '财务回填的续费花费金额（CNY）。', example: '3680.00' }) renewalCostCny!: string
  @ApiProperty({ type: ProxyNodeRenewalMediaDto }) proof!: ProxyNodeRenewalMediaDto
  @ApiProperty({ type: 'string', description: '付款时间，ISO 8601。', example: '2026-12-01T08:00:00.000Z' }) paidAt!: string
  @ApiProperty({ type: ProxyNodeRenewalPersonDto }) paidBy!: ProxyNodeRenewalPersonDto
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '资金批次号。', example: 'EXAMPLE-001' }) fundPostingBatchNo!: string | null
}

export class ProxyNodeRenewalRejectDto {
  @ApiProperty({ type: 'string', description: '审核时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) reviewedAt!: string
  @ApiProperty({ type: ProxyNodeRenewalPersonDto }) reviewedBy!: ProxyNodeRenewalPersonDto
  @ApiProperty({ description: '原因说明。', example: '示例原因' }) reason!: string
}

export class ProxyNodeRenewalVoidDto {
  @ApiProperty({ type: 'string', description: '作废时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) voidedAt!: string
  @ApiProperty({ type: ProxyNodeRenewalPersonDto }) voidedBy!: ProxyNodeRenewalPersonDto
  @ApiProperty({ description: '原因说明。', example: '示例原因' }) reason!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '冲正资金批次号。', example: 'EXAMPLE-001' }) reversalBatchNo!: string | null
}

export class ProxyNodeRenewalDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ type: 'integer', description: '乐观锁版本号；所有写操作必须回传。', example: 1 }) version!: number
  @ApiProperty({ description: '续费编号。', example: 'EXAMPLE-001' }) renewalNo!: string
  @ApiProperty({ enum: PROXY_NODE_RENEWAL_STATUS_VALUES, description: '当前状态。可选值：PENDING_PAYMENT_CODE=待处理付款编码；PENDING=待处理；COMPLETED=已完成；REJECTED=已驳回；WITHDRAWN=已撤回；VOIDED=已作废。', example: 'PENDING_PAYMENT_CODE' }) status!: ProxyNodeRenewalStatusValue
  @ApiProperty({ type: ProxyNodeRenewalNodeDto }) node!: ProxyNodeRenewalNodeDto
  @ApiProperty({ type: ProxyNodeRenewalPersonDto }) applicant!: ProxyNodeRenewalPersonDto
  @ApiProperty({ type: 'string', description: '提交时间，ISO 8601。', example: '2026-12-01T08:00:00.000Z' }) submittedAt!: string
  @ApiPropertyOptional({ type: ProxyNodeRenewalMediaDto, nullable: true, description: '付款二维码。' }) paymentQr!: ProxyNodeRenewalMediaDto | null
  @ApiPropertyOptional({ type: ProxyNodeRenewalPaymentDto, nullable: true, description: '付款。' }) payment!: ProxyNodeRenewalPaymentDto | null
  @ApiPropertyOptional({ type: ProxyNodeRenewalRejectDto, nullable: true, description: '驳回。' }) reject!: ProxyNodeRenewalRejectDto | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '已撤回时间。', example: '2026-12-01T08:00:00.000Z' }) withdrawnAt!: string | null
  @ApiPropertyOptional({ type: ProxyNodeRenewalVoidDto, nullable: true, description: '作废。' }) void!: ProxyNodeRenewalVoidDto | null
}

/** 运营可选节点摘要：只暴露续费所需字段，不返回密码或专用链接。 */
export class EligibleProxyNodeDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ enum: ['IPFOXY', 'MANUAL'], description: '数据来源。可选值：IPFOXY=IPFOXY；MANUAL=手动。', example: 'IPFOXY' }) source!: 'IPFOXY' | 'MANUAL'
  @ApiProperty({ description: '供应商代理标识。', example: '00000000-0000-4000-8000-000000000001' }) providerProxyId!: string
  @ApiProperty({ description: '主机。', example: '示例文本' }) host!: string
  @ApiProperty({ type: 'integer', description: '端口。', example: 1 }) port!: number
  @ApiProperty({ enum: ['SOCKS5', 'HTTP', 'SSH', 'VLESS'], description: '协议。可选值：SOCKS5=SOCKS5；HTTP=HTTP；SSH=SSH；VLESS=VLESS。', example: 'SOCKS5' }) protocol!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '国家编码。', example: '示例地区' }) countryCode!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '国家名称。', example: '示例地区' }) countryName!: string | null
  @ApiProperty({ description: 'IP类型。', example: '示例文本' }) ipType!: string
  @ApiProperty({ description: 'IP版本。', example: '示例文本' }) ipVersion!: string
  @ApiProperty({ type: 'string', format: 'date-time', description: '到期时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) expiresAt!: string
}

export class ProxyNodeRenewalStatusCountDto {
  @ApiProperty({ enum: PROXY_NODE_RENEWAL_STATUS_VALUES, description: '当前状态。可选值：PENDING_PAYMENT_CODE=待处理付款编码；PENDING=待处理；COMPLETED=已完成；REJECTED=已驳回；WITHDRAWN=已撤回；VOIDED=已作废。', example: 'PENDING_PAYMENT_CODE' }) status!: ProxyNodeRenewalStatusValue
  @ApiProperty({ type: 'integer', minimum: 0, description: '数量。', example: 1 }) count!: number
}

export class ProxyNodeRenewalPageDto {
  @ApiProperty({ type: [ProxyNodeRenewalDto], description: '当前页数据列表。' }) items!: ProxyNodeRenewalDto[]
  @ApiProperty({ description: '符合条件的总记录数。', example: 1 }) total!: number
  @ApiProperty({ description: '页码，从 1 开始。', example: 1 }) page!: number
  @ApiProperty({ description: '每页返回条数。', example: 1 }) pageSize!: number
  @ApiProperty({
    type: [ProxyNodeRenewalStatusCountDto],
    description: '同一数据范围下的各状态数量；与当前分页、状态筛选相互独立',
  }) statusCounts!: ProxyNodeRenewalStatusCountDto[]
}

export class ProxyNodeRenewalMediaUploadDto {
  @ApiProperty({ format: 'uuid', description: '媒体资产唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) mediaAssetId!: string
  @ApiProperty({ description: '自动生成的展示文件名。', example: 'example.png' }) fileName!: string
}
