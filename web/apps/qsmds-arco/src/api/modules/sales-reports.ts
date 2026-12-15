import type { AxiosInstance } from 'axios'
import type {
  SalesReportIssuerOptionsDto,
  SalesReportOverviewDto,
  SalesReportsOverviewData,
} from '../generated/types.gen'
import api from '../index'

export type SalesReportOverviewQuery = NonNullable<SalesReportsOverviewData['query']>

/**
 * 销售报表 API 适配只负责传输契约。
 *
 * 数据范围与可切换视图能力由服务端按会话与 DataScope 校验；前端只传筛选参数，
 * 不自行推断或扩大可见范围。
 */
export function createSalesReportsApi(client: AxiosInstance) {
  return {
    overview: (query: SalesReportOverviewQuery, signal: AbortSignal) =>
      client.get<SalesReportOverviewDto>('sales-reports/overview', {
        errorPresentation: 'local',
        params: query,
        signal,
      }),
    issuerOptions: (signal: AbortSignal) =>
      client.get<SalesReportIssuerOptionsDto>('sales-reports/issuer-options', {
        errorPresentation: 'local',
        signal,
      }),
  }
}

export default createSalesReportsApi(api)
