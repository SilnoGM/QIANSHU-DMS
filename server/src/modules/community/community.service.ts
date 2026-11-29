import { HttpStatus, Injectable } from '@nestjs/common'

import type { Prisma } from '../../generated/prisma/client'
import { AuditActorType, AuditEventType, AuditOutcome } from '../../generated/prisma/enums'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { applyTransactionTimeouts } from '../../infrastructure/database/transaction-timeouts'
import { PERSON_REFERENCE_SELECT, toPersonReference, type PersonReference } from '../../infrastructure/database/person-reference'
import { ApiException } from '../../infrastructure/http/api.exception'
import { AuditService } from '../audit/audit.service'
import type {
  CommunityAdminPostDto,
  CommunityAdminPostListQueryDto,
  CommunityAdminPostPageDto,
  CommunityPostCreateDto,
  CommunityPostDto,
  CommunityPostListQueryDto,
  CommunityPostPageDto,
  CommunityPostStatusUpdateDto,
} from './community.dto'
import {
  CommunityPostNotFoundError,
  CommunityPostStateChangedError,
  CommunityPostValidationError,
  normalizeCommunityPostCreate,
} from './community.logic'

export interface CommunityCommandContext {
  readonly actorUserId: string
  readonly requestId: string
}

const COMMUNITY_POST_SELECT = {
  id: true,
  authorUserId: true,
  category: true,
  title: true,
  content: true,
  status: true,
  publishedAt: true,
  hiddenAt: true,
  deletedAt: true,
  author: { select: PERSON_REFERENCE_SELECT },
} as const satisfies Prisma.CommunityPostSelect

type CommunityPostRow = Prisma.CommunityPostGetPayload<{
  select: typeof COMMUNITY_POST_SELECT
}>

