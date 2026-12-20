import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import {
  ArrayMaxSize,
  ArrayMinSize,
  IsArray,
  IsBoolean,
  IsISO8601,
  IsIn,
  IsInt,
  IsObject,
  IsOptional,
  IsString,
  IsUUID,
  Matches,
  Max,
  MaxLength,
  Min,
  ValidateIf,
  ValidateNested,
} from 'class-validator'

import { NOTIFICATION_MESSAGE_KINDS, NOTIFICATION_SEND_METHODS } from './notification-content'

const TEMPLATE_DOMAINS = ['SALES', 'PURCHASE', 'SHIPMENT', 'FINANCE', 'INVOICE', 'RECONCILIATION', 'OPERATIONS', 'SYSTEM'] as const
const NOTIFICATION_TARGET_MODES = ['COMMAND_TARGET', 'USERS', 'ROLE', 'PERMISSION', 'GROUP'] as const

export const NOTIFICATION_CHANNEL_VALUES = ['IN_APP', 'WECOM'] as const
export type NotificationChannelValue = (typeof NOTIFICATION_CHANNEL_VALUES)[number]

export class NotificationEventVariableDto {
  @ApiProperty({ description: '名称。', example: '示例名称' }) name!: string
  @ApiProperty({ description: '展示名称或标签。', example: '示例文本' }) label!: string
  @ApiProperty({ description: '业务说明。', example: '示例描述' }) description!: string
  @ApiProperty({ description: '示例。', example: '示例文本' }) example!: string
  @ApiProperty({ description: '敏感。', example: true }) sensitive!: boolean
  @ApiProperty({ type: 'integer', description: '最大长度。', example: 1 }) maxLength!: number
  @ApiProperty({ description: '必填。', example: true }) required!: boolean
}

export class NotificationEventMediaSourceDto {
  @ApiProperty({ description: '键。', example: '示例文本' }) key!: string
  @ApiProperty({ description: '展示名称或标签。', example: '示例文本' }) label!: string
}

export class NotificationEventMediaDto {
  @ApiProperty({ type: 'integer', minimum: 1, maximum: 3, description: '最大数量。', example: 1 }) maxCount!: number
  @ApiProperty({ enum: ['IMAGE'], isArray: true, description: '类别。', example: ["IMAGE"] }) kinds!: string[]
  @ApiProperty({ type: () => [NotificationEventMediaSourceDto], description: '来源。' }) sources!: NotificationEventMediaSourceDto[]
}

export class NotificationEventDto {
  @ApiProperty({ description: '事件类型。', example: '示例文本' }) eventType!: string
  @ApiProperty({ description: '展示名称或标签。', example: '示例文本' }) label!: string
  @ApiProperty({ enum: TEMPLATE_DOMAINS, description: '领域。可选值：SALES=销售；PURCHASE=采购；SHIPMENT=货件；FINANCE=FINANCE；INVOICE=开票；RECONCILIATION=对账；OPERATIONS=OPERATIONS；SYSTEM=系统。', example: 'SALES' }) domain!: string
  @ApiProperty({ type: [String], description: '变量。', example: ["示例文本"] }) variables!: string[]
  @ApiProperty({ type: () => [NotificationEventVariableDto], description: '变量定义。' }) variableDefinitions!: NotificationEventVariableDto[]
  @ApiProperty({ description: '变量已知。', example: true }) variablesKnown!: boolean
  @ApiProperty({ description: '已实现。', example: true }) implemented!: boolean
  /** 已验收过附件能力的事件返回上限与类型；空表示该事件未接入。 */
  @ApiProperty({ type: () => NotificationEventMediaDto, nullable: true, description: '媒体。' }) media!: NotificationEventMediaDto | null
}

export class NotificationEventChannelMessageDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ type: 'integer', minimum: 0, description: '排序值，用于接口约定的展示顺序。', example: 1 }) sortOrder!: number
  @ApiProperty({ enum: NOTIFICATION_MESSAGE_KINDS, description: '业务类别。可选值：TEXT=文本；MARKDOWN=MARKDOWN；MARKDOWN_V2=MARKDOWN_V2；IMAGE=图片；VOICE=VOICE；VIDEO=视频；FILE=文件；TEXTCARD=TEXTCARD；NEWS=NEWS；MPNEWS=MPNEWS；MINIPROGRAM_NOTICE=通知；TEMPLATE_CARD=模板；INTERACTIVE_TASKCARD=INTERACTIVE_TASKCARD。', example: 'TEXT' }) kind!: string
  @ApiProperty({ type: 'object', additionalProperties: true, description: '负载。' }) payload!: Record<string, unknown>
  @ApiProperty({ type: 'object', additionalProperties: true, description: '媒体策略。' }) mediaPolicy!: Record<string, unknown>
  @ApiProperty({ description: '是否启用。', example: true }) enabled!: boolean
  @ApiProperty({ type: 'string', nullable: true, description: '内容哈希。', example: '示例文本' }) contentHash!: string | null
}

export class NotificationEventChannelConfigDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ enum: NOTIFICATION_CHANNEL_VALUES, description: '渠道。可选值：IN_APP=入应用；WECOM=企业微信。', example: 'IN_APP' }) channel!: string
  @ApiProperty({ enum: NOTIFICATION_SEND_METHODS, description: '发送方式。可选值：IN_APP=入应用；APP=应用；ROBOT=ROBOT。', example: 'IN_APP' }) sendMethod!: string
  @ApiProperty({ description: '是否启用。', example: true }) enabled!: boolean
  @ApiProperty({ enum: NOTIFICATION_TARGET_MODES, description: '目标模式。可选值：COMMAND_TARGET=目标；USERS=USERS；ROLE=角色；PERMISSION=权限；GROUP=分组。', example: 'COMMAND_TARGET' }) targetMode!: string
  @ApiProperty({ type: 'object', additionalProperties: true, description: '目标配置。' }) targetConfig!: Record<string, unknown>
  @ApiProperty({ type: 'integer', nullable: true, description: 'TTL秒。', example: 1 }) ttlSeconds!: number | null
  @ApiProperty({ type: 'object', nullable: true, additionalProperties: true, description: '安静小时。' }) quietHours!: Record<string, unknown> | null
  @ApiProperty({ description: '允许敏感。', example: true }) allowSensitive!: boolean
  @ApiProperty({ type: 'integer', description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) version!: number
  @ApiProperty({ format: 'date-time', description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) updatedAt!: string
  @ApiProperty({ type: 'string', nullable: true, description: '更新人名称。', example: '2026-12-01' }) updatedByName!: string | null
  @ApiProperty({ type: () => [NotificationEventChannelMessageDto], description: '消息。' }) messages!: NotificationEventChannelMessageDto[]
}

export class NotificationEventConfigDto {
  @ApiProperty({ description: '事件类型。', example: '示例文本' }) eventType!: string
  @ApiProperty({ description: '展示名称或标签。', example: '示例文本' }) label!: string
  @ApiProperty({ enum: TEMPLATE_DOMAINS, description: '领域。可选值：SALES=销售；PURCHASE=采购；SHIPMENT=货件；FINANCE=FINANCE；INVOICE=开票；RECONCILIATION=对账；OPERATIONS=OPERATIONS；SYSTEM=系统。', example: 'SALES' }) domain!: string
  @ApiProperty({ type: [String], description: '变量。', example: ["示例文本"] }) variables!: string[]
  @ApiProperty({ type: () => [NotificationEventVariableDto], description: '变量定义。' }) variableDefinitions!: NotificationEventVariableDto[]
  @ApiProperty({ description: '变量已知。', example: true }) variablesKnown!: boolean
  @ApiProperty({ description: '已实现。', example: true }) implemented!: boolean
  @ApiProperty({
    example: '示例文本',
    type: 'string',
    nullable: true,
    description: 'COMMAND_TARGET 动态目标的业务解析说明；固定目标模式无意义',
  })
  dynamicTargetLabel!: string | null
  @ApiProperty({ type: () => NotificationEventMediaDto, nullable: true, description: '媒体。' }) media!: NotificationEventMediaDto | null
  @ApiProperty({ type: () => [NotificationEventChannelConfigDto], description: '渠道。' }) channels!: NotificationEventChannelConfigDto[]
}

export class NotificationEventConfigSummaryChannelDto {
  @ApiProperty({ enum: NOTIFICATION_CHANNEL_VALUES, description: '渠道。可选值：IN_APP=入应用；WECOM=企业微信。', example: 'IN_APP' }) channel!: string
  @ApiProperty({ enum: NOTIFICATION_SEND_METHODS, description: '发送方式。可选值：IN_APP=入应用；APP=应用；ROBOT=ROBOT。', example: 'IN_APP' }) sendMethod!: string
  @ApiProperty({ description: '是否启用。', example: true }) enabled!: boolean
  @ApiProperty({ enum: NOTIFICATION_TARGET_MODES, description: '目标模式。可选值：COMMAND_TARGET=目标；USERS=USERS；ROLE=角色；PERMISSION=权限；GROUP=分组。', example: 'COMMAND_TARGET' }) targetMode!: string
  @ApiProperty({ type: 'object', additionalProperties: true, description: '目标配置。' }) targetConfig!: Record<string, unknown>
  @ApiProperty({ type: 'integer', description: '消息数量。', example: 1 }) messageCount!: number
  @ApiProperty({ format: 'date-time', description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) updatedAt!: string
  @ApiProperty({ type: 'string', nullable: true, description: '更新人名称。', example: '2026-12-01' }) updatedByName!: string | null
}

export class NotificationEventConfigSummaryDto {
  @ApiProperty({ description: '事件类型。', example: '示例文本' }) eventType!: string
  @ApiProperty({ description: '展示名称或标签。', example: '示例文本' }) label!: string
  @ApiProperty({ enum: TEMPLATE_DOMAINS, description: '领域。可选值：SALES=销售；PURCHASE=采购；SHIPMENT=货件；FINANCE=FINANCE；INVOICE=开票；RECONCILIATION=对账；OPERATIONS=OPERATIONS；SYSTEM=系统。', example: 'SALES' }) domain!: string
  @ApiProperty({ description: '已实现。', example: true }) implemented!: boolean
  @ApiProperty({ type: () => [NotificationEventConfigSummaryChannelDto], description: '渠道。' }) channels!: NotificationEventConfigSummaryChannelDto[]
}

export class NotificationEventChannelMessageInputDto {
  @ApiProperty({ enum: NOTIFICATION_MESSAGE_KINDS, description: '业务类别。可选值：TEXT=文本；MARKDOWN=MARKDOWN；MARKDOWN_V2=MARKDOWN_V2；IMAGE=图片；VOICE=VOICE；VIDEO=视频；FILE=文件；TEXTCARD=TEXTCARD；NEWS=NEWS；MPNEWS=MPNEWS；MINIPROGRAM_NOTICE=通知；TEMPLATE_CARD=模板；INTERACTIVE_TASKCARD=INTERACTIVE_TASKCARD。', example: 'TEXT' }) @IsIn(NOTIFICATION_MESSAGE_KINDS) kind!: string
  @ApiProperty({ type: 'object', additionalProperties: true, description: '负载。' }) @IsObject() payload!: Record<string, unknown>
  @ApiPropertyOptional({ type: 'object', additionalProperties: true, description: '媒体策略。' }) @IsOptional() @IsObject() mediaPolicy?: Record<string, unknown>
  @ApiPropertyOptional({ description: '是否启用。', example: true }) @IsOptional() @IsBoolean() enabled?: boolean
}

export class NotificationEventChannelConfigInputDto {
  @ApiProperty({ enum: NOTIFICATION_CHANNEL_VALUES, description: '渠道。可选值：IN_APP=入应用；WECOM=企业微信。', example: 'IN_APP' }) @IsIn(NOTIFICATION_CHANNEL_VALUES) channel!: string
  @ApiProperty({ enum: NOTIFICATION_SEND_METHODS, description: '发送方式。可选值：IN_APP=入应用；APP=应用；ROBOT=ROBOT。', example: 'IN_APP' }) @IsIn(NOTIFICATION_SEND_METHODS) sendMethod!: string
  @ApiPropertyOptional({ default: true, description: '是否启用。', example: true }) @IsOptional() @IsBoolean() enabled?: boolean
  @ApiProperty({ enum: NOTIFICATION_TARGET_MODES, description: '目标模式。可选值：COMMAND_TARGET=目标；USERS=USERS；ROLE=角色；PERMISSION=权限；GROUP=分组。', example: 'COMMAND_TARGET' }) @IsIn(NOTIFICATION_TARGET_MODES) targetMode!: string
  @ApiProperty({ type: 'object', additionalProperties: true, description: '目标配置。' }) @IsObject() targetConfig!: Record<string, unknown>
  @ApiPropertyOptional({ nullable: true, type: 'integer', minimum: 60, maximum: 604800, description: 'TTL秒。', example: 1 })
  @IsOptional()
  @ValidateIf((_object, value: unknown) => value !== null)
  @IsInt()
  @Min(60)
  @Max(604800)
  ttlSeconds?: number | null

  @ApiPropertyOptional({ type: 'object', nullable: true, additionalProperties: true, description: '安静小时。' })
  @IsOptional()
  @ValidateIf((_object, value: unknown) => value !== null)
  @IsObject()
  quietHours?: Record<string, unknown> | null

  @ApiPropertyOptional({ description: '允许敏感。', example: true }) @IsOptional() @IsBoolean() allowSensitive?: boolean
  @ApiProperty({ type: 'integer', minimum: 0, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 }) @IsInt() @Min(0) expectedVersion!: number
  @ApiProperty({ type: () => [NotificationEventChannelMessageInputDto], description: '消息。' })
  @IsArray()
  @ArrayMaxSize(50)
  @ValidateNested({ each: true })
  @Type(() => NotificationEventChannelMessageInputDto)
  messages!: NotificationEventChannelMessageInputDto[]
}

export class NotificationEventConfigUpdateDto {
  @ApiProperty({ type: () => [NotificationEventChannelConfigInputDto], description: '渠道。' })
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(2)
  @ValidateNested({ each: true })
  @Type(() => NotificationEventChannelConfigInputDto)
  channels!: NotificationEventChannelConfigInputDto[]
}

export class NotificationEventConfigPreviewDto {
  @ApiPropertyOptional({ type: 'object', additionalProperties: true, description: '变量。' })
  @IsOptional()
  @IsObject()
  variables?: Record<string, string | number | null>
}

export class NotificationEventConfigPreviewItemDto {
  @ApiProperty({ enum: NOTIFICATION_MESSAGE_KINDS, description: '业务类别。可选值：TEXT=文本；MARKDOWN=MARKDOWN；MARKDOWN_V2=MARKDOWN_V2；IMAGE=图片；VOICE=VOICE；VIDEO=视频；FILE=文件；TEXTCARD=TEXTCARD；NEWS=NEWS；MPNEWS=MPNEWS；MINIPROGRAM_NOTICE=通知；TEMPLATE_CARD=模板；INTERACTIVE_TASKCARD=INTERACTIVE_TASKCARD。', example: 'TEXT' }) kind!: string
  @ApiProperty({ type: 'object', additionalProperties: true, description: '负载。' }) payload!: Record<string, unknown>
  @ApiProperty({ type: [String], description: '警告。', example: ["示例文本"] }) warnings!: string[]
  @ApiPropertyOptional({ type: [String], description: 'mpnews 封面与正文引用的媒体资产 ID', example: ["示例文本"] }) assetIds?: string[]
}

export class NotificationEventConfigPreviewChannelDto {
  @ApiProperty({ enum: NOTIFICATION_CHANNEL_VALUES, description: '渠道。可选值：IN_APP=入应用；WECOM=企业微信。', example: 'IN_APP' }) channel!: string
  @ApiProperty({ enum: NOTIFICATION_SEND_METHODS, description: '发送方式。可选值：IN_APP=入应用；APP=应用；ROBOT=ROBOT。', example: 'IN_APP' }) sendMethod!: string
  @ApiProperty({ type: () => [NotificationEventConfigPreviewItemDto], description: '当前页数据列表。' }) items!: NotificationEventConfigPreviewItemDto[]
}

export class NotificationEventConfigPreviewResultDto {
  @ApiProperty({ description: '事件类型。', example: '示例文本' }) eventType!: string
  @ApiProperty({ type: () => [NotificationEventConfigPreviewChannelDto], description: '渠道。' }) channels!: NotificationEventConfigPreviewChannelDto[]
}

export class NotificationEventTypeParamDto {
  @ApiProperty({ maxLength: 64, description: '事件类型。', example: '示例文本' }) @IsString() @MaxLength(64) @Matches(/^[A-Z0-9_]+$/u) eventType!: string
}

export class NotificationRecordQueryDto {
  @ApiPropertyOptional({ description: '事件类型。', example: '示例文本' }) @IsOptional() @IsString() @MaxLength(64) eventType?: string
  @ApiPropertyOptional({ enum: TEMPLATE_DOMAINS, description: '领域。可选值：SALES=销售；PURCHASE=采购；SHIPMENT=货件；FINANCE=FINANCE；INVOICE=开票；RECONCILIATION=对账；OPERATIONS=OPERATIONS；SYSTEM=系统。', example: 'SALES' }) @IsOptional() @IsIn(TEMPLATE_DOMAINS) domain?: string
  @ApiPropertyOptional({ enum: NOTIFICATION_CHANNEL_VALUES, description: '渠道。可选值：IN_APP=入应用；WECOM=企业微信。', example: 'IN_APP' }) @IsOptional() @IsIn(NOTIFICATION_CHANNEL_VALUES) channel?: string
  @ApiPropertyOptional({ enum: ['PENDING', 'COMPLETED', 'PARTIAL', 'FAILED', 'SKIPPED', 'EXPIRED', 'CANCELLED'], description: '当前状态。可选值：ACTIVE=生效；DISABLED=已停用。', example: 'ACTIVE' })
  @IsOptional() @IsIn(['PENDING', 'COMPLETED', 'PARTIAL', 'FAILED', 'SKIPPED', 'EXPIRED', 'CANCELLED']) status?: string
  @ApiPropertyOptional({ enum: ['NORMAL', 'HIGH'], description: '优先级。可选值：NORMAL=NORMAL；HIGH=HIGH。', example: 'NORMAL' }) @IsOptional() @IsIn(['NORMAL', 'HIGH']) priority?: string
  @ApiPropertyOptional({ type: 'string', format: 'date-time', description: '已发布从。', example: '2026-12-01T08:00:00.000Z' }) @IsOptional() @IsISO8601() publishedFrom?: string
  @ApiPropertyOptional({ type: 'string', format: 'date-time', description: '已发布至。', example: '2026-12-01T08:00:00.000Z' }) @IsOptional() @IsISO8601() publishedTo?: string
  @ApiPropertyOptional({ maxLength: 128, description: '关键词。', example: '示例文本' }) @IsOptional() @IsString() @MaxLength(128) keyword?: string
  @ApiPropertyOptional({ type: 'integer', minimum: 1, default: 1, description: '页码，从 1 开始。', example: 1 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) page = 1
  @ApiPropertyOptional({ type: 'integer', minimum: 1, maximum: 100, default: 20, description: '每页返回条数。', example: 20 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) pageSize = 20
}

export class NotificationRecordEventOptionDto {
  @ApiProperty({ description: '事件类型。', example: '示例文本' }) eventType!: string
  @ApiProperty({ description: '展示名称或标签。', example: '示例文本' }) label!: string
  @ApiProperty({ enum: TEMPLATE_DOMAINS, description: '领域。可选值：SALES=销售；PURCHASE=采购；SHIPMENT=货件；FINANCE=FINANCE；INVOICE=开票；RECONCILIATION=对账；OPERATIONS=OPERATIONS；SYSTEM=系统。', example: 'SALES' }) domain!: string
}

export class NotificationRecordOptionsDto {
  @ApiProperty({ type: () => [NotificationRecordEventOptionDto], description: '事件。' }) events!: NotificationRecordEventOptionDto[]
}

export class NotificationDeliveryDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiPropertyOptional({ enum: ['WECOM'], description: '历史记录未标记时视为企业微信', example: 'WECOM' }) channel?: string
  @ApiProperty({ type: 'string', nullable: true, description: '收件人姓名。', example: '示例收件人' }) recipientName!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '目标名称。', example: '示例名称' }) targetName!: string | null
  @ApiProperty({ enum: ['PENDING', 'SENDING', 'ACCEPTED', 'PARTIAL', 'FAILED', 'SKIPPED', 'EXPIRED', 'CANCELLED'], description: '当前状态。可选值：PENDING=待处理；SENDING=SENDING；ACCEPTED=已接受；PARTIAL=PARTIAL；FAILED=失败；SKIPPED=已跳过；EXPIRED=EXPIRED；CANCELLED=已取消。', example: 'PENDING' }) status!: string
  @ApiProperty({ type: 'integer', description: '尝试数量。', example: 1 }) attemptCount!: number
  @ApiProperty({ description: '内容标识：历史记录为旧模板键，新记录为事件类型', example: '示例文本' }) contentKey!: string
  @ApiProperty({ type: 'integer', description: '内容配置版本快照', example: 1 }) contentVersion!: number
  @ApiProperty({ description: '实际发送的正文快照', example: '示例文本' }) renderedContent!: string
  @ApiProperty({ type: 'integer', description: '该投递的附件项总数', example: 1 }) mediaTotal!: number
  @ApiProperty({ type: 'integer', description: '已接受的附件项数', example: 1 }) mediaAccepted!: number
  @ApiProperty({ type: 'integer', description: '永久失败或过期的附件项数', example: 1 }) mediaFailed!: number
  @ApiProperty({ type: 'string', nullable: true, description: '失败编码。', example: 'EXAMPLE' }) failureCode!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '失败消息。', example: '示例文本' }) failureMessage!: string | null
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '已接受时间。', example: '2026-12-01T08:00:00.000Z' }) acceptedAt!: string | null
}

