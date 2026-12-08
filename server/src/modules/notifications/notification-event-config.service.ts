import { randomUUID } from 'node:crypto'

import { Injectable } from '@nestjs/common'

import { Prisma } from '../../generated/prisma/client'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { ApiException } from '../../infrastructure/http/api.exception'
import { AuditService } from '../audit/audit.service'
import { MediaAssetService } from '../media/media-asset.service'
import { MediaAssetRetentionService } from '../media/media-retention.service'
import {
  extractMpnewsMediaSourceSlots,
  extractNotificationContentAssetIds,
  FILE_MAX_BYTES,
  parseNotificationImageMediaPolicy,
  renderMpnewsHtml,
  validateNotificationContentGroup,
  type NotificationMessageKindValue,
  type NotificationSendMethodValue,
} from './notification-content'
import {
  DEFAULT_NOTIFICATION_QUIET_HOURS,
  parseNotificationQuietHoursSetting,
} from './notification-quiet-hours'
import { renderNotificationTemplate } from './notification-template.renderer'
import type {
  NotificationEventChannelConfigDto,
  NotificationEventChannelConfigInputDto,
  NotificationEventChannelMessageDto,
  NotificationEventConfigDto,
  NotificationEventConfigPreviewDto,
  NotificationEventConfigPreviewItemDto,
  NotificationEventConfigPreviewResultDto,
  NotificationEventConfigSummaryDto,
  NotificationEventConfigUpdateDto,
} from './notification-admin.dto'
import {
  IMPLEMENTED_NOTIFICATION_EVENT_TYPES,
  MAX_NOTIFICATION_EXTRA_RECIPIENTS,
  NOTIFICATION_EVENT_DOMAIN,
  NOTIFICATION_EVENT_LABELS,
  NOTIFICATION_EVENT_TYPES,
  NOTIFICATION_USER_ID_PATTERN,
  notificationEventDynamicTargetLabel,
  notificationEventMediaCapability,
  notificationEventVariableDefinitions,
  notificationEventVariables,
} from './notification.types'

export interface NotificationEventConfigContext {
  readonly actorUserId: string
  readonly requestId: string
}

function asRecord(value: unknown): Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
    ? value as Record<string, unknown>
    : {}
}

function asRecordOrNull(value: unknown): Record<string, unknown> | null {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
    ? value as Record<string, unknown>
    : null
}

function stringArray(value: unknown): string[] {
  return Array.isArray(value) ? value.filter((item): item is string => typeof item === 'string') : []
}

function toMessageDto(message: {
  readonly id: string
  readonly sortOrder: number
  readonly kind: string
  readonly payload: Prisma.JsonValue
  readonly mediaPolicy: Prisma.JsonValue
  readonly enabled: boolean
  readonly contentHash: string | null
}): NotificationEventChannelMessageDto {
  return {
    id: message.id,
    sortOrder: message.sortOrder,
    kind: message.kind,
    payload: asRecord(message.payload),
    mediaPolicy: asRecord(message.mediaPolicy),
    enabled: message.enabled,
    contentHash: message.contentHash,
  }
}

function toChannelDto(channel: {
  readonly id: string
  readonly channel: string
  readonly sendMethod: string
  readonly enabled: boolean
  readonly targetMode: string
  readonly targetConfig: Prisma.JsonValue
  readonly ttlSeconds: number | null
  readonly quietHours: Prisma.JsonValue | null
  readonly allowSensitive: boolean
  readonly version: number
  readonly updatedAt: Date
  readonly updatedBy: { readonly displayName: string } | null
  readonly messages: readonly {
    readonly id: string
    readonly sortOrder: number
    readonly kind: string
    readonly payload: Prisma.JsonValue
    readonly mediaPolicy: Prisma.JsonValue
    readonly enabled: boolean
    readonly contentHash: string | null
  }[]
}): NotificationEventChannelConfigDto {
  return {
    id: channel.id,
    channel: channel.channel,
    sendMethod: channel.sendMethod,
    enabled: channel.enabled,
    targetMode: channel.targetMode,
    targetConfig: asRecord(channel.targetConfig),
    ttlSeconds: channel.ttlSeconds,
    quietHours: channel.quietHours === null ? null : asRecord(channel.quietHours),
    allowSensitive: channel.allowSensitive,
    version: channel.version,
    updatedAt: channel.updatedAt.toISOString(),
    updatedByName: channel.updatedBy?.displayName ?? null,
    messages: channel.messages.map(toMessageDto),
  }
}

function eventLabel(eventType: string): string {
  return NOTIFICATION_EVENT_LABELS[eventType as keyof typeof NOTIFICATION_EVENT_LABELS] ?? eventType
}

function eventDomain(eventType: string): string {
  return NOTIFICATION_EVENT_DOMAIN[eventType as keyof typeof NOTIFICATION_EVENT_DOMAIN] ?? 'system'
}

function assertEventType(eventType: string): void {
  if (!(NOTIFICATION_EVENT_TYPES as readonly string[]).includes(eventType)) {
    throw new ApiException(404, 'NOTIFICATION_EVENT_NOT_FOUND', '通知事件不存在')
  }
}

