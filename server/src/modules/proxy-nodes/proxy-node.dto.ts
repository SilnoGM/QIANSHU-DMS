import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import {
  IsBoolean,
  IsEnum,
  IsInt,
  IsISO8601,
  IsString,
  IsUUID,
  Matches,
  Max,
  Min,
  ValidateIf,
} from 'class-validator'

import { IsUnicodeCodePointLength } from '../auth/dto/unicode-code-point-length.validator'
import {
  ProxyIpType,
  ProxyNodeSource,
  ProxyProtocol,
} from '../../generated/prisma/enums'
import {
  PROXY_NODE_STATUSES,
  type ProxyNodeStatus,
} from './proxy-node-status'

const COUNTRY_CODE_PATTERN = /^[A-Z]{2}$/u

function optionalString(value: unknown): boolean {
  return value !== undefined
}

export class ProxyNodeAssigneeDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', description: '展示名称。', example: '示例名称' })
  displayName!: string

  @ApiProperty({ type: 'string', description: '登录用户名。', example: 'example_user' })
  username!: string

  @ApiProperty({ type: 'string', nullable: true, description: '头像访问地址。', example: '/api/example/avatar' })
  avatarUrl!: string | null
}

export class ProxyNodeDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({
    example: '示例文本',
    type: 'string',
    description: 'IPFoxy 代理 ID；手动节点统一为 manual:<host>:<port>',
  })
  providerProxyId!: string

  @ApiProperty({
    example: 'IPFOXY',
    enum: ProxyNodeSource,
    description: 'IPFOXY 为供应商自动同步，MANUAL 为管理员手动维护',
  })
  source!: ProxyNodeSource

  @ApiProperty({ type: 'string', description: '主机。', example: '示例文本' })
  host!: string

  @ApiProperty({ type: 'string', nullable: true, description: '公开IP。', example: '示例文本' })
  publicIp!: string | null

  @ApiProperty({ type: 'integer', minimum: 1, maximum: 65535, description: '端口。', example: 1 })
  port!: number

  @ApiProperty({ enum: ProxyProtocol, description: '协议。可选值：SOCKS5=SOCKS5；HTTP=HTTP；SSH=SSH；VLESS=VLESS。', example: 'SOCKS5' })
  protocol!: ProxyProtocol

  @ApiProperty({ type: 'string', nullable: true, description: '国家编码。', example: '示例地区' })
  countryCode!: string | null

  @ApiProperty({
    example: '示例地区',
    type: 'string',
    nullable: true,
    description: '展示用地区名；手动节点优先使用录入的地区名',
  })
  countryName!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '区域标识。', example: '示例文本' })
  areaId!: string | null

  @ApiProperty({ enum: ProxyIpType, description: 'IP类型。可选值：STATIC_DATACENTER=STATIC_DATACENTER；STATIC_ISP=STATIC_ISP；STATIC_ISP_PRO=STATIC_ISP_PRO；MANUAL=手动。', example: 'STATIC_DATACENTER' })
  ipType!: ProxyIpType

  @ApiProperty({ type: 'string', description: 'IP版本。', example: '示例文本' })
  ipVersion!: string

  @ApiProperty({ type: 'boolean', description: '自动延长。', example: true })
  autoExtend!: boolean

  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '已购时间。', example: '2026-12-01T08:00:00.000Z' })
  boughtAt!: string | null

  @ApiProperty({ type: 'string', format: 'date-time', description: '到期时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  expiresAt!: string

  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '最后已续费时间。', example: '2026-12-01T08:00:00.000Z' })
  lastRenewedAt!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '登录用户名。', example: 'example_user' })
  username!: string | null

  @ApiProperty({
    example: '示例文本',
    type: 'string',
    nullable: true,
    description: '仅本人或管理权限可读；服务端静态加密存储',
  })
  password!: string | null

  @ApiProperty({
    example: '/api/example/content',
    type: 'string',
    nullable: true,
    description: 'VLESS 等协议的专用链接，仅本人或管理权限可读；服务端静态加密存储',
  })
  credentialUri!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '手动维护备注', example: '示例备注' })
  remark!: string | null

  @ApiProperty({
    example: true,
    type: 'boolean',
    description: '任一凭据密文损坏或密钥不匹配时为 true，凭据字段为空',
  })
  credentialUnavailable!: boolean

  @ApiProperty({ enum: PROXY_NODE_STATUSES, description: '当前状态。可选值：ACTIVE=生效；EXPIRING_SOON=EXPIRING_SOON；EXPIRING_CRITICAL=EXPIRING_CRITICAL；EXPIRED=EXPIRED。', example: 'ACTIVE' })
  status!: ProxyNodeStatus

  @ApiProperty({ type: () => ProxyNodeAssigneeDto, nullable: true, description: '已分配用户。' })
  assignedUser!: ProxyNodeAssigneeDto | null

  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '已分配时间。', example: '2026-12-01T08:00:00.000Z' })
  assignedAt!: string | null

  @ApiProperty({ type: 'boolean', description: '最近一次同步时供应商侧未返回该节点', example: true })
  vendorMissing!: boolean

  @ApiProperty({
    example: '2026-12-01T08:00:00.000Z',
    type: 'string',
    format: 'date-time',
    description: 'IPFoxy 节点为最后同步时间；手动节点为最后维护时间',
  })
  lastSyncedAt!: string
}

