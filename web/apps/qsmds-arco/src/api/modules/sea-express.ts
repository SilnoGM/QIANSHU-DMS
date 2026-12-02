import type { AxiosInstance } from 'axios'
import type {
  DispatchSeaExpressDto,
  SeaExpressBillImportResultDto,
  SeaExpressLinkRowDto,
  SeaExpressListRowsData,
  SeaExpressReverseDto,
  SeaExpressRowDto,
  SeaExpressRowPageDto,
  SeaExpressRowUpdateDto,
  SeaExpressSettleDto,
  SeaExpressSettleResultDto,
  SeaExpressShipmentCandidateDto,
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
    importBill: (vendor: SeaExpressVendorPath, file: File, signal: AbortSignal) => {
      const form = new FormData()
      form.append('file', file)
      return client.post<SeaExpressBillImportResultDto>(`${vendorPath(vendor)}/bill-import`, form, write(signal))
    },
    updateRow: (vendor: SeaExpressVendorPath, id: string, data: SeaExpressRowUpdateDto, signal: AbortSignal) =>
      client.patch<SeaExpressRowDto>(rowPath(vendor, id), data, write(signal)),
    linkRow: (vendor: SeaExpressVendorPath, id: string, data: SeaExpressLinkRowDto, signal: AbortSignal) =>
      client.post<SeaExpressRowDto>(`${rowPath(vendor, id)}/link`, data, write(signal)),
    settle: (vendor: SeaExpressVendorPath, id: string, data: SeaExpressSettleDto, signal: AbortSignal) =>
      client.post<SeaExpressSettleResultDto>(`${rowPath(vendor, id)}/settle`, data, write(signal)),
    reverseSettlement: (vendor: SeaExpressVendorPath, id: string, data: SeaExpressReverseDto, signal: AbortSignal) =>
      client.post<SeaExpressRowDto>(`${rowPath(vendor, id)}/settle-reverse`, data, write(signal)),
    shipmentCandidates: (keyword: string, signal: AbortSignal) =>
      client.get<SeaExpressShipmentCandidateDto[]>('sea-express/shipment-candidates', { ...read(signal), params: { keyword } }),
  }
}

export default createSeaExpressApi(api)
