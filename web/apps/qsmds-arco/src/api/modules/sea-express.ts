import type { AxiosInstance } from 'axios'
import type {
  DispatchSeaExpressDto,
  SeaExpressListRowsData,
  SeaExpressRowDto,
  SeaExpressRowPageDto,
  VoidSeaExpressDto,
} from '../generated/types.gen'
import api from '../index'

export type SeaExpressVendorPath = 'slh' | 'youji'
export type SeaExpressListQuery = NonNullable<SeaExpressListRowsData['query']>

const read = (signal: AbortSignal) => ({ signal, errorPresentation: 'local' as const })
const write = (signal: AbortSignal) => ({ ...read(signal), retry: false as const })
const vendorPath = (vendor: SeaExpressVendorPath) => `sea-express/${vendor}`
const rowPath = (vendor: SeaExpressVendorPath, id: string) => `${vendorPath(vendor)}/rows/${encodeURIComponent(id)}`

export function createSeaExpressApi(client: AxiosInstance) {
  return {
    list: (vendor: SeaExpressVendorPath, query: SeaExpressListQuery, signal: AbortSignal) =>
      client.get<SeaExpressRowPageDto>(`${vendorPath(vendor)}/rows`, { ...read(signal), params: query }),
    get: (vendor: SeaExpressVendorPath, id: string, signal: AbortSignal) =>
      client.get<SeaExpressRowDto>(rowPath(vendor, id), read(signal)),
    dispatch: (data: DispatchSeaExpressDto, signal: AbortSignal) =>
      client.post<SeaExpressRowDto>('sea-express/dispatch', data, write(signal)),
    voidRow: (vendor: SeaExpressVendorPath, id: string, data: VoidSeaExpressDto, signal: AbortSignal) =>
      client.post<SeaExpressRowDto>(`${rowPath(vendor, id)}/void`, data, write(signal)),
  }
}

export default createSeaExpressApi(api)
