import type { Prisma } from '../../generated/prisma/client'
import {
  machineViewingMachineTypeLabel,
  machineViewingPeriodLabel,
  machineViewingSiteLabel,
  machineViewingStatusLabel,
} from '../notifications/notification-display-labels'
import {
  renderNotificationTemplate,
} from '../notifications/notification-template.renderer'
import type { SystemNotificationService } from '../notifications/system-notification.service'
import {
  notificationEventVariableDefinitions,
  type SystemNotificationPublishResult,
} from '../notifications/notification.types'
import { MACHINE_VIEWING_NOTIFICATION_MEDIA_SOURCE_KEY } from './machine-viewing.contract'
import {
  formatMachineViewingDate,
  shanghaiCalendarDate,
} from './machine-viewing.logic'

export const MACHINE_VIEWING_NOTIFICATION_TIME_MINUTES = 8 * 60 + 30

export interface MachineViewingNoticeAppointment {
  readonly id: string
  readonly appointmentNo: string
  readonly appointmentDate: Date
  readonly period: string
  readonly hour: number | null
  readonly site: string
  readonly machineType: string
  readonly customerName: string
  readonly customerPhone: string | null
  readonly contactPerson: string
  readonly scheduleRevision: number
  /** 仅新建预约通知使用：备注与带标签展示图资产 ID（按照片顺序）。 */
  readonly remark?: string | null
  readonly photoMediaAssetIds?: readonly string[]
}

export interface MachineViewingManualNotificationText {
  readonly title: string | null
  readonly body: string
}

/** 手动文案不可用属于可预期业务失败，由服务层翻译为 422。 */
export class MachineViewingNotificationTextUnavailableError extends Error {
  constructor(message: string) {
    super(message)
    this.name = 'MachineViewingNotificationTextUnavailableError'
  }
}

function shanghaiDateKey(now: Date): string {
  const parts = shanghaiCalendarDate(now)
  return `${parts.year}-${String(parts.month).padStart(2, '0')}-${String(parts.day).padStart(2, '0')}`
}

export function isMachineViewingToday(appointmentDate: Date, now: Date): boolean {
  return formatMachineViewingDate(appointmentDate) === shanghaiDateKey(now)
}

/** 08:30 之前不发送当天的批量通知；之后 any time 都允许补跑。 */
export function isMachineViewingNotificationTimeReached(now: Date): boolean {
  const parts = new Intl.DateTimeFormat('en-CA-u-ca-gregory-nu-latn', {
    hour: '2-digit',
    hourCycle: 'h23',
    minute: '2-digit',
    timeZone: 'Asia/Shanghai',
  }).formatToParts(now)
  const hour = Number(parts.find(part => part.type === 'hour')?.value)
  const minute = Number(parts.find(part => part.type === 'minute')?.value)
  return Number.isSafeInteger(hour) && Number.isSafeInteger(minute)
    && hour * 60 + minute >= MACHINE_VIEWING_NOTIFICATION_TIME_MINUTES
}

/** 通知文案统一用「MM/DD + 时段 + 可选小时」，小时使用繁体「點」。 */
export function formatMachineViewingNoticeTime(
  appointmentDate: Date,
  period: string,
  hour: number | null,
): string {
  const dateLabel = formatMachineViewingNoticeDate(appointmentDate)
  const hourLabel = hour === null ? '' : ` ${hour}點`
  return `${dateLabel} ${machineViewingPeriodLabel(period)}${hourLabel}`
}

export function formatMachineViewingNoticeDate(appointmentDate: Date): string {
  const [, monthText, dayText] = formatMachineViewingDate(appointmentDate).split('-')
  return `${monthText}/${dayText}`
}

export function appointmentNotificationDedupeKey(id: string, revision: number): string {
  return `machine-viewing-notified:${id}:r${revision}`
}

export function rescheduleNotificationDedupeKey(id: string, revision: number): string {
  return `machine-viewing-rescheduled:${id}:r${revision}`
}

export function feedbackNotificationDedupeKey(id: string): string {
  return `machine-viewing-feedback:${id}`
}

