import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import {
  ArrayMaxSize,
  ArrayUnique,
  IsArray,
  IsBoolean,
  IsInt,
  IsOptional,
  IsString,
  IsUUID,
  Matches,
  Max,
  MaxLength,
  Min,
} from 'class-validator'

export class WecomUuidParamDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID() id!: string
}

export class WecomUserIdParamDto {
  @ApiProperty({ format: 'uuid', description: '用户唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID() userId!: string
}

export class WecomAppMemberParamDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID() id!: string
  @ApiProperty({ format: 'uuid', description: '用户唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID() userId!: string
}

export class WecomChannelDto {
  @ApiProperty({ description: '是否启用。', example: true }) enabled!: boolean
  @ApiProperty({ type: 'object', nullable: true, additionalProperties: true, description: '默认安静小时。' })
  defaultQuietHours!: Record<string, unknown> | null
  @ApiProperty({ type: 'integer', description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) version!: number
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) updatedAt!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '更新人名称。', example: '2026-12-01' }) updatedByName!: string | null
}

export class WecomChannelUpdateDto {
  @ApiProperty({ description: '是否启用。', example: true }) @IsBoolean() enabled!: boolean
  @ApiPropertyOptional({ type: 'object', nullable: true, additionalProperties: true, description: '默认安静小时。' })
  @IsOptional()
  defaultQuietHours?: Record<string, unknown> | null
  @ApiProperty({ type: 'integer', minimum: 0, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 }) @IsInt() @Min(0) expectedVersion!: number
}

export class WecomAppDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ description: '键。', example: '示例文本' }) key!: string
  @ApiProperty({ description: '名称。', example: '示例名称' }) name!: string
  @ApiProperty({ type: 'string', nullable: true, description: '企业标识。', example: '示例文本' }) corpId!: string | null
  @ApiProperty({ type: 'integer', nullable: true, description: '应用标识。', example: 1 }) agentId!: number | null
  @ApiProperty({ description: '是否默认。', example: true }) isDefault!: boolean
  @ApiProperty({ description: '是否启用。', example: true }) enabled!: boolean
  @ApiProperty({ enum: ['PENDING', 'ACTIVE', 'INVALID', 'DISABLED'], description: '当前状态。可选值：PENDING=待处理；ACTIVE=生效；INVALID=INVALID；DISABLED=已停用。', example: 'PENDING' }) status!: string
  @ApiProperty({ description: '是否密钥。', example: true }) hasSecret!: boolean
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '最后已核对时间。', example: '2026-12-01T08:00:00.000Z' }) lastCheckedAt!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '最后错误编码。', example: 'EXAMPLE' }) lastErrorCode!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '最后错误消息。', example: '示例文本' }) lastErrorMessage!: string | null
  @ApiProperty({ type: 'integer', description: '事件数量。', example: 1 }) eventCount!: number
  @ApiProperty({ type: 'integer', description: '成员数量。', example: 1 }) memberCount!: number
  @ApiProperty({ type: 'integer', description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) version!: number
  @ApiProperty({ type: 'string', format: 'date-time', description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) updatedAt!: string
}

export class WecomAppCreateDto {
  @ApiProperty({ maxLength: 32, description: '键。', example: '示例文本' }) @IsString() @Matches(/^[a-z][a-z0-9_-]{0,31}$/u) key!: string
  @ApiProperty({ maxLength: 32, description: '名称。', example: '示例名称' }) @IsString() @Matches(/\S/u) @MaxLength(32) name!: string
  @ApiProperty({ maxLength: 64, description: '企业标识。', example: '示例文本' }) @IsString() @Matches(/\S/u) @MaxLength(64) corpId!: string
  @ApiProperty({ type: 'integer', minimum: 1, maximum: 2_147_483_647, description: '应用标识。', example: 1 })
  @IsInt()
  @Min(1)
  @Max(2_147_483_647)
  agentId!: number
  @ApiProperty({ maxLength: 512, description: '密钥。', example: '示例文本' }) @IsString() @Matches(/\S/u) @MaxLength(512) secret!: string
  @ApiPropertyOptional({ default: false, description: '是否默认。', example: true }) @IsOptional() @IsBoolean() isDefault?: boolean
}

export class WecomAppUpdateDto {
  @ApiPropertyOptional({ maxLength: 32, description: '名称。', example: '示例名称' }) @IsOptional() @IsString() @Matches(/\S/u) @MaxLength(32) name?: string
  @ApiPropertyOptional({ maxLength: 64, description: '企业标识。', example: '示例文本' }) @IsOptional() @IsString() @Matches(/\S/u) @MaxLength(64) corpId?: string
  @ApiPropertyOptional({ type: 'integer', minimum: 1, maximum: 2_147_483_647, description: '应用标识。', example: 1 })
  @IsOptional()
  @IsInt()
  @Min(1)
  @Max(2_147_483_647)
  agentId?: number
  @ApiPropertyOptional({ description: '是否启用。', example: true }) @IsOptional() @IsBoolean() enabled?: boolean
  @ApiPropertyOptional({ description: '是否默认。', example: true }) @IsOptional() @IsBoolean() isDefault?: boolean
  @ApiProperty({ type: 'integer', minimum: 1, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 }) @IsInt() @Min(1) expectedVersion!: number
}

export class WecomAppSecretUpdateDto {
  @ApiProperty({ maxLength: 512, description: '密钥。', example: '示例文本' }) @IsString() @Matches(/\S/u) @MaxLength(512) secret!: string
}

export class WecomAppTestResultDto {
  @ApiProperty({ description: '正常。', example: true }) ok!: boolean
  @ApiProperty({ description: '当前状态。', example: '示例文本' }) status!: string
  @ApiProperty({ type: 'string', nullable: true, description: '消息内容。', example: '示例消息' }) message!: string | null
}

export class WecomEventRoutesDto {
  @ApiProperty({ format: 'uuid', description: '应用标识。', example: '00000000-0000-4000-8000-000000000001' }) appId!: string
  @ApiProperty({ type: [String], description: '事件类型列表。', example: ["示例文本"] }) eventTypes!: string[]
}

export class WecomEventRoutesUpdateDto {
  @ApiProperty({ type: [String], description: '事件类型列表。', example: ["示例文本"] }) @IsArray() @ArrayUnique() @IsString({ each: true }) eventTypes!: string[]
}

export class WecomBindingDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ format: 'uuid', description: '用户唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) userId!: string
  @ApiProperty({ description: '用户名称。', example: '示例名称' }) userName!: string
  @ApiProperty({ description: '登录用户名。', example: 'example_user' }) username!: string
  @ApiProperty({ description: '企业微信用户标识。', example: '00000000-0000-4000-8000-000000000001' }) wecomUserId!: string
  @ApiProperty({ type: 'string', nullable: true, description: '展示名称。', example: '示例名称' }) displayName!: string | null
  @ApiProperty({ enum: ['ACTIVE', 'INVALID', 'DISABLED'], description: '当前状态。可选值：ACTIVE=生效；INVALID=INVALID；DISABLED=已停用。', example: 'ACTIVE' }) status!: string
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '已验证时间。', example: '2026-12-01T08:00:00.000Z' }) verifiedAt!: string | null
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '最后测试已发送时间。', example: '2026-12-01T08:00:00.000Z' }) lastTestSentAt!: string | null
}

