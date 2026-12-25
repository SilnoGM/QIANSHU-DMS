/** 开放打木架费用提报的仓库稳定值：顺联航 B5 仓与深圳百荣达物流园仓库，避免名称调整影响入口。 */
const WOODEN_PACKING_WAREHOUSE_VALUES: ReadonlySet<string> = new Set([
  'SLH.SZ.BA.SJJD.HSNP.B5',
  'SLH.SZ.BA.SJ.BRDWLY.17-21',
])

/** 判断仓库稳定值是否开放打木架费用提报。 */
export function isWoodenPackingWarehouse(warehouseValue: string | null | undefined): boolean {
  return typeof warehouseValue === 'string' && WOODEN_PACKING_WAREHOUSE_VALUES.has(warehouseValue)
}
