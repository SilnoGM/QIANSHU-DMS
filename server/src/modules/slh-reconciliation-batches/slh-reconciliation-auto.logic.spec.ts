import type { SlhAutoReconcileMemberSnapshot } from './slh-reconciliation-auto.logic'
import { SlhReconciliationAutoSkipReasonDto } from './slh-reconciliation-batch.dto'
import { evaluateSlhAutoReconcileGroups } from './slh-reconciliation-auto.logic'

const ORDER = {
  id: 'order-1',
  orderNo: 'SO-001',
  currencyCode: 'TWD',
  orderStatus: 'PENDING_RECONCILIATION',
  outstandingAmount: '1000.00',
  inFlightReceiptAmount: '0.00',
}

function member(overrides: Partial<SlhAutoReconcileMemberSnapshot> = {}): SlhAutoReconcileMemberSnapshot {
  return {
    id: 'member-1',
    billCodAmountTwd: '1000.00',
    loadingCodAmountTwd: '1000.00',
    isCorrectionLinked: false,
    shippingMarkText: 'J-TEST-1',
    reconciledAt: null,
    hasOpenIssue: false,
    hasActiveSettlement: false,
    hasPurchaseSource: true,
    hasSalesSource: true,
    order: ORDER,
    ...overrides,
  }
}

