import { HttpStatus, Injectable } from '@nestjs/common'

import { Prisma } from '../../generated/prisma/client'
import { AuditActorType, AuditEventType, AuditOutcome, type CommunityPostCategory } from '../../generated/prisma/enums'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { applyTransactionTimeouts } from '../../infrastructure/database/transaction-timeouts'
import { PERSON_REFERENCE_SELECT, toPersonReference, type PersonReference } from '../../infrastructure/database/person-reference'
import { ApiException } from '../../infrastructure/http/api.exception'
import { AccessControlService } from '../access-control/access-control.service'
import { COMMUNITY_PERMISSION_CODES } from '../access-control/permission.constants'
import { AuditService } from '../audit/audit.service'
import { MediaAssetService } from '../media/media-asset.service'
import { MediaAssetLifecycleError } from '../media/media-asset.service'
import { MediaAssetRetentionService } from '../media/media-retention.service'
import {
  COMMUNITY_POST_IMAGE_MAX_BYTES,
  COMMUNITY_POST_IMAGE_MIME_TYPES,
  prepareCommunityContentHtml,
} from './community-content'
import type {
  CommunityAdminPostDto,
  CommunityAdminPostListQueryDto,
  CommunityAdminPostPageDto,
  CommunityCommentCreateDto,
  CommunityCommentDto,
  CommunityCommentListQueryDto,
  CommunityCommentPageDto,
  CommunityLikeResultDto,
  CommunityPostCreateDto,
  CommunityPostDto,
  CommunityPostListQueryDto,
  CommunityPostNeighborsDto,
  CommunityPostPageDto,
  CommunityPostStatusUpdateDto,
  CommunityPostFeaturedUpdateDto,
  CommunityPostUpdateDto,
  CommunityRelatedPostListDto,
  CommunityViewResultDto,
} from './community.dto'
import {
  CommunityCommentNotFoundError,
  CommunityPostNotFoundError,
  CommunityPostStateChangedError,
  CommunityPostValidationError,
  normalizeCommunityCommentSort,
  normalizeCommunityPostCreate,
  normalizeCommunityPostUpdate,
  normalizeCommunityCommentContent,
  type CommunityCommentSort,
} from './community.logic'

export interface CommunityCommandContext {
  readonly actorUserId: string
  readonly requestId: string
}

const COMMUNITY_MANAGE_PERMISSION = COMMUNITY_PERMISSION_CODES[0]

const COMMUNITY_POST_SELECT = {
  id: true,
  authorUserId: true,
  category: true,
  title: true,
  content: true,
  contentHtml: true,
  status: true,
  isFeatured: true,
  publishedAt: true,
  hiddenAt: true,
  deletedAt: true,
  viewCount: true,
  updatedAt: true,
  editedAt: true,
  author: { select: PERSON_REFERENCE_SELECT },
  _count: {
    select: {
      likes: true,
      comments: { where: { status: 'PUBLISHED' } },
    },
  },
} as const satisfies Prisma.CommunityPostSelect

const COMMUNITY_COMMENT_SELECT = {
  id: true,
  postId: true,
  authorUserId: true,
  parentCommentId: true,
  rootCommentId: true,
  depth: true,
  content: true,
  createdAt: true,
  author: { select: PERSON_REFERENCE_SELECT },
  parent: {
    select: {
      id: true,
      author: { select: PERSON_REFERENCE_SELECT },
    },
  },
} as const satisfies Prisma.CommunityCommentSelect

type CommunityPostRow = Prisma.CommunityPostGetPayload<{
  select: typeof COMMUNITY_POST_SELECT
}>

type CommunityCommentRow = Prisma.CommunityCommentGetPayload<{
  select: typeof COMMUNITY_COMMENT_SELECT
}>

