import type { AxiosInstance } from 'axios'
import type {
  CommunityAdminPostDto,
  CommunityAdminPostPageDto,
  CommunityCommentCreateDto,
  CommunityCommentDto,
  CommunityCommentPageDto,
  CommunityLikeResultDto,
  CommunityPostCreateDto,
  CommunityPostDto,
  CommunityPostImageUploadDto,
  CommunityPostNeighborsDto,
  CommunityPostPageDto,
  CommunityPostStatusUpdateDto,
  CommunityPostUpdateDto,
  CommunityRelatedPostListDto,
  CommunityViewResultDto,
} from '../generated/types.gen'
import api from '../index'

type CommunityCategory = CommunityPostDto['category']
type CommunityCommentSort = 'time' | 'hot'

/**
 * 社群帖子 API：发布与作者删除只要求登录；管理员列表与隐藏/恢复使用 community:manage。
 */
export function createCommunityApi(client: AxiosInstance) {
  const read = (signal: AbortSignal) => ({ errorPresentation: 'local' as const, signal })
  const write = (signal: AbortSignal) => ({ ...read(signal), retry: false as const })

  return {
    list: (
      params: { category?: CommunityCategory, featured?: boolean, page?: number, pageSize?: number },
      signal: AbortSignal,
    ) =>
      client.get<CommunityPostPageDto>('community/posts', {
        ...read(signal),
        params,
      }),
    create: (data: CommunityPostCreateDto, signal: AbortSignal) =>
      client.post<CommunityPostDto>('community/posts', data, write(signal)),
    uploadImage: (file: File, signal: AbortSignal) => {
      const data = new FormData()
      data.append('mediaType', 'IMAGE')
      data.append('file', file)
      return client.post<CommunityPostImageUploadDto>('community/post-images', data, write(signal))
    },
    get: (id: string, signal: AbortSignal) =>
      client.get<CommunityPostDto>(`community/posts/${encodeURIComponent(id)}`, read(signal)),
    getManaged: (id: string, signal: AbortSignal) =>
      client.get<CommunityAdminPostDto>(`community/manage/posts/${encodeURIComponent(id)}`, read(signal)),
    update: (id: string, data: CommunityPostUpdateDto, signal: AbortSignal) =>
      client.patch<CommunityPostDto>(`community/posts/${encodeURIComponent(id)}`, data, write(signal)),
    like: (id: string, signal: AbortSignal) =>
      client.put<CommunityLikeResultDto>(`community/posts/${encodeURIComponent(id)}/like`, {}, write(signal)),
    unlike: (id: string, signal: AbortSignal) =>
      client.delete<CommunityLikeResultDto>(`community/posts/${encodeURIComponent(id)}/like`, {
        ...write(signal),
        data: {},
      }),
    recordView: (id: string, signal: AbortSignal) =>
      client.post<CommunityViewResultDto>(`community/posts/${encodeURIComponent(id)}/views`, {}, write(signal)),
    related: (id: string, signal: AbortSignal) =>
      client.get<CommunityRelatedPostListDto>(`community/posts/${encodeURIComponent(id)}/related`, read(signal)),
    neighbors: (id: string, category: CommunityCategory | undefined, signal: AbortSignal) =>
      client.get<CommunityPostNeighborsDto>(`community/posts/${encodeURIComponent(id)}/neighbors`, {
        ...read(signal),
        params: category === undefined ? undefined : { category },
      }),
    comments: (id: string, page: number, pageSize: number, sort: CommunityCommentSort, signal: AbortSignal) =>
      client.get<CommunityCommentPageDto>(`community/posts/${encodeURIComponent(id)}/comments`, {
        ...read(signal),
        params: { page, pageSize, sort },
      }),
    createComment: (id: string, data: CommunityCommentCreateDto, signal: AbortSignal) =>
      client.post<CommunityCommentDto>(`community/posts/${encodeURIComponent(id)}/comments`, data, write(signal)),
    pinComment: (postId: string, commentId: string, signal: AbortSignal) =>
      client.put<void>(
        `community/posts/${encodeURIComponent(postId)}/comments/${encodeURIComponent(commentId)}/pin`,
        {},
        write(signal),
      ),
    unpinComment: (postId: string, commentId: string, signal: AbortSignal) =>
      client.delete<void>(
        `community/posts/${encodeURIComponent(postId)}/comments/${encodeURIComponent(commentId)}/pin`,
        {
          ...write(signal),
          data: {},
        },
      ),
    deleteComment: (id: string, signal: AbortSignal) =>
      client.delete<void>(`community/comments/${encodeURIComponent(id)}`, {
        ...write(signal),
        data: {},
      }),
    deleteManagedComment: (id: string, signal: AbortSignal) =>
      client.delete<void>(`community/manage/comments/${encodeURIComponent(id)}`, {
        ...write(signal),
        data: {},
      }),
    deleteOwn: (id: string, signal: AbortSignal) =>
      client.delete<void>(`community/posts/${encodeURIComponent(id)}`, {
        ...write(signal),
        data: {},
      }),
    adminList: (
      params: {
        status?: 'PUBLISHED' | 'HIDDEN' | 'DELETED'
        category?: CommunityCategory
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
    setFeatured: (id: string, featured: boolean, signal: AbortSignal) =>
      client.patch<void>(
        `community/manage/posts/${encodeURIComponent(id)}/featured`,
        { featured },
        write(signal),
      ),
  }
}

export default createCommunityApi(api)