@Injectable()
export class CommunityPostService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly audit: AuditService,
  ) {}

  async list(
    actorUserId: string,
    query: CommunityPostListQueryDto,
  ): Promise<CommunityPostPageDto> {
    const page = query.page ?? 1
    const pageSize = query.pageSize ?? 20
    const where: Prisma.CommunityPostWhereInput = {
      status: 'PUBLISHED',
      ...(query.category === undefined ? {} : { category: query.category }),
    }
    const [total, rows] = await Promise.all([
      this.prisma.communityPost.count({ where }),
      this.prisma.communityPost.findMany({
        where,
        orderBy: [{ publishedAt: 'desc' }, { id: 'desc' }],
        skip: (page - 1) * pageSize,
        take: pageSize,
        select: COMMUNITY_POST_SELECT,
      }),
    ])
    return {
      items: rows.map(row => this.toDto(row, actorUserId)),
      page,
      pageSize,
      total,
    }
  }

  async create(
    context: CommunityCommandContext,
    input: CommunityPostCreateDto,
  ): Promise<CommunityPostDto> {
    try {
      const normalized = normalizeCommunityPostCreate(input)
      return await this.prisma.$transaction(async (transaction) => {
        await applyTransactionTimeouts(transaction)
        const created = await transaction.communityPost.create({
          data: {
            authorUserId: context.actorUserId,
            category: normalized.category,
            title: normalized.title,
            content: normalized.content,
          },
          select: COMMUNITY_POST_SELECT,
        })
        await this.audit.record(transaction, {
          eventType: AuditEventType.COMMUNITY_POST_CREATED,
          outcome: AuditOutcome.SUCCESS,
          actorType: AuditActorType.USER,
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'CommunityPost',
          targetId: created.id,
          metadata: {
            category: created.category,
            authorUserId: created.authorUserId,
          },
        })
        return this.toDto(created, context.actorUserId)
      })
    }
    catch (error) {
      throw this.mapError(error)
    }
  }

  async deleteOwn(context: CommunityCommandContext, id: string): Promise<void> {
    try {
      await this.prisma.$transaction(async (transaction) => {
        await applyTransactionTimeouts(transaction)
        const existing = await transaction.communityPost.findFirst({
          where: {
            id,
            authorUserId: context.actorUserId,
            status: 'PUBLISHED',
          },
          select: { id: true, status: true },
        })
        if (existing === null) {
          throw new CommunityPostNotFoundError()
        }
        await transaction.communityPost.update({
          where: { id },
          data: {
            status: 'DELETED',
            deletedAt: new Date(),
            deletedByUserId: context.actorUserId,
          },
        })
        await this.audit.record(transaction, {
          eventType: AuditEventType.COMMUNITY_POST_DELETED,
          outcome: AuditOutcome.SUCCESS,
          actorType: AuditActorType.USER,
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'CommunityPost',
          targetId: id,
          metadata: {
            authorUserId: context.actorUserId,
            previousStatus: 'PUBLISHED',
            nextStatus: 'DELETED',
          },
        })
      })
    }
    catch (error) {
      throw this.mapError(error)
    }
  }

  async adminList(
    actorUserId: string,
    query: CommunityAdminPostListQueryDto,
  ): Promise<CommunityAdminPostPageDto> {
    const page = query.page ?? 1
    const pageSize = query.pageSize ?? 20
    const where: Prisma.CommunityPostWhereInput = {
      ...(query.status === undefined ? {} : { status: query.status }),
      ...(query.category === undefined ? {} : { category: query.category }),
    }
    const [total, rows] = await Promise.all([
      this.prisma.communityPost.count({ where }),
      this.prisma.communityPost.findMany({
        where,
        orderBy: [{ publishedAt: 'desc' }, { id: 'desc' }],
        skip: (page - 1) * pageSize,
        take: pageSize,
        select: COMMUNITY_POST_SELECT,
      }),
    ])
    return {
      items: rows.map(row => this.toAdminDto(row, actorUserId)),
      page,
      pageSize,
      total,
    }
  }

  async updateStatus(
    context: CommunityCommandContext,
    id: string,
    input: CommunityPostStatusUpdateDto,
  ): Promise<void> {
    try {
      await this.prisma.$transaction(async (transaction) => {
        await applyTransactionTimeouts(transaction)
        const existing = await transaction.communityPost.findUnique({
          where: { id },
          select: { id: true, authorUserId: true, status: true },
        })
        if (existing === null) {
          throw new CommunityPostNotFoundError()
        }
        if (existing.status === 'DELETED') {
          throw new CommunityPostStateChangedError('已删除的帖子不能隐藏或恢复')
        }

        if (input.status === 'HIDDEN') {
          if (existing.status !== 'PUBLISHED') {
            throw new CommunityPostStateChangedError('只有已发布帖子可以隐藏')
          }
          await transaction.communityPost.update({
            where: { id },
            data: {
              status: 'HIDDEN',
              hiddenAt: new Date(),
              hiddenByUserId: context.actorUserId,
            },
          })
          await this.audit.record(transaction, {
            eventType: AuditEventType.COMMUNITY_POST_HIDDEN,
            outcome: AuditOutcome.SUCCESS,
            actorType: AuditActorType.USER,
            actorUserId: context.actorUserId,
            requestId: context.requestId,
            targetType: 'CommunityPost',
            targetId: id,
            metadata: {
              authorUserId: existing.authorUserId,
              previousStatus: existing.status,
              nextStatus: 'HIDDEN',
            },
          })
          return
        }

        if (existing.status !== 'HIDDEN') {
          throw new CommunityPostStateChangedError('只有已隐藏帖子可以恢复')
        }
        await transaction.communityPost.update({
          where: { id },
          data: {
            status: 'PUBLISHED',
            hiddenAt: null,
            hiddenByUserId: null,
          },
        })
        await this.audit.record(transaction, {
          eventType: AuditEventType.COMMUNITY_POST_RESTORED,
          outcome: AuditOutcome.SUCCESS,
          actorType: AuditActorType.USER,
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'CommunityPost',
          targetId: id,
          metadata: {
            authorUserId: existing.authorUserId,
            previousStatus: existing.status,
            nextStatus: 'PUBLISHED',
          },
        })
      })
    }
    catch (error) {
      throw this.mapError(error)
    }
  }

  private toPerson(row: CommunityPostRow): PersonReference {
    return toPersonReference(row.author)
  }

  private toDto(row: CommunityPostRow, actorUserId: string): CommunityPostDto {
    const author = this.toPerson(row)
    return {
      id: row.id,
      author,
      category: row.category,
      title: row.title,
      content: row.content,
      publishedAt: row.publishedAt.toISOString(),
      isOwn: row.authorUserId === actorUserId,
    }
  }

  private toAdminDto(row: CommunityPostRow, actorUserId: string): CommunityAdminPostDto {
    return {
      ...this.toDto(row, actorUserId),
      status: row.status,
      hiddenAt: row.hiddenAt?.toISOString() ?? null,
      deletedAt: row.deletedAt?.toISOString() ?? null,
    }
  }

  private mapError(error: unknown): unknown {
    if (error instanceof CommunityPostValidationError) {
      return new ApiException(HttpStatus.UNPROCESSABLE_ENTITY, error.code, error.message)
    }
    if (error instanceof CommunityPostNotFoundError) {
      return new ApiException(HttpStatus.NOT_FOUND, error.code, error.message)
    }
    if (error instanceof CommunityPostStateChangedError) {
      return new ApiException(HttpStatus.CONFLICT, error.code, error.message)
    }
    return error
  }
}
