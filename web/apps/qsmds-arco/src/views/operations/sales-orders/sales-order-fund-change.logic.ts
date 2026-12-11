import type {
  SalesOrderFundChangeItemDto,
  SalesOrderFundChangePageDto,
} from '@/api/generated/types.gen'

/** 资金账户变更页签的纯展示口径：标签、筛选与提示文案。 */

export type FundChangeCategory = SalesOrderFundChangeItemDto['category']
export type FundChangeCategoryFilter = 'ALL' | FundChangeCategory
export type FundChangeDirectionFilter = 'ALL' | 'IN' | 'OUT'
export type FundChangeSourceRole = SalesOrderFundChangeItemDto['sourceRole']
export type FundChangeAccountSummary = SalesOrderFundChangeItemDto['accountSummary']

const CATEGORY_LABELS: Readonly<Record<FundChangeCategory, string>> = {
  RECEIPT: '收款',
  PURCHASE: '采购',
  PACKAGING: '包装木架',
  STORAGE: '寄仓调货',
  SLH_SETTLEMENT: '海运结算',
  SEA_EXPRESS: '海快结算',
  OTHER: '其他',
}

const SOURCE_ROLE_LABELS: Readonly<Record<FundChangeSourceRole, string>> = {
  CURRENT_ORDER: '现单',
  ORIGIN_ORDER: '原单分摊',
  COMPANY: '公司承担',
  GENERAL: '一般',
}

const ACCOUNT_SUMMARY_LABELS: Readonly<Record<FundChangeAccountSummary, string>> = {
  CURRENT_ISSUER: '本单出单人',
  COMPANY_ONLY: '公司账户',
  CURRENT_AND_COMPANY: '本单出单人 + 公司',
  OTHER_ACCOUNT: '其他运营账户',
}

const REVERSAL_LABELS: Readonly<Record<SalesOrderFundChangeItemDto['reversalStatus'], string | null>> = {
  NONE: null,
  REVERSED: '已冲正',
  REVERSAL: '冲正记录',
}

export function describeFundChangeCategory(value: FundChangeCategory): string {
  return CATEGORY_LABELS[value] ?? value
}

export function describeFundChangeSourceRole(value: FundChangeSourceRole): string {
  return SOURCE_ROLE_LABELS[value] ?? value
}

export function describeFundChangeAccountSummary(value: FundChangeAccountSummary): string {
  return ACCOUNT_SUMMARY_LABELS[value] ?? value
}

export function describeFundChangeDirection(value: SalesOrderFundChangeItemDto['direction']): string {
  return value === 'IN' ? '入账' : value === 'OUT' ? '出账' : '无净额'
}

export function describeFundChangeReversal(value: SalesOrderFundChangeItemDto['reversalStatus']): string | null {
  return REVERSAL_LABELS[value]
}

export interface FundChangeFilterOption<T extends string> {
  readonly label: string
  readonly value: T
}

export const FUND_CHANGE_CATEGORY_OPTIONS: readonly FundChangeFilterOption<FundChangeCategoryFilter>[] = [
  { label: '全部', value: 'ALL' },
  { label: '收款', value: 'RECEIPT' },
  { label: '采购', value: 'PURCHASE' },
  { label: '包装木架', value: 'PACKAGING' },
  { label: '寄仓调货', value: 'STORAGE' },
  { label: '海运结算', value: 'SLH_SETTLEMENT' },
  { label: '海快结算', value: 'SEA_EXPRESS' },
  { label: '其他', value: 'OTHER' },
]

export const FUND_CHANGE_DIRECTION_OPTIONS: readonly FundChangeFilterOption<FundChangeDirectionFilter>[] = [
  { label: '全部', value: 'ALL' },
  { label: '入账', value: 'IN' },
  { label: '出账', value: 'OUT' },
]

export function buildFundChangeQuery(
  category: FundChangeCategoryFilter,
  direction: FundChangeDirectionFilter,
  page: number,
  pageSize: number,
): {
  category: FundChangeCategoryFilter
  direction: FundChangeDirectionFilter
  page: number
  pageSize: number
} {
  return { category, direction, page, pageSize }
}

/** 缺少源域权限时只提示被隐藏的类别，不假装这些资金不存在。 */
export function buildHiddenCategoryMessage(
  hiddenCategories: SalesOrderFundChangePageDto['hiddenCategories'],
): string | null {
  const labels = hiddenCategories.map((value) => {
    if (value === 'PURCHASE') {
      return '采购付款'
    }
    if (value === 'PACKAGING') {
      return '包装木架'
    }
    if (value === 'STORAGE') {
      return '寄仓调货'
    }
    return describeFundChangeCategory(value)
  })
  if (labels.length === 0) {
    return null
  }
  return `缺少${labels.join('、')}读取权限，对应资金流水未展示。`
}

/** 方向着色：入账用收益色，出账用成本色，无净额保持中性。 */
export function resolveFundChangeTone(value: SalesOrderFundChangeItemDto['direction']): 'positive' | 'negative' | 'neutral' {
  return value === 'IN' ? 'positive' : value === 'OUT' ? 'negative' : 'neutral'
}

/** 个人净额与业务净额使用同一套正负着色。 */
export function resolveFundChangeAmountTone(value: string): 'positive' | 'negative' | 'neutral' {
  const normalized = value.trim()
  const absolute = normalized.startsWith('-') ? normalized.slice(1) : normalized
  if (absolute === '' || /^0(?:\.0+)?$/u.test(absolute)) {
    return 'neutral'
  }
  return normalized.startsWith('-') ? 'negative' : 'positive'
}