export class WecomBindingCreateDto {
  @ApiProperty({ format: 'uuid', description: '用户唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID() userId!: string
  @ApiProperty({ maxLength: 128, description: '企业微信用户标识。', example: '示例文本' }) @IsString() @Matches(/\S/u) @MaxLength(128) wecomUserId!: string
  @ApiPropertyOptional({ maxLength: 128, description: '展示名称。', example: '示例名称' }) @IsOptional() @IsString() @MaxLength(128) displayName?: string
}

export class WecomBindingVerifyDto {
  @ApiPropertyOptional({ maxLength: 500, description: '内容。', example: '示例文本' }) @IsOptional() @IsString() @MaxLength(500) content?: string
}

export class WecomMembershipDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ format: 'uuid', description: '用户唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) userId!: string
  @ApiProperty({ description: '用户名称。', example: '示例名称' }) userName!: string
  @ApiProperty({ description: '登录用户名。', example: 'example_user' }) username!: string
  @ApiProperty({ enum: ['ACTIVE', 'INVALID', 'DISABLED'], description: '当前状态。可选值：ACTIVE=生效；INVALID=INVALID；DISABLED=已停用。', example: 'ACTIVE' }) status!: string
  @ApiProperty({ enum: ['MANUAL', 'AGENT_GET'], description: '数据来源。可选值：MANUAL=手动；AGENT_GET=应用。', example: 'MANUAL' }) source!: string
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '已验证时间。', example: '2026-12-01T08:00:00.000Z' }) verifiedAt!: string | null
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '最后已同步时间。', example: '2026-12-01T08:00:00.000Z' }) lastSyncedAt!: string | null
}

