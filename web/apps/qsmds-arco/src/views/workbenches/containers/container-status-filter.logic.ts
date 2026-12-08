import type { ContainerBindingFilter } from './binding-stats.logic'
import type { ContainerReconciliationFilter } from './reconciliation-stats.logic'

/**
 * 柜次列表顶部唯一的状态筛选：绑定三态与对账三态合成七个互斥页签。
 * 两个维度不能同时生效——选中任一维度会清空另一维度；计数只随搜索与仓库变化，
 * 这样点任何页签看到的数字都与切换后的列表总数一致。
 */
export type ContainerStatusFilter
  = | 'ALL'
    | 'BINDING_FULL'
    | 'BINDING_PARTIAL'
    | 'BINDING_NONE'
    | 'RECONCILIATION_NONE'
    | 'RECONCILIATION_PARTIAL'
    | 'RECONCILIATION_FULL'

export interface ContainerStatusFilterDefinition {
  readonly value: ContainerStatusFilter
  readonly labelKey: string
  /** 选中该页签时提交给接口的两个维度；恒有一个为 ALL。 */
  readonly bindingState: ContainerBindingFilter
  readonly reconciliationState: ContainerReconciliationFilter
}

/** 顺序固定：全部柜次、绑定三态、对账三态；标签复用各维度既有文案。 */
export const containerStatusFilterDefinitions: readonly ContainerStatusFilterDefinition[] = [
  { value: 'ALL', labelKey: 'containerPage.bindingFilterAll', bindingState: 'ALL', reconciliationState: 'ALL' },
  { value: 'BINDING_FULL', labelKey: 'containerPage.bindingAll', bindingState: 'FULL', reconciliationState: 'ALL' },
  { value: 'BINDING_PARTIAL', labelKey: 'containerPage.bindingPartial', bindingState: 'PARTIAL', reconciliationState: 'ALL' },
  { value: 'BINDING_NONE', labelKey: 'containerPage.bindingNone', bindingState: 'NONE', reconciliationState: 'ALL' },
  { value: 'RECONCILIATION_NONE', labelKey: 'slhBill.reconciliationStatus.PENDING', bindingState: 'ALL', reconciliationState: 'NONE' },
  { value: 'RECONCILIATION_PARTIAL', labelKey: 'slhBill.reconciliationStatus.PARTIAL', bindingState: 'ALL', reconciliationState: 'PARTIAL' },
  { value: 'RECONCILIATION_FULL', labelKey: 'slhBill.reconciliationStatus.COMPLETED', bindingState: 'ALL', reconciliationState: 'FULL' },
]

export function resolveContainerStatusFilter(value: string): ContainerStatusFilterDefinition | undefined {
  return containerStatusFilterDefinitions.find(item => item.value === value)
}

export interface ContainerStatusCountSource {
  readonly bindingCounts: readonly { readonly value: string, readonly count: number }[]
  readonly reconciliationCounts: readonly { readonly value: string, readonly count: number }[]
}

/**
 * 每个页签只取自己维度的计数；「全部柜次」取总数。
 * 服务端返回的两组计数都只保留搜索/仓库筛选，因此数字不随当前页签跳变。
 */
export function resolveContainerStatusCount(
  definition: ContainerStatusFilterDefinition,
  source: ContainerStatusCountSource,
): number {
  if (definition.value === 'ALL') {
    return source.bindingCounts.find(item => item.value === 'ALL')?.count
      ?? source.reconciliationCounts.find(item => item.value === 'ALL')?.count
      ?? 0
  }
  const counts = definition.bindingState === 'ALL' ? source.reconciliationCounts : source.bindingCounts
  const state = definition.bindingState === 'ALL' ? definition.reconciliationState : definition.bindingState
  return counts.find(item => item.value === state)?.count ?? 0
}
