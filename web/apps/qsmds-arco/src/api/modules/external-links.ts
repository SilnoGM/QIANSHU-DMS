import type { AxiosInstance } from 'axios'
import type {
  ExternalLinkActiveListDto,
  ExternalLinkAdminListDto,
  ExternalLinkCreateDto,
  ExternalLinkDto,
  ExternalLinkUpdateDto,
} from '../generated/types.gen'
import api from '../index'

/**
 * 首页常用外链 API：active 登录即可读取，管理端接口由 external-links:manage 收敛。
 */
export function createExternalLinksApi(client: AxiosInstance) {
  const read = (signal: AbortSignal) => ({ errorPresentation: 'local' as const, signal })
  const write = (signal: AbortSignal) => ({ ...read(signal), retry: false as const })

  return {
    active: (signal: AbortSignal) =>
      client.get<ExternalLinkActiveListDto>('external-links/active', read(signal)),
    list: (signal: AbortSignal) =>
      client.get<ExternalLinkAdminListDto>('external-links', read(signal)),
    create: (data: ExternalLinkCreateDto, signal: AbortSignal) =>
      client.post<ExternalLinkDto>('external-links', data, write(signal)),
    update: (id: string, data: ExternalLinkUpdateDto, signal: AbortSignal) =>
      client.patch<ExternalLinkDto>(`external-links/${encodeURIComponent(id)}`, data, write(signal)),
    remove: (id: string, signal: AbortSignal) =>
      client.delete<void>(`external-links/${encodeURIComponent(id)}`, {
        ...write(signal),
        data: {},
      }),
  }
}

export default createExternalLinksApi(api)
