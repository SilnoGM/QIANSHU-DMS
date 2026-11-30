import type { AxiosInstance } from 'axios'
import type {
  SalesPerformanceAdminTargetListDto,
  SalesPerformanceCurrentTargetsDto,
  SalesPerformanceLeaderboardDto,
  SalesPerformanceTargetAdminUpdateDto,
  SalesPerformanceTargetNoticeAckDto,
  SalesPerformanceTargetNoticeResponseDto,
  SalesPerformanceTargetSelfUpdateDto,
} from '../generated/types.gen'
import api from '../index'

/**
 * 首页业绩看板 API。
 *
 * 排行榜周期与目标周期都由服务端按上海自然日计算，前端只传枚举与金额；
 * 写请求不自动重试，避免目标被重复覆盖。
 */
export function createSalesPerformanceApi(client: AxiosInstance) {
  const read = (signal: AbortSignal) => ({ errorPresentation: 'local' as const, signal })
  const write = (signal: AbortSignal) => ({ ...read(signal), retry: false as const })

  return {
    currentTargets: (signal: AbortSignal) =>
      client.get<SalesPerformanceCurrentTargetsDto>('sales-performance/targets/current', read(signal)),
    updateSelf: (data: SalesPerformanceTargetSelfUpdateDto, signal: AbortSignal) =>
      client.put<SalesPerformanceCurrentTargetsDto>('sales-performance/targets/self', data, write(signal)),
    targetNotice: (signal: AbortSignal) =>
      client.get<SalesPerformanceTargetNoticeResponseDto>('sales-performance/targets/notice', read(signal)),
    acknowledgeTargetNotice: (data: SalesPerformanceTargetNoticeAckDto, signal: AbortSignal) =>
      client.post<void>('sales-performance/targets/notice/acknowledge', data, write(signal)),
    leaderboard: (period: 'MONTH' | 'YEAR', signal: AbortSignal) =>
      client.get<SalesPerformanceLeaderboardDto>('sales-performance/leaderboard', {
        ...read(signal),
        params: { period, limit: 12 },
      }),
    adminTargets: (
      params: { year: number, keyword?: string, page?: number, pageSize?: number },
      signal: AbortSignal,
    ) =>
      client.get<SalesPerformanceAdminTargetListDto>('sales-performance/targets', {
        ...read(signal),
        params,
      }),
    updateUserTargets: (
      userId: string,
      data: SalesPerformanceTargetAdminUpdateDto,
      signal: AbortSignal,
    ) =>
      client.put<void>(
        `sales-performance/targets/${encodeURIComponent(userId)}`,
        data,
        write(signal),
      ),
  }
}

export default createSalesPerformanceApi(api)
