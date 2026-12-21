import type { Prisma } from '../../generated/prisma/client'
import type { MediaAssetService } from '../media/media-asset.service'
import type { MediaAssetRetentionService } from '../media/media-retention.service'
import { CommunityPostService } from './community.service'

const AUTHOR_ID = '00000000-0000-4000-8000-000000000801'
const ADMIN_ID = '00000000-0000-4000-8000-000000000802'
const OUTSIDER_ID = '00000000-0000-4000-8000-000000000803'
const POST_ID = '00000000-0000-4000-8000-000000000804'
const COMMENT_ID = '00000000-0000-4000-8000-000000000805'
const OTHER_COMMENT_ID = '00000000-0000-4000-8000-000000000806'
const PARENT_COMMENT_ID = '00000000-0000-4000-8000-000000000807'
const REPLY_ID = '00000000-0000-4000-8000-000000000808'
const context = { actorUserId: AUTHOR_ID, requestId: 'request-pin' }

function commentRow(id: string, overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return {
    id,
    postId: POST_ID,
    authorUserId: AUTHOR_ID,
    parentCommentId: null,
    rootCommentId: null,
    depth: 0,
    content: '评论内容',
    createdAt: new Date('2026-12-01T08:00:00.000Z'),
    author: {
      id: AUTHOR_ID,
      displayName: '贴文作者',
      profile: { avatarUrl: null },
    },
    parent: null,
    ...overrides,
  }
}

function createPinFixture(options: {
  readonly post?: Record<string, unknown> | null
  readonly comment?: Record<string, unknown> | null
  readonly permissions?: readonly string[]
} = {}) {
  const tx = {
    $queryRaw: jest.fn().mockResolvedValue([]),
    communityPost: {
      findFirst: jest.fn().mockResolvedValue(options.post === undefined
        ? { id: POST_ID, authorUserId: AUTHOR_ID, pinnedCommentId: null }
        : options.post),
      findUnique: jest.fn().mockResolvedValue({ pinnedCommentId: null }),
      update: jest.fn().mockResolvedValue({}),
    },
    communityComment: {
      findFirst: jest.fn().mockResolvedValue(options.comment === undefined
        ? { id: COMMENT_ID, parentCommentId: null }
        : options.comment),
      findUnique: jest.fn().mockResolvedValue({
        id: COMMENT_ID,
        postId: POST_ID,
        authorUserId: AUTHOR_ID,
        status: 'PUBLISHED',
        parentCommentId: null,
      }),
      updateMany: jest.fn().mockResolvedValue({ count: 1 }),
    },
  }
  const prisma = {
    $transaction: jest.fn(async (callback: (client: typeof tx) => Promise<unknown>) => callback(tx)),
  }
  const audit = { record: jest.fn().mockResolvedValue({}) }
  const access = {
    getPermissionCodesInTransaction: jest.fn().mockResolvedValue([...(options.permissions ?? [])]),
  }
  const service = new CommunityPostService(
    prisma as never,
    audit,
    {} as MediaAssetService,
    {} as MediaAssetRetentionService,
    access as never,
  )
  return { tx, prisma, audit, access, service }
}

