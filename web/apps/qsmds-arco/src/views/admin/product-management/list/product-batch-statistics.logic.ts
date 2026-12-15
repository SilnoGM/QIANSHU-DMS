import type { BatchUpdateProductReportStatisticsRequestDto } from '@/api/generated/types.gen'

export type ProductReportStatisticsChoice = 'exclude' | 'participate'

export interface ProductBatchStatisticsCandidate {
  readonly id: string
  readonly excludeFromSalesReport: boolean
}

export interface ProductBatchStatisticsSummary {
  readonly selectedCount: number
  readonly participatingCount: number
  readonly excludedCount: number
}

export function summarizeProductBatchStatistics(
  products: readonly ProductBatchStatisticsCandidate[],
): ProductBatchStatisticsSummary {
  let excludedCount = 0
  for (const product of products) {
    if (product.excludeFromSalesReport) {
      excludedCount += 1
    }
  }
  return {
    selectedCount: products.length,
    participatingCount: products.length - excludedCount,
    excludedCount,
  }
}

export function targetExcludeFromSalesReport(
  choice: ProductReportStatisticsChoice,
): boolean {
  return choice === 'exclude'
}

export function countProductBatchStatisticsChanges(
  products: readonly ProductBatchStatisticsCandidate[],
  choice: ProductReportStatisticsChoice,
): number {
  const target = targetExcludeFromSalesReport(choice)
  return products.filter(product => product.excludeFromSalesReport !== target).length
}

export function buildProductBatchStatisticsRequest(
  products: readonly ProductBatchStatisticsCandidate[],
  choice: ProductReportStatisticsChoice,
): BatchUpdateProductReportStatisticsRequestDto {
  return {
    productIds: products.map(product => product.id),
    excludeFromSalesReport: targetExcludeFromSalesReport(choice),
  }
}
