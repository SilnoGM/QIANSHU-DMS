import type { AxiosInstance } from 'axios'
import type {
  OrderProfitReportIssuerOptionsDto,
  OrderProfitReportOrderPageDto,
  OrderProfitReportOverviewDto,
  OrderProfitReportsOrdersData,
  OrderProfitReportsOverviewData,
} from '../generated/types.gen'
import api from '../index'

export type OrderProfitReportOverviewQuery = NonNullable<OrderProfitReportsOverviewData['query']>
export type OrderProfitReportOrderListQuery = NonNullable<OrderProfitReportsOrdersData['query']>

/**
 * 订单利润报表 API 适配只负责传输契约。
 *
 * 数据范围、运营筛选能力与口径计算全部由服务端校验与计算；前端仅传筛选、
 * 排序与分页参数，不自行扩大可见范围或重新计算利润。
 */
export function createOrderProfitReportsApi(client: AxiosInstance) {
  return {
    overview: (query: OrderProfitReportOverviewQuery, signal: AbortSignal) =>
      client.get<OrderProfitReportOverviewDto>('order-profit-reports/overview', {
        errorPresentation: 'local',
        params: query,
        signal,
      }),
    orders: (query: OrderProfitReportOrderListQuery, signal: AbortSignal) =>
      client.get<OrderProfitReportOrderPageDto>('order-profit-reports/orders', {
        errorPresentation: 'local',
        params: query,
        signal,
      }),
    issuerOptions: (signal: AbortSignal) =>
      client.get<OrderProfitReportIssuerOptionsDto>('order-profit-reports/issuer-options', {
        errorPresentation: 'local',
        signal,
      }),
  }
}

export default createOrderProfitReportsApi(api)