describe('evaluateSlhAutoReconcileGroups', () => {
  it('groups rows by current sales order and marks a matching group ready', () => {
    const groups = evaluateSlhAutoReconcileGroups([
      member({ id: 'member-1', billCodAmountTwd: '400.00', loadingCodAmountTwd: '400.00' }),
      member({ id: 'member-2', billCodAmountTwd: '600.00', loadingCodAmountTwd: '600.00', shippingMarkText: 'J-TEST-2' }),
    ])

    expect(groups).toHaveLength(1)
    expect(groups[0]).toMatchObject({
      salesOrderId: 'order-1',
      salesOrderNo: 'SO-001',
      memberIds: ['member-1', 'member-2'],
      memberCount: 2,
      shippingMarkTexts: ['J-TEST-1', 'J-TEST-2'],
      billCodAmountTwd: '1000.00',
      expectedOutstandingAmount: '1000.00',
      status: 'READY',
      reason: null,
    })
  })

  it('compares the group total with outstanding minus in-flight receipts', () => {
    const expected = evaluateSlhAutoReconcileGroups([
      member({
        order: { ...ORDER, outstandingAmount: '1000.00', inFlightReceiptAmount: '250.00' },
        billCodAmountTwd: '750.00',
        loadingCodAmountTwd: '750.00',
      }),
    ])
    expect(expected[0]).toMatchObject({ status: 'READY', expectedOutstandingAmount: '750.00' })

    const mismatched = evaluateSlhAutoReconcileGroups([
      member({
        order: { ...ORDER, outstandingAmount: '1000.00', inFlightReceiptAmount: '250.00' },
        billCodAmountTwd: '1000.00',
        loadingCodAmountTwd: '1000.00',
      }),
    ])
    expect(mismatched[0]).toMatchObject({
      status: 'SKIPPED',
      reason: SlhReconciliationAutoSkipReasonDto.AMOUNT_MISMATCH,
      billCodAmountTwd: '1000.00',
      expectedOutstandingAmount: '750.00',
    })
  })

  it('allows zero collection rows and a zero expected outstanding', () => {
    const groups = evaluateSlhAutoReconcileGroups([
      member({
        billCodAmountTwd: '0.00',
        loadingCodAmountTwd: '0.00',
        order: { ...ORDER, outstandingAmount: '0.00', inFlightReceiptAmount: '0.00' },
      }),
    ])
    expect(groups[0]).toMatchObject({ status: 'READY', billCodAmountTwd: '0.00', expectedOutstandingAmount: '0.00' })
  })

  it('requires per-line loading and bill COD to match exactly', () => {
    const groups = evaluateSlhAutoReconcileGroups([
      member({ loadingCodAmountTwd: '999.99' }),
    ])
    expect(groups[0]).toMatchObject({
      status: 'SKIPPED',
      reason: SlhReconciliationAutoSkipReasonDto.LINE_COD_MISMATCH,
    })
  })

  it('treats empty COD as zero when both sides are empty', () => {
    const groups = evaluateSlhAutoReconcileGroups([
      member({ id: 'member-1', billCodAmountTwd: '1000.00', loadingCodAmountTwd: '1000.00' }),
      member({ id: 'member-2', billCodAmountTwd: null, loadingCodAmountTwd: null, shippingMarkText: 'J-TEST-2' }),
      member({ id: 'member-3', billCodAmountTwd: null, loadingCodAmountTwd: null, shippingMarkText: 'J-TEST-3' }),
    ])
    expect(groups[0]).toMatchObject({
      salesOrderNo: 'SO-001',
      status: 'READY',
      billCodAmountTwd: '1000.00',
      expectedOutstandingAmount: '1000.00',
    })
  })

  it('marks a fully empty COD group ready when the expected outstanding is zero', () => {
    const groups = evaluateSlhAutoReconcileGroups([
      member({
        billCodAmountTwd: null,
        loadingCodAmountTwd: null,
        order: { ...ORDER, outstandingAmount: '0.00', inFlightReceiptAmount: '0.00' },
      }),
    ])
    expect(groups[0]).toMatchObject({ status: 'READY', billCodAmountTwd: '0.00', expectedOutstandingAmount: '0.00' })
  })

  it('still rejects a line where only one side has COD', () => {
    const groups = evaluateSlhAutoReconcileGroups([
      member({ billCodAmountTwd: null, loadingCodAmountTwd: '1000.00' }),
    ])
    expect(groups[0]).toMatchObject({ status: 'SKIPPED', reason: SlhReconciliationAutoSkipReasonDto.LINE_COD_MISMATCH })
  })

  it('skips the whole group when a member is already reconciled or has an active settlement', () => {
    const reconciled = evaluateSlhAutoReconcileGroups([
      member({ id: 'member-1', billCodAmountTwd: '400.00', loadingCodAmountTwd: '400.00' }),
      member({ id: 'member-2', billCodAmountTwd: '600.00', loadingCodAmountTwd: '600.00', reconciledAt: new Date() }),
    ])
    expect(reconciled[0]).toMatchObject({ status: 'SKIPPED', reason: SlhReconciliationAutoSkipReasonDto.ALREADY_RECONCILED })

    const settled = evaluateSlhAutoReconcileGroups([
      member({ hasActiveSettlement: true }),
    ])
    expect(settled[0]).toMatchObject({ status: 'SKIPPED', reason: SlhReconciliationAutoSkipReasonDto.ALREADY_RECONCILED })
  })

  it('skips held groups without resolving their open issues', () => {
    const groups = evaluateSlhAutoReconcileGroups([
      member({ hasOpenIssue: true }),
    ])
    expect(groups[0]).toMatchObject({ status: 'SKIPPED', reason: SlhReconciliationAutoSkipReasonDto.HELD })
  })

  it('skips non-TWD, unsettleable orders and missing sources', () => {
    expect(evaluateSlhAutoReconcileGroups([
      member({ order: { ...ORDER, currencyCode: 'MYR' } }),
    ])[0]).toMatchObject({ reason: SlhReconciliationAutoSkipReasonDto.NON_TWD })

    expect(evaluateSlhAutoReconcileGroups([
      member({ order: { ...ORDER, orderStatus: 'COMPLETED' } }),
    ])[0]).toMatchObject({ reason: SlhReconciliationAutoSkipReasonDto.ORDER_STATUS_NOT_SETTLEABLE })

    expect(evaluateSlhAutoReconcileGroups([
      member({ order: null }),
    ])[0]).toMatchObject({ status: 'SKIPPED', reason: SlhReconciliationAutoSkipReasonDto.SOURCE_MISSING })

    expect(evaluateSlhAutoReconcileGroups([
      member({ hasPurchaseSource: false }),
    ])[0]).toMatchObject({ reason: SlhReconciliationAutoSkipReasonDto.SOURCE_MISSING })
  })

  it('evaluates multiple orders independently', () => {
    const groups = evaluateSlhAutoReconcileGroups([
      member({ id: 'a-1', order: { ...ORDER, id: 'order-a', orderNo: 'SO-A' } }),
      member({ id: 'b-1', order: { ...ORDER, id: 'order-b', orderNo: 'SO-B' }, billCodAmountTwd: '1.00', loadingCodAmountTwd: '2.00' }),
    ])
    expect(groups.map(group => [group.salesOrderNo, group.status, group.reason])).toEqual([
      ['SO-A', 'READY', null],
      ['SO-B', 'SKIPPED', SlhReconciliationAutoSkipReasonDto.LINE_COD_MISMATCH],
    ])
  })
})
