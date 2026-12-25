/** 打木架费用提报只向深圳南浦科技园 B5 仓开放，以仓库稳定值判断，避免名称调整影响入口。 */
export const WOODEN_PACKING_WAREHOUSE_VALUE = 'SLH.SZ.BA.SJJD.HSNP.B5'

/** 判断仓库稳定值是否开放打木架费用提报。 */
export function isWoodenPackingWarehouse(warehouseValue: string | null | undefined): boolean {
  return warehouseValue === WOODEN_PACKING_WAREHOUSE_VALUE
}
