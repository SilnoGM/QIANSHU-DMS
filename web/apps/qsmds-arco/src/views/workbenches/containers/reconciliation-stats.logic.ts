import { containerStatsTagByState, containerStatsToneByState } from './binding-stats.logic'

/**
 * 柜次列表「对账统计」的展示判定：按装柜明细行计，口径是「批次完成才算已对账」。
 * 空柜并入未对账——三态必须互斥且并集为全部柜次，否则筛选会漏柜次。
 * 颜色与绑定统计共用同一组口径，标签文案直接复用账单域的三态文案。
 */
export type ContainerReconciliationState = 'ALL' | 'PARTIAL' | 'NONE'

/**
 * 列表页签的取值与展示态同名但含义不同：`ALL` 是「全部柜次」，`FULL` 才是完全对账。
 * 与 binding-stats.logic 的筛选类型同一写法，取值必须与接口 DTO 一致。
 */
export type ContainerReconciliationFilter = 'ALL' | 'FULL' | 'PARTIAL' | 'NONE'

export interface ContainerReconciliationFilterDefinition {
  readonly value: ContainerReconciliationFilter
  readonly labelKey: string
}

/** 页签顺序与文案；三态标签复用账单管理页的同名文案，不另造一套叫法。 */
export const containerReconciliationFilterDefinitions: readonly ContainerReconciliationFilterDefinition[] = [
  { value: 'ALL', labelKey: 'slhBill.reconciliationStatus.all' },
  { value: 'NONE', labelKey: 'slhBill.reconciliationStatus.PENDING' },
  { value: 'PARTIAL', labelKey: 'slhBill.reconciliationStatus.PARTIAL' },
  { value: 'FULL', labelKey: 'slhBill.reconciliationStatus.COMPLETED' },
]

export interface ContainerReconciliationStats {
  readonly state: ContainerReconciliationState
  readonly reconciled: number
  readonly total: number
  readonly labelKey: string
  readonly toneClass: string
  readonly tagClass: string
}

const labelByState: Record<ContainerReconciliationState, string> = {
  ALL: 'slhBill.reconciliationStatus.COMPLETED',
  PARTIAL: 'slhBill.reconciliationStatus.PARTIAL',
  NONE: 'slhBill.reconciliationStatus.PENDING',
}

function count(value: number): number {
  return Number.isFinite(value) && value > 0 ? Math.floor(value) : 0
}

export function resolveContainerReconciliationStats(reconciledItemCount: number, itemCount: number): ContainerReconciliationStats {
  const total = count(itemCount)
  // 已对账行数不允许超过总行数；服务端两者同源，这里只兜住未来口径变化时的错位展示。
  const reconciled = Math.min(count(reconciledItemCount), total)
  // 空柜没有可对账的行，与「没有任何已对账行」一起归入未对账。
  const state: ContainerReconciliationState = total === 0 || reconciled === 0 ? 'NONE' : reconciled === total ? 'ALL' : 'PARTIAL'
  return {
    state,
    reconciled,
    total,
    labelKey: labelByState[state],
    toneClass: containerStatsToneByState[state],
    tagClass: containerStatsTagByState[state],
  }
}

/**
 * 已对账行浅绿底：与账单明细「有差异标黄」同一写法，含固定列与深色模式。
 * 只在桌面表格生效；移动端卡片由表格组件写死背景，本期不染色。
 */
export const CONTAINER_RECONCILED_ROW_CLASS = '[&>td]:bg-emerald-50 dark:[&>td]:bg-emerald-500/10 [&>td[data-pinned]]:bg-emerald-50! dark:[&>td[data-pinned]]:bg-emerald-500/10!'
