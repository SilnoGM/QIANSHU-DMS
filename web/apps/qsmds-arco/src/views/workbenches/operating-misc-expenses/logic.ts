import type {
  OperatingMiscExpenseDto,
  OperatingMiscExpenseOptionsDto,
  OperatingMiscExpenseUserCandidateDto,
} from '@/api/generated/types.gen'

export type OperatingMiscExpenseStatus = OperatingMiscExpenseDto['status']
export type OperatingMiscExpenseCategory = OperatingMiscExpenseDto['category']
export type OperatingMiscExpenseSettlementMode = OperatingMiscExpenseDto['settlementMode']

export const OPERATING_MISC_EXPENSE_STATUS_META: Record<OperatingMiscExpenseStatus, { labelKey: string, tagClass: string }> = {
  POSTED: {
    labelKey: 'operatingMisc.status.posted',
    tagClass: 'border-primary/35 bg-primary/10 text-primary dark:text-emerald-300',
  },
  VOIDED: {
    labelKey: 'operatingMisc.status.voided',
    tagClass: 'border-border bg-muted text-muted-foreground',
  },
}

export function operatingMiscExpenseStatusMeta(status: OperatingMiscExpenseStatus) {
  return OPERATING_MISC_EXPENSE_STATUS_META[status]
}

export const OPERATING_MISC_EXPENSE_STATUS_FILTER_OPTIONS: { value: 'ALL' | OperatingMiscExpenseStatus, labelKey: string }[] = [
  { value: 'ALL', labelKey: 'operatingMisc.status.all' },
  ...(Object.keys(OPERATING_MISC_EXPENSE_STATUS_META) as OperatingMiscExpenseStatus[]).map(status => ({
    value: status,
    labelKey: OPERATING_MISC_EXPENSE_STATUS_META[status].labelKey,
  })),
]

export const OPERATING_MISC_EXPENSE_CATEGORY_LABEL_KEYS: Record<OperatingMiscExpenseCategory, string> = {
  AD_ACCOUNT_OPENING: 'operatingMisc.category.adAccountOpening',
  ACCOUNT_PAGE_BM_LINE: 'operatingMisc.category.accountPageBmLine',
  UNBAN_CERTIFICATION: 'operatingMisc.category.unbanCertification',
  REPAIR: 'operatingMisc.category.repair',
  RENT_PROPERTY: 'operatingMisc.category.rentProperty',
  UTILITY_AIRCON_HEAT: 'operatingMisc.category.utilityAirconHeat',
  OFFICE_DRINKING_WATER: 'operatingMisc.category.officeDrinkingWater',
  PUBLIC_VPN: 'operatingMisc.category.publicVpn',
  TAIWAN_ACCOUNT_TRANSFER: 'operatingMisc.category.taiwanAccountTransfer',
  MACHINE_VIEWING_SHARED: 'operatingMisc.category.machineViewingShared',
  DMS_DEVELOPMENT_MAINTENANCE: 'operatingMisc.category.dmsDevelopmentMaintenance',
  OTHER: 'operatingMisc.category.other',
}

export const OPERATING_MISC_EXPENSE_SETTLEMENT_MODE_LABEL_KEYS: Record<OperatingMiscExpenseSettlementMode, string> = {
  USER_COMPANY_SHARE: 'operatingMisc.mode.userCompanyShare',
  COMPANY_FULL: 'operatingMisc.mode.companyFull',
  USER_FULL: 'operatingMisc.mode.userFull',
}

export function operatingMiscExpenseCategoryLabelKey(category: string): string {
  return OPERATING_MISC_EXPENSE_CATEGORY_LABEL_KEYS[category as OperatingMiscExpenseCategory]
    ?? 'operatingMisc.category.other'
}

export function operatingMiscExpenseSettlementModeLabelKey(mode: string): string {
  return OPERATING_MISC_EXPENSE_SETTLEMENT_MODE_LABEL_KEYS[mode as OperatingMiscExpenseSettlementMode]
    ?? 'operatingMisc.mode.companyFull'
}

