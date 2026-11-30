import type { AxiosInstance } from 'axios'
import type {
  CommunityAdminPostPageDto,
  CommunityPostCreateDto,
  CommunityPostDto,
  CommunityPostPageDto,
  CommunityPostStatusUpdateDto,
} from '../generated/types.gen'
import api from '../index'

/**
 * 社群帖子 API：发布与作者删除只要求登录；管理员列表与隐藏/恢复使用 community:manage。
 */
export function createCommunityApi(client: AxiosInstance) {
  const read = (signal: AbortSignal) => ({ errorPresentation: 'local' as const, signal })
  const write = (signal: AbortSignal) => ({ ...read(signal), retry: false as const })

  return {
    list: (
      params: { category?: 'EXPERIENCE' | 'DEAL_WIN' | 'TIPS', page?: number, pageSize?: number },
      signal: AbortSignal,
    ) =>
      client.get<CommunityPostPageDto>('community/posts', {
        ...read(signal),
        params,
      }),
    create: (data: CommunityPostCreateDto, signal: AbortSignal) =>
      client.post<CommunityPostDto>('community/posts', data, write(signal)),
    deleteOwn: (id: string, signal: AbortSignal) =>
      client.delete<void>(`community/posts/${encodeURIComponent(id)}`, {
        ...write(signal),
        data: {},
      }),
    adminList: (
      params: {
        status?: 'PUBLISHED' | 'HIDDEN' | 'DELETED'
        category?: 'EXPERIENCE' | 'DEAL_WIN' | 'TIPS'
        page?: number
        pageSize?: number
      },
      signal: AbortSignal,
    ) =>
      client.get<CommunityAdminPostPageDto>('community/manage/posts', {
        ...read(signal),
        params,
      }),
    updateStatus: (id: string, status: 'PUBLISHED' | 'HIDDEN', signal: AbortSignal) => {
      const data: CommunityPostStatusUpdateDto = { status }
      return client.patch<void>(
        `community/posts/${encodeURIComponent(id)}/status`,
        data,
        write(signal),
      )
    },
  }
}

export default createCommunityApi(api)
