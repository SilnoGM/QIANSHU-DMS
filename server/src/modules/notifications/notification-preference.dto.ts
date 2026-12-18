import { ApiProperty } from '@nestjs/swagger'
import { IsBoolean, IsIn, IsString, MaxLength } from 'class-validator'

import type { NotificationDomain } from './notification.types'

export const NOTIFICATION_PREFERENCE_CHANNELS = ['IN_APP', 'WECOM'] as const

export type NotificationPreferenceChannel = (typeof NOTIFICATION_PREFERENCE_CHANNELS)[number]

export type NotificationPreferenceUnavailableReason =
  | 'NOT_CONFIGURED'
  | 'CONFIG_DISABLED'
  | 'CHANNEL_DISABLED'
  | 'GROUP_TARGET'
  | 'CONTENT_MISSING'

export class NotificationPreferenceParamDto {
  @ApiProperty({ maxLength: 64, description: '事件类型。', example: '示例文本' })
  @IsString()
  @MaxLength(64)
  eventType!: string

  @ApiProperty({ enum: NOTIFICATION_PREFERENCE_CHANNELS, description: '渠道。可选值：IN_APP=入应用；WECOM=企业微信。', example: 'IN_APP' })
  @IsIn(NOTIFICATION_PREFERENCE_CHANNELS)
  channel!: NotificationPreferenceChannel
}

export class NotificationPreferenceUpdateDto {
  @ApiProperty({ description: '已静音。', example: true })
  @IsBoolean()
  muted!: boolean
}

export class NotificationPreferenceChannelDto {
  @ApiProperty({ enum: NOTIFICATION_PREFERENCE_CHANNELS, description: '渠道。可选值：IN_APP=入应用；WECOM=企业微信。', example: 'IN_APP' }) channel!: NotificationPreferenceChannel
  @ApiProperty({ description: '可用。', example: true }) available!: boolean
  @ApiProperty({ description: '已静音。', example: true }) muted!: boolean
  @ApiProperty({ type: 'string', nullable: true, description: '不可用原因。', example: '示例原因' })
  unavailableReason!: NotificationPreferenceUnavailableReason | null
}

export class NotificationPreferenceEventDto {
  @ApiProperty({ description: '事件类型。', example: '示例文本' }) eventType!: string
  @ApiProperty({ description: '展示名称或标签。', example: '示例文本' }) label!: string
  @ApiProperty({ enum: ['sales', 'purchase', 'shipment', 'finance', 'invoice', 'reconciliation', 'operations', 'system'], description: '领域。可选值：sales=销售；purchase=采购；shipment=货件；finance=finance；invoice=开票；reconciliation=对账；operations=operations；system=系统。', example: 'sales' })
  domain!: NotificationDomain
  @ApiProperty({ type: () => [NotificationPreferenceChannelDto], description: '渠道。' })
  channels!: NotificationPreferenceChannelDto[]
}

export class NotificationPreferenceChannelSettingDto {
  @ApiProperty({ enum: NOTIFICATION_PREFERENCE_CHANNELS, description: '渠道。可选值：IN_APP=入应用；WECOM=企业微信。', example: 'IN_APP' }) channel!: NotificationPreferenceChannel
  @ApiProperty({ description: '是否启用。', example: true }) enabled!: boolean
}

export class NotificationPreferenceListDto {
  @ApiProperty({ type: () => [NotificationPreferenceChannelSettingDto], description: '渠道。' })
  channels!: NotificationPreferenceChannelSettingDto[]
  @ApiProperty({ type: () => [NotificationPreferenceEventDto], description: '事件。' })
  events!: NotificationPreferenceEventDto[]
}

export class NotificationPreferenceUpdateResultDto {
  @ApiProperty({ description: '事件类型。', example: '示例文本' }) eventType!: string
  @ApiProperty({ enum: NOTIFICATION_PREFERENCE_CHANNELS , description: '渠道。可选值：IN_APP=入应用；WECOM=企业微信。', example: 'IN_APP' }) channel!: NotificationPreferenceChannel
  @ApiProperty({ description: '已静音。', example: true }) muted!: boolean
}
