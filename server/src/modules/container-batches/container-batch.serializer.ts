import { Prisma, type ContainerBatch, type ContainerLoadingItem } from '../../generated/prisma/client'
import { formatDecimal, parseDecimal } from '../ocean-freight-calculation/ocean-decimal'
import { VOLUME_CAI_SCALE, volumeDifferenceAtRecordScale } from '../ocean-freight-calculation/ocean-freight-calculation'
import type { ContainerBatchDto, ContainerLoadingItemDto } from './container-batch.dto'
import { ContainerLoadingItemReconciliationStatusDto } from './container-batch.dto'
import { CONTAINER_RECONCILED_MEMBER_WHERE } from './container-reconciliation-filter'

export const containerSummaryInclude = {
  items: {
    select: {
      shipmentId: true, packageCount: true, grossWeightKg: true, volumeCai: true, chargeableVolumeCai: true,
      // 对账统计只数「属于已完成批次」的核对成员；`> 0` 即已对账，重复对账不会重复计行。
      _count: { select: { reconciliationBatchLines: { where: CONTAINER_RECONCILED_MEMBER_WHERE } } },
    },
  },
} satisfies Prisma.ContainerBatchInclude
type SummaryItem = Pick<ContainerLoadingItem, 'shipmentId' | 'packageCount' | 'grossWeightKg' | 'volumeCai' | 'chargeableVolumeCai'> & { _count: { reconciliationBatchLines: number } }
interface ItemReferences {
  shipment?: { shipmentNo: string | null, shippingMarkText: string | null, purchaseOrder: { id: string, orderNo: string, salesOrder?: { id: string, orderNo: string } | null }, ownershipCurrent?: { ownerSalesOrder?: { id: string, orderNo: string, customerName: string } | null } | null } | null
  reconciliationBatchLines?: { id: string }[]
}
function summarize(items: SummaryItem[]) {
  // 合计保留全部十进制位，且任一行缺值时不能伪装为完整合计。汇总只展示，不写回单行存储量程。
  const total = (field: 'grossWeightKg' | 'volumeCai', scale: number) => {
    if (items.some(item => item[field] == null)) return null
    const sum = items.reduce((value, item) => value + BigInt(item[field]!.toFixed(scale).replace('.', '')), 0n)
    if (scale === 0) return sum.toString()
    const text = sum.toString().padStart(scale + 1, '0')
    return `${text.slice(0, -scale)}.${text.slice(-scale)}`
  }
  // 计费材数按 0.5 材步进，用两位定点相加后再折回数值，避免 Decimal 直接参与 number 运算。
  const chargeableTotal = () => {
    if (items.some(item => item.chargeableVolumeCai == null)) return null
    const sum = items.reduce((value, item) => value + BigInt(item.chargeableVolumeCai!.toFixed(2).replace('.', '')), 0n)
    return Number(sum) / 100
  }
  // 绑定统计按装柜明细行计，同一货件占多行也各算一行；签收不会清 shipmentId，解绑才会变未绑定。
  // 对账统计同样按行计：只要该行存在「已核对且批次已完成」的成员行就算一次。
  return { itemCount: items.length, boundItemCount: items.filter(item => item.shipmentId !== null).length, reconciledItemCount: items.filter(item => item._count.reconciliationBatchLines > 0).length, shipmentCount: new Set(items.flatMap(item => item.shipmentId ? [item.shipmentId] : [])).size, packageCountTotal: items.reduce((sum, item) => sum + item.packageCount, 0), grossWeightKgTotal: total('grossWeightKg', 2), volumeCaiTotal: total('volumeCai', 2), chargeableVolumeCaiTotal: chargeableTotal() }
}
export function serializeContainerBatch(row: ContainerBatch & { items?: SummaryItem[] }): ContainerBatchDto {
  return { ...summarize(row.items ?? []), createdById: row.createdById, id: row.id, containerBatchNo: row.containerBatchNo, containerBatchName: row.containerBatchName, loadingDate: row.loadingDate.toISOString().slice(0, 10), sequenceInDay: row.sequenceInDay, warehouseValue: row.warehouseValue, sourceFileId: row.sourceFileId, remark: row.remark, version: row.version, createdAt: row.createdAt.toISOString(), updatedAt: row.updatedAt.toISOString() }
}
export function serializeContainerItem(row: ContainerLoadingItem & ItemReferences, canPurchase = false, canSales = false, reconciliationStatus: ContainerLoadingItemReconciliationStatusDto | null = null): ContainerLoadingItemDto {
  return {
    reconciliationStatus,
    shipmentNo: canPurchase ? row.shipment?.shipmentNo ?? null : null, shippingMark: canPurchase ? row.shipment?.shippingMarkText ?? null : null,
    purchaseOrderId: canPurchase ? row.shipment?.purchaseOrder.id ?? null : null, purchaseOrderNo: canPurchase ? row.shipment?.purchaseOrder.orderNo ?? null : null,
    salesOrderId: canPurchase && canSales ? row.shipment?.purchaseOrder.salesOrder?.id ?? null : null, salesOrderNo: canPurchase && canSales ? row.shipment?.purchaseOrder.salesOrder?.orderNo ?? null : null,
    ownerSalesOrderId: canPurchase && canSales ? row.shipment?.ownershipCurrent?.ownerSalesOrder?.id ?? null : null,
    ownerSalesOrderNo: canPurchase && canSales ? row.shipment?.ownershipCurrent?.ownerSalesOrder?.orderNo ?? null : null,
    ownerCustomerName: canPurchase && canSales ? row.shipment?.ownershipCurrent?.ownerSalesOrder?.customerName ?? null : null,
    recipientName: row.recipientName ?? null, recipientPhone: row.recipientPhone ?? null, recipientAddress: row.recipientAddress ?? null, codAmountTwd: row.codAmountTwd?.toFixed(2) ?? null,
    id: row.id, containerBatchId: row.containerBatchId, shipmentId: row.shipmentId, lineNumber: row.lineNumber, oceanShippingMarkText: row.oceanShippingMarkText, warehouseReceiptReference: row.warehouseReceiptReference, goodsName: row.goodsName, packageCount: row.packageCount, packageUnit: row.packageUnit, remark: row.remark, version: row.version,
    grossWeightKg: row.grossWeightKg?.toFixed(2) ?? null,
    lengthCm: row.lengthCm?.toFixed(0) ?? null, widthCm: row.widthCm?.toFixed(0) ?? null, heightCm: row.heightCm?.toFixed(0) ?? null,
    volumeCai: row.volumeCai?.toFixed(2) ?? null, chargeableVolumeCai: row.chargeableVolumeCai?.toNumber() ?? null,
    reportedVolumeCai: row.reportedVolumeCai?.toFixed(2) ?? null,
    // 差异也按定点数相减，避免 Decimal 默认有效位数截掉大来源值的小数位。
    volumeDifferenceCai: row.volumeCai == null || row.reportedVolumeCai == null ? null : formatDecimal(
      volumeDifferenceAtRecordScale(
        parseDecimal(row.volumeCai.toFixed(VOLUME_CAI_SCALE), 24, VOLUME_CAI_SCALE, 'volumeCai'),
        parseDecimal(row.reportedVolumeCai.toFixed(VOLUME_CAI_SCALE), 24, VOLUME_CAI_SCALE, 'reportedVolumeCai'),
      ), 24, VOLUME_CAI_SCALE, 'volumeDifferenceCai'),
  }
}