describe('CommunityPostService comment pin', () => {
  it('lets the post author pin a root comment and records the audit event', async () => {
    const fixture = createPinFixture()

    await fixture.service.setCommentPinned(context, POST_ID, COMMENT_ID, true)

    expect(fixture.tx.communityPost.update).toHaveBeenCalledWith({
      where: { id: POST_ID },
      data: { pinnedCommentId: COMMENT_ID },
    })
    expect(fixture.audit.record).toHaveBeenCalledWith(
      fixture.tx,
      expect.objectContaining({
        eventType: 'COMMUNITY_COMMENT_PINNED',
        targetType: 'CommunityComment',
        targetId: COMMENT_ID,
        metadata: {
          postId: POST_ID,
          previousPinnedCommentId: null,
        },
      }),
    )
    expect(fixture.access.getPermissionCodesInTransaction).not.toHaveBeenCalled()
  })

  it('lets a community manager pin a root comment on someone else post', async () => {
    const fixture = createPinFixture({
      post: { id: POST_ID, authorUserId: AUTHOR_ID, pinnedCommentId: OTHER_COMMENT_ID },
      permissions: ['community:manage'],
    })

    await fixture.service.setCommentPinned(
      { actorUserId: ADMIN_ID, requestId: 'request-pin-admin' },
      POST_ID,
      COMMENT_ID,
      true,
    )

    expect(fixture.access.getPermissionCodesInTransaction).toHaveBeenCalledWith(fixture.tx, ADMIN_ID)
    expect(fixture.tx.communityPost.update).toHaveBeenCalledWith({
      where: { id: POST_ID },
      data: { pinnedCommentId: COMMENT_ID },
    })
    expect(fixture.audit.record).toHaveBeenCalledWith(
      fixture.tx,
      expect.objectContaining({
        eventType: 'COMMUNITY_COMMENT_PINNED',
        metadata: {
          postId: POST_ID,
          previousPinnedCommentId: OTHER_COMMENT_ID,
        },
      }),
    )
  })

  it('rejects a non-author without community manage permission', async () => {
    const fixture = createPinFixture({ permissions: [] })

    await expect(fixture.service.setCommentPinned(
      { actorUserId: OUTSIDER_ID, requestId: 'request-pin-forbidden' },
      POST_ID,
      COMMENT_ID,
      true,
    )).rejects.toMatchObject({ code: 'FORBIDDEN' })
    expect(fixture.tx.communityPost.update).not.toHaveBeenCalled()
    expect(fixture.audit.record).not.toHaveBeenCalled()
  })

  it('rejects pinning a reply comment', async () => {
    const fixture = createPinFixture({
      comment: { id: COMMENT_ID, parentCommentId: PARENT_COMMENT_ID },
    })

    await expect(fixture.service.setCommentPinned(context, POST_ID, COMMENT_ID, true))
      .rejects.toMatchObject({ code: 'COMMUNITY_POST_INVALID' })
    expect(fixture.tx.communityPost.update).not.toHaveBeenCalled()
  })

  it('rejects pinning a missing or deleted comment', async () => {
    const fixture = createPinFixture({ comment: null })

    await expect(fixture.service.setCommentPinned(context, POST_ID, COMMENT_ID, true))
      .rejects.toMatchObject({ code: 'COMMUNITY_COMMENT_NOT_FOUND' })
    expect(fixture.tx.communityPost.update).not.toHaveBeenCalled()
  })

  it('treats pinning the current pinned comment as an idempotent no-op', async () => {
    const fixture = createPinFixture({
      post: { id: POST_ID, authorUserId: AUTHOR_ID, pinnedCommentId: COMMENT_ID },
    })

    await fixture.service.setCommentPinned(context, POST_ID, COMMENT_ID, true)

    expect(fixture.tx.communityPost.update).not.toHaveBeenCalled()
    expect(fixture.audit.record).not.toHaveBeenCalled()
  })

  it('unpins only the matching pinned comment and records the audit event', async () => {
    const fixture = createPinFixture({
      post: { id: POST_ID, authorUserId: AUTHOR_ID, pinnedCommentId: COMMENT_ID },
    })

    await fixture.service.setCommentPinned(context, POST_ID, COMMENT_ID, false)

    expect(fixture.tx.communityPost.update).toHaveBeenCalledWith({
      where: { id: POST_ID },
      data: { pinnedCommentId: null },
    })
    expect(fixture.audit.record).toHaveBeenCalledWith(
      fixture.tx,
      expect.objectContaining({
        eventType: 'COMMUNITY_COMMENT_UNPINNED',
        targetId: COMMENT_ID,
        metadata: {
          postId: POST_ID,
          previousPinnedCommentId: COMMENT_ID,
        },
      }),
    )
  })

  it('does not unpin when the target comment is not the current pinned one', async () => {
    const fixture = createPinFixture({
      post: { id: POST_ID, authorUserId: AUTHOR_ID, pinnedCommentId: OTHER_COMMENT_ID },
    })

    await fixture.service.setCommentPinned(context, POST_ID, COMMENT_ID, false)

    expect(fixture.tx.communityPost.update).not.toHaveBeenCalled()
    expect(fixture.audit.record).not.toHaveBeenCalled()
  })

  it('clears the post pin when deleting the pinned comment tree', async () => {
    const fixture = createPinFixture()
    fixture.tx.communityPost.findUnique.mockResolvedValue({ pinnedCommentId: COMMENT_ID })
    fixture.tx.$queryRaw
      .mockResolvedValueOnce([])
      .mockResolvedValueOnce([])
      .mockResolvedValueOnce([{ id: COMMENT_ID }])

    await fixture.service.deleteComment(context, COMMENT_ID, false)

    expect(fixture.tx.communityPost.update).toHaveBeenCalledWith({
      where: { id: POST_ID },
      data: { pinnedCommentId: null },
    })
    expect(fixture.audit.record).toHaveBeenCalledWith(
      fixture.tx,
      expect.objectContaining({
        eventType: 'COMMUNITY_COMMENT_DELETED',
        metadata: {
          postId: POST_ID,
          affectedCount: 1,
          managed: false,
          clearedPinned: true,
        },
      }),
    )
  })

  it('keeps the post pin when deleting another comment tree', async () => {
    const fixture = createPinFixture()
    fixture.tx.communityPost.findUnique.mockResolvedValue({ pinnedCommentId: OTHER_COMMENT_ID })
    fixture.tx.$queryRaw
      .mockResolvedValueOnce([])
      .mockResolvedValueOnce([])
      .mockResolvedValueOnce([{ id: COMMENT_ID }])

    await fixture.service.deleteComment(context, COMMENT_ID, false)

    expect(fixture.tx.communityPost.update).not.toHaveBeenCalled()
    expect(fixture.audit.record).toHaveBeenCalledWith(
      fixture.tx,
      expect.objectContaining({
        eventType: 'COMMUNITY_COMMENT_DELETED',
        metadata: {
          postId: POST_ID,
          affectedCount: 1,
          managed: false,
          clearedPinned: false,
        },
      }),
    )
  })
})

