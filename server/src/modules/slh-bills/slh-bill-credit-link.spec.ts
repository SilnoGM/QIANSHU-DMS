import { Prisma } from '../../generated/prisma/client'
import type { ParsedSlhBillLine } from './slh-bill-parser.types'
import {
  findSlhCreditCandidates,
  isSlhCreditLine,
  normalizeSlhCreditMark,
  planSlhCreditCorrections,
  type SlhCreditCandidate,
  type SlhCreditCorrectionInput,
} from './slh-bill-credit-link'

function line(overrides: Partial<ParsedSlhBillLine> = {}): ParsedSlhBillLine {
  return {
    lineNumber: 1,
    sourceSheetName: '账单',
    sourceRowNumber: 14,
    loadingDate: '2026-10-20',
    containerBatchName: '1020-02柜',
    shippingMarkText: 'J-102041-01',
    goodsName: '工业焚烧炉',
    packageCount: 1,
    packageUnit: 'CTN',
    grossWeightKg: null,
    weightUnit: null,
    lengthCm: null,
    widthCm: null,
    heightCm: null,
    volumeCai: null,
    reportedVolumeCai: null,
    categoryCode: null,
    unitPriceAmount: null,
    pricingBasis: null,
    freightAmountCny: '0',
    codHandlingAmountCny: null,
    surchargeAmountCny: null,
    payableAmountCny: '0',
    codAmountTwd: null,
    ntdSurchargeAmountTwd: null,
    recipientInfoRaw: null,
    recipientName: null,
    recipientPhones: null,
    recipientAddress: null,
    remark: null,
    warehouseReceiptReference: null,
    charges: [],
    errors: [],
    sourceData: { cells: {} },
    ...overrides,
  }
}

function candidate(overrides: Partial<SlhCreditCandidate> = {}): SlhCreditCandidate {
  return {
    source: 'EXISTING',
    billId: 'bill-1',
    billNo: 'CBILL/202612-36',
    billName: '10 月账单',
    lineId: 'line-46',
    lineNumber: 46,
    sourceRowNumber: 59,
    codAmountTwd: '50000.00',
    payableAmountCny: '1878.40',
    containerBatchNameText: '1020-02柜',
    shippingMarkText: 'J-102041-01',
    loadingDate: '2026-10-20',
    state: 'UNRECONCILED',
    settlementId: null,
    requiresPostedReversalAck: false,
    blockedReason: null,
    ...overrides,
  }
}

const correction = (overrides: Partial<SlhCreditCorrectionInput> = {}): SlhCreditCorrectionInput => ({
  lineNumber: 2,
  originalLineId: 'line-46',
  originalLineNumber: null,
  reason: '顺联航误记代收，红字冲回',
  ...overrides,
})

