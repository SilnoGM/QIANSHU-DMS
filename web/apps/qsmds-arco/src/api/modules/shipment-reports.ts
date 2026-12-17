import type { AxiosInstance } from 'axios'
import type {
  ShipmentReportIssuerOptionsDto,
  ShipmentReportOverviewDto,
  ShipmentReportsOverviewData,
} from '../generated/types.gen'
import api from '../index'

export type ShipmentReportOverviewQuery = NonNullable<ShipmentReportsOverviewData['query']>

/**
 * 货件仓运报表 API 适配只负责传输契约。
 *
 * 数据范围、运营筛选能力由服务端按会话与 DataScope 校验；前端只传筛选参数，
 * 不自行推断或扩大可见范围。
 */
export function createShipmentReportsApi(client: AxiosInstance) {
  return {
    overview: (query: ShipmentReportOverviewQuery, signal: AbortSignal) =>
      client.get<ShipmentReportOverviewDto>('shipment-reports/overview', {
        errorPresentation: 'local',
        params: query,
        signal,
      }),
    issuerOptions: (signal: AbortSignal) =>
      client.get<ShipmentReportIssuerOptionsDto>('shipment-reports/issuer-options', {
        errorPresentation: 'local',
        signal,
      }),
  }
}

export default createShipmentReportsApi(api)