export class NotificationRecordMediaDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ type: 'integer', description: '排序值，用于接口约定的展示顺序。', example: 1 }) sortOrder!: number
  @ApiProperty({ description: '媒体类型。', example: '示例文本' }) mediaType!: string
  @ApiProperty({ type: 'string', nullable: true, description: 'MIME 类型。', example: '示例文本' }) mimeType!: string | null
  @ApiProperty({ description: '上传时的原始文件名。', example: 'example.png' }) originalFilename!: string
  @ApiProperty({ type: 'string', description: '字节数，避免 BigInt 序列化问题', example: '示例文本' }) sizeBytes!: string
  @ApiProperty({ type: 'string', nullable: true, description: '业务语义来源键；历史附件为空', example: '示例文本' }) sourceKey!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '来源中文名；历史附件为空', example: '示例文本' }) sourceLabel!: string | null
  @ApiProperty({
    example: '示例原因',
    type: 'string',
    nullable: true,
    description: '非空表示附件被事件渠道内容策略或校验拦截，未进入投递',
  })
  blockedReason!: string | null
}

export class NotificationRecordInlineMediaDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ type: 'integer', description: '所属渲染消息在渠道内容中的序号', example: 1 }) renderedMessageSortOrder!: number
  @ApiProperty({ type: 'integer', description: '图片在正文中的序号', example: 1 }) sortOrder!: number
  @ApiProperty({ description: '媒体类型。', example: '示例文本' }) mediaType!: string
  @ApiProperty({ type: 'string', nullable: true, description: 'MIME 类型。', example: '示例文本' }) mimeType!: string | null
  @ApiProperty({ description: '上传时的原始文件名。', example: 'example.png' }) originalFilename!: string
  @ApiProperty({ type: 'string', description: '字节数，避免 BigInt 序列化问题', example: '示例文本' }) sizeBytes!: string
  @ApiProperty({ type: 'string', nullable: true, description: '业务语义来源键', example: '示例文本' }) sourceKey!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '来源中文名', example: '示例文本' }) sourceLabel!: string | null
}

