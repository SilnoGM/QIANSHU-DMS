import type { AxiosInstance } from 'axios'
import type {
  TechnicianCreateDto,
  TechnicianDto,
  TechnicianImageUploadDto,
  TechnicianListDto,
  TechnicianUpdateDto,
} from '../generated/types.gen'
import api from '../index'

/**
 * 首页师傅名录 API：列表登录即可读取；新增/修改/删除由 technicians:manage-own 收敛，
 * 服务端再按 createdByUserId 与 technicians:manage-all 判定跨用户维护边界。
 */
export function createTechniciansApi(client: AxiosInstance) {
  const read = (signal: AbortSignal) => ({ errorPresentation: 'local' as const, signal })
  const write = (signal: AbortSignal) => ({ ...read(signal), retry: false as const })

  return {
    list: (kind: TechnicianDto['kind'], signal: AbortSignal) =>
      client.get<TechnicianListDto>('technicians', {
        ...read(signal),
        params: { kind },
      }),
    create: (data: TechnicianCreateDto, signal: AbortSignal) =>
      client.post<TechnicianDto>('technicians', data, write(signal)),
    update: (id: string, data: TechnicianUpdateDto, signal: AbortSignal) =>
      client.patch<TechnicianDto>(`technicians/${encodeURIComponent(id)}`, data, write(signal)),
    remove: (id: string, signal: AbortSignal) =>
      client.delete<void>(`technicians/${encodeURIComponent(id)}`, {
        ...write(signal),
        data: {},
      }),
    uploadImage: (file: File, signal: AbortSignal) => {
      const body = new FormData()
      body.append('mediaType', 'IMAGE')
      body.append('file', file, file.name)
      return client.post<TechnicianImageUploadDto>('technicians/image-uploads', body, write(signal))
    },
    imageContentBlob: (id: string, signal: AbortSignal) =>
      client.get<Blob>(`technicians/${encodeURIComponent(id)}/image-content`, {
        ...read(signal),
        responseType: 'blob',
      }),
  }
}

export default createTechniciansApi(api)
