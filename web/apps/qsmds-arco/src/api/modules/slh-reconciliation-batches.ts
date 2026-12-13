import type { AxiosInstance } from 'axios'
import type {
  SlhBillPageDto,
  SlhReconciliationAutoReconcileRequestDto,
  SlhReconciliationAutoReconcileResultDto,
  SlhReconciliationBatchCandidatesData,
  SlhReconciliationBatchCompleteDto,
  SlhReconciliationBatchCreateDto,
  SlhReconciliationBatchDetailDto,
  SlhReconciliationBatchesListData,
  SlhReconciliationBatchPageDto,
  SlhReconciliationBillOptionPageDto,
  SlhReconciliationBillOptionsData,
  SlhReconciliationIssueCancelDto,
  SlhReconciliationIssueCreateDto,
  SlhReconciliationIssuePageDto,
  SlhReconciliationIssuesListData,
  SlhReconciliationIssueSummaryDto,
  SlhReconciliationLoadingItemFixDto,
  SlhReconciliationLoadingItemFixResultDto,
  SlhReconciliationPostReconciledRequestDto,
  SlhReconciliationPostReconciledResultDto,
  SlhReconciliationReconcilableCountsDto,
  SlhReconciliationReconcilableCountsRequestDto,
  SlhReconciliationRevertResultDto,
  SlhReconciliationSalesAmountAdjustDto,
  SlhReconciliationSalesAmountResultDto,
  SlhReconciliationSettlementCreateDto,
  SlhReconciliationSettlementDto,
  SlhReconciliationSettlementListDto,
} from '../generated/types.gen'
import api from '../index'

export type SlhReconciliationBatchListQuery = NonNullable<SlhReconciliationBatchesListData['query']>
export type SlhReconciliationBatchCandidateQuery = NonNullable<SlhReconciliationBatchCandidatesData['query']>
export type SlhReconciliationBillOptionQuery = NonNullable<SlhReconciliationBillOptionsData['query']>
export type SlhReconciliationIssueListQuery = NonNullable<SlhReconciliationIssuesListData['query']>

const path = (id: string) => `slh-reconciliation-batches/${encodeURIComponent(id)}`
const linePath = (id: string, batchLineId: string) => `${path(id)}/lines/${encodeURIComponent(batchLineId)}`
const read = (signal: AbortSignal) => ({ signal, errorPresentation: 'local' as const })
const write = (signal: AbortSignal) => ({ ...read(signal), retry: false as const })

