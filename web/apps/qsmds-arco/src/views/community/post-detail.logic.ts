/**
 * 详情页只有“公开接口明确返回贴文不存在”时才回退到管理员接口。
 *
 * 请求层抛出的错误是归一化后的 ApiClientError（{ kind: 'http', status, body }），
 * 不是 ApiError 本身；直接对 error 调用 isApiError 会永远失败，导致管理员在隐藏后
 * 被挡在详情页外、无法恢复贴文。
 */
export function isCommunityPostNotFoundFailure(error: unknown): boolean {
  if (typeof error !== 'object' || error === null) {
    return false
  }
  if (!('kind' in error) || error.kind !== 'http') {
    return false
  }
  if (!('body' in error) || typeof error.body !== 'object' || error.body === null) {
    return false
  }
  return 'code' in error.body && error.body.code === 'COMMUNITY_POST_NOT_FOUND'
}

/**
 * 评论区置顶入口只对根评论开放，并由贴文作者或管理员操作。
 * 与后端权限和根评论校验保持一致，避免把不可置顶的回复按钮展示给用户。
 */
export function canPinCommunityComment(input: {
  readonly depth: number
  readonly isPostOwn: boolean
  readonly canManage: boolean
}): boolean {
  return input.depth === 0 && (input.isPostOwn || input.canManage)
}
