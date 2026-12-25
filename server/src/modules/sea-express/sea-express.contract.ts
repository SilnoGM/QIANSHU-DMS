/** 海快渠道路径参数：slh=顺联航，youji=优集；数据库层对应两张独立表。 */
export const SEA_EXPRESS_VENDOR_PATHS = ['slh', 'youji'] as const
export type SeaExpressVendorPath = (typeof SEA_EXPRESS_VENDOR_PATHS)[number]

export type SeaExpressVendorValue = 'SLH' | 'YOUJI'

export const SEA_EXPRESS_VENDOR_LABELS: Readonly<Record<SeaExpressVendorValue, string>> = {
  SLH: '顺联航海快',
  YOUJI: '优集海快',
}

/** 允许发海快的仓库：顺联航 B5 与深圳百荣达、优集大熊猫与优集瑞达。瑞达的值前缀是 YOUJI.，不能按 YJ. 前缀判断。 */
export const SEA_EXPRESS_WAREHOUSES: Readonly<Record<string, SeaExpressVendorValue>> = {
  'SLH.SZ.BA.SJJD.HSNP.B5': 'SLH',
  'SLH.SZ.BA.SJ.BRDWLY.17-21': 'SLH',
  'YJ.594540.DGHM.ZTBHCG.B.DXM': 'YOUJI',
  'YOUJI.SZ.BA.RUIDA.CB.WH.NO.2': 'YOUJI',
}

export function resolveSeaExpressVendor(warehouseValue: string | null | undefined): SeaExpressVendorValue | null {
  if (typeof warehouseValue !== 'string') {
    return null
  }
  return SEA_EXPRESS_WAREHOUSES[warehouseValue] ?? null
}

export function vendorFromPath(path: SeaExpressVendorPath): SeaExpressVendorValue {
  return path === 'slh' ? 'SLH' : 'YOUJI'
}

export const SEA_EXPRESS_PERMISSIONS = {
  READ: 'sea-express:read',
  DISPATCH: 'sea-express:dispatch',
  VOID: 'sea-express:void',
  RECONCILE: 'sea-express:reconcile',
  SETTLE: 'sea-express:settle',
  SETTLE_REVERSE: 'sea-express:settle-reverse',
} as const

export const SEA_EXPRESS_ROW_STATUS_VALUES = ['DISPATCHED', 'BILL_ONLY', 'BILLED', 'SETTLED', 'VOID'] as const
export type SeaExpressRowStatusValue = (typeof SEA_EXPRESS_ROW_STATUS_VALUES)[number]

export const SEA_EXPRESS_ROW_STATUS_LABELS: Readonly<Record<SeaExpressRowStatusValue, string>> = {
  DISPATCHED: '待补账单',
  BILL_ONLY: '待关联货件',
  BILLED: '待核对',
  SETTLED: '已结算',
  VOID: '已作废',
}

/** 发海快时顺联航只写 6 个 DMS 字段；优集额外要求重量、运费、入仓单号与品名。 */
export const SEA_EXPRESS_YOUJI_DISPATCH_REQUIRED_FIELDS = [
  'grossWeightKg',
  'freightAmountCny',
  'warehouseReceiptReference',
  'goodsName',
] as const

export const SEA_EXPRESS_TEXT_LIMITS = {
  receipt: 64,
  carrierMark: 255,
  goodsName: 1000,
  dimensions: 100,
  voidReason: 500,
} as const
