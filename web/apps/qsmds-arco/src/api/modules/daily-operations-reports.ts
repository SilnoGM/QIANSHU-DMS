import type { AxiosInstance } from 'axios'
import type {
  DailyOperationsReportIssuerOptionsDto,
  DailyOperationsReportOverviewDto,
  DailyOperationsReportsOverviewData,
} from '../generated/types.gen'
import api from '../index'

export type DailyOperationsReportOverviewQuery = NonNullable<DailyOperationsReportsOverviewData['query']>

/**
 * 日常运营报表 API 适配只负责传输契约。
 *
 * 数据范围与分类可见性由服务端按会话、DataScope 与业务读取权限裁剪；
 * 前端只传筛选参数，不自行推断或扩大可见范围。
 */
export function createDailyOperationsReportsApi(client: AxiosInstance) {
  return {
    overview: (query: DailyOperationsReportOverviewQuery, signal: AbortSignal) =>
      client.get<DailyOperationsReportOverviewDto>('daily-operations-reports/overview', {
        errorPresentation: 'local',
        params: query,
        signal,
      }),
    issuerOptions: (signal: AbortSignal) =>
      client.get<DailyOperationsReportIssuerOptionsDto>('daily-operations-reports/issuer-options', {
        errorPresentation: 'local',
        signal,
      }),
  }
}

export default createDailyOperationsReportsApi(api)
