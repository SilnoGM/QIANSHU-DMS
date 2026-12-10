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
  @ApiProperty({ type: 'string', format: 'uuid' })
  id!: string

  @ApiProperty({ type: 'string' })
  displayName!: string

  @ApiProperty({ type: 'string' })
  username!: string

  @ApiProperty({ type: 'string', nullable: true })
  avatarUrl!: string | null
}

export class ProxyNodeDto {
  @ApiProperty({ type: 'string', format: 'uuid' })
  id!: string

  @ApiProperty({
    type: 'string',
    description: 'IPFoxy 代理 ID；手动节点统一为 manual:<host>:<port>',
  })
  providerProxyId!: string

  @ApiProperty({
    enum: ProxyNodeSource,
    description: 'IPFOXY 为供应商自动同步，MANUAL 为管理员手动维护',
  })
  source!: ProxyNodeSource

  @ApiProperty({ type: 'string' })
  host!: string

  @ApiProperty({ type: 'string', nullable: true })
  publicIp!: string | null

  @ApiProperty({ type: 'integer', minimum: 1, maximum: 65535 })
  port!: number

  @ApiProperty({ enum: ProxyProtocol })
  protocol!: ProxyProtocol

  @ApiProperty({ type: 'string', nullable: true })
  countryCode!: string | null

  @ApiProperty({
    type: 'string',
    nullable: true,
    description: '展示用地区名；手动节点优先使用录入的地区名',
  })
  countryName!: string | null

  @ApiProperty({ type: 'string', nullable: true })
  areaId!: string | null

  @ApiProperty({ enum: ProxyIpType })
  ipType!: ProxyIpType

  @ApiProperty({ type: 'string' })
  ipVersion!: string

  @ApiProperty({ type: 'boolean' })
  autoExtend!: boolean

  @ApiProperty({ type: 'string', format: 'date-time', nullable: true })
  boughtAt!: string | null

  @ApiProperty({ type: 'string', format: 'date-time' })
  expiresAt!: string

  @ApiProperty({ type: 'string', format: 'date-time', nullable: true })
  lastRenewedAt!: string | null

  @ApiProperty({ type: 'string', nullable: true })
  username!: string | null

  @ApiProperty({
    type: 'string',
    nullable: true,
    description: '仅本人或管理权限可读；服务端静态加密存储',
  })
  password!: string | null

  @ApiProperty({
    type: 'string',
    nullable: true,
    description: 'VLESS 等协议的专用链接，仅本人或管理权限可读；服务端静态加密存储',
  })
  credentialUri!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '手动维护备注' })
  remark!: string | null

  @ApiProperty({
    type: 'boolean',
    description: '任一凭据密文损坏或密钥不匹配时为 true，凭据字段为空',
  })
  credentialUnavailable!: boolean

  @ApiProperty({ enum: PROXY_NODE_STATUSES })
  status!: ProxyNodeStatus

  @ApiProperty({ type: () => ProxyNodeAssigneeDto, nullable: true })
  assignedUser!: ProxyNodeAssigneeDto | null

  @ApiProperty({ type: 'string', format: 'date-time', nullable: true })
  assignedAt!: string | null

  @ApiProperty({ type: 'boolean', description: '最近一次同步时供应商侧未返回该节点' })
  vendorMissing!: boolean

  @ApiProperty({
    type: 'string',
    format: 'date-time',
    description: 'IPFoxy 节点为最后同步时间；手动节点为最后维护时间',
  })
  lastSyncedAt!: string
}

export class ProxyNodeListDto {
  @ApiProperty({ type: () => [ProxyNodeDto] })
  items!: ProxyNodeDto[]

  @ApiProperty({ type: 'string', format: 'date-time', description: '服务端当前时刻，用于倒计时校准' })
  serverNow!: string

  @ApiProperty({
    type: 'string',
    format: 'date-time',
    nullable: true,
    description: 'IPFoxy 节点的最后同步时间；手动节点不参与',
  })
  lastSyncedAt!: string | null
}

export class ProxyNodeExpirySummaryDto {
  @ApiProperty({ type: 'integer', minimum: 0, description: '剩余时间大于 0 且不超过 48 小时的节点数' })
  expiring2d!: number
}