export function appointmentNotificationVariables(
  appointment: MachineViewingNoticeAppointment,
): Readonly<Record<string, string | number | null>> {
  return {
    appointmentDate: formatMachineViewingNoticeDate(appointment.appointmentDate),
    appointmentNo: appointment.appointmentNo,
    contactPerson: appointment.contactPerson,
    customerName: appointment.customerName,
    customerPhone: appointment.customerPhone ?? '—',
    hour: appointment.hour === null ? null : `${appointment.hour}點`,
    machineType: machineViewingMachineTypeLabel(appointment.machineType),
    period: machineViewingPeriodLabel(appointment.period),
    remark: appointment.remark ?? '',
    site: machineViewingSiteLabel(appointment.site),
    status: machineViewingStatusLabel('PENDING_APPOINTMENT'),
  }
}

export function rescheduleNotificationVariables(
  previous: MachineViewingNoticeAppointment,
  next: MachineViewingNoticeAppointment,
): Readonly<Record<string, string | number | null>> {
  return {
    appointmentNo: next.appointmentNo,
    appointmentTime: formatMachineViewingNoticeTime(next.appointmentDate, next.period, next.hour),
    contactPerson: next.contactPerson,
    customerName: next.customerName,
    machineType: machineViewingMachineTypeLabel(next.machineType),
    previousAppointmentTime: formatMachineViewingNoticeTime(
      previous.appointmentDate,
      previous.period,
      previous.hour,
    ),
    site: machineViewingSiteLabel(next.site),
  }
}

export function feedbackNotificationVariables(
  appointment: MachineViewingNoticeAppointment,
  feedback: string,
): Readonly<Record<string, string | number | null>> {
  return {
    appointmentNo: appointment.appointmentNo,
    appointmentTime: formatMachineViewingNoticeTime(appointment.appointmentDate, appointment.period, appointment.hour),
    contactPerson: appointment.contactPerson,
    customerName: appointment.customerName,
    customerPhone: appointment.customerPhone ?? '—',
    feedback,
    machineType: machineViewingMachineTypeLabel(appointment.machineType),
    site: machineViewingSiteLabel(appointment.site),
  }
}

async function isNotificationAccepted(
  transaction: Prisma.TransactionClient,
  result: SystemNotificationPublishResult,
): Promise<boolean> {
  const notification = await transaction.notification.findUnique({
    where: { id: result.notificationId },
    select: { status: true },
  })
  return notification !== null
    && (notification.status === 'PENDING'
      || notification.status === 'COMPLETED'
      || notification.status === 'PARTIAL')
}

export async function publishAppointmentNotification(
  transaction: Prisma.TransactionClient,
  notifications: SystemNotificationService,
  appointment: MachineViewingNoticeAppointment,
  now: Date,
  requestedByUserId?: string,
): Promise<boolean> {
  const media = (appointment.photoMediaAssetIds ?? []).map(assetId => ({
    assetId,
    sourceKey: MACHINE_VIEWING_NOTIFICATION_MEDIA_SOURCE_KEY,
  }))
  const result = await notifications.publish({
    eventType: 'MACHINE_VIEWING_APPOINTMENT_CREATED',
    source: { type: 'MACHINE_VIEWING_APPOINTMENT', id: appointment.id },
    target: { kind: 'ROLE', roleCodes: ['purchasing_staff'] },
    variables: appointmentNotificationVariables(appointment),
    ...(media.length === 0 ? {} : { media }),
    dedupeKey: appointmentNotificationDedupeKey(appointment.id, appointment.scheduleRevision),
    priority: 'NORMAL',
    ...(requestedByUserId === undefined ? {} : { requestedByUserId }),
  }, { transaction, now })
  return isNotificationAccepted(transaction, result)
}

export async function publishRescheduleNotification(
  transaction: Prisma.TransactionClient,
  notifications: SystemNotificationService,
  previous: MachineViewingNoticeAppointment,
  next: MachineViewingNoticeAppointment,
  now: Date,
  requestedByUserId?: string,
): Promise<boolean> {
  const result = await notifications.publish({
    eventType: 'MACHINE_VIEWING_APPOINTMENT_RESCHEDULED',
    source: { type: 'MACHINE_VIEWING_APPOINTMENT', id: next.id },
    target: { kind: 'ROLE', roleCodes: ['purchasing_staff'] },
    variables: rescheduleNotificationVariables(previous, next),
    dedupeKey: rescheduleNotificationDedupeKey(next.id, next.scheduleRevision),
    priority: 'NORMAL',
    ...(requestedByUserId === undefined ? {} : { requestedByUserId }),
  }, { transaction, now })
  return isNotificationAccepted(transaction, result)
}