@Injectable()
export class CommunityPostService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly audit: AuditService,
    private readonly media: MediaAssetService,
    private readonly mediaRetention: MediaAssetRetentionService,
    private readonly access: AccessControlService,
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
      ...(query.featured === undefined ? {} : { isFeatured: query.featured }),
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
    const likedIds = await this.likedPostIds(actorUserId, rows.map(row => row.id))
    return {
      items: rows.map(row => this.toDto(row, actorUserId, likedIds.has(row.id))),
      page,
      pageSize,
      total,
    }
  }

  async getPublished(actorUserId: string, id: string): Promise<CommunityPostDto> {
    try {
      const row = await this.prisma.communityPost.findFirst({
        where: { id, status: 'PUBLISHED' },
        select: COMMUNITY_POST_SELECT,
      })
      if (row === null) {
        throw new CommunityPostNotFoundError()
      }
      return this.toDto(row, actorUserId, await this.isLikedBy(actorUserId, id))
    }
    catch (error) {
      throw this.mapError(error)
    }
  }

  async getForManage(actorUserId: string, id: string): Promise<CommunityAdminPostDto> {
    const row = await this.prisma.communityPost.findUnique({
      where: { id },
      select: COMMUNITY_POST_SELECT,
    })
    if (row === null) {
      throw this.notFound()
    }
    return this.toAdminDto(row, actorUserId, await this.isLikedBy(actorUserId, id))
  }

  async update(
    context: CommunityCommandContext,
    id: string,
    input: CommunityPostUpdateDto,
  ): Promise<CommunityPostDto> {
    try {
      const prepared = input.contentHtml === undefined ? null : prepareCommunityContentHtml(input.contentHtml)
      const normalized = normalizeCommunityPostUpdate({
        ...input,
        ...(prepared === null ? {} : { content: prepared.text }),
      })
      return await this.prisma.$transaction(async (transaction) => {
        await applyTransactionTimeouts(transaction)
        const existing = await transaction.communityPost.findUnique({
          where: { id },
          select: COMMUNITY_POST_SELECT,
        })
        if (existing === null) {
          throw this.notFound()
        }
        if (existing.authorUserId !== context.actorUserId) {
          throw new ApiException(HttpStatus.FORBIDDEN, 'FORBIDDEN', '只能编辑自己的贴文')
        }
        if (existing.status !== 'PUBLISHED') {
          throw new CommunityPostStateChangedError('只有已发布贴文可以编辑')
        }
        const data = {
          ...normalized,
          ...(prepared === null ? {} : { contentHtml: prepared.html }),
        }
        const changedFields = Object.entries(data)
          .filter(([key, value]) => existing[key as keyof CommunityPostRow] !== value)
          .map(([key]) => key)
        if (changedFields.length === 0) {
          return this.toDto(existing, context.actorUserId, await this.isLikedBy(context.actorUserId, id))
        }
        const updated = await transaction.communityPost.update({
          where: { id },
          data: { ...data, editedAt: new Date() },
          select: COMMUNITY_POST_SELECT,
        })
        if (prepared !== null) {
          await this.syncImages(transaction, id, context.actorUserId, prepared.assetIds)
        }
        await this.audit.record(transaction, {
          eventType: AuditEventType.COMMUNITY_POST_UPDATED,
          outcome: AuditOutcome.SUCCESS,
          actorType: AuditActorType.USER,
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'CommunityPost',
          targetId: id,
          metadata: { changedFields: changedFields.join(',') },
        })
        return this.toDto(updated, context.actorUserId, await this.isLikedBy(context.actorUserId, id))
      })
    }
    catch (error) {
      throw this.mapError(error)
    }
  }

  async setLike(actorUserId: string, id: string, liked: boolean): Promise<CommunityLikeResultDto> {
    return await this.prisma.$transaction(async (transaction) => {
      await applyTransactionTimeouts(transaction)
      const post = await transaction.communityPost.findFirst({
        where: { id, status: 'PUBLISHED' },
        select: { id: true },
      })
      if (post === null) {
        throw this.notFound()
      }
      if (liked) {
        await transaction.communityPostLike.createMany({
          data: [{ postId: id, userId: actorUserId }],
          skipDuplicates: true,
        })
      }
      else {
        await transaction.communityPostLike.deleteMany({
          where: { postId: id, userId: actorUserId },
        })
      }
      return {
        liked,
        likeCount: await transaction.communityPostLike.count({ where: { postId: id } }),
      }
    })
  }

  async recordView(actorUserId: string, id: string): Promise<CommunityViewResultDto> {
    return await this.prisma.$transaction(async (transaction) => {
      await applyTransactionTimeouts(transaction)
      const post = await transaction.communityPost.findFirst({
        where: { id, status: 'PUBLISHED' },
        select: { id: true },
      })
      if (post === null) {
        throw this.notFound()
      }
      const inserted = await transaction.communityPostView.createMany({
        data: [{ postId: id, userId: actorUserId }],
        skipDuplicates: true,
      })
      if (inserted.count === 1) {
        await transaction.communityPost.update({
          where: { id },
          data: { viewCount: { increment: 1 } },
        })
      }
      const row = await transaction.communityPost.findUnique({
        where: { id },
        select: { viewCount: true },
      })
      return { counted: inserted.count === 1, viewCount: row?.viewCount ?? 0 }
    })
  }

  async related(actorUserId: string, id: string): Promise<CommunityRelatedPostListDto> {
    const current = await this.prisma.communityPost.findFirst({
      where: { id, status: 'PUBLISHED' },
      select: { category: true },
    })
    if (current === null) {
      throw this.notFound()
    }
    const rows = await this.prisma.communityPost.findMany({
      where: {
        status: 'PUBLISHED',
        category: current.category,
        id: { not: id },
      },
      orderBy: [{ publishedAt: 'desc' }, { id: 'desc' }],
      take: 5,
      select: COMMUNITY_POST_SELECT,
    })
    const likedIds = await this.likedPostIds(actorUserId, rows.map(row => row.id))
    return {
      items: rows.map(row => this.toDto(row, actorUserId, likedIds.has(row.id))),
    }
  }

  async neighbors(
    actorUserId: string,
    id: string,
    category?: CommunityPostCategory,
  ): Promise<CommunityPostNeighborsDto> {
    const current = await this.prisma.communityPost.findFirst({
      where: { id, status: 'PUBLISHED' },
      select: { id: true, publishedAt: true },
    })
    if (current === null) {
      throw this.notFound()
    }
    const baseWhere: Prisma.CommunityPostWhereInput = {
      status: 'PUBLISHED',
      ...(category === undefined ? {} : { category }),
    }
    const [previous, next] = await Promise.all([
      this.prisma.communityPost.findFirst({
        where: {
          ...baseWhere,
          OR: [
            { publishedAt: { lt: current.publishedAt } },
            { publishedAt: current.publishedAt, id: { lt: current.id } },
          ],
        },
        orderBy: [{ publishedAt: 'desc' }, { id: 'desc' }],
        select: COMMUNITY_POST_SELECT,
      }),
      this.prisma.communityPost.findFirst({
        where: {
          ...baseWhere,
          OR: [
            { publishedAt: { gt: current.publishedAt } },
            { publishedAt: current.publishedAt, id: { gt: current.id } },
          ],
        },
        orderBy: [{ publishedAt: 'asc' }, { id: 'asc' }],
        select: COMMUNITY_POST_SELECT,
      }),
    ])
    const ids = [previous?.id, next?.id].filter((value): value is string => value !== undefined)
    const likedIds = await this.likedPostIds(actorUserId, ids)
    return {
      previous: previous === null ? null : this.toDto(previous, actorUserId, likedIds.has(previous.id)),
      next: next === null ? null : this.toDto(next, actorUserId, likedIds.has(next.id)),
    }
  }

  async listComments(
    actorUserId: string,
    postId: string,
    query: CommunityCommentListQueryDto,
  ): Promise<CommunityCommentPageDto> {
    const post = await this.prisma.communityPost.findFirst({
      where: { id: postId, status: 'PUBLISHED' },
      select: { id: true, pinnedCommentId: true },
    })
    if (post === null) {
      throw this.notFound()
    }
    const page = query.page ?? 1
    const pageSize = query.pageSize ?? 20
    const sort = normalizeCommunityCommentSort(query.sort)
    const rootWhere: Prisma.CommunityCommentWhereInput = {
      postId,
      parentCommentId: null,
      status: 'PUBLISHED',
    }
    const [rootTotal, total] = await Promise.all([
      this.prisma.communityComment.count({ where: rootWhere }),
      this.prisma.communityComment.count({ where: { postId, status: 'PUBLISHED' } }),
    ])
    const roots = await this.orderedRootPage(postId, post.pinnedCommentId, sort, page, pageSize)
    const rootIds = roots.map(root => root.id)
    const replies = rootIds.length === 0
      ? []
      : await this.prisma.communityComment.findMany({
          where: {
            postId,
            rootCommentId: { in: rootIds },
            status: 'PUBLISHED',
          },
          orderBy: [{ createdAt: 'asc' }, { id: 'asc' }],
          select: COMMUNITY_COMMENT_SELECT,
        })
    const nodes = new Map<string, CommunityCommentDto>()
    for (const root of roots) {
      nodes.set(root.id, this.toCommentDto(root, actorUserId, [], root.id === post.pinnedCommentId))
    }
    for (const reply of replies) {
      const node = this.toCommentDto(reply, actorUserId, [])
      nodes.set(reply.id, node)
      const parentId = reply.parentCommentId
      nodes.get(parentId ?? '')?.replies.push(node)
    }
    return {
      items: roots.map(root => nodes.get(root.id)).filter((node): node is CommunityCommentDto => node !== undefined),
      page,
      pageSize,
      rootTotal,
      total,
    }
  }

  /**
   * 根评论分页：置顶评论在时间/热度两种排序下都固定排在最前，且随第一页返回、不重复出现。
   * 热度按该根评论下全部已发布回复数计算；删除回复不计入，分页仍以根评论为单位。
   * 先取有序 id 再按原顺序回表，避免把 Raw SQL 结果直接映射成带关联的 Prisma 行。
   */
  private async orderedRootPage(
    postId: string,
    pinnedCommentId: string | null,
    sort: CommunityCommentSort,
    page: number,
    pageSize: number,
  ): Promise<CommunityCommentRow[]> {
    // 必须用表达式而非数字字面量：ORDER BY 1 会被 PostgreSQL 解释为按第一列排序。
    const pinnedFirst = pinnedCommentId === null
      ? Prisma.sql`NULL::int`
      : Prisma.sql`CASE WHEN comment.id = CAST(${pinnedCommentId} AS uuid) THEN 0 ELSE 1 END`
    const offset = (page - 1) * pageSize
    const ids = sort === 'hot'
      ? await this.prisma.$queryRaw<Array<{ id: string }>>(Prisma.sql`
          SELECT comment.id
          FROM community_comments AS comment
          LEFT JOIN (
            SELECT root_comment_id, COUNT(*)::int AS reply_count
            FROM community_comments
            WHERE post_id = CAST(${postId} AS uuid)
              AND status = 'PUBLISHED'
              AND root_comment_id IS NOT NULL
            GROUP BY root_comment_id
          ) AS reply_counts ON reply_counts.root_comment_id = comment.id
          WHERE comment.post_id = CAST(${postId} AS uuid)
            AND comment.parent_comment_id IS NULL
            AND comment.status = 'PUBLISHED'
          ORDER BY ${pinnedFirst}, COALESCE(reply_counts.reply_count, 0) DESC, comment.created_at ASC, comment.id ASC
          LIMIT ${pageSize} OFFSET ${offset}
        `)
      : await this.prisma.$queryRaw<Array<{ id: string }>>(Prisma.sql`
          SELECT comment.id
          FROM community_comments AS comment
          WHERE comment.post_id = CAST(${postId} AS uuid)
            AND comment.parent_comment_id IS NULL
            AND comment.status = 'PUBLISHED'
          ORDER BY ${pinnedFirst}, comment.created_at ASC, comment.id ASC
          LIMIT ${pageSize} OFFSET ${offset}
        `)
    if (ids.length === 0) {
      return []
    }
    const rows = await this.prisma.communityComment.findMany({
      where: { id: { in: ids.map(row => row.id) } },
      select: COMMUNITY_COMMENT_SELECT,
    })
    const rowsById = new Map(rows.map(row => [row.id, row]))
    return ids
      .map(row => rowsById.get(row.id))
      .filter((row): row is CommunityCommentRow => row !== undefined)
  }

  async createComment(
    context: CommunityCommandContext,
    postId: string,
    input: CommunityCommentCreateDto,
  ): Promise<CommunityCommentDto> {
    try {
      return await this.prisma.$transaction(async (transaction) => {
        await applyTransactionTimeouts(transaction)
        const post = await transaction.communityPost.findFirst({
          where: { id: postId, status: 'PUBLISHED' },
          select: { id: true },
        })
        if (post === null) {
          throw this.notFound()
        }
        let parent: { id: string, rootCommentId: string | null, depth: number } | null = null
        if (input.parentCommentId !== undefined) {
          parent = await transaction.communityComment.findFirst({
            where: { id: input.parentCommentId, postId, status: 'PUBLISHED' },
            select: { id: true, rootCommentId: true, depth: true },
          })
          if (parent === null) {
            throw new CommunityCommentNotFoundError()
          }
          if (parent.depth >= 5) {
            throw new CommunityPostValidationError('回复最多支持 5 级')
          }
        }
        const created = await transaction.communityComment.create({
          data: {
            postId,
            authorUserId: context.actorUserId,
            parentCommentId: parent?.id ?? null,
            rootCommentId: parent === null ? null : parent.rootCommentId ?? parent.id,
            depth: parent === null ? 0 : parent.depth + 1,
            content: normalizeCommunityCommentContent(input.content),
          },
          select: COMMUNITY_COMMENT_SELECT,
        })
        await this.audit.record(transaction, {
          eventType: AuditEventType.COMMUNITY_COMMENT_CREATED,
          outcome: AuditOutcome.SUCCESS,
          actorType: AuditActorType.USER,
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'CommunityComment',
          targetId: created.id,
          metadata: {
            postId,
            parentCommentId: created.parentCommentId,
            rootCommentId: created.rootCommentId,
            depth: created.depth,
          },
        })
        return this.toCommentDto(created, context.actorUserId, [])
      })
    }
    catch (error) {
      throw this.mapError(error)
    }
  }

  /**
   * 置顶或取消置顶单条根评论：每篇贴文只保存一个 pinnedCommentId，置顶新评论会替换旧置顶。
   * 仅贴文作者或拥有社群管理权限的管理员可操作；先锁定贴文行再读评论状态，
   * 避免与删除置顶评论并发时留下指向已删除评论的置顶引用。
   */
  async setCommentPinned(
    context: CommunityCommandContext,
    postId: string,
    commentId: string,
    pinned: boolean,
  ): Promise<void> {
    try {
      await this.prisma.$transaction(async (transaction) => {
        await applyTransactionTimeouts(transaction)
        await transaction.$queryRaw(Prisma.sql`SELECT id FROM community_posts WHERE id = ${postId}::uuid FOR UPDATE`)
        const post = await transaction.communityPost.findFirst({
          where: { id: postId, status: 'PUBLISHED' },
          select: { id: true, authorUserId: true, pinnedCommentId: true },
        })
        if (post === null) {
          throw this.notFound()
        }
        if (post.authorUserId !== context.actorUserId) {
          const permissions = await this.access.getPermissionCodesInTransaction(transaction, context.actorUserId)
          if (!permissions.includes(COMMUNITY_MANAGE_PERMISSION)) {
            throw new ApiException(HttpStatus.FORBIDDEN, 'FORBIDDEN', '只有贴文作者或管理员可以置顶评论')
          }
        }
        const comment = await transaction.communityComment.findFirst({
          where: { id: commentId, postId, status: 'PUBLISHED' },
          select: { id: true, parentCommentId: true },
        })
        if (comment === null) {
          throw new CommunityCommentNotFoundError()
        }
        if (comment.parentCommentId !== null) {
          throw new CommunityPostValidationError('只能置顶根评论')
        }
        if (pinned) {
          if (post.pinnedCommentId === commentId) {
            return
          }
          await transaction.communityPost.update({
            where: { id: postId },
            data: { pinnedCommentId: commentId },
          })
          await this.audit.record(transaction, {
            eventType: AuditEventType.COMMUNITY_COMMENT_PINNED,
            outcome: AuditOutcome.SUCCESS,
            actorType: AuditActorType.USER,
            actorUserId: context.actorUserId,
            requestId: context.requestId,
            targetType: 'CommunityComment',
            targetId: commentId,
            metadata: {
              postId,
              previousPinnedCommentId: post.pinnedCommentId,
            },
          })
          return
        }
        if (post.pinnedCommentId !== commentId) {
          return
        }
        await transaction.communityPost.update({
          where: { id: postId },
          data: { pinnedCommentId: null },
        })
        await this.audit.record(transaction, {
          eventType: AuditEventType.COMMUNITY_COMMENT_UNPINNED,
          outcome: AuditOutcome.SUCCESS,
          actorType: AuditActorType.USER,
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'CommunityComment',
          targetId: commentId,
          metadata: {
            postId,
            previousPinnedCommentId: commentId,
          },
        })
      })
    }
    catch (error) {
      throw this.mapError(error)
    }
  }

  async deleteComment(
    context: CommunityCommandContext,
    id: string,
    manage: boolean,
  ): Promise<void> {
    try {
      await this.prisma.$transaction(async (transaction) => {
        await applyTransactionTimeouts(transaction)
        const comment = await transaction.communityComment.findUnique({
          where: { id },
          select: { id: true, postId: true, authorUserId: true, status: true },
        })
        if (comment === null || comment.status !== 'PUBLISHED') {
          throw new CommunityCommentNotFoundError()
        }
        if (!manage && comment.authorUserId !== context.actorUserId) {
          throw new ApiException(HttpStatus.FORBIDDEN, 'FORBIDDEN', '只能删除自己的评论')
        }
        // 与置顶共用贴文行锁：删除置顶评论树后在同一事务清空 pinnedCommentId，避免悬空引用。
        await transaction.$queryRaw(Prisma.sql`SELECT id FROM community_posts WHERE id = ${comment.postId}::uuid FOR UPDATE`)
        const post = await transaction.communityPost.findUnique({
          where: { id: comment.postId },
          select: { pinnedCommentId: true },
        })
        const descendants = await transaction.$queryRaw<Array<{ id: string }>>(Prisma.sql`
          WITH RECURSIVE comment_tree AS (
            SELECT id FROM community_comments WHERE id = CAST(${id} AS uuid)
            UNION ALL
            SELECT child.id
            FROM community_comments AS child
            JOIN comment_tree AS parent ON child.parent_comment_id = parent.id
          )
          SELECT id FROM comment_tree
        `)
        const ids = descendants.map(row => row.id)
        const deleted = await transaction.communityComment.updateMany({
          where: { id: { in: ids }, status: 'PUBLISHED' },
          data: {
            status: 'DELETED',
            deletedAt: new Date(),
            deletedByUserId: context.actorUserId,
          },
        })
        const pinnedCommentId = post?.pinnedCommentId ?? null
        const clearedPinned = pinnedCommentId !== null && ids.includes(pinnedCommentId)
        if (clearedPinned) {
          await transaction.communityPost.update({
            where: { id: comment.postId },
            data: { pinnedCommentId: null },
          })
        }
        await this.audit.record(transaction, {
          eventType: AuditEventType.COMMUNITY_COMMENT_DELETED,
          outcome: AuditOutcome.SUCCESS,
          actorType: AuditActorType.USER,
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'CommunityComment',
          targetId: id,
          metadata: {
            postId: comment.postId,
            affectedCount: deleted.count,
            managed: manage,
            clearedPinned,
          },
        })
      })
    }
    catch (error) {
      throw this.mapError(error)
    }
  }

  async create(
    context: CommunityCommandContext,
    input: CommunityPostCreateDto,
  ): Promise<CommunityPostDto> {
    try {
      const prepared = input.contentHtml === undefined ? null : prepareCommunityContentHtml(input.contentHtml)
      const normalized = normalizeCommunityPostCreate({
        ...input,
        ...(prepared === null ? {} : { content: prepared.text }),
      })
      return await this.prisma.$transaction(async (transaction) => {
        await applyTransactionTimeouts(transaction)
        const created = await transaction.communityPost.create({
          data: {
            authorUserId: context.actorUserId,
            category: normalized.category,
            title: normalized.title,
            content: normalized.content,
            contentHtml: prepared?.html ?? null,
          },
          select: COMMUNITY_POST_SELECT,
        })
        if (prepared !== null) {
          await this.syncImages(transaction, created.id, context.actorUserId, prepared.assetIds)
        }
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
        return this.toDto(created, context.actorUserId, false)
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
        const imageRows = await transaction.communityPostImage.findMany({
          where: { postId: id },
          select: { mediaAssetId: true },
        })
        if (imageRows.length > 0) {
          await transaction.communityPostImage.deleteMany({ where: { postId: id } })
          for (const row of imageRows) {
            await this.mediaRetention.markUnreferencedForTrash(transaction, row.mediaAssetId)
          }
        }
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
    const likedIds = await this.likedPostIds(actorUserId, rows.map(row => row.id))
    return {
      items: rows.map(row => this.toAdminDto(row, actorUserId, likedIds.has(row.id))),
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

  async setFeatured(
    context: CommunityCommandContext,
    id: string,
    input: CommunityPostFeaturedUpdateDto,
  ): Promise<void> {
    try {
      await this.prisma.$transaction(async (transaction) => {
        await applyTransactionTimeouts(transaction)
        const existing = await transaction.communityPost.findUnique({
          where: { id },
          select: {
            id: true,
            authorUserId: true,
            status: true,
            isFeatured: true,
          },
        })
        if (existing === null) {
          throw new CommunityPostNotFoundError()
        }
        if (existing.status === 'DELETED') {
          throw new CommunityPostStateChangedError('已删除的帖子不能设为精选')
        }
        if (existing.isFeatured === input.featured) {
          return
        }
        await transaction.communityPost.update({
          where: { id },
          data: { isFeatured: input.featured },
        })
        await this.audit.record(transaction, {
          eventType: input.featured
            ? AuditEventType.COMMUNITY_POST_FEATURED
            : AuditEventType.COMMUNITY_POST_UNFEATURED,
          outcome: AuditOutcome.SUCCESS,
          actorType: AuditActorType.USER,
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'CommunityPost',
          targetId: id,
          metadata: {
            authorUserId: existing.authorUserId,
            previousFeatured: existing.isFeatured,
            nextFeatured: input.featured,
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

  private async likedPostIds(userId: string, postIds: readonly string[]): Promise<Set<string>> {
    if (postIds.length === 0) {
      return new Set()
    }
    const rows = await this.prisma.communityPostLike.findMany({
      where: { userId, postId: { in: [...postIds] } },
      select: { postId: true },
    })
    return new Set(rows.map(row => row.postId))
  }

  private async isLikedBy(userId: string, postId: string): Promise<boolean> {
    return await this.prisma.communityPostLike.findUnique({
      where: { postId_userId: { postId, userId } },
      select: { postId: true },
    }) !== null
  }

  private toDto(row: CommunityPostRow, actorUserId: string, likedByMe: boolean): CommunityPostDto {
    const author = this.toPerson(row)
    return {
      id: row.id,
      author,
      category: row.category,
      title: row.title,
      content: row.content,
      contentHtml: row.contentHtml,
      isFeatured: row.isFeatured,
      publishedAt: row.publishedAt.toISOString(),
      updatedAt: row.updatedAt.toISOString(),
      editedAt: row.editedAt?.toISOString() ?? null,
      viewCount: row.viewCount,
      likeCount: row._count.likes,
      commentCount: row._count.comments,
      likedByMe,
      isOwn: row.authorUserId === actorUserId,
    }
  }

  private toAdminDto(
    row: CommunityPostRow,
    actorUserId: string,
    likedByMe: boolean,
  ): CommunityAdminPostDto {
    return {
      ...this.toDto(row, actorUserId, likedByMe),
      status: row.status,
      hiddenAt: row.hiddenAt?.toISOString() ?? null,
      deletedAt: row.deletedAt?.toISOString() ?? null,
    }
  }

  private toCommentDto(
    row: CommunityCommentRow,
    actorUserId: string,
    replies: CommunityCommentDto[],
    isPinned = false,
  ): CommunityCommentDto {
    return {
      id: row.id,
      postId: row.postId,
      parentId: row.parentCommentId,
      rootId: row.rootCommentId,
      depth: row.depth,
      author: toPersonReference(row.author),
      replyTo: row.parent === null ? null : toPersonReference(row.parent.author),
      content: row.content,
      createdAt: row.createdAt.toISOString(),
      isOwn: row.authorUserId === actorUserId,
      isPinned,
      replies,
    }
  }

  private notFound(): CommunityPostNotFoundError {
    return new CommunityPostNotFoundError()
  }

  private async syncImages(
    transaction: Prisma.TransactionClient,
    postId: string,
    actorUserId: string,
    assetIds: readonly string[],
  ): Promise<void> {
    const desired = [...new Set(assetIds)]
    const currentRows = await transaction.communityPostImage.findMany({
      where: { postId },
      select: { mediaAssetId: true },
    })
    const current = new Set(currentRows.map(row => row.mediaAssetId))
    const desiredSet = new Set(desired)

    for (const assetId of current) {
      if (desiredSet.has(assetId)) {
        continue
      }
      await transaction.communityPostImage.deleteMany({
        where: { postId, mediaAssetId: assetId },
      })
      // 删除引用后由媒体保留策略决定是回收还是继续被其它业务引用。
      await this.mediaRetention.markUnreferencedForTrash(transaction, assetId)
    }

    if (desired.length === 0) {
      return
    }

    const assets = await transaction.mediaAsset.findMany({
      where: { id: { in: desired } },
      select: {
        id: true,
        createdByUserId: true,
        uploadPurpose: true,
        mediaType: true,
        mimeType: true,
        sizeBytes: true,
        status: true,
        deletedAt: true,
        uploadExpiresAt: true,
        objectKey: true,
        checksumSha256: true,
      },
    })
    if (assets.length !== desired.length) {
      throw new CommunityPostValidationError('正文包含不可用的图片')
    }
    const assetsById = new Map(assets.map(asset => [asset.id, asset]))
    const references = await transaction.communityPostImage.findMany({
      where: { mediaAssetId: { in: desired } },
      select: { mediaAssetId: true, postId: true },
    })
    const referencedElsewhere = new Set(
      references
        .filter(reference => reference.postId !== postId)
        .map(reference => reference.mediaAssetId),
    )

    for (const assetId of desired) {
      const asset = assetsById.get(assetId)
      if (
        asset === undefined
        || asset.deletedAt !== null
        || asset.uploadPurpose !== 'COMMUNITY_POST_IMAGE'
        || asset.mediaType !== 'IMAGE'
        || asset.mimeType === null
        || !COMMUNITY_POST_IMAGE_MIME_TYPES.includes(asset.mimeType as typeof COMMUNITY_POST_IMAGE_MIME_TYPES[number])
        || asset.sizeBytes === null
        || asset.sizeBytes <= 0n
        || asset.sizeBytes > COMMUNITY_POST_IMAGE_MAX_BYTES
        || asset.objectKey === null
        || asset.checksumSha256 === null
        || referencedElsewhere.has(assetId)
      ) {
        throw new CommunityPostValidationError('正文包含不可用的图片')
      }
      if (current.has(assetId)) {
        if (asset.status !== 'READY') {
          throw new CommunityPostValidationError('正文图片状态已变化，请重新上传')
        }
        continue
      }
      if (
        asset.createdByUserId !== actorUserId
        || asset.status !== 'UPLOADING'
        || asset.uploadExpiresAt === null
        || asset.uploadExpiresAt.getTime() <= Date.now()
      ) {
        throw new CommunityPostValidationError('正文图片已失效，请重新上传')
      }
    }

    const added = desired.filter(assetId => !current.has(assetId))
    if (added.length === 0) {
      return
    }
    await transaction.communityPostImage.createMany({
      data: added.map(assetId => ({ postId, mediaAssetId: assetId })),
    })
    for (const assetId of added) {
      await this.media.activate(transaction, assetId)
    }
  }

  private mapError(error: unknown): unknown {
    if (error instanceof CommunityPostValidationError) {
      return new ApiException(HttpStatus.UNPROCESSABLE_ENTITY, error.code, error.message)
    }
    if (error instanceof CommunityPostNotFoundError) {
      return new ApiException(HttpStatus.NOT_FOUND, error.code, error.message)
    }
    if (error instanceof CommunityCommentNotFoundError) {
      return new ApiException(HttpStatus.NOT_FOUND, error.code, error.message)
    }
    if (error instanceof CommunityPostStateChangedError) {
      return new ApiException(HttpStatus.CONFLICT, error.code, error.message)
    }
    if (error instanceof MediaAssetLifecycleError) {
      return new ApiException(
        HttpStatus.CONFLICT,
        'COMMUNITY_POST_IMAGE_UNAVAILABLE',
        '正文图片状态已变化，请重新上传',
      )
    }
    return error
  }
}
