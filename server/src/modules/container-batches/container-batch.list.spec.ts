import type { ContainerBatch } from '../../generated/prisma/client'
import type { PrismaService } from '../../infrastructure/database/prisma.service'
import type { AccessControlService } from '../access-control/access-control.service'
import type { DictionaryLookupService } from '../dictionaries/dictionary-lookup.service'
import type { OceanFreightSourceFileService } from '../media/ocean-freight-source-file.service'
import type { NumberingGeneratorService } from '../numbering/numbering-generator.service'
import { ContainerBindingFilterDto, ContainerReconciliationFilterDto } from './container-batch.dto'
import { ContainerBatchService } from './container-batch.service'
import { CONTAINER_RECONCILED_MEMBER_WHERE } from './container-reconciliation-filter'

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
const bindingConditions = [
  { items: { some: { shipmentId: { not: null } } } },
  { items: { some: { shipmentId: null } } },
]
const reconciliationConditions = [
  { items: { some: { reconciliationBatchLines: { some: CONTAINER_RECONCILED_MEMBER_WHERE } } } },
  { items: { some: { reconciliationBatchLines: { none: CONTAINER_RECONCILED_MEMBER_WHERE } } } },
]
type CountCall = [{ where: { AND?: unknown[], warehouseValue?: unknown, OR?: unknown } }]

function harness(counts: readonly number[]) {
  const count = jest.fn()
  for (const value of counts) {
    count.mockResolvedValueOnce(value)
  }
  const findMany = jest.fn().mockResolvedValue([{ ...batch, items: [] }])
  const prisma = {
    containerBatch: { findMany, count },
    $transaction: jest.fn((operations: Promise<unknown>[]) => Promise.all(operations)),
  }
  const service = new ContainerBatchService(
    prisma as unknown as PrismaService,
    {} as NumberingGeneratorService,
    {} as DictionaryLookupService,
    {} as OceanFreightSourceFileService,
    {} as AccessControlService,
    {} as never,
  )
  return { service, count, findMany }
}

describe('ContainerBatchService list 对账统计与筛选', () => {
  it('returns the combined total instead of reusing a single tab count', async () => {
    // 调用顺序：total、绑定四档、对账四档。
    const test = harness([17, 40, 10, 20, 10, 41, 21, 12, 8])
    const result = await test.service.list({ page: 1, pageSize: 20, bindingState: ContainerBindingFilterDto.PARTIAL, reconciliationState: ContainerReconciliationFilterDto.PARTIAL })
    expect(result.total).toBe(17)
    expect(result.bindingCounts).toEqual([
      { value: 'ALL', count: 40 },
      { value: 'FULL', count: 10 },
      { value: 'PARTIAL', count: 20 },
      { value: 'NONE', count: 10 },
    ])
    expect(result.reconciliationCounts).toEqual([
      { value: 'ALL', count: 41 },
      { value: 'FULL', count: 21 },
      { value: 'PARTIAL', count: 12 },
      { value: 'NONE', count: 8 },
    ])
    expect(result.items).toHaveLength(1)
    expect(result.items[0]?.reconciledItemCount).toBe(0)
  })

  it('applies both dimensions to the list query while each tab count only carries its own dimension', async () => {
    const test = harness([0, 0, 0, 0, 0, 0, 0, 0, 0])
    await test.service.list({ page: 2, pageSize: 50, bindingState: ContainerBindingFilterDto.PARTIAL, reconciliationState: ContainerReconciliationFilterDto.PARTIAL })

    expect(test.findMany).toHaveBeenCalledWith(expect.objectContaining({
      where: { AND: [...bindingConditions, ...reconciliationConditions] },
      skip: 50,
      take: 50,
    }))
    const calls = test.count.mock.calls as unknown as CountCall[]
    // 第一个是组合 total；绑定四档只带绑定条件，对账四档只带对账条件，两组计数互不交叉。
    for (const call of calls.slice(1, 5)) {
      expect(JSON.stringify(call[0].where)).not.toContain('reconciliationBatchLines')
    }
    for (const call of calls.slice(5, 9)) {
      expect(JSON.stringify(call[0].where)).not.toContain('shipmentId')
    }
  })

  it('keeps search and warehouse filters in every count baseline', async () => {
    const test = harness([0, 0, 0, 0, 0, 0, 0, 0, 0])
    await test.service.list({ page: 1, pageSize: 20, search: '柜次', warehouseValue: 'B5' })
    const calls = test.count.mock.calls as unknown as CountCall[]
    for (const call of calls) {
      expect(call[0].where).toMatchObject({ warehouseValue: 'B5' })
      expect(call[0].where.OR).toBeDefined()
    }
  })
})
