import type { AxiosInstance } from 'axios'
import type {
  PurchaseReportBuyerOptionsDto,
  PurchaseReportOverviewDto,
  PurchaseReportsOverviewData,
} from '../generated/types.gen'
import api from '../index'

export type PurchaseReportOverviewQuery = NonNullable<PurchaseReportsOverviewData['query']>

/**
 * 采购报表 API 适配只负责传输契约。
 *
 * 数据范围、采购经办人可筛选能力由服务端按会话与 DataScope 校验；前端只传筛选参数，
 * 不自行推断或扩大可见范围。
 */
export function createPurchaseReportsApi(client: AxiosInstance) {
  return {
    overview: (query: PurchaseReportOverviewQuery, signal: AbortSignal) =>
      client.get<PurchaseReportOverviewDto>('purchase-reports/overview', {
        errorPresentation: 'local',
        params: query,
        signal,
      }),
    buyerOptions: (signal: AbortSignal) =>
      client.get<PurchaseReportBuyerOptionsDto>('purchase-reports/buyer-options', {
        errorPresentation: 'local',
        signal,
      }),
  }
}

export default createPurchaseReportsApi(api)
