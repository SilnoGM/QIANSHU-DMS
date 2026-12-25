import type { SeaExpressRowDto } from '@/api/generated/types.gen'
import type { SeaExpressVendorPath } from '@/api/modules/sea-express'

export type SeaExpressStatus = SeaExpressRowDto['status']

/** 发海快仓库白名单：顺联航 B5 与深圳百荣达走顺联航，优集大熊猫与瑞达走优集。瑞达的值前缀是 YOUJI.，不能按 YJ. 判断。 */
export const SEA_EXPRESS_WAREHOUSE_VENDORS: Readonly<Record<string, SeaExpressVendorPath>> = {
  'SLH.SZ.BA.SJJD.HSNP.B5': 'slh',
  'SLH.SZ.BA.SJ.BRDWLY.17-21': 'slh',
  'YJ.594540.DGHM.ZTBHCG.B.DXM': 'youji',
  'YOUJI.SZ.BA.RUIDA.CB.WH.NO.2': 'youji',
}

export function isSeaExpressWarehouse(destinationWarehouseValue: string | null | undefined): boolean {
  return typeof destinationWarehouseValue === 'string' && destinationWarehouseValue in SEA_EXPRESS_WAREHOUSE_VENDORS
}

export function resolveSeaExpressVendorPath(destinationWarehouseValue: string | null | undefined): SeaExpressVendorPath | null {
  if (typeof destinationWarehouseValue !== 'string') {
    return null
  }
  return SEA_EXPRESS_WAREHOUSE_VENDORS[destinationWarehouseValue] ?? null
}

export function isYoujiSeaExpressWarehouse(destinationWarehouseValue: string | null | undefined): boolean {
  return resolveSeaExpressVendorPath(destinationWarehouseValue) === 'youji'
}

export const SEA_EXPRESS_STATUS_LABEL_KEYS: Readonly<Record<SeaExpressStatus, string>> = {
  DISPATCHED: 'seaExpress.status.DISPATCHED',
  BILL_ONLY: 'seaExpress.status.BILL_ONLY',
  BILLED: 'seaExpress.status.BILLED',
  SETTLED: 'seaExpress.status.SETTLED',
  VOID: 'seaExpress.status.VOID',
}

export function seaExpressStatusLabelKey(status: SeaExpressStatus): string {
  return SEA_EXPRESS_STATUS_LABEL_KEYS[status]
}

export function seaExpressStatusClass(status: SeaExpressStatus): string {
  switch (status) {
    case 'DISPATCHED': return 'text-sky-700 dark:text-sky-300'
    case 'BILL_ONLY': return 'text-amber-700 dark:text-amber-300'
    case 'BILLED': return 'text-cyan-700 dark:text-cyan-300'
    case 'SETTLED': return 'text-emerald-700 dark:text-emerald-300'
    case 'VOID': return 'text-muted-foreground'
  }
}

export function isSeaExpressRowVoidable(status: SeaExpressStatus): boolean {
  return status === 'DISPATCHED'
}