/**
 * 首次填写反馈只通知预约提交人；同一预约只发一次，后续修改反馈不再触发。
 */
export async function publishFeedbackNotification(
  transaction: Prisma.TransactionClient,
  notifications: SystemNotificationService,
  appointment: MachineViewingNoticeAppointment,
  submitterUserId: string,
  feedback: string,
  now: Date,
  requestedByUserId?: string,
): Promise<boolean> {
  const result = await notifications.publish({
    eventType: 'MACHINE_VIEWING_APPOINTMENT_FEEDBACK',
    source: { type: 'MACHINE_VIEWING_APPOINTMENT', id: appointment.id },
    target: { kind: 'USERS', userIds: [submitterUserId] },
    variables: feedbackNotificationVariables(appointment, feedback),
    dedupeKey: feedbackNotificationDedupeKey(appointment.id),
    priority: 'NORMAL',
    ...(requestedByUserId === undefined ? {} : { requestedByUserId }),
  }, { transaction, now })
  return isNotificationAccepted(transaction, result)
}

function asRecord(value: unknown): Record<string, unknown> | null {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
    ? value as Record<string, unknown>
    : null
}

function appointmentContentVariables(): Array<{
  readonly name: string
  readonly required: boolean
  readonly maxLength: number
  readonly sensitive: boolean
}> {
  return (notificationEventVariableDefinitions('MACHINE_VIEWING_APPOINTMENT_CREATED') ?? []).map(definition => ({
    name: definition.name,
    required: definition.required,
    maxLength: definition.maxLength,
    sensitive: definition.sensitive,
  }))
}

/**
 * 手动标记只生成可复制的文案，不发布通知；优先取站内模板标题和企业微信纯文本正文。
 */
export async function renderManualAppointmentNotificationText(
  transaction: Prisma.TransactionClient,
  appointment: MachineViewingNoticeAppointment,
): Promise<MachineViewingManualNotificationText> {
  const channels = await transaction.notificationEventChannel.findMany({
    where: {
      eventType: 'MACHINE_VIEWING_APPOINTMENT_CREATED',
      channel: { in: ['IN_APP', 'WECOM'] },
      enabled: true,
    },
    select: {
      channel: true,
      messages: {
        where: { kind: 'TEXT', enabled: true },
        orderBy: { sortOrder: 'asc' },
        take: 1,
        select: { payload: true },
      },
    },
  })
  const inApp = channels.find(channel => channel.channel === 'IN_APP' && channel.messages.length > 0)
  const wecom = channels.find(channel => channel.channel === 'WECOM' && channel.messages.length > 0)
  const bodyChannel = wecom ?? inApp
  const bodyPayload = asRecord(bodyChannel?.messages[0]?.payload)
  const bodyTemplate = typeof bodyPayload?.content === 'string' ? bodyPayload.content : null
  if (bodyTemplate === null || bodyTemplate.trim().length === 0) {
    throw new MachineViewingNotificationTextUnavailableError('看机预约通知内容不可用')
  }
  const variables = appointmentNotificationVariables(appointment)
  const allowed = appointmentContentVariables()
  const body = renderNotificationTemplate({
    body: bodyTemplate,
    linkUrlTemplate: typeof bodyPayload?.linkUrl === 'string' ? bodyPayload.linkUrl : null,
    variables,
    allowed,
    allowSensitive: true,
    maxLength: 2_000,
  })
  if (!body.ok) {
    throw new MachineViewingNotificationTextUnavailableError(body.message)
  }
  let title: string | null = null
  const titleTemplate = asRecord(inApp?.messages[0]?.payload)?.title
  if (typeof titleTemplate === 'string' && titleTemplate.trim().length > 0) {
    const renderedTitle = renderNotificationTemplate({
      body: titleTemplate,
      variables,
      allowed,
      allowSensitive: true,
      maxLength: 200,
    })
    if (!renderedTitle.ok) {
      throw new MachineViewingNotificationTextUnavailableError(renderedTitle.message)
    }
    title = renderedTitle.content
  }
  return { title, body: body.content }
}
