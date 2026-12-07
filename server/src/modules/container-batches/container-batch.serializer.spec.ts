import { Prisma, type ContainerBatch } from '../../generated/prisma/client'
import { serializeContainerBatch, serializeContainerItem } from './container-batch.serializer'
import { ContainerLoadingItemReconciliationStatusDto } from './container-batch.dto'

const actorId = '44444444-4444-4444-8444-444444444444'
const batch: ContainerBatch = {
  id: '11111111-1111-4111-8111-111111111111',
  containerBatchNo: 'CB/20261106-0001',
  numberingIssuanceId: '22222222-2222-4222-8222-222222222222',
  containerBatchName: '1106-01柜',
  loadingDate: new Date('2026-11-06T00:00:00.000Z'),
  sequenceInDay: 1,
  warehouseValue: 'B5',
  sourceFileId: null,
  remark: null,
  version: 1,
  creationRequestKey: '33333333-3333-4333-8333-333333333333',
  creationPayloadHash: 'a'.repeat(64),
  createdById: actorId,
  updatedById: actorId,
  createdAt: new Date('2026-11-06T01:00:00.000Z'),
  updatedAt: new Date('2026-11-06T01:00:00.000Z'),
}

function line(shipmentId: string | null, reconciledMemberCount = 0) {
  return { shipmentId, packageCount: 1, grossWeightKg: null, volumeCai: null, chargeableVolumeCai: null, _count: { reconciliationBatchLines: reconciledMemberCount } }
}

describe('serializeContainerBatch 绑定统计', () => {
  it('只统计已绑定货件的装柜明细行', () => {
    const dto = serializeContainerBatch({ ...batch, items: [line('shipment-a'), line(null), line('shipment-b')] })
    expect(dto.boundItemCount).toBe(2)
    expect(dto.itemCount).toBe(3)
    expect(dto.shipmentCount).toBe(2)
  })

  it('全部绑定与全部未绑定分别落到行数两端', () => {
    expect(serializeContainerBatch({ ...batch, items: [line('shipment-a'), line('shipment-a')] }).boundItemCount).toBe(2)
    expect(serializeContainerBatch({ ...batch, items: [line(null), line(null)] }).boundItemCount).toBe(0)
  })

  it('没有装柜明细的空柜统计为 0/0', () => {
    const dto = serializeContainerBatch({ ...batch, items: [] })
    expect(dto.boundItemCount).toBe(0)
    expect(dto.reconciledItemCount).toBe(0)
    expect(dto.itemCount).toBe(0)
  })

  it('只统计属于已完成对账批次的装柜明细行', () => {
    const dto = serializeContainerBatch({ ...batch, items: [line('shipment-a', 1), line(null), line('shipment-b', 2), line(null)] })
    expect(dto.reconciledItemCount).toBe(2)
    expect(dto.itemCount).toBe(4)
  })

  it('同一装柜行命中多条已完成成员行时只计一次', () => {
    const dto = serializeContainerBatch({ ...batch, items: [line(null, 3), line(null, 1)] })
    expect(dto.reconciledItemCount).toBe(2)
    expect(dto.itemCount).toBe(2)
  })

  it('计费材数按两位定点汇总，保留 0.5 材', () => {
    const dto = serializeContainerBatch({ ...batch, items: [
      { ...line('shipment-a'), chargeableVolumeCai: new Prisma.Decimal('0.50') },
      { ...line('shipment-b'), chargeableVolumeCai: new Prisma.Decimal('2.50') },
    ] })
    expect(dto.chargeableVolumeCaiTotal).toBe(3)
  })

  it('毛重合计按两位小数汇总', () => {
    const dto = serializeContainerBatch({ ...batch, items: [
      { ...line(null), grossWeightKg: new Prisma.Decimal('180.50') },
      { ...line(null), grossWeightKg: new Prisma.Decimal('0.50') },
    ] })
    expect(dto.grossWeightKgTotal).toBe('181.00')
  })
})

describe('serializeContainerItem 对账状态', () => {
  const item = {
    id: '55555555-5555-4555-8555-555555555555', containerBatchId: '11111111-1111-4111-8111-111111111111',
    shipmentId: null, lineNumber: 1, creationRequestKey: '33333333-3333-4333-8333-333333333333',
    creationPayloadHash: 'a'.repeat(64), warehouseReceiptReference: null, oceanShippingMarkText: null,
    goodsName: '履带', packageCount: 1, packageUnit: null, remark: null, version: 1,
    grossWeightKg: null, lengthCm: null, widthCm: null, heightCm: null, volumeCai: null,
    chargeableVolumeCai: null, reportedVolumeCai: null, recipientName: null, recipientPhone: null,
    recipientAddress: null, codAmountTwd: null, sourceSheetName: null, sourceRowNumber: null, sourceData: null,
    createdById: actorId, updatedById: actorId, createdAt: new Date('2026-11-06T01:00:00.000Z'),
    updatedAt: new Date('2026-11-06T01:00:00.000Z'),
  }

  it('创建/更新响应不伪造状态，只在明细列表显式传入实际值', () => {
    expect(serializeContainerItem(item).reconciliationStatus).toBeNull()
    expect(serializeContainerItem(item, false, false, ContainerLoadingItemReconciliationStatusDto.RECONCILED).reconciliationStatus).toBe('RECONCILED')
    expect(serializeContainerItem(item, false, false, ContainerLoadingItemReconciliationStatusDto.PENDING).reconciliationStatus).toBe('PENDING')
  })
})