export function findOperatingMiscCategoryMode(
  options: Pick<OperatingMiscExpenseOptionsDto, 'categories'> | null,
  category: OperatingMiscExpenseCategory | '',
): OperatingMiscExpenseSettlementMode | null {
  if (category === '') {
    return null
  }
  return options?.categories.find(option => option.value === category)?.settlementMode ?? null
}

export function filterOperatingMiscUserCandidates(
  candidates: readonly OperatingMiscExpenseUserCandidateDto[],
  keyword: string,
): OperatingMiscExpenseUserCandidateDto[] {
  const normalized = keyword.trim().toLocaleLowerCase()
  if (normalized.length === 0) {
    return [...candidates]
  }
  return candidates.filter(candidate =>
    candidate.displayName.toLocaleLowerCase().includes(normalized)
    || candidate.username.toLocaleLowerCase().includes(normalized),
  )
}

const MONEY_PATTERN = /^(?:0|[1-9]\d{0,27})(?:\.\d{1,2})?$/u

export function moneyToCents(value: string): bigint | null {
  const normalized = value.trim()
  if (!MONEY_PATTERN.test(normalized)) {
    return null
  }
  const [integer, fraction = ''] = normalized.split('.')
  return BigInt(integer) * 100n + BigInt(fraction.padEnd(2, '0'))
}

export function formatMoneyCents(cents: bigint): string {
  const negative = cents < 0n
  const absolute = negative ? -cents : cents
  const integer = absolute / 100n
  const fraction = (absolute % 100n).toString().padStart(2, '0')
  return `${negative ? '-' : ''}${integer}.${fraction}`
}

export function normalizePositiveMoney(value: string): string | null {
  const cents = moneyToCents(value)
  if (cents === null || cents <= 0n) {
    return null
  }
  return formatMoneyCents(cents)
}

/**
 * 一键均摊：按分整除，前 n-1 人取向下取整，尾差全部归最后一人。
 * 总额小到无法给每人分配至少 1 分时返回 null，由用户调整总额或人数。
 */
export function splitOperatingMiscEvenly(totalAmount: string, count: number): string[] | null {
  const totalCents = moneyToCents(totalAmount)
  if (totalCents === null || totalCents <= 0n || !Number.isInteger(count) || count < 1) {
    return null
  }
  const base = totalCents / BigInt(count)
  if (count > 1 && base === 0n) {
    return null
  }
  const remainder = totalCents % BigInt(count)
  if (count === 1) {
    return [formatMoneyCents(totalCents)]
  }
  const amounts = Array.from({ length: count - 1 }, () => formatMoneyCents(base))
  amounts.push(formatMoneyCents(base + remainder))
  return amounts
}

export function summarizeOperatingMiscAllocation(
  totalAmount: string,
  items: readonly { readonly amount: string }[],
): { readonly valid: boolean, readonly balanced: boolean, readonly allocated: string, readonly difference: string } {
  const totalCents = moneyToCents(totalAmount)
  if (totalCents === null || totalCents <= 0n || items.length === 0) {
    return { valid: false, balanced: false, allocated: '', difference: '' }
  }
  let allocatedCents = 0n
  for (const item of items) {
    const cents = moneyToCents(item.amount)
    if (cents === null || cents <= 0n) {
      return { valid: false, balanced: false, allocated: '', difference: '' }
    }
    allocatedCents += cents
  }
  const differenceCents = totalCents - allocatedCents
  const sign = differenceCents > 0n ? '+' : ''
  return {
    valid: true,
    balanced: differenceCents === 0n,
    allocated: formatMoneyCents(allocatedCents),
    difference: `${sign}${formatMoneyCents(differenceCents)}`,
  }
}

export function operatingMiscExpenseProofUrl(id: string): string {
  return `/api/operating-misc-expenses/${encodeURIComponent(id)}/payment-proof-content`
}

export function sumOperatingMiscExpenseCounts(
  counts: readonly { status: OperatingMiscExpenseStatus, count: number }[],
): Record<string, number> {
  const result: Record<string, number> = {}
  let all = 0
  for (const entry of counts) {
    result[entry.status] = entry.count
    all += entry.count
  }
  result.ALL = all
  return result
}