export function createSlhReconciliationBatchesApi(client: AxiosInstance) {
  return {
    list: (query: SlhReconciliationBatchListQuery, signal: AbortSignal) => client.get<SlhReconciliationBatchPageDto>('slh-reconciliation-batches', { ...read(signal), params: query }),
    candidates: (query: SlhReconciliationBatchCandidateQuery, signal: AbortSignal) => client.get<SlhBillPageDto>('slh-reconciliation-batches/candidates', { ...read(signal), params: query }),
    // 可选/不可选两组账单：group 选择返回哪一组，计数始终同时给出。
    selectableBills: (query: SlhReconciliationBillOptionQuery, signal: AbortSignal) => client.get<SlhReconciliationBillOptionPageDto>('slh-reconciliation-batches/selectable-bills', { ...read(signal), params: query }),
    // 批量算「当前可核对」是只读查询，但用 POST 传账单标识：不进 URL，也就不进日志与历史记录。
    reconcilableCounts: (data: SlhReconciliationReconcilableCountsRequestDto, signal: AbortSignal) => client.post<SlhReconciliationReconcilableCountsDto>('slh-reconciliation-batches/reconcilable-counts', data, write(signal)),
    // 创建会消耗批次编号，重复提交必须命中同一批次：携带幂等键且禁用自动重试。
    create: (data: SlhReconciliationBatchCreateDto, key: string, signal: AbortSignal) => client.post<SlhReconciliationBatchDetailDto>('slh-reconciliation-batches', data, { ...write(signal), headers: { 'Idempotency-Key': key } }),
    get: (id: string, signal: AbortSignal) => client.get<SlhReconciliationBatchDetailDto>(path(id), read(signal)),
    complete: (id: string, data: SlhReconciliationBatchCompleteDto, signal: AbortSignal) => client.post<SlhReconciliationBatchDetailDto>(`${path(id)}/complete`, data, write(signal)),
    // 确认结算：同样携带幂等键，双击或网络重试只会恢复同一条结算记录。
    settle: (id: string, data: SlhReconciliationSettlementCreateDto, key: string, signal: AbortSignal) => client.post<SlhReconciliationSettlementDto>(`${path(id)}/settlements`, data, { ...write(signal), headers: { 'Idempotency-Key': key } }),
    // 自动对账：dryRun 预检；执行按订单组整组写结算，只核对不完成批次。
    autoReconcile: (id: string, data: SlhReconciliationAutoReconcileRequestDto, signal: AbortSignal) => client.post<SlhReconciliationAutoReconcileResultDto>(`${path(id)}/auto-reconcile`, data, write(signal)),
    // 入账已核对项：按订单组提前入账并回填 COD；全入账时自动完成批次。
    postReconciled: (id: string, data: SlhReconciliationPostReconciledRequestDto, signal: AbortSignal) => client.post<SlhReconciliationPostReconciledResultDto>(`${path(id)}/post-reconciled`, data, write(signal)),
    // 核对记录：按批次成员行取历史（同一行最多一条有效），最新的在最前。
    settlements: (id: string, batchLineId: string, signal: AbortSignal) => client.get<SlhReconciliationSettlementListDto>(`${path(id)}/settlements`, { ...read(signal), params: { batchLineId } }),
    // 撤销本行核对：作废有效结算并清批次行/账单行留痕。
    revertLine: (id: string, batchLineId: string, signal: AbortSignal) => client.post<SlhReconciliationRevertResultDto>(`${linePath(id, batchLineId)}/revert`, {}, write(signal)),
    // 修正装柜：只改代收货款与收货人，携带装柜行版本号防覆盖。
    fixLoadingItem: (id: string, batchLineId: string, data: SlhReconciliationLoadingItemFixDto, signal: AbortSignal) => client.post<SlhReconciliationLoadingItemFixResultDto>(`${linePath(id, batchLineId)}/fix-loading-item`, data, write(signal)),
    // 修正销售金额：目标总额由服务端重算，客户端提交逐行单价与定金/尾款拆分。
    adjustSalesAmount: (id: string, batchLineId: string, data: SlhReconciliationSalesAmountAdjustDto, signal: AbortSignal) => client.post<SlhReconciliationSalesAmountResultDto>(`${linePath(id, batchLineId)}/adjust-sales-amount`, data, write(signal)),
    // 挂起问题单：携带幂等键，双击或网络重试恢复同一条 OPEN 记录。
    holdIssue: (id: string, batchLineId: string, data: SlhReconciliationIssueCreateDto, key: string, signal: AbortSignal) => client.post<SlhReconciliationIssueSummaryDto>(`${linePath(id, batchLineId)}/issues`, data, { ...write(signal), headers: { 'Idempotency-Key': key } }),
    cancelIssue: (id: string, batchLineId: string, issueId: string, data: SlhReconciliationIssueCancelDto, signal: AbortSignal) => client.post<SlhReconciliationIssueSummaryDto>(`${linePath(id, batchLineId)}/issues/${encodeURIComponent(issueId)}/cancel`, data, write(signal)),
    // 问题单列表：跨批次跟踪挂起与已解决记录。
    issues: (query: SlhReconciliationIssueListQuery, signal: AbortSignal) => client.get<SlhReconciliationIssuePageDto>('slh-reconciliation-issues', { ...read(signal), params: query }),
  }
}

export default createSlhReconciliationBatchesApi(api)
