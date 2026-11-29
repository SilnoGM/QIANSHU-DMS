import type { AxiosInstance } from 'axios'
import type {
  AnnouncementActiveListDto,
  AnnouncementAdminListDto,
  AnnouncementCreateDto,
  AnnouncementDto,
  AnnouncementUpdateDto,
} from '../generated/types.gen'
import api from '../index'

/**
 * 首页公告 API：active 登录即可读取，管理端接口由 announcements:manage 收敛。
 */
export function createAnnouncementsApi(client: AxiosInstance) {
  const read = (signal: AbortSignal) => ({ errorPresentation: 'local' as const, signal })
  const write = (signal: AbortSignal) => ({ ...read(signal), retry: false as const })

  return {
    active: (signal: AbortSignal) =>
      client.get<AnnouncementActiveListDto>('announcements/active', read(signal)),
    list: (signal: AbortSignal) =>
      client.get<AnnouncementAdminListDto>('announcements', read(signal)),
    create: (data: AnnouncementCreateDto, signal: AbortSignal) =>
      client.post<AnnouncementDto>('announcements', data, write(signal)),
    update: (id: string, data: AnnouncementUpdateDto, signal: AbortSignal) =>
      client.patch<AnnouncementDto>(`announcements/${encodeURIComponent(id)}`, data, write(signal)),
    remove: (id: string, signal: AbortSignal) =>
      client.delete<void>(`announcements/${encodeURIComponent(id)}`, {
        ...write(signal),
        data: {},
      }),
  }
}

export default createAnnouncementsApi(api)
