import { HttpStatus, Injectable } from '@nestjs/common'

import type { Prisma } from '../../generated/prisma/client'
import { AuditActorType, AuditEventType, AuditOutcome } from '../../generated/prisma/enums'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { applyTransactionTimeouts } from '../../infrastructure/database/transaction-timeouts'
import { ApiException } from '../../infrastructure/http/api.exception'
import { AuditService } from '../audit/audit.service'
import type {
  AnnouncementActiveListDto,
  AnnouncementAdminListDto,
  AnnouncementCreateDto,
  AnnouncementDto,
  AnnouncementUpdateDto,
} from './announcement.dto'
import {
  AnnouncementValidationError,
  announcementChangedFields,
  normalizeAnnouncementCreate,
  normalizeAnnouncementUpdate,
  type NormalizedAnnouncementInput,
} from './announcement.logic'

export interface AnnouncementCommandContext {
  readonly actorUserId: string
  readonly requestId: string
}

const ANNOUNCEMENT_SELECT = {
  id: true,
  title: true,
  subtitle: true,
  badgeText: true,
  ctaLabel: true,
  linkUrl: true,
  theme: true,
  sortOrder: true,
  enabled: true,
  startsAt: true,
  endsAt: true,
  createdAt: true,
  updatedAt: true,
} as const satisfies Prisma.AnnouncementSelect

type AnnouncementRow = Prisma.AnnouncementGetPayload<{
  select: typeof ANNOUNCEMENT_SELECT
}>

@Injectable()
export class AnnouncementService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly audit: AuditService,
  ) {}

  async active(now: Date = new Date()): Promise<AnnouncementActiveListDto> {
    const rows = await this.prisma.announcement.findMany({
      where: {
        enabled: true,
        AND: [
          { OR: [{ startsAt: null }, { startsAt: { lte: now } }] },
          { OR: [{ endsAt: null }, { endsAt: { gt: now } }] },
        ],
      },
      orderBy: [{ sortOrder: 'asc' }, { createdAt: 'desc' }],
      take: 5,
      select: ANNOUNCEMENT_SELECT,
    })
    return {
      items: rows.map(row => ({
        id: row.id,
        title: row.title,
        subtitle: row.subtitle,
        badgeText: row.badgeText,
        ctaLabel: row.ctaLabel,
        linkUrl: row.linkUrl,
        theme: row.theme,
      })),
    }
  }

  async list(): Promise<AnnouncementAdminListDto> {
    const rows = await this.prisma.announcement.findMany({
      orderBy: [{ sortOrder: 'asc' }, { createdAt: 'desc' }],
      select: ANNOUNCEMENT_SELECT,
    })
    return { items: rows.map(row => this.toDto(row)) }
  }

  async create(
    context: AnnouncementCommandContext,
    input: AnnouncementCreateDto,
  ): Promise<AnnouncementDto> {
    try {
      const normalized = normalizeAnnouncementCreate(input)
      return await this.prisma.$transaction(async (transaction) => {
        await applyTransactionTimeouts(transaction)
        const created = await transaction.announcement.create({
          data: {
            ...normalized,
            createdByUserId: context.actorUserId,
            updatedByUserId: context.actorUserId,
          },
          select: ANNOUNCEMENT_SELECT,
        })
        await this.audit.record(transaction, {
          eventType: AuditEventType.ANNOUNCEMENT_CREATED,
          outcome: AuditOutcome.SUCCESS,
          actorType: AuditActorType.USER,
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'Announcement',
          targetId: created.id,
          metadata: {
            theme: created.theme,
            sortOrder: created.sortOrder,
            enabled: created.enabled,
            hasLink: created.linkUrl !== null,
          },
        })
        return this.toDto(created)
      })
    }
    catch (error) {
      throw this.mapError(error)
    }
  }

  async update(
    context: AnnouncementCommandContext,
    id: string,
    input: AnnouncementUpdateDto,
  ): Promise<AnnouncementDto> {
    try {
      return await this.prisma.$transaction(async (transaction) => {
        await applyTransactionTimeouts(transaction)
        const existing = await transaction.announcement.findUnique({
          where: { id },
          select: ANNOUNCEMENT_SELECT,
        })
        if (existing === null) {
          throw this.notFound()
        }
        const existingNormalized = this.toNormalized(existing)
        const next = normalizeAnnouncementUpdate(existingNormalized, input)
        const changedFields = announcementChangedFields(existingNormalized, next)
        if (changedFields.length === 0) {
          return this.toDto(existing)
        }

        const updated = await transaction.announcement.update({
          where: { id },
          data: {
            ...next,
            updatedByUserId: context.actorUserId,
          },
          select: ANNOUNCEMENT_SELECT,
        })
        await this.audit.record(transaction, {
          eventType: AuditEventType.ANNOUNCEMENT_UPDATED,
          outcome: AuditOutcome.SUCCESS,
          actorType: AuditActorType.USER,
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'Announcement',
          targetId: id,
          metadata: { changedFields: changedFields.join(',') },
        })
        return this.toDto(updated)
      })
    }
    catch (error) {
      throw this.mapError(error)
    }
  }

  async delete(context: AnnouncementCommandContext, id: string): Promise<void> {
    await this.prisma.$transaction(async (transaction) => {
      await applyTransactionTimeouts(transaction)
      const existing = await transaction.announcement.findUnique({
        where: { id },
        select: { id: true },
      })
      if (existing === null) {
        throw this.notFound()
      }
      await transaction.announcement.delete({ where: { id } })
      await this.audit.record(transaction, {
        eventType: AuditEventType.ANNOUNCEMENT_DELETED,
        outcome: AuditOutcome.SUCCESS,
        actorType: AuditActorType.USER,
        actorUserId: context.actorUserId,
        requestId: context.requestId,
        targetType: 'Announcement',
        targetId: id,
      })
    })
  }

  private toNormalized(row: AnnouncementRow): NormalizedAnnouncementInput {
    return {
      title: row.title,
      subtitle: row.subtitle,
      badgeText: row.badgeText,
      ctaLabel: row.ctaLabel,
      linkUrl: row.linkUrl,
      theme: row.theme,
      sortOrder: row.sortOrder,
      enabled: row.enabled,
      startsAt: row.startsAt,
      endsAt: row.endsAt,
    }
  }

  private toDto(row: AnnouncementRow): AnnouncementDto {
    return {
      id: row.id,
      title: row.title,
      subtitle: row.subtitle,
      badgeText: row.badgeText,
      ctaLabel: row.ctaLabel,
      linkUrl: row.linkUrl,
      theme: row.theme,
      sortOrder: row.sortOrder,
      enabled: row.enabled,
      startsAt: row.startsAt?.toISOString() ?? null,
      endsAt: row.endsAt?.toISOString() ?? null,
      createdAt: row.createdAt.toISOString(),
      updatedAt: row.updatedAt.toISOString(),
    }
  }

  private notFound(): ApiException {
    return new ApiException(404, 'ANNOUNCEMENT_NOT_FOUND', '公告不存在')
  }

  private mapError(error: unknown): unknown {
    if (error instanceof AnnouncementValidationError) {
      return new ApiException(HttpStatus.UNPROCESSABLE_ENTITY, error.code, error.message)
    }
    return error
  }
}