export class NotificationRecordDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ type: 'string', nullable: true, description: '历史通知可能没有编号', example: 'EXAMPLE-001' }) notificationNo!: string | null
  @ApiProperty({ description: '事件类型。', example: '示例文本' }) eventType!: string
  @ApiProperty({ description: '事件标签。', example: '示例文本' }) eventLabel!: string
  @ApiProperty({ enum: TEMPLATE_DOMAINS, description: '领域。可选值：SALES=销售；PURCHASE=采购；SHIPMENT=货件；FINANCE=FINANCE；INVOICE=开票；RECONCILIATION=对账；OPERATIONS=OPERATIONS；SYSTEM=系统。', example: 'SALES' }) domain!: string
  @ApiProperty({ description: '来源类型。', example: '示例文本' }) sourceType!: string
  @ApiProperty({ description: '来源标识。', example: '00000000-0000-4000-8000-000000000001' }) sourceId!: string
  @ApiProperty({ enum: ['NORMAL', 'HIGH'], description: '优先级。可选值：NORMAL=NORMAL；HIGH=HIGH。', example: 'NORMAL' }) priority!: string
  @ApiProperty({ enum: ['PENDING', 'COMPLETED', 'PARTIAL', 'FAILED', 'SKIPPED', 'EXPIRED', 'CANCELLED'], description: '当前状态。可选值：PENDING=待处理；COMPLETED=已完成；PARTIAL=PARTIAL；FAILED=失败；SKIPPED=已跳过；EXPIRED=EXPIRED；CANCELLED=已取消。', example: 'PENDING' }) status!: string
  @ApiProperty({ description: '内容标识：历史记录为旧模板键，新记录为事件类型', example: '示例文本' }) contentKey!: string
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '到期时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) expiresAt!: string | null
  @ApiProperty({ format: 'date-time', description: '已发布时间。', example: '2026-12-01T08:00:00.000Z' }) publishedAt!: string
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '已完成时间。', example: '2026-12-01T08:00:00.000Z' }) completedAt!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '请求人名称。', example: '示例名称' }) requestedByName!: string | null
  @ApiProperty({ enum: NOTIFICATION_CHANNEL_VALUES, isArray: true, description: '渠道。', example: ["IN_APP"] }) channels!: NotificationChannelValue[]
  @ApiProperty({ type: 'integer', description: '站内收件箱条目数', example: 1 }) inAppItemCount!: number
  @ApiProperty({ type: 'integer', description: '站内未读条目数', example: 1 }) inAppUnreadCount!: number
  @ApiProperty({ type: 'object', additionalProperties: { type: 'integer' }, description: '企业微信 WecomDelivery 按状态计数' }) wecomDeliveryCounts!: Record<string, number>
  @ApiProperty({ type: 'integer', description: '业务附件数量（含被策略拦截的）', example: 1 }) mediaCount!: number
}

