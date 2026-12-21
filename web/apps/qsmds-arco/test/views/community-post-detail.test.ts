import assert from 'node:assert/strict'
// eslint-disable-next-line test/no-import-node-test -- 详情页管理员回退判定使用 Node.js 内置 runner 验证。
import test from 'node:test'
import {
  canPinCommunityComment,
  isCommunityPostNotFoundFailure,
} from '../../src/views/community/post-detail.logic'

test('识别归一化后的 404 贴文不存在错误', () => {
  assert.equal(
    isCommunityPostNotFoundFailure({
      kind: 'http',
      status: 404,
      body: {
        code: 'COMMUNITY_POST_NOT_FOUND',
        message: '帖子不存在',
        requestId: 'req_test',
      },
    }),
    true,
  )
})

test('其他业务错误不触发管理员回退', () => {
  assert.equal(
    isCommunityPostNotFoundFailure({
      kind: 'http',
      status: 403,
      body: {
        code: 'FORBIDDEN',
        message: '没有权限',
        requestId: 'req_test',
      },
    }),
    false,
  )
})

test('原始 ApiError 形状不是归一化请求错误，不触发回退', () => {
  assert.equal(
    isCommunityPostNotFoundFailure({
      code: 'COMMUNITY_POST_NOT_FOUND',
      message: '帖子不存在',
      requestId: 'req_test',
    }),
    false,
  )
})

test('网络错误与不可解析错误不触发回退', () => {
  assert.equal(
    isCommunityPostNotFoundFailure({ kind: 'network', code: 'NETWORK_ERROR', message: '网络连接失败' }),
    false,
  )
  assert.equal(
    isCommunityPostNotFoundFailure({ kind: 'http-unparseable', status: 502, message: '无法识别' }),
    false,
  )
})

test('不支持的错误值安全返回 false', () => {
  assert.equal(isCommunityPostNotFoundFailure(undefined), false)
  assert.equal(isCommunityPostNotFoundFailure(null), false)
  assert.equal(isCommunityPostNotFoundFailure('COMMUNITY_POST_NOT_FOUND'), false)
})

test('只有贴文作者或管理员可以置顶根评论', () => {
  assert.equal(canPinCommunityComment({ depth: 0, isPostOwn: true, canManage: false }), true)
  assert.equal(canPinCommunityComment({ depth: 0, isPostOwn: false, canManage: true }), true)
  assert.equal(canPinCommunityComment({ depth: 0, isPostOwn: false, canManage: false }), false)
})

test('回复评论不能置顶，作者和管理员都不显示置顶入口', () => {
  assert.equal(canPinCommunityComment({ depth: 1, isPostOwn: true, canManage: false }), false)
  assert.equal(canPinCommunityComment({ depth: 1, isPostOwn: false, canManage: true }), false)
  assert.equal(canPinCommunityComment({ depth: 5, isPostOwn: true, canManage: true }), false)
})
