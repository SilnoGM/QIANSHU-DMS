import { Injectable } from '@nestjs/common'

import { Prisma } from '../../generated/prisma/client'
import { AuditEventType } from '../../generated/prisma/enums'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { applyTransactionTimeouts } from '../../infrastructure/database/transaction-timeouts'
import { AuditService } from '../audit/audit.service'
import { NumberingGeneratorService } from '../numbering/numbering-generator.service'
import { noopSystemNotifications } from '../notifications/noop-system-notification'
import { SystemNotificationService } from '../notifications/system-notification.service'
import {
  MACHINE_VIEWING_EDITABLE_STATUS_VALUES,
  MACHINE_VIEWING_NO_CONSUMER_CODE,
  MACHINE_VIEWING_NO_RULE_CODE,
} from './machine-viewing.contract'
import type {
  CreateMachineViewingDto,
  MachineViewingDto,
  MachineViewingStatusTransitionDto,
  UpdateMachineViewingDto,
} from './machine-viewing.dto'
import {
  MACHINE_VIEWING_ERROR_CODES,
  machineViewingFailure,
  mapMachineViewingError,
} from './machine-viewing.errors'
import {
  formatMachineViewingDate,
  hashMachineViewingNumberFingerprint,
  hashMachineViewingRequestKey,
  MachineViewingValidationError,
  machineViewingChangeEntries,
  normalizeMachineViewingCreate,
  normalizeMachineViewingStatusTransition,
  normalizeMachineViewingUpdate,
  requireMachineViewingRequestKey,
  resolveMachineViewingTransition,
  sameMachineViewingPayload,
  type NormalizedMachineViewingCreate,
} from './machine-viewing.logic'
import {
  isMachineViewingNotificationTimeReached,
  isMachineViewingToday,
  MachineViewingNotificationTextUnavailableError,
  publishAppointmentNotification,
  publishFeedbackNotification,
  publishRescheduleNotification,
  renderManualAppointmentNotificationText,
  type MachineViewingManualNotificationText,
  type MachineViewingNoticeAppointment,
} from './machine-viewing-notification'
import {
  MachineViewingPhotoService,
  type PreparedMachineViewingPhoto,
  type MachineViewingSourceAsset,
} from './machine-viewing-photo.service'
import {
  MachineViewingQueryService,
  resolveMachineViewingViewer,
  type MachineViewingViewer,
} from './machine-viewing-query.service'

export interface MachineViewingCommandContext {
  readonly actorUserId: string
  readonly requestId: string
}

function translateValidation(error: unknown): never {
  if (error instanceof MachineViewingValidationError) {
    machineViewingFailure(MACHINE_VIEWING_ERROR_CODES.VALIDATION_FAILED, error.message)
  }
  throw error
}

const UUID_V4_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/iu

function requireMachineViewingId(value: string): string {
  if (!UUID_V4_PATTERN.test(value)) {
    machineViewingFailure(MACHINE_VIEWING_ERROR_CODES.VALIDATION_FAILED, '看机预约 ID 无效')
  }
  return value.toLowerCase()
}

/** 编辑与状态流转都要锁行，且 SELF 范围下「他人预约」与「不存在」返回同一个 404。 */
function scopeSql(viewer: MachineViewingViewer): Prisma.Sql {
  return viewer.canViewAll
    ? Prisma.sql``
    : Prisma.sql`AND "created_by_user_id" = CAST(${viewer.actorUserId} AS uuid)`
}

const EDITABLE_SELECT = {
  id: true,
  appointmentNo: true,
  site: true,
  machineType: true,
  appointmentDate: true,
  period: true,
  hour: true,
  customerName: true,
  customerPhone: true,
  contactPerson: true,
  remark: true,
  status: true,
  feedback: true,
  scheduleRevision: true,
  createdByUserId: true,
  photos: {
    orderBy: { sortOrder: 'asc' },
    select: {
      id: true,
      sourceMediaAssetId: true,
      renderedMediaAssetId: true,
      canTestRun: true,
      sortOrder: true,
    },
  },
} satisfies Prisma.MachineViewingAppointmentSelect

