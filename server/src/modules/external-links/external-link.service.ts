import { HttpStatus, Injectable } from '@nestjs/common'

import type { Prisma } from '../../generated/prisma/client'
import { AuditActorType, AuditEventType, AuditOutcome } from '../../generated/prisma/enums'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { applyTransactionTimeouts } from '../../infrastructure/database/transaction-timeouts'
import { ApiException } from '../../infrastructure/http/api.exception'
import { AuditService } from '../audit/audit.service'
import type {
  ExternalLinkActiveListDto,
  ExternalLinkAdminListDto,
  ExternalLinkCreateDto,
  ExternalLinkDto,
  ExternalLinkIconKey,
  ExternalLinkUpdateDto,
} from './external-link.dto'
import {
  ExternalLinkValidationError,
  externalLinkChangedFields,
  normalizeExternalLinkCreate,
  normalizeExternalLinkUpdate,
  type NormalizedExternalLinkInput,
} from './external-link.logic'

export interface ExternalLinkCommandContext {
  readonly actorUserId: string
  readonly requestId: string
}

export const EXTERNAL_LINK_SELECT = {
  id: true,
  name: true,
  url: true,
  description: true,
  iconKey: true,
  sortOrder: true,
  enabled: true,
  createdAt: true,
  updatedAt: true,
} as const satisfies Prisma.ExternalLinkSelect

type ExternalLinkRow = Prisma.ExternalLinkGetPayload<{
  select: typeof EXTERNAL_LINK_SELECT
}>

@Injectable()
export class ExternalLinkService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly audit: AuditService,
  ) {}

  async active(): Promise<ExternalLinkActiveListDto> {
    const rows = await this.prisma.externalLink.findMany({
      where: { enabled: true },
      orderBy: [{ sortOrder: 'asc' }, { createdAt: 'asc' }],
      take: 12,
      select: EXTERNAL_LINK_SELECT,
    })
    return { items: rows.map(row => this.toDto(row)) }
  }

  async list(): Promise<ExternalLinkAdminListDto> {
    const rows = await this.prisma.externalLink.findMany({
      orderBy: [{ sortOrder: 'asc' }, { createdAt: 'asc' }],
      select: EXTERNAL_LINK_SELECT,
    })
    return { items: rows.map(row => this.toDto(row)) }
  }

  async create(
    context: ExternalLinkCommandContext,
    input: ExternalLinkCreateDto,
  ): Promise<ExternalLinkDto> {
    try {
      const normalized = normalizeExternalLinkCreate(input)
      return await this.prisma.$transaction(async (transaction) => {
        await applyTransactionTimeouts(transaction)
        const created = await transaction.externalLink.create({
          data: {
            ...normalized,
            createdByUserId: context.actorUserId,
            updatedByUserId: context.actorUserId,
          },
          select: EXTERNAL_LINK_SELECT,
        })
        await this.audit.record(transaction, {
          eventType: AuditEventType.EXTERNAL_LINK_CREATED,
          outcome: AuditOutcome.SUCCESS,
          actorType: AuditActorType.USER,
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'ExternalLink',
          targetId: created.id,
          metadata: {
            iconKey: created.iconKey,
            sortOrder: created.sortOrder,
            enabled: created.enabled,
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
    context: ExternalLinkCommandContext,
    id: string,
    input: ExternalLinkUpdateDto,
  ): Promise<ExternalLinkDto> {
    try {
      return await this.prisma.$transaction(async (transaction) => {
        await applyTransactionTimeouts(transaction)
        const existing = await transaction.externalLink.findUnique({
          where: { id },
          select: EXTERNAL_LINK_SELECT,
        })
        if (existing === null) {
          throw this.notFound()
        }
        const current = this.toNormalized(existing)
        const next = normalizeExternalLinkUpdate(current, input)
        const changedFields = externalLinkChangedFields(current, next)
        if (changedFields.length === 0) {
          return this.toDto(existing)
        }

        const updated = await transaction.externalLink.update({
          where: { id },
          data: {
            ...next,
            updatedByUserId: context.actorUserId,
          },
          select: EXTERNAL_LINK_SELECT,
        })
        await this.audit.record(transaction, {
          eventType: AuditEventType.EXTERNAL_LINK_UPDATED,
          outcome: AuditOutcome.SUCCESS,
          actorType: AuditActorType.USER,
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'ExternalLink',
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

  async delete(context: ExternalLinkCommandContext, id: string): Promise<void> {
    await this.prisma.$transaction(async (transaction) => {
      await applyTransactionTimeouts(transaction)
      const existing = await transaction.externalLink.findUnique({
        where: { id },
        select: { id: true },
      })
      if (existing === null) {
        throw this.notFound()
      }
      await transaction.externalLink.delete({ where: { id } })
      await this.audit.record(transaction, {
        eventType: AuditEventType.EXTERNAL_LINK_DELETED,
        outcome: AuditOutcome.SUCCESS,
        actorType: AuditActorType.USER,
        actorUserId: context.actorUserId,
        requestId: context.requestId,
        targetType: 'ExternalLink',
        targetId: id,
      })
    })
  }

  private toNormalized(row: ExternalLinkRow): NormalizedExternalLinkInput {
    return {
      name: row.name,
      url: row.url,
      description: row.description,
      iconKey: row.iconKey as ExternalLinkIconKey,
      sortOrder: row.sortOrder,
      enabled: row.enabled,
    }
  }

  private toDto(row: ExternalLinkRow): ExternalLinkDto {
    return {
      id: row.id,
      name: row.name,
      url: row.url,
      description: row.description,
      iconKey: row.iconKey as ExternalLinkIconKey,
      sortOrder: row.sortOrder,
      enabled: row.enabled,
      createdAt: row.createdAt.toISOString(),
      updatedAt: row.updatedAt.toISOString(),
    }
  }

  private notFound(): ApiException {
    return new ApiException(404, 'EXTERNAL_LINK_NOT_FOUND', '常用外链不存在')
  }

  private mapError(error: unknown): unknown {
    if (error instanceof ExternalLinkValidationError) {
      return new ApiException(HttpStatus.UNPROCESSABLE_ENTITY, error.code, error.message)
    }
    return error
  }
}
