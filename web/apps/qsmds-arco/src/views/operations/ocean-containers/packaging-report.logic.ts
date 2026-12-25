import type { OperationsOceanContainerDto } from '@/api/generated/types.gen'
import type { OceanContainerLine } from '@/components/business/QsOceanContainerList/types'
import { canReportOceanContainerPackaging } from '../../../components/business/QsOceanContainerList/logic'

/** 打开木架补报弹窗所需的定位与兜底展示字段；归属与可提报状态仍由上下文接口服务端复核。 */
export interface OceanPackagingReportTarget {
  containerId: string
  lineId: string
  containerName: string
  shipmentId: string
  shipmentNo: string | null
  shippingMarkText: string | null
  purchaseOrderNo: string | null
  salesOrderNo: string | null
}

/** 校验页面、权限、开放木架补报的仓库、本人归属与货件标识后返回木架补报目标；任一条件不满足返回 null。 */
export function buildOceanPackagingReportTarget(input: {
  enabled: boolean
  canReportPackaging: boolean
  scope: 'SELF' | 'ALL'
  container: Pick<OperationsOceanContainerDto, 'id' | 'containerBatchName' | 'warehouseValue' | 'myItemCount'> | null | undefined
  line: OceanContainerLine | null | undefined
  request: { containerId: string, lineId: string }
}): OceanPackagingReportTarget | null {
  const { container, line } = input
  if (!input.enabled || !input.canReportPackaging || !container || !line || !container.myItemCount) {
    return null
  }
  // 点击时的明细可能来自上一柜或上一页缓存，必须与柜次和明细标识同时匹配。
  if (container.id !== input.request.containerId || line.id !== input.request.lineId) {
    return null
  }
  if (!canReportOceanContainerPackaging({
    canReportPackaging: input.canReportPackaging,
    warehouseValue: container.warehouseValue,
    line,
    restrictToOwned: input.scope === 'ALL',
  })) {
    return null
  }
  if (!line.shipmentId) {
    return null
  }
  return {
    containerId: container.id,
    lineId: line.id,
    containerName: container.containerBatchName,
    shipmentId: line.shipmentId,
    shipmentNo: line.shipmentNo ?? null,
    shippingMarkText: line.shippingMark ?? null,
    purchaseOrderNo: line.purchaseOrderNo ?? null,
    salesOrderNo: line.salesOrderNo ?? null,
  }
}