export class WecomMembershipCreateDto {
  @ApiProperty({ format: 'uuid', description: '用户唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID() userId!: string
}

export class WecomAppMemberVerifyBatchDto {
  @ApiProperty({ type: [String], maxItems: 50, description: '用户标识列表。', example: ["示例文本"] })
  @IsArray()
  @ArrayMaxSize(50)
  @ArrayUnique()
  @IsUUID('4', { each: true })
  userIds!: string[]

  @ApiPropertyOptional({ default: true, description: '已验证成员默认跳过，避免重复发送测试消息', example: true })
  @IsOptional()
  @IsBoolean()
  skipVerified?: boolean
}

export class WecomMemberVerificationResultDto {
  @ApiProperty({ format: 'uuid', description: '用户唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) userId!: string
  @ApiProperty({ description: '用户名称。', example: '示例名称' }) userName!: string
  @ApiProperty({ description: '登录用户名。', example: 'example_user' }) username!: string
  @ApiProperty({ enum: ['VERIFIED', 'FAILED', 'SKIPPED'], description: '当前状态。可选值：VERIFIED=已验证；FAILED=失败；SKIPPED=已跳过。', example: 'VERIFIED' }) status!: string
  @ApiProperty({ type: 'string', nullable: true, description: '业务编码。', example: 'EXAMPLE' }) code!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '消息内容。', example: '示例消息' }) message!: string | null
}

export class WecomAppMemberVerifyBatchResultDto {
  @ApiProperty({ format: 'uuid', description: '应用标识。', example: '00000000-0000-4000-8000-000000000001' }) appId!: string
  @ApiProperty({ type: 'integer', description: '符合条件的总记录数。', example: 1 }) total!: number
  @ApiProperty({ type: 'integer', description: '已验证。', example: 1 }) verified!: number
  @ApiProperty({ type: 'integer', description: '失败。', example: 1 }) failed!: number
  @ApiProperty({ type: 'integer', description: '已跳过。', example: 1 }) skipped!: number
  @ApiProperty({ type: () => [WecomMemberVerificationResultDto], description: '结果。' })
  results!: WecomMemberVerificationResultDto[]
}

export class WecomTargetDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ description: '键。', example: '示例文本' }) key!: string
  @ApiProperty({ description: '名称。', example: '示例名称' }) name!: string
  @ApiProperty({ type: 'string', nullable: true, description: '用途。', example: '示例文本' }) purpose!: string | null
  @ApiProperty({ description: '是否启用。', example: true }) enabled!: boolean
  @ApiProperty({ description: '内部仅。', example: true }) internalOnly!: boolean
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '最后已测试时间。', example: '2026-12-01T08:00:00.000Z' }) lastTestedAt!: string | null
  @ApiProperty({ type: 'integer', description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) version!: number
  @ApiProperty({ type: 'string', format: 'date-time', description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) updatedAt!: string
}

export class WecomTargetCreateDto {
  @ApiProperty({ maxLength: 64, description: '键。', example: '示例文本' }) @IsString() @Matches(/^[a-z0-9][a-z0-9_-]{0,63}$/u) key!: string
  @ApiProperty({ maxLength: 128, description: '名称。', example: '示例名称' }) @IsString() @Matches(/\S/u) @MaxLength(128) name!: string
  @ApiPropertyOptional({ maxLength: 255, description: '用途。', example: '示例文本' }) @IsOptional() @IsString() @MaxLength(255) purpose?: string
  @ApiProperty({ maxLength: 128, description: 'Webhook键。', example: '示例文本' }) @IsString() @Matches(/\S/u) @MaxLength(128) webhookKey!: string
  @ApiPropertyOptional({ default: true, description: '是否启用。', example: true }) @IsOptional() @IsBoolean() enabled?: boolean
}

export class WecomTargetUpdateDto {
  @ApiPropertyOptional({ maxLength: 128, description: '名称。', example: '示例名称' }) @IsOptional() @IsString() @Matches(/\S/u) @MaxLength(128) name?: string
  @ApiPropertyOptional({ type: 'string', nullable: true, maxLength: 255, description: '用途。', example: '示例文本' }) @IsOptional() @IsString() @MaxLength(255) purpose?: string | null
  @ApiPropertyOptional({ maxLength: 128, description: 'Webhook键。', example: '示例文本' }) @IsOptional() @IsString() @Matches(/\S/u) @MaxLength(128) webhookKey?: string
  @ApiPropertyOptional({ description: '是否启用。', example: true }) @IsOptional() @IsBoolean() enabled?: boolean
  @ApiProperty({ type: 'integer', minimum: 1, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 }) @IsInt() @Min(1) expectedVersion!: number
}

export class WecomTestResultDto {
  @ApiProperty({ description: '正常。', example: true }) ok!: boolean
  @ApiProperty({ type: 'string', nullable: true , description: '消息内容。', example: '示例消息' }) message!: string | null
}

export const WECOM_APP_STATUSES = ['PENDING', 'ACTIVE', 'INVALID', 'DISABLED'] as const
export const WECOM_BINDING_STATUSES = ['ACTIVE', 'INVALID', 'DISABLED'] as const
export const WECOM_MEMBERSHIP_SOURCES = ['MANUAL', 'AGENT_GET'] as const