export class NotificationRecordPageDto {
  @ApiProperty({ type: () => [NotificationRecordDto], description: '当前页数据列表。' }) items!: NotificationRecordDto[]
  @ApiProperty({ type: 'integer', description: '页码，从 1 开始。', example: 1 }) page!: number
  @ApiProperty({ type: 'integer', description: '每页返回条数。', example: 1 }) pageSize!: number
  @ApiProperty({ type: 'integer', description: '符合条件的总记录数。', example: 1 }) total!: number
}

export class NotificationRecordDetailDto extends NotificationRecordDto {
  @ApiProperty({ type: () => [NotificationDeliveryDto], description: '投递。' }) deliveries!: NotificationDeliveryDto[]
  @ApiProperty({ type: () => [NotificationRecordMediaDto], description: '媒体。' }) media!: NotificationRecordMediaDto[]
  @ApiProperty({ type: () => [NotificationRecordInlineMediaDto], description: '内联媒体。' }) inlineMedia!: NotificationRecordInlineMediaDto[]
}

export class NotificationCancelResultDto {
  @ApiProperty({ type: 'integer', description: '已取消。', example: 1 }) cancelled!: number
  @ApiProperty({ enum: ['PENDING', 'COMPLETED', 'PARTIAL', 'FAILED', 'SKIPPED', 'EXPIRED', 'CANCELLED'], description: '当前状态。可选值：PENDING=待处理；COMPLETED=已完成；PARTIAL=PARTIAL；FAILED=失败；SKIPPED=已跳过；EXPIRED=EXPIRED；CANCELLED=已取消。', example: 'PENDING' }) status!: string
}

export class NotificationOverviewDto {
  @ApiProperty({ description: '企业微信渠道是否启用', example: true }) channelEnabled!: boolean
  @ApiProperty({ type: 'object', additionalProperties: { type: 'integer' }, description: '最近 24 小时小时。' }) last24Hours!: Record<string, number>
  @ApiProperty({ type: 'object', additionalProperties: true , description: '队列。' }) queue!: Record<string, string | number | null>
}

export class NotificationRecordIdParamDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID() id!: string
}

export class NotificationUuidParamDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID() id!: string
}