type EditableMachineViewing = Prisma.MachineViewingAppointmentGetPayload<{ select: typeof EDITABLE_SELECT }>

@Injectable()
export class MachineViewingService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly queries: MachineViewingQueryService,
    private readonly audit: AuditService,
    private readonly numbering: NumberingGeneratorService,
    private readonly photos: MachineViewingPhotoService,
    private readonly notifications: SystemNotificationService = noopSystemNotifications,
  ) {}

  async create(
    context: MachineViewingCommandContext,
    input: CreateMachineViewingDto,
    idempotencyKey: unknown,
    now: Date = new Date(),
  ): Promise<MachineViewingDto> {
    let requestKey: string
    let normalized: NormalizedMachineViewingCreate
    try {
      requestKey = requireMachineViewingRequestKey(idempotencyKey)
      normalized = normalizeMachineViewingCreate(input, now)
    }
    catch (error) {
      translateValidation(error)
    }

    const preparedRenderedIds: string[] = []
    try {
      return await this.prisma.$transaction(async (transaction) => {
        await applyTransactionTimeouts(transaction)
        await transaction.$executeRaw(Prisma.sql`
          SELECT pg_advisory_xact_lock(
            hashtextextended(${['machine-viewing.create:', context.actorUserId, ':', requestKey].join('')}, 0)
          )
        `)
        const requestKeyHash = hashMachineViewingRequestKey(requestKey)
        const previous = await transaction.machineViewingAppointment.findUnique({
          where: { createdByUserId_requestKeyHash: { createdByUserId: context.actorUserId, requestKeyHash } },
          select: {
            id: true,
            site: true,
            machineType: true,
            appointmentDate: true,
            period: true,
            hour: true,
            customerName: true,
            customerPhone: true,
            contactPerson: true,
            remark: true,
            photos: {
              orderBy: { sortOrder: 'asc' },
              select: { sourceMediaAssetId: true, canTestRun: true },
            },
          },
        })
        if (previous !== null) {
          if (!sameMachineViewingPayload(previous, normalized)) {
            machineViewingFailure(
              MACHINE_VIEWING_ERROR_CODES.IDEMPOTENCY_CONFLICT,
              '同一个提交标识已用于不同的看机预约',
              409,
            )
          }
          return await this.requireDto(transaction, previous.id)
        }

        const appointmentDate = normalized.appointmentDate.toISOString().slice(0, 10)
        const issuance = await this.numbering.generateScopedInTransaction(transaction, {
          ruleCode: MACHINE_VIEWING_NO_RULE_CODE,
          consumerCode: MACHINE_VIEWING_NO_CONSUMER_CODE,
          idempotencyKey: [context.actorUserId, ':', requestKey].join(''),
          requestFingerprint: hashMachineViewingNumberFingerprint({
            actorUserId: context.actorUserId,
            site: normalized.site,
            machineType: normalized.machineType,
            appointmentDate,
            period: normalized.period,
            hour: normalized.hour,
            customerName: normalized.customerName,
            customerPhone: normalized.customerPhone,
            contactPerson: normalized.contactPerson,
            remark: normalized.remark,
            photos: normalized.photos,
            requestKey,
          }),
        })
        const photoBindings: PreparedMachineViewingPhoto[] = []
        for (const [sortOrder, photo] of normalized.photos.entries()) {
          const sourceAsset = await this.photos.requireUploadedSource(
            transaction,
            context.actorUserId,
            photo.sourceMediaAssetId,
          )
          const renderedMediaAssetId = await this.photos.prepareRenderedAsset(
            context.actorUserId,
            sourceAsset,
            photo.canTestRun,
          )
          preparedRenderedIds.push(renderedMediaAssetId)
          photoBindings.push({
            sourceMediaAssetId: sourceAsset.id,
            renderedMediaAssetId,
            canTestRun: photo.canTestRun,
            sortOrder,
          })
        }
        const created = await transaction.machineViewingAppointment.create({
          data: {
            appointmentNo: issuance.number,
            numberingIssuanceId: issuance.issuanceId,
            site: normalized.site,
            machineType: normalized.machineType,
            appointmentDate: normalized.appointmentDate,
            period: normalized.period,
            hour: normalized.hour,
            customerName: normalized.customerName,
            customerPhone: normalized.customerPhone,
            contactPerson: normalized.contactPerson,
            remark: normalized.remark,
            createdByUserId: context.actorUserId,
            requestKeyHash,
          },
          select: { id: true, scheduleRevision: true },
        })
        for (const binding of photoBindings) {
          await transaction.machineViewingPhoto.create({
            data: {
              appointmentId: created.id,
              sourceMediaAssetId: binding.sourceMediaAssetId,
              renderedMediaAssetId: binding.renderedMediaAssetId,
              canTestRun: binding.canTestRun,
              sortOrder: binding.sortOrder,
            },
          })
        }
        if (photoBindings.length > 0) {
          await this.photos.activateAssets(
            transaction,
            photoBindings.flatMap(binding => [binding.sourceMediaAssetId, binding.renderedMediaAssetId]),
          )
        }
        await this.audit.record(transaction, {
          eventType: AuditEventType.MACHINE_VIEWING_APPOINTMENT_CREATED,
          outcome: 'SUCCESS',
          actorType: 'USER',
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'MACHINE_VIEWING_APPOINTMENT',
          targetId: created.id,
          metadata: {
            appointmentNo: issuance.number,
            site: normalized.site,
            machineType: normalized.machineType,
            appointmentDate,
            period: normalized.period,
            hour: normalized.hour,
            customerName: normalized.customerName,
            remark: normalized.remark,
            photoCount: photoBindings.length,
          },
        })
        // 未来预约和 08:30 前创建的当天预约都进入当天批次；只有 08:30 后的当天预约立即通知。
        if (isMachineViewingToday(normalized.appointmentDate, now)
          && isMachineViewingNotificationTimeReached(now)) {
          const notice = {
            id: created.id,
            appointmentNo: issuance.number,
            appointmentDate: normalized.appointmentDate,
            period: normalized.period,
            hour: normalized.hour,
            site: normalized.site,
            machineType: normalized.machineType,
            customerName: normalized.customerName,
            customerPhone: normalized.customerPhone,
            contactPerson: normalized.contactPerson,
            remark: normalized.remark,
            photoMediaAssetIds: photoBindings.map(binding => binding.renderedMediaAssetId),
            scheduleRevision: created.scheduleRevision,
          } satisfies MachineViewingNoticeAppointment
          const triggered = await publishAppointmentNotification(
            transaction,
            this.notifications,
            notice,
            now,
            context.actorUserId,
          )
          if (triggered) {
            await transaction.machineViewingAppointment.update({
              where: { id: created.id },
              data: { status: 'APPOINTED' },
            })
            await this.audit.record(transaction, {
              eventType: AuditEventType.MACHINE_VIEWING_APPOINTMENT_STATUS_CHANGED,
              outcome: 'SUCCESS',
              actorType: 'USER',
              actorUserId: context.actorUserId,
              requestId: context.requestId,
              targetType: 'MACHINE_VIEWING_APPOINTMENT',
              targetId: created.id,
              metadata: {
                appointmentNo: issuance.number,
                fromStatus: 'PENDING_APPOINTMENT',
                toStatus: 'APPOINTED',
                trigger: 'IMMEDIATE_NOTIFICATION',
              },
            })
          }
        }
        return await this.requireDto(transaction, created.id)
      }, { timeout: 30_000 })
    }
    catch (error) {
      await this.photos.failPrepared(preparedRenderedIds)
      return mapMachineViewingError(error)
    }
  }

  /**
   * 编辑预约内容：预约编号、提交人、提交时间都不可变；日期由前端传完整值，
   * 服务端只负责校验真实日期与今年/明年范围，避免二次推断年份。
   */
  async update(
    context: MachineViewingCommandContext,
    rawId: string,
    input: UpdateMachineViewingDto,
    now: Date = new Date(),
  ): Promise<MachineViewingDto> {
    const id = requireMachineViewingId(rawId)
    let normalized: NormalizedMachineViewingCreate
    try {
      normalized = normalizeMachineViewingUpdate(input, now)
    }
    catch (error) {
      translateValidation(error)
    }

    const preparedRenderedIds: string[] = []
    try {
      return await this.prisma.$transaction(async (transaction) => {
        await applyTransactionTimeouts(transaction)
        const viewer = await resolveMachineViewingViewer(transaction, context.actorUserId)
        await transaction.$queryRaw(Prisma.sql`
          SELECT "id" FROM "machine_viewing_appointments"
          WHERE "id" = ${id}::uuid ${scopeSql(viewer)}
          FOR UPDATE
        `)
        const previous = await transaction.machineViewingAppointment.findFirst({
          where: {
            id,
            ...(viewer.canViewAll ? {} : { createdByUserId: viewer.actorUserId }),
          },
          select: EDITABLE_SELECT,
        })
        if (previous === null) {
          machineViewingFailure(MACHINE_VIEWING_ERROR_CODES.NOT_FOUND, '看机预约不存在', 404)
        }
        if (!(MACHINE_VIEWING_EDITABLE_STATUS_VALUES as readonly string[]).includes(previous.status)) {
          machineViewingFailure(MACHINE_VIEWING_ERROR_CODES.STATE_CHANGED, '当前状态不允许编辑预约', 409)
        }
        const changes = machineViewingChangeEntries(previous, normalized)
        const changedFields = changes.map(entry => entry.field)
        if (changedFields.length === 0) {
          return await this.requireDto(transaction, id)
        }
        // 审计元数据只接受标量：把每个变化拍平成 `previousX` / `x` 两个键，
        // 既保留前后值，又不触发结构化元数据的白名单限制。
        const changeMetadata: Record<string, string | null> = {}
        for (const entry of changes) {
          const suffix = `${entry.field.charAt(0).toUpperCase()}${entry.field.slice(1)}`
          changeMetadata[`previous${suffix}`] = entry.from
          changeMetadata[entry.field] = entry.to
        }

        const scheduleChanged = changedFields.some(field =>
          field === 'appointmentDate' || field === 'period' || field === 'hour')
        const nextRevision = scheduleChanged ? previous.scheduleRevision + 1 : previous.scheduleRevision
        const finalPhotos = await this.syncPhotos(
          transaction,
          context,
          id,
          previous.photos,
          normalized.photos,
          preparedRenderedIds,
        )
        const nextNotice = {
          appointmentDate: normalized.appointmentDate,
          appointmentNo: previous.appointmentNo,
          contactPerson: normalized.contactPerson,
          customerName: normalized.customerName,
          customerPhone: normalized.customerPhone,
          hour: normalized.hour,
          id,
          machineType: normalized.machineType,
          period: normalized.period,
          remark: normalized.remark,
          photoMediaAssetIds: finalPhotos.map(photo => photo.renderedMediaAssetId),
          scheduleRevision: nextRevision,
          site: normalized.site,
        } satisfies MachineViewingNoticeAppointment

        let nextStatus = previous.status
        let rescheduleNotificationTriggered = false
        let appointmentNotificationTriggered = false
        if (scheduleChanged) {
          // 只有已经通知过的预约才有「改期」语义；待通知预约改日期只更新排期。
          if (previous.status === 'APPOINTED') {
            rescheduleNotificationTriggered = await publishRescheduleNotification(
              transaction,
              this.notifications,
              previous,
              nextNotice,
              now,
              context.actorUserId,
            )
            nextStatus = 'PENDING_APPOINTMENT'
          }
          // 今天 08:30 后的改期按「当天新增」处理，立即补一次预约通知。
          if (isMachineViewingToday(normalized.appointmentDate, now)
            && isMachineViewingNotificationTimeReached(now)) {
            appointmentNotificationTriggered = await publishAppointmentNotification(
              transaction,
              this.notifications,
              nextNotice,
              now,
              context.actorUserId,
            )
            if (appointmentNotificationTriggered) {
              nextStatus = 'APPOINTED'
            }
          }
        }

        await transaction.machineViewingAppointment.update({
          where: { id },
          data: {
            site: normalized.site,
            machineType: normalized.machineType,
            appointmentDate: normalized.appointmentDate,
            period: normalized.period,
            hour: normalized.hour,
            customerName: normalized.customerName,
            customerPhone: normalized.customerPhone,
            contactPerson: normalized.contactPerson,
            remark: normalized.remark,
            ...(scheduleChanged ? { scheduleRevision: nextRevision } : {}),
            ...(nextStatus === previous.status ? {} : { status: nextStatus }),
          },
        })
        await this.audit.record(transaction, {
          eventType: AuditEventType.MACHINE_VIEWING_APPOINTMENT_UPDATED,
          outcome: 'SUCCESS',
          actorType: 'USER',
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'MACHINE_VIEWING_APPOINTMENT',
          targetId: id,
          metadata: {
            appointmentNo: previous.appointmentNo,
            changedFields: changedFields.join(','),
            previousStatus: previous.status,
            status: nextStatus,
            appointmentDate: formatMachineViewingDate(normalized.appointmentDate),
            ...(scheduleChanged ? { scheduleRevision: nextRevision } : {}),
            ...changeMetadata,
          },
        })
        if (scheduleChanged) {
          await this.audit.record(transaction, {
            eventType: AuditEventType.MACHINE_VIEWING_APPOINTMENT_RESCHEDULED,
            outcome: 'SUCCESS',
            actorType: 'USER',
            actorUserId: context.actorUserId,
            requestId: context.requestId,
            targetType: 'MACHINE_VIEWING_APPOINTMENT',
            targetId: id,
            metadata: {
              appointmentNo: previous.appointmentNo,
              previousAppointmentDate: formatMachineViewingDate(previous.appointmentDate),
              appointmentDate: formatMachineViewingDate(normalized.appointmentDate),
              previousPeriod: previous.period,
              period: normalized.period,
              previousHour: previous.hour,
              hour: normalized.hour,
              fromStatus: previous.status,
              toStatus: nextStatus,
              scheduleRevision: nextRevision,
              rescheduleNotificationTriggered,
              appointmentNotificationTriggered,
            },
          })
        }
        if (nextStatus !== previous.status) {
          await this.audit.record(transaction, {
            eventType: AuditEventType.MACHINE_VIEWING_APPOINTMENT_STATUS_CHANGED,
            outcome: 'SUCCESS',
            actorType: 'USER',
            actorUserId: context.actorUserId,
            requestId: context.requestId,
            targetType: 'MACHINE_VIEWING_APPOINTMENT',
            targetId: id,
            metadata: {
              appointmentNo: previous.appointmentNo,
              fromStatus: previous.status,
              toStatus: nextStatus,
              trigger: scheduleChanged ? 'RESCHEDULE' : 'IMMEDIATE_NOTIFICATION',
            },
          })
        }
        return await this.requireDto(transaction, id)
      }, { timeout: 30_000 })
    }
    catch (error) {
      await this.photos.failPrepared(preparedRenderedIds)
      return mapMachineViewingError(error)
    }
  }

  private async syncPhotos(
    transaction: Prisma.TransactionClient,
    context: MachineViewingCommandContext,
    appointmentId: string,
    previousPhotos: EditableMachineViewing['photos'],
    desiredPhotos: NormalizedMachineViewingCreate['photos'],
    preparedRenderedIds: string[],
  ): Promise<PreparedMachineViewingPhoto[]> {
    const previousBySource = new Map(previousPhotos.map(photo => [photo.sourceMediaAssetId, photo]))
    const desiredSources = new Set(desiredPhotos.map(photo => photo.sourceMediaAssetId))
    const assetsToActivate: string[] = []
    const finalPhotos: PreparedMachineViewingPhoto[] = []

    for (const [sortOrder, photo] of desiredPhotos.entries()) {
      const existing = previousBySource.get(photo.sourceMediaAssetId)
      if (existing !== undefined) {
        const toggleChanged = existing.canTestRun !== photo.canTestRun
        let renderedMediaAssetId = existing.renderedMediaAssetId
        if (toggleChanged) {
          const sourceAsset: MachineViewingSourceAsset = await this.photos.requireExistingSource(
            transaction,
            existing.sourceMediaAssetId,
          )
          renderedMediaAssetId = await this.photos.prepareRenderedAsset(
            context.actorUserId,
            sourceAsset,
            photo.canTestRun,
          )
          preparedRenderedIds.push(renderedMediaAssetId)
          assetsToActivate.push(renderedMediaAssetId)
        }
        if (toggleChanged || existing.sortOrder !== sortOrder) {
          await transaction.machineViewingPhoto.update({
            where: { id: existing.id },
            data: {
              canTestRun: photo.canTestRun,
              sortOrder,
              ...(toggleChanged ? { renderedMediaAssetId } : {}),
            },
          })
        }
        if (toggleChanged) {
          await this.photos.releaseUnreferenced(transaction, [existing.renderedMediaAssetId])
        }
        finalPhotos.push({
          sourceMediaAssetId: existing.sourceMediaAssetId,
          renderedMediaAssetId,
          canTestRun: photo.canTestRun,
          sortOrder,
        })
        continue
      }

      const sourceAsset = await this.photos.requireUploadedSource(
        transaction,
        context.actorUserId,
        photo.sourceMediaAssetId,
      )
      const renderedMediaAssetId = await this.photos.prepareRenderedAsset(
        context.actorUserId,
        sourceAsset,
        photo.canTestRun,
      )
      preparedRenderedIds.push(renderedMediaAssetId)
      assetsToActivate.push(sourceAsset.id, renderedMediaAssetId)
      await transaction.machineViewingPhoto.create({
        data: {
          appointmentId,
          sourceMediaAssetId: sourceAsset.id,
          renderedMediaAssetId,
          canTestRun: photo.canTestRun,
          sortOrder,
        },
      })
      finalPhotos.push({
        sourceMediaAssetId: sourceAsset.id,
        renderedMediaAssetId,
        canTestRun: photo.canTestRun,
        sortOrder,
      })
    }

    for (const existing of previousPhotos) {
      if (desiredSources.has(existing.sourceMediaAssetId)) {
        continue
      }
      await transaction.machineViewingPhoto.delete({ where: { id: existing.id } })
      await this.photos.releaseUnreferenced(transaction, [
        existing.sourceMediaAssetId,
        existing.renderedMediaAssetId,
      ])
    }

    if (assetsToActivate.length > 0) {
      await this.photos.activateAssets(transaction, assetsToActivate)
    }
    return finalPhotos
  }

  /**
   * 状态流转与反馈录入共用同一入口：同一状态重复提交按幂等处理，已反馈允许
   * 原地修改反馈；取消原因只进审计，不写入反馈字段。
   */
  async transition(
    context: MachineViewingCommandContext,
    rawId: string,
    input: MachineViewingStatusTransitionDto,
    now: Date = new Date(),
  ): Promise<MachineViewingDto> {
    const id = requireMachineViewingId(rawId)
    let normalized: ReturnType<typeof normalizeMachineViewingStatusTransition>
    try {
      normalized = normalizeMachineViewingStatusTransition(input)
    }
    catch (error) {
      translateValidation(error)
    }

    try {
      return await this.prisma.$transaction(async (transaction) => {
        await applyTransactionTimeouts(transaction)
        const viewer = await resolveMachineViewingViewer(transaction, context.actorUserId)
        await transaction.$queryRaw(Prisma.sql`
          SELECT "id" FROM "machine_viewing_appointments"
          WHERE "id" = ${id}::uuid ${scopeSql(viewer)}
          FOR UPDATE
        `)
        const previous = await transaction.machineViewingAppointment.findFirst({
          where: {
            id,
            ...(viewer.canViewAll ? {} : { createdByUserId: viewer.actorUserId }),
          },
          select: EDITABLE_SELECT,
        })
        if (previous === null) {
          machineViewingFailure(MACHINE_VIEWING_ERROR_CODES.NOT_FOUND, '看机预约不存在', 404)
        }
        if (normalized.status === 'APPOINTED' && !isMachineViewingToday(previous.appointmentDate, now)) {
          machineViewingFailure(
            MACHINE_VIEWING_ERROR_CODES.STATE_CHANGED,
            '只能标记今天的看机预约为已预约',
            409,
          )
        }

        const action = resolveMachineViewingTransition(previous.status, normalized.status)
        if (action === 'NOOP') {
          return await this.requireDto(transaction, id)
        }
        if (action === 'INVALID') {
          machineViewingFailure(MACHINE_VIEWING_ERROR_CODES.STATE_CHANGED, '当前状态不能流转到目标状态', 409)
        }

        if (action === 'FEEDBACK_EDIT') {
          if (previous.feedback === normalized.feedback) {
            return await this.requireDto(transaction, id)
          }
          await transaction.machineViewingAppointment.update({
            where: { id },
            data: { feedback: normalized.feedback },
          })
          await this.audit.record(transaction, {
            eventType: AuditEventType.MACHINE_VIEWING_APPOINTMENT_UPDATED,
            outcome: 'SUCCESS',
            actorType: 'USER',
            actorUserId: context.actorUserId,
            requestId: context.requestId,
            targetType: 'MACHINE_VIEWING_APPOINTMENT',
            targetId: id,
            metadata: {
              appointmentNo: previous.appointmentNo,
              changedFields: 'feedback',
              status: previous.status,
              feedback: normalized.feedback,
            },
          })
          return await this.requireDto(transaction, id)
        }

        await transaction.machineViewingAppointment.update({
          where: { id },
          data: normalized.status === 'FEEDBACK_GIVEN'
            ? { status: normalized.status, feedback: normalized.feedback }
            : { status: normalized.status },
        })
        await this.audit.record(transaction, {
          eventType: AuditEventType.MACHINE_VIEWING_APPOINTMENT_STATUS_CHANGED,
          outcome: 'SUCCESS',
          actorType: 'USER',
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'MACHINE_VIEWING_APPOINTMENT',
          targetId: id,
          metadata: {
            appointmentNo: previous.appointmentNo,
            fromStatus: previous.status,
            toStatus: normalized.status,
            ...(normalized.feedback === null ? {} : { feedback: normalized.feedback }),
            ...(normalized.cancelReason === null ? {} : { cancelReason: normalized.cancelReason }),
          },
        })
        // 只有首次填写反馈才通知预约提交人；已反馈后的修改走上面的 FEEDBACK_EDIT 分支，不发事件。
        if (normalized.status === 'FEEDBACK_GIVEN' && normalized.feedback !== null) {
          await publishFeedbackNotification(
            transaction,
            this.notifications,
            previous,
            previous.createdByUserId,
            normalized.feedback,
            now,
            context.actorUserId,
          )
        }
        return await this.requireDto(transaction, id)
      }, { timeout: 30_000 })
    }
    catch (error) {
      return mapMachineViewingError(error)
    }
  }

  /**
   * 手动标记只面向「今天 + 待预约」：生成可复制的通知文案，复制动作由前端完成。
   * 文案读取与状态推进分两步，避免复制失败却已经把状态改掉。
   */
  async manualNotificationText(
    actorUserId: string,
    rawId: string,
    now: Date = new Date(),
  ): Promise<MachineViewingManualNotificationText> {
    const id = requireMachineViewingId(rawId)
    return this.prisma.$transaction(async (transaction) => {
      const viewer = await resolveMachineViewingViewer(transaction, actorUserId)
      const row = await transaction.machineViewingAppointment.findFirst({
        where: {
          id,
          ...(viewer.canViewAll ? {} : { createdByUserId: viewer.actorUserId }),
        },
        select: EDITABLE_SELECT,
      })
      if (row === null) {
        machineViewingFailure(MACHINE_VIEWING_ERROR_CODES.NOT_FOUND, '看机预约不存在', 404)
      }
      if (row.status !== 'PENDING_APPOINTMENT' || !isMachineViewingToday(row.appointmentDate, now)) {
        machineViewingFailure(
          MACHINE_VIEWING_ERROR_CODES.STATE_CHANGED,
          '只能对今天的待预约生成通知文案',
          409,
        )
      }
      try {
        return await renderManualAppointmentNotificationText(transaction, row)
      }
      catch (error) {
        if (error instanceof MachineViewingNotificationTextUnavailableError) {
          machineViewingFailure(
            MACHINE_VIEWING_ERROR_CODES.NOTIFICATION_TEXT_UNAVAILABLE,
            error.message,
            422,
          )
        }
        throw error
      }
    })
  }

  async markManuallyNotified(
    context: MachineViewingCommandContext,
    rawId: string,
    now: Date = new Date(),
  ): Promise<MachineViewingDto> {
    const id = requireMachineViewingId(rawId)
    try {
      return await this.prisma.$transaction(async (transaction) => {
        await applyTransactionTimeouts(transaction)
        const viewer = await resolveMachineViewingViewer(transaction, context.actorUserId)
        await transaction.$queryRaw(Prisma.sql`
          SELECT "id" FROM "machine_viewing_appointments"
          WHERE "id" = ${id}::uuid ${scopeSql(viewer)}
          FOR UPDATE
        `)
        const row = await transaction.machineViewingAppointment.findFirst({
          where: {
            id,
            ...(viewer.canViewAll ? {} : { createdByUserId: viewer.actorUserId }),
          },
          select: EDITABLE_SELECT,
        })
        if (row === null) {
          machineViewingFailure(MACHINE_VIEWING_ERROR_CODES.NOT_FOUND, '看机预约不存在', 404)
        }
        if (row.status === 'APPOINTED' && isMachineViewingToday(row.appointmentDate, now)) {
          return await this.requireDto(transaction, id)
        }
        if (row.status !== 'PENDING_APPOINTMENT' || !isMachineViewingToday(row.appointmentDate, now)) {
          machineViewingFailure(
            MACHINE_VIEWING_ERROR_CODES.STATE_CHANGED,
            '只能手动标记今天的待预约',
            409,
          )
        }
        await transaction.machineViewingAppointment.update({
          where: { id },
          data: { status: 'APPOINTED' },
        })
        await this.audit.record(transaction, {
          eventType: AuditEventType.MACHINE_VIEWING_APPOINTMENT_STATUS_CHANGED,
          outcome: 'SUCCESS',
          actorType: 'USER',
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'MACHINE_VIEWING_APPOINTMENT',
          targetId: id,
          metadata: {
            appointmentNo: row.appointmentNo,
            fromStatus: 'PENDING_APPOINTMENT',
            toStatus: 'APPOINTED',
            trigger: 'MANUAL_COPY',
          },
        })
        return await this.requireDto(transaction, id)
      }, { timeout: 30_000 })
    }
    catch (error) {
      return mapMachineViewingError(error)
    }
  }

  private async requireDto(transaction: Prisma.TransactionClient, id: string): Promise<MachineViewingDto> {
    const dto = await this.queries.findById(transaction, id)
    if (dto === null) {
      machineViewingFailure(MACHINE_VIEWING_ERROR_CODES.INTERNAL_ERROR, '看机预约写入后无法读取', 500)
    }
    return dto
  }
}