export class SyncProxyNodesResultDto {
  @ApiProperty({ type: 'integer' })
  created!: number

  @ApiProperty({ type: 'integer' })
  updated!: number

  @ApiProperty({ type: 'integer' })
  skipped!: number

  @ApiProperty({ type: 'integer', description: '同步后仍标记为供应商侧缺失的节点数' })
  vendorMissing!: number

  @ApiProperty({ type: 'string', format: 'date-time' })
  lastSyncedAt!: string

  @ApiProperty({ type: 'array', items: { type: 'string' }, description: '跳过的节点与地区查询失败原因，不含凭据' })
  warnings!: string[]
}

export class AssignProxyNodeRequestDto {
  @ApiProperty({ type: 'string', format: 'uuid' })
  @IsUUID(undefined, { message: '必须是有效的用户 UUID' })
  userId!: string

  @ApiPropertyOptional({ type: 'boolean', default: false, description: '节点已绑定他人时是否显式改绑' })
  @ValidateIf((_object: AssignProxyNodeRequestDto, value: unknown) =>
    value !== undefined,
  )
  @IsBoolean({ message: '必须是布尔值' })
  replace?: boolean
}

export class ProxyNodeAssignmentResultDto {
  @ApiProperty({ type: 'string', format: 'uuid' })
  id!: string

  @ApiProperty({ type: 'string', format: 'uuid' })
  assignedUserId!: string

  @ApiProperty({ type: 'string', format: 'date-time' })
  assignedAt!: string
}

export class ProxyNodeReleaseResultDto {
  @ApiProperty({ type: 'string', format: 'uuid' })
  id!: string
}

export class ProxyNodeMutationResultDto {
  @ApiProperty({ type: 'string', format: 'uuid' })
  id!: string
}

/**
 * 手动维护静态节点的创建入参。
 *
 * 字段形状只做基础校验；凭据组合、协议与链接一致性由命令服务在事务内裁决，
 * 避免只靠 DTO 校验被绕过或产生难以维护的跨字段注解。
 */
