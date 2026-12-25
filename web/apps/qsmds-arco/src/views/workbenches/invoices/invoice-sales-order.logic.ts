import type { SalesOrderListItemDto } from '@/api/generated/types.gen'

/** 开票申请关联销售单选择器的纯数据口径：只携带展示与回传所需的最小字段。 */
export interface InvoiceSalesOrderSelection {
  readonly id: string
  readonly orderNo: string
  readonly customerName: string
  readonly orderStatus: string
}

export interface InvoiceSalesOrderQuery {
  readonly page: number
  readonly pageSize: number
  readonly keyword?: string
  readonly issuerUserId?: string
}

/**
 * 构造销售单选择查询：显式按开票申请人过滤，运营与财务共用同一查询口径。
 * 服务端关联接口仍会再次校验销售单出单人，前端过滤只负责收窄候选项。
 */
export function buildInvoiceSalesOrderQuery(input: {
  readonly keyword: string
  readonly page: number
  readonly pageSize: number
  readonly ownerUserId: string | null
}): InvoiceSalesOrderQuery {
  const keyword = input.keyword.trim()
  return {
    page: input.page,
    pageSize: input.pageSize,
    ...(keyword === '' ? {} : { keyword }),
    ...(input.ownerUserId === null || input.ownerUserId === ''
      ? {}
      : { issuerUserId: input.ownerUserId }),
  }
}

/** 销售单列表 DTO → 选择器回传结构，避免页面携带大对象进入表单状态。 */
export function toInvoiceSalesOrderSelection(item: SalesOrderListItemDto): InvoiceSalesOrderSelection {
  return {
    id: item.id,
    orderNo: item.orderNo,
    customerName: item.customerName,
    orderStatus: item.orderStatus,
  }
}