function isChannelMethodPairAllowed(channel: string, sendMethod: string): boolean {
  return (channel === 'IN_APP' && sendMethod === 'IN_APP')
    || (channel === 'WECOM' && (sendMethod === 'APP' || sendMethod === 'ROBOT'))
}

function normalizeTargetConfig(value: unknown): Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
    ? value as Record<string, unknown>
    : {}
}

/**
 * 事件渠道配置与渠道独享内容的读写。
 *
 * 这里是新内容模型的唯一管理端入口：不存在模板 key、模板库或模板选择器。
 * 保存时先做方法和内容校验，再在单事务内替换消息项，避免半套配置落库。
 */
@Injectable()
export class NotificationEventConfigService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly audit: AuditService,
    private readonly mediaAsset: MediaAssetService,
    private readonly retention: MediaAssetRetentionService,
  ) {}

  async list(): Promise<NotificationEventConfigSummaryDto[]> {
    const channels = await this.prisma.notificationEventChannel.findMany({
      orderBy: [{ eventType: 'asc' }, { channel: 'asc' }],
      include: {
        updatedBy: { select: { displayName: true } },
        _count: { select: { messages: true } },
      },
    })
    const byEvent = new Map<string, typeof channels>()
    for (const channel of channels) {
      const list = byEvent.get(channel.eventType) ?? []
      list.push(channel)
      byEvent.set(channel.eventType, list)
    }
    return NOTIFICATION_EVENT_TYPES.map((eventType) => ({
      eventType,
      label: eventLabel(eventType),
      domain: eventDomain(eventType).toUpperCase(),
      implemented: (IMPLEMENTED_NOTIFICATION_EVENT_TYPES as readonly string[]).includes(eventType),
      channels: (byEvent.get(eventType) ?? []).map(channel => ({
        channel: channel.channel,
        sendMethod: channel.sendMethod,
        enabled: channel.enabled,
        targetMode: channel.targetMode,
        targetConfig: asRecord(channel.targetConfig),
        messageCount: channel._count.messages,
        updatedAt: channel.updatedAt.toISOString(),
        updatedByName: channel.updatedBy?.displayName ?? null,
      })),
    }))
  }

  async get(eventType: string): Promise<NotificationEventConfigDto> {
    assertEventType(eventType)
    const channels = await this.prisma.notificationEventChannel.findMany({
      where: { eventType },
      orderBy: { channel: 'asc' },
      include: {
        updatedBy: { select: { displayName: true } },
        messages: { orderBy: { sortOrder: 'asc' } },
      },
    })
    const variables = notificationEventVariables(eventType)
    const definitions = notificationEventVariableDefinitions(eventType)
    return {
      eventType,
      label: eventLabel(eventType),
      domain: eventDomain(eventType).toUpperCase(),
      variables: variables === null ? [] : [...variables],
      variableDefinitions: definitions === null
        ? []
        : definitions.map(definition => ({
            name: definition.name,
            label: definition.label,
            description: definition.description,
            example: definition.example,
            sensitive: definition.sensitive,
            maxLength: definition.maxLength,
            required: definition.required,
          })),
      variablesKnown: variables !== null,
      implemented: (IMPLEMENTED_NOTIFICATION_EVENT_TYPES as readonly string[]).includes(eventType),
      dynamicTargetLabel: notificationEventDynamicTargetLabel(eventType),
      media: notificationEventMediaCapability(eventType) === null
        ? null
        : {
            maxCount: notificationEventMediaCapability(eventType)!.maxCount,
            kinds: [...notificationEventMediaCapability(eventType)!.kinds],
            sources: notificationEventMediaCapability(eventType)!.sources.map(source => ({ key: source.key, label: source.label })),
          },
      channels: channels.map(toChannelDto),
    }
  }

  async preview(
    eventType: string,
    input: NotificationEventConfigPreviewDto,
  ): Promise<NotificationEventConfigPreviewResultDto> {
    assertEventType(eventType)
    const variables = input.variables ?? {}
    const allowed = this.contentVariableDefinitions(eventType)
    const channels = await this.prisma.notificationEventChannel.findMany({
      where: { eventType },
      orderBy: { channel: 'asc' },
      include: {
        messages: {
          where: { enabled: true },
          orderBy: { sortOrder: 'asc' },
        },
      },
    })
    return {
      eventType,
      channels: channels.map(channel => ({
        channel: channel.channel,
        sendMethod: channel.sendMethod,
        items: channel.messages.map(message => this.previewMessage({
          eventType,
          channel,
          message,
          variables,
          allowed,
        })),
      })),
    }
  }

  private previewMessage(input: {
    readonly eventType: string
    readonly channel: { readonly channel: string, readonly allowSensitive: boolean }
    readonly message: {
      readonly kind: string
      readonly payload: Prisma.JsonValue
      readonly mediaPolicy: Prisma.JsonValue
    }
    readonly variables: Readonly<Record<string, string | number | null>>
    readonly allowed: readonly {
      readonly name: string
      readonly required: boolean
      readonly maxLength: number
      readonly sensitive: boolean
    }[]
  }): NotificationEventConfigPreviewItemDto {
    const payload = asRecord(input.message.payload)
    if (input.message.kind === 'TEXT') {
      const rawTitle = typeof payload.title === 'string' ? payload.title : null
      const rawContent = typeof payload.content === 'string' ? payload.content : ''
      const rawLink = typeof payload.linkUrl === 'string' ? payload.linkUrl : null
      const title = rawTitle !== null && rawTitle.trim().length > 0
        ? renderNotificationTemplate({
            body: rawTitle,
            variables: input.variables,
            allowed: input.allowed,
            allowSensitive: input.channel.allowSensitive,
            maxLength: 200,
          })
        : null
      const body = renderNotificationTemplate({
        body: rawContent,
        linkUrlTemplate: rawLink,
        variables: input.variables,
        allowed: input.allowed,
        allowSensitive: input.channel.allowSensitive,
        maxLength: 2_000,
      })
      const warnings: string[] = []
      if (title !== null && !title.ok) warnings.push(title.message)
      if (!body.ok) warnings.push(body.message)
      if (title?.ok === true) warnings.push(...title.warnings)
      if (body.ok) warnings.push(...body.warnings)
      return {
        kind: input.message.kind,
        payload: body.ok
          ? {
              title: title?.ok === true ? title.content : null,
              content: body.content,
              linkUrl: body.linkUrl,
            }
          : {
              title: rawTitle,
              content: rawContent,
              linkUrl: rawLink,
            },
        warnings: [...new Set(warnings)],
      }
    }

    if (input.message.kind === 'MARKDOWN' || input.message.kind === 'MARKDOWN_V2') {
      const rawContent = typeof payload.content === 'string' ? payload.content : ''
      const maxBytes = input.message.kind === 'MARKDOWN_V2' ? 4_096 : 2_048
      const rendered = renderNotificationTemplate({
        body: rawContent,
        variables: input.variables,
        allowed: input.allowed,
        allowSensitive: input.channel.allowSensitive,
        maxLength: maxBytes,
        maxLengthLimit: maxBytes,
        maxBytes,
      })
      return {
        kind: input.message.kind,
        payload: { content: rendered.ok ? rendered.content : rawContent },
        warnings: rendered.ok ? [...rendered.warnings] : [rendered.message],
      }
    }

    if (input.message.kind === 'TEXTCARD') {
      const renderField = (key: string, maxLength: number) => {
        const raw = typeof payload[key] === 'string' ? payload[key] : ''
        return { raw, result: renderNotificationTemplate({
          body: raw,
          variables: input.variables,
          allowed: input.allowed,
          allowSensitive: input.channel.allowSensitive,
          maxLength,
          maxBytes: maxLength,
        }) }
      }
      const title = renderField('title', 128)
      const description = renderField('description', 512)
      const url = typeof payload.url === 'string' ? payload.url : ''
      const urlResult = renderNotificationTemplate({
        body: '',
        linkUrlTemplate: url,
        variables: input.variables,
        allowed: input.allowed,
        allowSensitive: input.channel.allowSensitive,
        maxLength: 1,
      })
      const btntxt = typeof payload.btntxt === 'string' ? payload.btntxt : null
      const btntxtResult = btntxt === null ? null : renderNotificationTemplate({
        body: btntxt,
        variables: input.variables,
        allowed: input.allowed,
        allowSensitive: input.channel.allowSensitive,
        maxLength: 16,
        maxBytes: 16,
      })
      const warnings: string[] = []
      for (const result of [title.result, description.result, urlResult, btntxtResult]) {
        if (result !== null && !result.ok) warnings.push(result.message)
      }
      return {
        kind: input.message.kind,
        payload: {
          title: title.result.ok ? title.result.content : title.raw,
          description: description.result.ok ? description.result.content : description.raw,
          url: urlResult.ok ? urlResult.linkUrl : url,
          btntxt: btntxtResult === null ? null : btntxtResult.ok ? btntxtResult.content : btntxt,
        },
        warnings: [...new Set(warnings)],
      }
    }

    if (input.message.kind === 'MINIPROGRAM_NOTICE') {
      const renderField = (value: unknown, maxLength: number, maxBytes?: number) => {
        const raw = typeof value === 'string' ? value.trim() : ''
        return {
          raw,
          result: raw.length === 0
            ? null
            : renderNotificationTemplate({
                body: raw,
                variables: input.variables,
                allowed: input.allowed,
                allowSensitive: input.channel.allowSensitive,
                maxLength,
                ...(maxBytes === undefined ? {} : { maxBytes }),
              }),
        }
      }
      const title = renderField(payload?.title, 12)
      const description = renderField(payload?.description, 12)
      const page = renderField(payload?.page, 1_024, 1_024)
      const warnings: string[] = []
      for (const field of [title, description, page]) {
        if (field.result !== null && !field.result.ok) warnings.push(field.result.message)
        if (field.result?.ok === true) warnings.push(...field.result.warnings)
      }
      if (title.result?.ok === true && title.result.content.length < 4) {
        warnings.push('小程序通知标题渲染后不足 4 个字符')
      }
      if (description.result?.ok === true && description.result.content.length > 0 && description.result.content.length < 4) {
        warnings.push('小程序通知描述渲染后不足 4 个字符')
      }
      if (page.result?.ok === true && page.result.truncated) {
        warnings.push('小程序通知页面路径渲染后超过 1024 字节')
      }
      const rawItems = Array.isArray(payload?.contentItems) ? payload.contentItems : []
      const contentItems = rawItems.map((rawItem) => {
        const item = asRecord(rawItem)
        const key = renderField(item?.key, 10)
        const value = renderField(item?.value, 30)
        for (const field of [key, value]) {
          if (field.result !== null && !field.result.ok) warnings.push(field.result.message)
          if (field.result?.ok === true) warnings.push(...field.result.warnings)
        }
        return {
          key: key.result?.ok === true ? key.result.content : key.raw.length === 0 ? null : key.raw,
          value: value.result?.ok === true ? value.result.content : value.raw.length === 0 ? null : value.raw,
        }
      })
      return {
        kind: input.message.kind,
        payload: {
          page: page.result?.ok === true ? page.result.content : page.raw.length === 0 ? null : page.raw,
          title: title.result?.ok === true ? title.result.content : title.raw,
          description: description.result?.ok === true
            ? description.result.content.length === 0 ? null : description.result.content
            : description.raw.length === 0 ? null : description.raw,
          emphasisFirstItem: payload?.emphasisFirstItem === true,
          contentItems,
        },
        warnings: [...new Set(warnings)],
      }
    }

    if (input.message.kind === 'MPNEWS') {
      const cover = asRecord(payload.cover)
      const mediaAssetId = typeof cover.mediaAssetId === 'string' ? cover.mediaAssetId : null
      const rawTitle = typeof payload.title === 'string' ? payload.title : ''
      const rawAuthor = typeof payload.author === 'string' ? payload.author : null
      const rawDigest = typeof payload.digest === 'string' ? payload.digest : null
      const rawContentSourceUrl = typeof payload.contentSourceUrl === 'string' ? payload.contentSourceUrl : null
      const rawContent = typeof payload.content === 'string' ? payload.content : ''
      const title = renderNotificationTemplate({
        body: rawTitle,
        variables: input.variables,
        allowed: input.allowed,
        allowSensitive: input.channel.allowSensitive,
        maxLength: 128,
        maxBytes: 128,
      })
      const author = rawAuthor === null ? null : renderNotificationTemplate({
        body: rawAuthor,
        variables: input.variables,
        allowed: input.allowed,
        allowSensitive: input.channel.allowSensitive,
        maxLength: 64,
        maxBytes: 64,
      })
      const digest = rawDigest === null ? null : renderNotificationTemplate({
        body: rawDigest,
        variables: input.variables,
        allowed: input.allowed,
        allowSensitive: input.channel.allowSensitive,
        maxLength: 512,
        maxBytes: 512,
      })
      const sourceUrl = rawContentSourceUrl === null ? null : renderNotificationTemplate({
        body: '',
        linkUrlTemplate: rawContentSourceUrl,
        variables: input.variables,
        allowed: input.allowed,
        allowSensitive: input.channel.allowSensitive,
        maxLength: 1,
      })
      const content = renderMpnewsHtml({
        html: rawContent,
        variables: input.variables,
        allowed: input.allowed,
        allowSensitive: input.channel.allowSensitive,
      })
      const warnings: string[] = []
      for (const result of [title, author, digest, sourceUrl]) {
        if (result !== null && !result.ok) warnings.push(result.message)
      }
      for (const [label, result, maxBytes] of [
        ['标题', title, 128],
        ['作者', author, 64],
        ['摘要', digest, 512],
      ] as const) {
        if (result !== null && result.ok && result.truncated) {
          warnings.push(`mpnews ${label}渲染后超过 ${maxBytes} 字节，已截断`)
        }
      }
      if (!content.ok) warnings.push(content.message)
      if (content.ok) warnings.push(...content.warnings)
      const mediaSourceSlots = extractMpnewsMediaSourceSlots(rawContent)
      if (mediaSourceSlots.length > 0) {
        warnings.push(`正文包含 ${mediaSourceSlots.length} 个业务图片占位，发布时按业务附件插入`)
      }
      const assetIds = new Set<string>()
      if (mediaAssetId !== null) assetIds.add(mediaAssetId)
      for (const match of (content.ok ? content.content : rawContent).matchAll(/\bdata-asset-id\s*=\s*["']([^"']+)["']/giu)) {
        if (match[1] !== undefined) assetIds.add(match[1])
      }
      return {
        kind: input.message.kind,
        payload: {
          cover: mediaAssetId === null ? null : { mediaAssetId },
          title: title.ok ? title.content : rawTitle,
          author: author === null ? null : author.ok ? author.content : rawAuthor,
          digest: digest === null ? null : digest.ok ? digest.content : rawDigest,
          contentSourceUrl: sourceUrl === null ? null : sourceUrl.ok ? sourceUrl.linkUrl : rawContentSourceUrl,
          content: content.ok ? content.content : rawContent,
        },
        warnings: [...new Set(warnings)],
        assetIds: [...assetIds],
      }
    }

    if (input.message.kind === 'FILE') {
      const mediaAssetId = typeof payload.mediaAssetId === 'string' && payload.mediaAssetId.length > 0
        ? payload.mediaAssetId
        : null
      const policy = asRecord(input.message.mediaPolicy)
      const sourceKeys = Array.isArray(policy?.sourceKeys) ? policy.sourceKeys : []
      return {
        kind: input.message.kind,
        payload: {
          mediaAssetId,
          filename: typeof payload.filename === 'string' ? payload.filename : null,
          sourceKeys,
        },
        warnings: mediaAssetId === null && sourceKeys.length === 0 ? ['文件消息尚未选择文件来源'] : [],
      }
    }

    if (input.message.kind === 'NEWS') {
      const articles = Array.isArray(payload.articles) ? payload.articles : []
      return {
        kind: input.message.kind,
        payload: {
          articles: articles.map((rawArticle) => {
            const article = asRecord(rawArticle)
            return {
              title: typeof article?.title === 'string' ? article.title : '',
              description: typeof article?.description === 'string' ? article.description : null,
              url: typeof article?.url === 'string' ? article.url : '',
              imageAssetId: typeof article?.imageAssetId === 'string' ? article.imageAssetId : null,
            }
          }),
        },
        warnings: [],
      }
    }

    if (input.message.kind === 'IMAGE') {
      const policy = parseNotificationImageMediaPolicy(input.message.mediaPolicy)
      return {
        kind: input.message.kind,
        payload: { mediaPolicy: policy },
        warnings: policy === null ? ['图片附件策略无效'] : [],
      }
    }

    return {
      kind: input.message.kind,
      payload,
      warnings: [`消息类型 ${input.message.kind} 尚未接入预览`],
    }
  }

  private contentVariableDefinitions(eventType: string): readonly {
    readonly name: string
    readonly required: boolean
    readonly maxLength: number
    readonly sensitive: boolean
  }[] {
    const definitions = notificationEventVariableDefinitions(eventType)
    return definitions === null
      ? []
      : definitions.map(definition => ({
          name: definition.name,
          required: definition.required,
          maxLength: definition.maxLength,
          sensitive: definition.sensitive,
        }))
  }

  async update(
    context: NotificationEventConfigContext,
    eventType: string,
    input: NotificationEventConfigUpdateDto,
  ): Promise<NotificationEventConfigDto> {
    assertEventType(eventType)
    const seenChannels = new Set<string>()
    for (const channel of input.channels) {
      if (seenChannels.has(channel.channel)) {
        throw new ApiException(422, 'NOTIFICATION_EVENT_CHANNEL_DUPLICATE', `同一事件不能重复配置渠道：${channel.channel}`)
      }
      seenChannels.add(channel.channel)
      this.validateChannelShape(channel)
    }

    const variables = notificationEventVariables(eventType)
    const normalizedChannels = input.channels.map(channel => ({
      input: channel,
      items: this.validateContent(eventType, channel, variables),
    }))

    await this.prisma.$transaction(async (transaction) => {
      await this.assertTargetUsersActive(transaction, normalizedChannels.map(channel => channel.input))
      for (const channel of normalizedChannels) {
        const current = await transaction.notificationEventChannel.findUnique({
          where: {
            eventType_channel: {
              eventType,
              channel: channel.input.channel as 'IN_APP' | 'WECOM',
            },
          },
        })
        if (current === null && channel.input.expectedVersion !== 0) {
          throw new ApiException(409, 'NOTIFICATION_EVENT_CONFIG_STATE_CHANGED', '渠道配置已变化，请刷新后重试')
        }
        if (current !== null && current.version !== channel.input.expectedVersion) {
          throw new ApiException(409, 'NOTIFICATION_EVENT_CONFIG_STATE_CHANGED', '渠道配置已变化，请刷新后重试')
        }

        // 企业微信渠道始终落完整静默设置：未传时使用 23:00–08:45 默认值；
        // 显式 enabled=false 时保留时间，只关闭静默。
        const quietHours = channel.input.channel === 'IN_APP'
          ? null
          : channel.input.quietHours === null || channel.input.quietHours === undefined
            ? DEFAULT_NOTIFICATION_QUIET_HOURS
            : parseNotificationQuietHoursSetting(channel.input.quietHours)
        if (channel.input.channel === 'WECOM' && quietHours === null) {
          throw new ApiException(422, 'NOTIFICATION_EVENT_QUIET_HOURS_INVALID', '静默时段格式不正确')
        }

        const saved = await transaction.notificationEventChannel.upsert({
          where: {
            eventType_channel: {
              eventType,
              channel: channel.input.channel as 'IN_APP' | 'WECOM',
            },
          },
          update: {
            sendMethod: channel.input.sendMethod as NotificationSendMethodValue,
            enabled: channel.input.enabled ?? true,
            targetMode: channel.input.targetMode as 'COMMAND_TARGET' | 'USERS' | 'ROLE' | 'PERMISSION' | 'GROUP',
            targetConfig: normalizeTargetConfig(channel.input.targetConfig) as Prisma.InputJsonValue,
            ttlSeconds: channel.input.ttlSeconds ?? null,
            quietHours: quietHours === null ? Prisma.DbNull : quietHours as unknown as Prisma.InputJsonValue,
            allowSensitive: channel.input.allowSensitive ?? false,
            updatedByUserId: context.actorUserId,
            version: { increment: 1 },
          },
          create: {
            eventType,
            channel: channel.input.channel as 'IN_APP' | 'WECOM',
            sendMethod: channel.input.sendMethod as NotificationSendMethodValue,
            enabled: channel.input.enabled ?? true,
            targetMode: channel.input.targetMode as 'COMMAND_TARGET' | 'USERS' | 'ROLE' | 'PERMISSION' | 'GROUP',
            targetConfig: normalizeTargetConfig(channel.input.targetConfig) as Prisma.InputJsonValue,
            ttlSeconds: channel.input.ttlSeconds ?? null,
            quietHours: quietHours === null ? Prisma.DbNull : quietHours as unknown as Prisma.InputJsonValue,
            allowSensitive: channel.input.allowSensitive ?? false,
            updatedByUserId: context.actorUserId,
          },
        })

        const previousMediaAssetIds = await transaction.notificationEventChannelMessageMedia.findMany({
          where: { message: { channelConfigId: saved.id } },
          select: { mediaAssetId: true },
        })
        await transaction.notificationEventChannelMessage.deleteMany({
          where: { channelConfigId: saved.id },
        })
        const messageRows = channel.items.map(item => ({
          id: randomUUID(),
          channelConfigId: saved.id,
          sortOrder: item.sortOrder,
          kind: item.kind,
          payload: item.payload as unknown as Prisma.InputJsonValue,
          mediaPolicy: item.mediaPolicy as Prisma.InputJsonValue,
          contentHash: item.contentHash,
          enabled: item.enabled,
        }))
        const assetIds = new Set<string>()
        for (const item of channel.items) {
          const extracted = extractNotificationContentAssetIds({ kind: item.kind, payload: item.payload })
          if (extracted.coverAssetId !== null) assetIds.add(extracted.coverAssetId)
          if (extracted.fileAssetId !== null) assetIds.add(extracted.fileAssetId)
          for (const assetId of extracted.newsImageAssetIds) assetIds.add(assetId)
          for (const assetId of extracted.inlineAssetIds) assetIds.add(assetId)
        }
        const assets = assetIds.size === 0
          ? []
          : await transaction.mediaAsset.findMany({
              where: { id: { in: [...assetIds] } },
              select: {
                id: true,
                mediaType: true,
                status: true,
                deletedAt: true,
                objectKey: true,
                sizeBytes: true,
                createdByUserId: true,
                uploadExpiresAt: true,
              },
            })
        const assetById = new Map(assets.map(asset => [asset.id, asset]))
        const now = new Date()
        const activationAssetIds = new Set<string>()
        const mediaRows: Array<{
          messageId: string
          mediaAssetId: string
          role: 'COVER' | 'INLINE' | 'FILE' | 'NEWS_IMAGE'
          sortOrder: number
        }> = []
        for (const [index, item] of channel.items.entries()) {
          const extracted = extractNotificationContentAssetIds({ kind: item.kind, payload: item.payload })
          const refs: Array<{ assetId: string, role: 'COVER' | 'INLINE' | 'FILE' | 'NEWS_IMAGE' }> = []
          if (extracted.coverAssetId !== null) {
            refs.push({ assetId: extracted.coverAssetId, role: 'COVER' })
          }
          if (extracted.fileAssetId !== null) {
            refs.push({ assetId: extracted.fileAssetId, role: 'FILE' })
          }
          for (const assetId of extracted.newsImageAssetIds) {
            refs.push({ assetId, role: 'NEWS_IMAGE' })
          }
          for (const assetId of extracted.inlineAssetIds) {
            refs.push({ assetId, role: 'INLINE' })
          }
          for (const [sortOrder, ref] of refs.entries()) {
            const asset = assetById.get(ref.assetId)
            const maxBytes = ref.role === 'COVER'
              ? 10n * 1_024n * 1_024n
              : ref.role === 'FILE' ? FILE_MAX_BYTES : 2n * 1_024n * 1_024n
            const expectedMediaType = ref.role === 'FILE' ? 'DOCUMENT' : 'IMAGE'
            // UPLOADING 只接受本次操作者刚上传且未过期的草稿；别人的在途上传不能被激活挪用。
            const uploadedByActor = asset !== undefined
              && asset.status === 'UPLOADING'
              && asset.createdByUserId === context.actorUserId
              && asset.uploadExpiresAt !== null
              && asset.uploadExpiresAt.getTime() > now.getTime()
            if (
              asset === undefined
              || asset.mediaType !== expectedMediaType
              || asset.deletedAt !== null
              || asset.objectKey === null
              || asset.sizeBytes === null
              || asset.sizeBytes > maxBytes
              || (asset.status !== 'READY' && !uploadedByActor)
            ) {
              throw new ApiException(
                422,
                'NOTIFICATION_EVENT_CONTENT_MEDIA_INVALID',
                `内容图片不可用或超过大小限制：${ref.assetId}`,
              )
            }
            if (asset.status === 'UPLOADING') activationAssetIds.add(asset.id)
            mediaRows.push({
              messageId: messageRows[index].id,
              mediaAssetId: ref.assetId,
              role: ref.role,
              sortOrder,
            })
          }
        }
        // 草稿上传的资产在保存事务内激活；事务回滚时资产仍停留在 UPLOADING 并按上传过期清理。
        for (const assetId of activationAssetIds) {
          await this.mediaAsset.activate(transaction, assetId)
        }
        if (messageRows.length > 0) {
          await transaction.notificationEventChannelMessage.createMany({ data: messageRows })
        }
        if (mediaRows.length > 0) {
          await transaction.notificationEventChannelMessageMedia.createMany({ data: mediaRows })
        }
        // 被移除的旧图片只有在没有任何事件内容引用时才回收，避免误删其他事件复用的资产。
        const nextAssetIds = new Set(mediaRows.map(row => row.mediaAssetId))
        for (const previous of previousMediaAssetIds) {
          if (!nextAssetIds.has(previous.mediaAssetId)) {
            await this.retention.markUnreferencedForTrash(transaction, previous.mediaAssetId)
          }
        }
        await this.audit.record(transaction, {
          eventType: 'NOTIFICATION_POLICY_UPDATED',
          outcome: 'SUCCESS',
          actorType: 'USER',
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'NOTIFICATION_EVENT_CHANNEL',
          targetId: saved.id,
          metadata: {
            eventType,
            channel: saved.channel,
            sendMethod: saved.sendMethod,
            version: saved.version,
            messageCount: channel.items.length,
          },
        })
      }
    })

    return this.get(eventType)
  }

  private validateChannelShape(channel: NotificationEventChannelConfigInputDto): void {
    if (!isChannelMethodPairAllowed(channel.channel, channel.sendMethod)) {
      throw new ApiException(422, 'NOTIFICATION_EVENT_CHANNEL_METHOD_INVALID', '渠道与发送方式不匹配')
    }
    this.validateTargetShape(channel)
    if (channel.channel === 'IN_APP') {
      if (channel.targetMode === 'GROUP') {
        throw new ApiException(422, 'NOTIFICATION_EVENT_TARGET_MODE_INVALID', '站内通知不能使用群目标')
      }
      if (channel.ttlSeconds !== null && channel.ttlSeconds !== undefined) {
        throw new ApiException(422, 'NOTIFICATION_EVENT_TTL_UNSUPPORTED', '站内通知不支持 TTL')
      }
      if (channel.quietHours !== null && channel.quietHours !== undefined) {
        throw new ApiException(422, 'NOTIFICATION_EVENT_QUIET_HOURS_UNSUPPORTED', '站内通知不支持静默时段')
      }
      if (channel.allowSensitive === true) {
        throw new ApiException(422, 'NOTIFICATION_EVENT_SENSITIVE_UNSUPPORTED', '站内通知不支持敏感内容开关')
      }
      return
    }
    if (channel.sendMethod === 'ROBOT' && channel.targetMode !== 'GROUP') {
      throw new ApiException(422, 'NOTIFICATION_EVENT_TARGET_MODE_INVALID', '群机器人必须使用群目标')
    }
    if (channel.sendMethod === 'APP' && channel.targetMode === 'GROUP') {
      throw new ApiException(422, 'NOTIFICATION_EVENT_TARGET_MODE_INVALID', '应用消息不能使用群目标')
    }
  }

  /**
   * 追加成员与群机器人 @ 是自由 JSONB 中仅有的会被发布链路解析的结构，
   * 保存时校验形状、UUID、上限与文本能力，避免配置成功却在发布时才失败。
   */
  private validateTargetShape(channel: NotificationEventChannelConfigInputDto): void {
    const targetConfig = asRecord(channel.targetConfig)
    const isRobot = channel.sendMethod === 'ROBOT'
    const invalid = (message: string) => new ApiException(422, 'NOTIFICATION_EVENT_TARGET_INVALID', message)

    if (targetConfig.additionalUserIds !== undefined) {
      const rawAdditionalUserIds = targetConfig.additionalUserIds
      if (!Array.isArray(rawAdditionalUserIds)) {
        throw invalid('追加成员必须是用户 ID 数组')
      }
      const additionalUserIds = rawAdditionalUserIds.filter((item): item is string => typeof item === 'string')
      if (additionalUserIds.length !== rawAdditionalUserIds.length) {
        throw invalid('追加成员必须是用户 ID 数组')
      }
      if (isRobot) {
        throw invalid('群机器人不能配置追加成员；请使用 @ 提醒')
      }
      if (additionalUserIds.length > MAX_NOTIFICATION_EXTRA_RECIPIENTS) {
        throw invalid(`追加成员不能超过 ${MAX_NOTIFICATION_EXTRA_RECIPIENTS} 人`)
      }
      if (additionalUserIds.some(userId => !NOTIFICATION_USER_ID_PATTERN.test(userId))) {
        throw invalid('追加成员包含非法用户 ID')
      }
    }

    if (targetConfig.mention === undefined) {
      return
    }
    if (!isRobot) {
      throw invalid('只有群机器人支持 @ 提醒')
    }
    const mention = asRecordOrNull(targetConfig.mention)
    if (mention === null) {
      throw invalid('@ 提醒配置格式不正确')
    }
    const mode = mention.mode ?? 'NONE'
    if (mode !== 'NONE' && mode !== 'ALL' && mode !== 'USERS') {
      throw invalid('@ 提醒模式不正确')
    }
    if (mention.includeDynamic !== undefined && typeof mention.includeDynamic !== 'boolean') {
      throw invalid('@ 动态目标开关必须是布尔值')
    }
    const includeDynamic = mention.includeDynamic === true
    if (mode === 'ALL' && includeDynamic) {
      throw invalid('@所有人不能与 @动态目标同时开启')
    }
    const mentionUserIds = stringArray(mention.userIds)
    if (mode === 'USERS') {
      if (mentionUserIds.length === 0 && !includeDynamic) {
        throw invalid('请选择要 @ 的成员')
      }
      if (mentionUserIds.length > MAX_NOTIFICATION_EXTRA_RECIPIENTS) {
        throw invalid(`@ 成员不能超过 ${MAX_NOTIFICATION_EXTRA_RECIPIENTS} 人`)
      }
      if (mentionUserIds.some(userId => !NOTIFICATION_USER_ID_PATTERN.test(userId))) {
        throw invalid('@ 成员包含非法用户 ID')
      }
    }
    const hasMention = mode === 'ALL'
      || (mode === 'USERS' && mentionUserIds.length > 0)
      || includeDynamic
    if (hasMention && !channel.messages.some(message => message.kind === 'TEXT' && message.enabled !== false)) {
      throw invalid('群机器人 @ 提醒需要至少一条启用的文本消息')
    }
  }

  /**
   * 保存时确认追加成员与 @ 成员都是当前启用的用户；
   * 发布阶段仍会按 ACTIVE 再过滤一次，覆盖保存后被停用的时间差。
   */
  private async assertTargetUsersActive(
    transaction: Prisma.TransactionClient,
    channels: readonly NotificationEventChannelConfigInputDto[],
  ): Promise<void> {
    const userIds = new Set<string>()
    for (const channel of channels) {
      const targetConfig = asRecord(channel.targetConfig)
      for (const userId of stringArray(targetConfig.additionalUserIds)) {
        userIds.add(userId)
      }
      if (channel.sendMethod === 'ROBOT') {
        const mention = asRecordOrNull(targetConfig.mention)
        if (mention?.mode === 'USERS') {
          for (const userId of stringArray(mention.userIds)) {
            userIds.add(userId)
          }
        }
      }
    }
    if (userIds.size === 0) {
      return
    }
    const rows = await transaction.user.findMany({
      where: { id: { in: [...userIds] }, status: 'ACTIVE' },
      select: { id: true },
    })
    const active = new Set(rows.map(row => row.id))
    const invalid = [...userIds].filter(userId => !active.has(userId))
    if (invalid.length > 0) {
      throw new ApiException(
        422,
        'NOTIFICATION_EVENT_TARGET_INVALID',
        `收件人不存在或已停用：${invalid.join('、')}`,
      )
    }
  }

  private validateContent(
    eventType: string,
    channel: NotificationEventChannelConfigInputDto,
    variables: readonly string[] | null,
  ) {
    if (channel.enabled === false && channel.messages.length === 0) {
      return []
    }
    const mediaCapability = notificationEventMediaCapability(eventType)
    const result = validateNotificationContentGroup({
      method: channel.sendMethod as NotificationSendMethodValue,
      items: channel.messages.map(message => ({
        kind: message.kind as NotificationMessageKindValue,
        payload: message.payload,
        mediaPolicy: message.mediaPolicy,
        enabled: message.enabled,
      })),
      allowedVariables: variables,
      mediaSources: mediaCapability?.sources.map(source => source.key) ?? null,
      mediaMaxCount: mediaCapability?.maxCount ?? 0,
    })
    if (!result.ok) {
      throw new ApiException(
        422,
        'NOTIFICATION_EVENT_CONTENT_INVALID',
        result.issues.map(issue => issue.message).join('；'),
        undefined,
        result.issues.map(issue => ({
          code: issue.code,
          message: issue.message,
          channel: channel.channel,
          ...(issue.itemIndex === undefined ? {} : { itemIndex: issue.itemIndex }),
          ...(issue.field === undefined ? {} : { field: issue.field }),
        })),
      )
    }
    return result.items
  }
}