export class CreateManualProxyNodeRequestDto {
  @ApiProperty({ type: 'string', maxLength: 255, description: '连接地址，IP 或域名' })
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 255, { message: '长度必须在 1 到 255 个字符之间' })
  host!: string

  @ApiProperty({ type: 'integer', minimum: 1, maximum: 65535 })
  @IsInt({ message: '必须是整数' })
  @Min(1, { message: '不能小于 1' })
  @Max(65535, { message: '不能大于 65535' })
  port!: number

  @ApiPropertyOptional({ enum: ProxyProtocol, default: ProxyProtocol.VLESS })
  @ValidateIf((_object: CreateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsEnum(ProxyProtocol, { message: '协议不受支持' })
  protocol?: ProxyProtocol

  @ApiPropertyOptional({ type: 'string', maxLength: 64, description: '出口 IP' })
  @ValidateIf((_object: CreateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 64, { message: '长度必须在 1 到 64 个字符之间' })
  publicIp?: string

  @ApiPropertyOptional({ type: 'string', minLength: 2, maxLength: 2, description: '两位大写国家码' })
  @ValidateIf((_object: CreateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsString({ message: '必须是字符串' })
  @Matches(COUNTRY_CODE_PATTERN, { message: '必须是两位大写国家码' })
  countryCode?: string

  @ApiPropertyOptional({ type: 'string', maxLength: 64, description: '展示用地区名，例如 台湾 · 台北' })
  @ValidateIf((_object: CreateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 64, { message: '长度必须在 1 到 64 个字符之间' })
  countryName?: string

  @ApiPropertyOptional({ type: 'string', format: 'date-time' })
  @ValidateIf((_object: CreateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsISO8601({ strict: true, strictSeparator: true }, { message: '必须是 ISO 8601 时间' })
  boughtAt?: string

  @ApiProperty({ type: 'string', format: 'date-time' })
  @IsISO8601({ strict: true, strictSeparator: true }, { message: '必须是 ISO 8601 时间' })
  expiresAt!: string

  @ApiPropertyOptional({ type: 'string', maxLength: 128 })
  @ValidateIf((_object: CreateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 128, { message: '长度必须在 1 到 128 个字符之间' })
  username?: string

  @ApiPropertyOptional({ type: 'string', maxLength: 512 })
  @ValidateIf((_object: CreateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 512, { message: '长度必须在 1 到 512 个字符之间' })
  password?: string

  @ApiPropertyOptional({ type: 'string', maxLength: 4096, description: 'VLESS 等协议专用链接' })
  @ValidateIf((_object: CreateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 4096, { message: '长度必须在 1 到 4096 个字符之间' })
  credentialUri?: string

  @ApiPropertyOptional({ type: 'string', maxLength: 255 })
  @ValidateIf((_object: CreateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 255, { message: '长度必须在 1 到 255 个字符之间' })
  remark?: string
}

/** 更新入参：所有字段可选，未提供的字段保持原值。 */
export class UpdateManualProxyNodeRequestDto {
  @ApiPropertyOptional({ type: 'string', maxLength: 255 })
  @ValidateIf((_object: UpdateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 255, { message: '长度必须在 1 到 255 个字符之间' })
  host?: string

  @ApiPropertyOptional({ type: 'integer', minimum: 1, maximum: 65535 })
  @ValidateIf((_object: UpdateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsInt({ message: '必须是整数' })
  @Min(1, { message: '不能小于 1' })
  @Max(65535, { message: '不能大于 65535' })
  port?: number

  @ApiPropertyOptional({ enum: ProxyProtocol })
  @ValidateIf((_object: UpdateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsEnum(ProxyProtocol, { message: '协议不受支持' })
  protocol?: ProxyProtocol

  @ApiPropertyOptional({ type: 'string', maxLength: 64 })
  @ValidateIf((_object: UpdateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 64, { message: '长度必须在 1 到 64 个字符之间' })
  publicIp?: string

  @ApiPropertyOptional({ type: 'string', minLength: 2, maxLength: 2 })
  @ValidateIf((_object: UpdateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsString({ message: '必须是字符串' })
  @Matches(COUNTRY_CODE_PATTERN, { message: '必须是两位大写国家码' })
  countryCode?: string

  @ApiPropertyOptional({ type: 'string', maxLength: 64 })
  @ValidateIf((_object: UpdateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 64, { message: '长度必须在 1 到 64 个字符之间' })
  countryName?: string

  @ApiPropertyOptional({ type: 'string', format: 'date-time' })
  @ValidateIf((_object: UpdateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsISO8601({ strict: true, strictSeparator: true }, { message: '必须是 ISO 8601 时间' })
  boughtAt?: string

  @ApiPropertyOptional({ type: 'string', format: 'date-time' })
  @ValidateIf((_object: UpdateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsISO8601({ strict: true, strictSeparator: true }, { message: '必须是 ISO 8601 时间' })
  expiresAt?: string

  @ApiPropertyOptional({ type: 'string', maxLength: 128 })
  @ValidateIf((_object: UpdateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 128, { message: '长度必须在 1 到 128 个字符之间' })
  username?: string

  @ApiPropertyOptional({ type: 'string', maxLength: 512 })
  @ValidateIf((_object: UpdateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 512, { message: '长度必须在 1 到 512 个字符之间' })
  password?: string

  @ApiPropertyOptional({ type: 'string', maxLength: 4096 })
  @ValidateIf((_object: UpdateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 4096, { message: '长度必须在 1 到 4096 个字符之间' })
  credentialUri?: string

  @ApiPropertyOptional({ type: 'string', maxLength: 255 })
  @ValidateIf((_object: UpdateManualProxyNodeRequestDto, value: unknown) =>
    optionalString(value),
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 255, { message: '长度必须在 1 到 255 个字符之间' })
  remark?: string
}

export class AssignableUserDto {
  @ApiProperty({ type: 'string', format: 'uuid' })
  id!: string

  @ApiProperty({ type: 'string' })
  displayName!: string

  @ApiProperty({ type: 'string' })
  username!: string

  @ApiProperty({ type: 'string', nullable: true })
  avatarUrl!: string | null
}

export class AssignableUsersQueryDto {
  @ApiPropertyOptional({ type: 'string', maxLength: 128 })
  @ValidateIf((_object: AssignableUsersQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(0, 128, { message: '长度不能超过 128 个字符' })
  keyword?: string
}
