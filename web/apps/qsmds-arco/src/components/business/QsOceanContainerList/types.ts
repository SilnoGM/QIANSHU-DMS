import type { CurrencyDescriptor } from '@/components/base/currency'

/** 卡片明细的读取范围；全部柜次页用 all 展示他人行，写入授权仍由服务端个人接口负责。 */
export type OceanContainerDetailScope = 'mine' | 'all'
export type OceanContainerMeasureScope = 'mine' | 'all'

/** 整柜概览与个人明细计数分开；调用方提供经过服务端授权的数据。 */
export interface OceanContainerSummary {
  id: string
  containerBatchNo: string
  containerBatchName: string
  /** YYYY-MM-DD 日历日期，沿用柜次数据口径，不进行时区转换。 */
  loadingDate: string
  /** 装柜仓库稳定值；正式列表由接口返回，用于判断是否开放木架补报。 */
  warehouseValue?: string | null
  warehouseName: string
  itemCount: number
  myItemCount: number
  grossWeightKgTotal: string | null
  volumeCaiTotal: string | null
}

/** 一行对应一条装柜明细，不按包装件数或关联货件合并、拆分。 */
export interface OceanContainerLine {
  id: string
  /** 关联货件标识；仅本人可操作明细返回，用于包装费用补报。 */
  shipmentId?: string | null
  oceanShippingMarkText: string | null
  goodsName: string
  shipmentNo: string | null
  shippingMark: string | null
  salesOrderId: string | null
  salesOrderNo: string | null
  purchaseOrderId: string | null
  purchaseOrderNo: string | null
  recipientName: string | null
  recipientPhone: string | null
  recipientAddress: string | null
  codAmountTwd: string | null
  /** 全部柜次页由服务端返回；个人页省略，视为本人。 */
  mine?: boolean
}

export interface OceanContainerDetailPage {
  status: 'idle' | 'loading' | 'ready' | 'error'
  items: readonly OceanContainerLine[]
  total: number
  page: number
  pageSize: number
  error?: string
}

export interface OceanContainerItemsRequest {
  containerId: string
  page: number
  pageSize: number
}

/** 只通知所点明细与来源类型，调用方复验归属后再读取最新订单引用。 */
export interface OceanContainerSourceRequest {
  containerId: string
  lineId: string
  kind: 'sales' | 'purchase'
}

export interface OceanContainerChangeRequest {
  containerId: string
  lineId: string
  kind: 'RECIPIENT' | 'COD' | 'CANCEL_COD'
}

/** 木架补报入口只通知所点柜次与明细，调用方复验仓库、归属与货件标识后再打开提报弹窗。 */
export interface OceanContainerReportPackagingRequest {
  containerId: string
  lineId: string
}

export interface OceanContainerListProps {
  items: readonly OceanContainerSummary[]
  details: Readonly<Record<string, OceanContainerDetailPage | undefined>>
  currencies: readonly CurrencyDescriptor[]
  total: number
  page?: number
  pageSize?: number
  loading?: boolean
  error?: string | null
  canViewSales?: boolean
  canViewPurchase?: boolean
  canModify?: boolean
  /** 具有包装费用提报权限且柜次仓库为 B5 或深圳百荣达时显示“木架补报”；逐行归属与货件标识由组件和调用方校验。 */
  canReportPackaging?: boolean
  detailScope?: OceanContainerDetailScope
  measureScope?: OceanContainerMeasureScope
  /** 全部柜次页按每行 mine 逐行禁用操作；个人页保持 false。 */
  restrictLineActions?: boolean
  /** 全部柜次页不展示销售/采购来源列与详情入口；个人页保持 true。 */
  showSource?: boolean
  /** 覆盖空态说明；个人页用于解释「仅显示含本人明细的柜次」。 */
  emptyDescription?: string
}