describe('CommunityPostService pinned comment listing', () => {
  function listFixture(pinnedCommentId: string | null = COMMENT_ID) {
    const queryRaw = jest.fn<Promise<Array<{ id: string }>>, [Prisma.Sql]>()
    queryRaw.mockResolvedValue([
      { id: COMMENT_ID },
      { id: OTHER_COMMENT_ID },
    ])
    const prisma = {
      communityPost: {
        findFirst: jest.fn().mockResolvedValue({ id: POST_ID, pinnedCommentId }),
      },
      communityComment: {
        count: jest.fn().mockResolvedValue(2),
        findMany: jest.fn().mockImplementation(({ where }: { where: { id?: unknown } }) => Promise.resolve(
          where.id === undefined
            ? [commentRow(REPLY_ID, {
                parentCommentId: COMMENT_ID,
                rootCommentId: COMMENT_ID,
                depth: 1,
                content: '回复内容',
                parent: {
                  id: COMMENT_ID,
                  author: {
                    id: AUTHOR_ID,
                    displayName: '贴文作者',
                    profile: { avatarUrl: null },
                  },
                },
              })]
            : [commentRow(OTHER_COMMENT_ID, { createdAt: new Date('2026-12-01T09:00:00.000Z') }), commentRow(COMMENT_ID)],
        )),
      },
      $queryRaw: queryRaw,
    }
    const service = new CommunityPostService(
      prisma as never,
      { record: jest.fn() },
      {} as MediaAssetService,
      {} as MediaAssetRetentionService,
      { getPermissionCodesInTransaction: jest.fn() } as never,
    )
    return { prisma, service }
  }

  it('keeps the pinned root first and only marks the pinned root', async () => {
    const { service } = listFixture()

    const page = await service.listComments(OUTSIDER_ID, POST_ID, { page: 1, pageSize: 20, sort: 'hot' })

    expect(page.items.map(item => item.id)).toEqual([COMMENT_ID, OTHER_COMMENT_ID])
    expect(page.items.map(item => item.isPinned)).toEqual([true, false])
    expect(page.items[0]?.replies.map(reply => [reply.id, reply.isPinned])).toEqual([[REPLY_ID, false]])
  })

  it('applies the pinned ordering to both hot and time queries', async () => {
    const { prisma, service } = listFixture()

    await service.listComments(OUTSIDER_ID, POST_ID, { page: 1, pageSize: 20, sort: 'hot' })
    await service.listComments(OUTSIDER_ID, POST_ID, { page: 1, pageSize: 20, sort: 'time' })

    const firstSql = prisma.$queryRaw.mock.calls[0]?.[0]
    const secondSql = prisma.$queryRaw.mock.calls[1]?.[0]
    expect(firstSql?.strings.join('')).toContain('CASE WHEN comment.id = CAST(')
    expect(firstSql?.strings.join('')).toContain('COALESCE(reply_counts.reply_count, 0) DESC')
    expect(secondSql?.strings.join('')).toContain('CASE WHEN comment.id = CAST(')
    expect(secondSql?.strings.join('')).not.toContain('LEFT JOIN')
  })

  it('keeps normal ordering expressions when no comment is pinned', async () => {
    const { prisma, service } = listFixture(null)

    const page = await service.listComments(OUTSIDER_ID, POST_ID, { page: 1, pageSize: 20, sort: 'time' })

    expect(page.items.map(item => item.isPinned)).toEqual([false, false])
    const sql = prisma.$queryRaw.mock.calls[0]?.[0]?.strings.join('')
    expect(sql).toContain('ORDER BY NULL::int, comment.created_at ASC')
    expect(sql).not.toContain('ORDER BY 1')
  })
})
