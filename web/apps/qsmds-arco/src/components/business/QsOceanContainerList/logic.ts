import type { OceanContainerDetailScope, OceanContainerLine, OceanContainerSummary } from './types'
import { isWoodenPackingWarehouse } from '../../../utils/warehouse'

export type OceanContainerColumn = 'recipient' | 'mark' | 'goods' | 'shippingMark' | 'cod' | 'source' | 'actions'

/** 操作列布局：木架补报与修改同时开放时按两行三列排布，避免增加行数。 */
export interface OceanContainerActionLayout {
  packaging: boolean
  columns: 1 | 2 | 3
}

const OCEAN_CONTAINER_COLUMNS: readonly OceanContainerColumn[] = ['recipient', 'mark', 'goods', 'shippingMark', 'cod', 'source', 'actions']

/** 全部柜次页不展示来源列；个人页保持原有销售/采购订单入口。 */
export function visibleOceanContainerColumns(showSource: boolean): OceanContainerColumn[] {
  return OCEAN_CONTAINER_COLUMNS.filter(column => showSource || column !== 'source')
}

/** 柜次是否含本人明细；与后端 personalOceanLineWhere 的归属口径一致。 */
export function isOwnOceanContainer(item: Pick<OceanContainerSummary, 'myItemCount'>): boolean {
  return item.myItemCount > 0
}

/** 个人页按本人计数决定是否加载；全部柜次页按整柜计数，零明细柜次不发起请求。 */
export function hasOceanContainerDetails(
  item: Pick<OceanContainerSummary, 'itemCount' | 'myItemCount'>,
  scope: OceanContainerDetailScope,
): boolean {
  return scope === 'all' ? item.itemCount > 0 : item.myItemCount > 0
}

/** 全部柜次页只放行服务端标记为 mine 的行；个人页的响应天然全是本人行。 */
export function isOceanContainerLineActionable(
  line: Pick<OceanContainerLine, 'mine'>,
  restrictToOwned: boolean,
): boolean {
  return !restrictToOwned || line.mine === true
}

/** 本人明细行的浅绿底色只在全部柜次页启用，个人页保持既有视觉。 */
export function isOceanContainerLineHighlighted(
  line: Pick<OceanContainerLine, 'mine'>,
  scope: OceanContainerDetailScope,
): boolean {
  return scope === 'all' && line.mine === true
}

/** 操作列是否提供木架补报入口：需要提报权限，且柜次装柜仓库为开放的 B5 或深圳百荣达仓库。 */
export function hasOceanContainerPackagingEntry(
  canReportPackaging: boolean,
  warehouseValue?: string | null,
): boolean {
  return canReportPackaging && isWoodenPackingWarehouse(warehouseValue)
}

/** 当前明细能否打开木架补报：入口开放、存在关联货件，且行归属本人才放行。 */
export function canReportOceanContainerPackaging(input: {
  canReportPackaging: boolean
  warehouseValue?: string | null
  line: Pick<OceanContainerLine, 'shipmentId' | 'mine'> | null | undefined
  restrictToOwned: boolean
}): boolean {
  const line = input.line
  return hasOceanContainerPackagingEntry(input.canReportPackaging, input.warehouseValue)
    && Boolean(line?.shipmentId)
    && isOceanContainerLineActionable(line ?? {}, input.restrictToOwned)
}

/** 根据权限与仓库决定操作列列数和是否渲染木架补报按钮；列宽在卡片中按列数映射。 */
export function oceanContainerActionLayout(input: {
  canModify: boolean
  canReportPackaging: boolean
  warehouseValue?: string | null
}): OceanContainerActionLayout {
  const packaging = hasOceanContainerPackagingEntry(input.canReportPackaging, input.warehouseValue)
  if (input.canModify && packaging) {
    return { packaging, columns: 3 }
  }
  if (input.canModify || packaging) {
    return { packaging, columns: 2 }
  }
  return { packaging, columns: 1 }
}
