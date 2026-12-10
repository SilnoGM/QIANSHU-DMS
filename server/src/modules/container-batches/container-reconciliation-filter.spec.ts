import { buildKeywordSearch } from '../../infrastructure/search/keyword-search'
import { ContainerBindingFilterDto, ContainerReconciliationFilterDto } from './container-batch.dto'
import { buildContainerBatchListWhere, withContainerBindingFilter } from './container-binding-filter'
import { CONTAINER_RECONCILED_MEMBER_WHERE, withContainerReconciliationFilter } from './container-reconciliation-filter'

function keywordOr(keyword: string) {
  return buildKeywordSearch(keyword).variants.flatMap(variant => [
    { containerBatchName: { contains: variant, mode: 'insensitive' } },
    { containerBatchNo: { contains: variant, mode: 'insensitive' } },
    { items: { some: { recipientName: { contains: variant, mode: 'insensitive' } } } },
  ])
}

describe('container batch reconciliation filter', () => {
  it('keeps search, warehouse and binding conditions while the default ALL adds no reconciliation condition', () => {
    const where = buildContainerBatchListWhere({
      search: '  柜次  ',
      warehouseValue: 'B5',
      bindingState: ContainerBindingFilterDto.FULL,
      reconciliationState: ContainerReconciliationFilterDto.ALL,
    })
    expect(where).toEqual({
      warehouseValue: 'B5',
      OR: keywordOr('柜次'),
      AND: [
        { items: { some: {} } },
        { items: { none: { shipmentId: null } } },
      ],
    })
    expect(buildContainerBatchListWhere({ reconciliationState: ContainerReconciliationFilterDto.ALL })).toEqual({})
  })

  it('requires at least one loading line and no unreconciled line for FULL', () => {
    expect(withContainerReconciliationFilter({}, ContainerReconciliationFilterDto.FULL).AND).toEqual([
      { items: { some: {} } },
      { items: { none: { reconciliationBatchLines: { none: CONTAINER_RECONCILED_MEMBER_WHERE } } } },
    ])
  })

  it('requires both a reconciled and an unreconciled loading line for PARTIAL', () => {
    expect(withContainerReconciliationFilter({}, ContainerReconciliationFilterDto.PARTIAL).AND).toEqual([
      { items: { some: { reconciliationBatchLines: { some: CONTAINER_RECONCILED_MEMBER_WHERE } } } },
      { items: { some: { reconciliationBatchLines: { none: CONTAINER_RECONCILED_MEMBER_WHERE } } } },
    ])
  })

  it('treats containers without any loading line as NONE so the three states partition all batches', () => {
    expect(withContainerReconciliationFilter({}, ContainerReconciliationFilterDto.NONE).AND).toEqual([
      { items: { none: { reconciliationBatchLines: { some: CONTAINER_RECONCILED_MEMBER_WHERE } } } },
    ])
    expect(withContainerReconciliationFilter({}, ContainerReconciliationFilterDto.NONE).AND).not.toEqual(expect.arrayContaining([
      { items: { some: {} } },
    ]))
  })

  it('counts members that are reconciled and posted, whether early-posted or posted by a completed batch', () => {
    expect(CONTAINER_RECONCILED_MEMBER_WHERE).toEqual({
      reconciledAt: { not: null },
      OR: [
        { fundPostedAt: { not: null } },
        { batch: { completedAt: { not: null } } },
      ],
    })
  })

  it('omits its own dimension for count baselines and keeps the binding dimension', () => {
    const base = buildContainerBatchListWhere({
      bindingState: ContainerBindingFilterDto.FULL,
      reconciliationState: ContainerReconciliationFilterDto.PARTIAL,
    }, { omitReconciliationState: true })
    expect(base.AND).toEqual([
      { items: { some: {} } },
      { items: { none: { shipmentId: null } } },
    ])
    expect(withContainerBindingFilter(base, ContainerBindingFilterDto.NONE).AND).toEqual([
      { items: { some: {} } },
      { items: { none: { shipmentId: null } } },
      { items: { none: { shipmentId: { not: null } } } },
    ])
  })

  it('merges the reconciliation condition into an existing AND clause', () => {
    const where = withContainerReconciliationFilter({ AND: [{ warehouseValue: 'B5' }] }, ContainerReconciliationFilterDto.PARTIAL)
    expect(where.AND).toEqual([
      { warehouseValue: 'B5' },
      { items: { some: { reconciliationBatchLines: { some: CONTAINER_RECONCILED_MEMBER_WHERE } } } },
      { items: { some: { reconciliationBatchLines: { none: CONTAINER_RECONCILED_MEMBER_WHERE } } } },
    ])
  })
})
