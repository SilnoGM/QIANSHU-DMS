import type { PrismaService } from '../../infrastructure/database/prisma.service'

/**
 * 全报表统一的产品排除口径：产品「不参与报表统计」时，只从各报表（销售报表、
 * 采购报表及后续报表）的「产品排行」剔除，不影响金额、订单/采购汇总或其他维度。
 * 字段名沿用历史 `excludeFromSalesReport`，避免修改公共契约与数据库列名。
 */
export async function loadExcludedReportProductIds(
  prisma: Pick<PrismaService, 'product'>,
): Promise<string[]> {
  const products = await prisma.product.findMany({
    where: { excludeFromSalesReport: true },
    select: { id: true },
  })
  return products.map(product => product.id)
}

/**
 * 组装产品行过滤条件；`productId=null` 的自定义行没有主数据，永远保留，
 * 不能改用裸 `NOT IN`，避免 SQL NULL 语义把自定义行一起过滤掉。
 */
export function reportProductLineFilter(
  excludedProductIds: readonly string[],
): {
  OR?: Array<{ productId: null } | { productId: { notIn: string[] } }>
} {
  if (excludedProductIds.length === 0) {
    return {}
  }
  return {
    OR: [
      { productId: null },
      { productId: { notIn: [...excludedProductIds] } },
    ],
  }
}