describe('slh bill credit link', () => {
  it('classifies a line as CREDIT when any of the four money columns is negative', () => {
    expect(isSlhCreditLine({
      freightAmountCny: '0', codHandlingAmountCny: '-30', payableAmountCny: '-30', codAmountTwd: '-50000',
    })).toBe(true)
    expect(isSlhCreditLine({
      freightAmountCny: '0', codHandlingAmountCny: '30', payableAmountCny: '30', codAmountTwd: '50000',
    })).toBe(false)
    expect(isSlhCreditLine({
      freightAmountCny: null, codHandlingAmountCny: null, payableAmountCny: null, codAmountTwd: null,
    })).toBe(false)
  })

  it('normalizes shipping marks by NFKC, whitespace and case', () => {
    expect(normalizeSlhCreditMark('ｊ－１０２０４１－０１')).toBe(normalizeSlhCreditMark(' J-102041-01 '))
  })

  it('plans a cross-bill correction and requires an explicit ack only for posted originals', () => {
    const parsed = [line({ lineNumber: 2, codAmountTwd: '-50000', codHandlingAmountCny: '-30', payableAmountCny: '-30' })]
    const candidates = new Map([[2, [candidate()]]])
    const plans = planSlhCreditCorrections(parsed, [correction()], candidates, false)
    expect(plans).toHaveLength(1)
    expect(plans[0]).toMatchObject({
      creditLineNumber: 2,
      original: { source: 'EXISTING', lineId: 'line-46' },
      reason: '顺联航误记代收，红字冲回',
      requiresPostedReversalAck: false,
    })

    const posted = candidate({ state: 'BACKFILL_POSTED', requiresPostedReversalAck: true })
    expect(() => planSlhCreditCorrections(parsed, [correction()], new Map([[2, [posted]]]), false))
      .toThrow('按代收回填入账')
    expect(planSlhCreditCorrections(parsed, [correction()], new Map([[2, [posted]]]), true)[0].requiresPostedReversalAck)
      .toBe(true)
  })

  it('supports a same-bill original selected by line number', () => {
    const parsed = [
      line({ lineNumber: 1, codAmountTwd: '50000', payableAmountCny: '1878.40' }),
      line({ lineNumber: 2, codAmountTwd: '-50000', codHandlingAmountCny: '-30', payableAmountCny: '-30' }),
    ]
    const sameBill = candidate({
      source: 'SAME_BILL', billId: null, billNo: null, billName: null, lineId: null, lineNumber: 1, codAmountTwd: '50000.00',
    })
    const plans = planSlhCreditCorrections(
      parsed,
      [correction({ originalLineId: null, originalLineNumber: 1 })],
      new Map([[2, [sameBill]]]),
      false,
    )
    expect(plans[0].original).toMatchObject({ source: 'SAME_BILL', lineNumber: 1 })
  })

  it('returns an unreconciled candidate when the existing original has no settlement', async () => {
    const client = {
      slhBillLine: {
        findMany: jest.fn().mockResolvedValue([{
          id: 'line-46',
          lineNumber: 46,
          sourceRowNumber: 59,
          shippingMarkText: 'J-102041-01',
          containerBatchNameText: '1020-02柜',
          loadingDate: new Date('2026-10-20T00:00:00.000Z'),
          freightAmountCny: new Prisma.Decimal(0),
          codHandlingAmountCny: new Prisma.Decimal(0),
          payableAmountCny: new Prisma.Decimal(0),
          codAmountTwd: new Prisma.Decimal(50000),
          bill: { id: 'bill-36', slhBillNo: 'CBILL/202612-36', billName: null },
          reconciliationSettlements: [],
        }]),
      },
      salesOrderPayment: { findMany: jest.fn().mockResolvedValue([]) },
    }
    const parsed = [
      line({ lineNumber: 2, codAmountTwd: '-50000', codHandlingAmountCny: '-30', payableAmountCny: '-30' }),
    ]

    const candidates = await findSlhCreditCandidates(
      client as unknown as Parameters<typeof findSlhCreditCandidates>[0],
      parsed,
    )

    expect(candidates.get(2)).toEqual([
      expect.objectContaining({
        source: 'EXISTING',
        lineId: 'line-46',
        billNo: 'CBILL/202612-36',
        state: 'UNRECONCILED',
        settlementId: null,
        requiresPostedReversalAck: false,
        blockedReason: null,
      }),
    ])
    expect(client.salesOrderPayment.findMany).not.toHaveBeenCalled()
  })

  it('rejects missing, duplicate or blocked corrections', () => {
    const parsed = [
      line({ lineNumber: 2, codAmountTwd: '-50000', codHandlingAmountCny: '-30', payableAmountCny: '-30' }),
      line({ lineNumber: 3, codAmountTwd: '-100', codHandlingAmountCny: '-10', payableAmountCny: '-10' }),
    ]
    const candidates = new Map([
      [2, [candidate()]],
      [3, [candidate({ lineId: 'line-47', lineNumber: 47, codAmountTwd: '100.00' })]],
    ])
    expect(() => planSlhCreditCorrections(parsed, [correction()], candidates, false))
      .toThrow('红字行必须关联原账单行')
    expect(() => planSlhCreditCorrections(parsed, [correction(), correction()], candidates, false))
      .toThrow('只能关联一条原账单行')
    const blocked = candidate({ blockedReason: '原账单行已按代收回填结算但尚未入账' })
    expect(() => planSlhCreditCorrections(parsed, [correction()], new Map([[2, [blocked]]]), false))
      .toThrow('尚未入账')
  })
})
