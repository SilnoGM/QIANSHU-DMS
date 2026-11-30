import { matchesSearchKeyword } from '../../../../utils/search-keyword'

export interface TargetValueOption {
  readonly label: string
  readonly value: string
  readonly description?: string
}

export function filterTargetOptions(
  options: readonly TargetValueOption[],
  keyword: string,
): TargetValueOption[] {
  return options.filter(option =>
    matchesSearchKeyword(keyword, [option.label, option.value, option.description]),
  )
}

export function toggleTargetValue(values: readonly string[], value: string): string[] {
  const next = new Set(values)
  if (next.has(value)) {
    next.delete(value)
  }
  else {
    next.add(value)
  }
  return [...next]
}

export function targetOptionLabel(
  options: readonly TargetValueOption[],
  value: string,
): string {
  return options.find(option => option.value === value)?.label ?? value
}
