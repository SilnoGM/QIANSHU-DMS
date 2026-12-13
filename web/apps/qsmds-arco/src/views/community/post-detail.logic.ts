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