export class ProxyNodeListDto {
  @ApiProperty({ type: () => [ProxyNodeDto], description: '当前页数据列表。' })
  items!: ProxyNodeDto[]

  @ApiProperty({ type: 'string', format: 'date-time', description: '服务端当前时刻，用于倒计时校准', example: '2026-12-01T08:00:00.000Z' })
  serverNow!: string

  @ApiProperty({
    example: '2026-12-01T08:00:00.000Z',
    type: 'string',
    format: 'date-time',
    nullable: true,
    description: 'IPFoxy 节点的最后同步时间；手动节点不参与',
  })
  lastSyncedAt!: string | null
}

export class ProxyNodeExpirySummaryDto {
  @ApiProperty({ type: 'integer', minimum: 0, description: '剩余时间大于 0 且不超过 48 小时的节点数', example: 1 })
  expiring2d!: number
}

export class SyncProxyNodesResultDto {
  @ApiProperty({ type: 'integer', description: '创建。', example: 1 })
  created!: number

  @ApiProperty({ type: 'integer', description: '更新。', example: 1 })
  updated!: number

  @ApiProperty({ type: 'integer', description: '已跳过。', example: 1 })
  skipped!: number

  @ApiProperty({ type: 'integer', description: '同步后仍标记为供应商侧缺失的节点数', example: 1 })
  vendorMissing!: number

  @ApiProperty({ type: 'string', format: 'date-time', description: '最后已同步时间。', example: '2026-12-01T08:00:00.000Z' })
  lastSyncedAt!: string

  @ApiProperty({ type: 'array', items: { type: 'string' }, description: '跳过的节点与地区查询失败原因，不含凭据', example: ["示例文本"] })
  warnings!: string[]
}

export class AssignProxyNodeRequestDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '用户唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID(undefined, { message: '必须是有效的用户 UUID' })
  userId!: string

  @ApiPropertyOptional({ type: 'boolean', default: false, description: '节点已绑定他人时是否显式改绑', example: true })
  @ValidateIf((_object: AssignProxyNodeRequestDto, value: unknown) =>
    value !== undefined,
  )
  @IsBoolean({ message: '必须是布尔值' })
  replace?: boolean
}

export class ProxyNodeAssignmentResultDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', format: 'uuid', description: '已分配用户标识。', example: '00000000-0000-4000-8000-000000000001' })
  assignedUserId!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '已分配时间。', example: '2026-12-01T08:00:00.000Z' })
  assignedAt!: string
}

export class ProxyNodeReleaseResultDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string
}

export class ProxyNodeMutationResultDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string
}

/**
 * 手动维护静态节点的创建入参。
 *
 * 字段形状只做基础校验；凭据组合、协议与链接一致性由命令服务在事务内裁决，
 * 避免只靠 DTO 校验被绕过或产生难以维护的跨字段注解。
 */
export class CreateManualProxyNodeRequestDto {
  @ApiProperty({ type: 'string', maxLength: 255, description: '连接地址，IP 或域名', example: '示例文本' })
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 255, { message: '长度必须在 1 到 255 个字符之间' })
  host!: string

  @ApiProperty({ type: 'integer', minimum: 1, maximum: 65535, description: '端口。', example: 1 })
  @IsInt({ message: '必须是整数' })
  @Min(1, { message: '不能小于 1' })
  @Max(65535, { message: '不能大于 65535' })
  port!: number

  @ApiPropertyOptional({ enum: ProxyProtocol, default: ProxyProtocol.VLESS, description: '协议。可选值：SOCKS5=SOCKS5；HTTP=HTTP；SSH=SSH；VLESS=VLESS。', example: 'SOCKS5' })
  @ValidateIf((_object: CreateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsEnum(ProxyProtocol, { message: '协议不受支持' })
  protocol?: ProxyProtocol

  @ApiPropertyOptional({ type: 'string', maxLength: 64, description: '出口 IP', example: '示例文本' })
  @ValidateIf((_object: CreateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 64, { message: '长度必须在 1 到 64 个字符之间' })
  publicIp?: string

  @ApiPropertyOptional({ type: 'string', minLength: 2, maxLength: 2, description: '两位大写国家码', example: '示例地区' })
  @ValidateIf((_object: CreateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsString({ message: '必须是字符串' })
  @Matches(COUNTRY_CODE_PATTERN, { message: '必须是两位大写国家码' })
  countryCode?: string

  @ApiPropertyOptional({ type: 'string', maxLength: 64, description: '展示用地区名，例如 台湾 · 台北', example: '示例地区' })
  @ValidateIf((_object: CreateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 64, { message: '长度必须在 1 到 64 个字符之间' })
  countryName?: string

  @ApiPropertyOptional({ type: 'string', format: 'date-time', description: '已购时间。', example: '2026-12-01T08:00:00.000Z' })
  @ValidateIf((_object: CreateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsISO8601({ strict: true, strictSeparator: true }, { message: '必须是 ISO 8601 时间' })
  boughtAt?: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '到期时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  @IsISO8601({ strict: true, strictSeparator: true }, { message: '必须是 ISO 8601 时间' })
  expiresAt!: string

  @ApiPropertyOptional({ type: 'string', maxLength: 128, description: '登录用户名。', example: 'example_user' })
  @ValidateIf((_object: CreateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 128, { message: '长度必须在 1 到 128 个字符之间' })
  username?: string

  @ApiPropertyOptional({ type: 'string', maxLength: 512, description: '密码。', example: '示例文本' })
  @ValidateIf((_object: CreateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 512, { message: '长度必须在 1 到 512 个字符之间' })
  password?: string

  @ApiPropertyOptional({ type: 'string', maxLength: 4096, description: 'VLESS 等协议专用链接', example: '/api/example/content' })
  @ValidateIf((_object: CreateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 4096, { message: '长度必须在 1 到 4096 个字符之间' })
  credentialUri?: string

  @ApiPropertyOptional({ type: 'string', maxLength: 255, description: '业务备注。', example: '示例备注' })
  @ValidateIf((_object: CreateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 255, { message: '长度必须在 1 到 255 个字符之间' })
  remark?: string
}

/** 更新入参：所有字段可选，未提供的字段保持原值。 */
export class UpdateManualProxyNodeRequestDto {
  @ApiPropertyOptional({ type: 'string', maxLength: 255, description: '主机。', example: '示例文本' })
  @ValidateIf((_object: UpdateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 255, { message: '长度必须在 1 到 255 个字符之间' })
  host?: string

  @ApiPropertyOptional({ type: 'integer', minimum: 1, maximum: 65535, description: '端口。', example: 1 })
  @ValidateIf((_object: UpdateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsInt({ message: '必须是整数' })
  @Min(1, { message: '不能小于 1' })
  @Max(65535, { message: '不能大于 65535' })
  port?: number

  @ApiPropertyOptional({ enum: ProxyProtocol, description: '协议。可选值：SOCKS5=SOCKS5；HTTP=HTTP；SSH=SSH；VLESS=VLESS。', example: 'SOCKS5' })
  @ValidateIf((_object: UpdateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsEnum(ProxyProtocol, { message: '协议不受支持' })
  protocol?: ProxyProtocol

  @ApiPropertyOptional({ type: 'string', maxLength: 64, description: '公开IP。', example: '示例文本' })
  @ValidateIf((_object: UpdateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 64, { message: '长度必须在 1 到 64 个字符之间' })
  publicIp?: string

  @ApiPropertyOptional({ type: 'string', minLength: 2, maxLength: 2, description: '国家编码。', example: '示例地区' })
  @ValidateIf((_object: UpdateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsString({ message: '必须是字符串' })
  @Matches(COUNTRY_CODE_PATTERN, { message: '必须是两位大写国家码' })
  countryCode?: string

  @ApiPropertyOptional({ type: 'string', maxLength: 64, description: '国家名称。', example: '示例地区' })
  @ValidateIf((_object: UpdateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 64, { message: '长度必须在 1 到 64 个字符之间' })
  countryName?: string

  @ApiPropertyOptional({ type: 'string', format: 'date-time', description: '已购时间。', example: '2026-12-01T08:00:00.000Z' })
  @ValidateIf((_object: UpdateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsISO8601({ strict: true, strictSeparator: true }, { message: '必须是 ISO 8601 时间' })
  boughtAt?: string

  @ApiPropertyOptional({ type: 'string', format: 'date-time', description: '到期时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  @ValidateIf((_object: UpdateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsISO8601({ strict: true, strictSeparator: true }, { message: '必须是 ISO 8601 时间' })
  expiresAt?: string

  @ApiPropertyOptional({ type: 'string', maxLength: 128, description: '登录用户名。', example: 'example_user' })
  @ValidateIf((_object: UpdateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 128, { message: '长度必须在 1 到 128 个字符之间' })
  username?: string

  @ApiPropertyOptional({ type: 'string', maxLength: 512, description: '密码。', example: '示例文本' })
  @ValidateIf((_object: UpdateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 512, { message: '长度必须在 1 到 512 个字符之间' })
  password?: string

  @ApiPropertyOptional({ type: 'string', maxLength: 4096, description: '凭证URI。', example: '/api/example/content' })
  @ValidateIf((_object: UpdateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 4096, { message: '长度必须在 1 到 4096 个字符之间' })
  credentialUri?: string

  @ApiPropertyOptional({ type: 'string', maxLength: 255, description: '业务备注。', example: '示例备注' })
  @ValidateIf((_object: UpdateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 255, { message: '长度必须在 1 到 255 个字符之间' })
  remark?: string
}

export class AssignableUserDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', description: '展示名称。', example: '示例名称' })
  displayName!: string

  @ApiProperty({ type: 'string', description: '登录用户名。', example: 'example_user' })
  username!: string

  @ApiProperty({ type: 'string', nullable: true , description: '头像访问地址。', example: '/api/example/avatar' })
  avatarUrl!: string | null
}

export class AssignableUsersQueryDto {
  @ApiPropertyOptional({ type: 'string', maxLength: 128, description: '关键词。', example: '示例文本' })
  @ValidateIf((_object: AssignableUsersQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(0, 128, { message: '长度不能超过 128 个字符' })
  keyword?: string
}
