import type { SlhBillCreditCandidateDto, SlhBillPreviewLineDto } from '../../src/api/generated/types.gen'
import assert from 'node:assert/strict'
// eslint-disable-next-line test/no-import-node-test -- 与账单导入测试保持一致的 Node 内置 runner。
import test from 'node:test'
import {
  buildSlhBillCorrections,
  buildSlhBillImportPayload,
  createSlhBillCreditDraft,
  hasSlhBillTwdAmounts,
  resolveSlhBillCreditBlock,
} from '../../src/views/workbenches/slh-bills/import.logic'

function candidate(overrides: Partial<SlhBillCreditCandidateDto> = {}): SlhBillCreditCandidateDto {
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

function creditLine(overrides: Partial<SlhBillPreviewLineDto> = {}): SlhBillPreviewLineDto {
  return {
    lineNumber: 2,
    sourceRowNumber: 15,
    loadingDate: '2026-10-20',
    containerBatchNameText: '1020-02柜',
    warehouseReceiptReference: null,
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
    volumeDifferenceCai: null,
    categoryCode: null,
    unitPriceAmount: null,
    pricingBasis: null,
    freightAmountCny: '0',
    codHandlingAmountCny: '-30',
    surchargeAmountCny: null,
    payableAmountCny: '-30',
    codAmountTwd: '-50000',
    ntdSurchargeAmountTwd: null,
    recipientInfoRaw: null,
    recipientName: null,
    recipientPhones: null,
    recipientAddress: null,
    remark: null,
    reconciliationStatus: 'PENDING',
    posted: false,
    kind: 'CREDIT',
    correctionOf: null,
    correctedBy: null,
    correctionReason: null,
    charges: [],
    findings: [],
    errors: [],
    correctionCandidates: [candidate()],
    correction: candidate(),
    ...overrides,
  } as SlhBillPreviewLineDto
}

const reason = (_line: SlhBillPreviewLineDto, item: SlhBillCreditCandidateDto) => `冲减 ${item.billNo} 第 ${item.lineNumber} 行`

test('negative COD bills still require a rate', () => {
  assert.equal(hasSlhBillTwdAmounts({ totals: { codTotalAmountTwd: '-50000', ntdSurchargeTotalAmountTwd: '0' } } as never), true)
  assert.equal(hasSlhBillTwdAmounts({ totals: { codTotalAmountTwd: '0', ntdSurchargeTotalAmountTwd: '0' } } as never), false)
})

test('credit draft pre-selects a single existing candidate and builds the correction payload', () => {
  const line = creditLine()
  const draft = createSlhBillCreditDraft([line], reason)
  assert.deepEqual(draft[2], { candidateKey: 'EXISTING:line-46', reason: '冲减 CBILL/202612-36 第 46 行' })
  assert.deepEqual(buildSlhBillCorrections([line], draft), [{
    lineNumber: 2,
    originalLineId: 'line-46',
    reason: '冲减 CBILL/202612-36 第 46 行',
  }])
})

test('same-bill candidates use the source line number instead of an id', () => {
  const line = creditLine({
    correctionCandidates: [candidate({ source: 'SAME_BILL', billId: null, billNo: null, billName: null, lineId: null, lineNumber: 1 })],
    correction: null,
  })
  const draft = createSlhBillCreditDraft([line], reason)
  assert.equal(draft[2].candidateKey, '')
  const selected = { ...draft, 2: { candidateKey: 'SAME_BILL:1', reason: '本账单冲减' } }
  assert.deepEqual(buildSlhBillCorrections([line], selected), [{
    lineNumber: 2,
    originalLineNumber: 1,
    reason: '本账单冲减',
  }])
})

test('posted originals require an explicit acknowledgment and blocked candidates keep the import blocked', () => {
  const posted = creditLine({
    correctionCandidates: [candidate({ state: 'BACKFILL_POSTED', requiresPostedReversalAck: true })],
    correction: candidate({ state: 'BACKFILL_POSTED', requiresPostedReversalAck: true }),
  })
  const draft = createSlhBillCreditDraft([posted], reason)
  assert.deepEqual(resolveSlhBillCreditBlock([posted], draft, false), {
    linkRequired: false,
    postedUnacknowledged: true,
    postedAckNeeded: true,
  })
  assert.deepEqual(resolveSlhBillCreditBlock([posted], draft, true), {
    linkRequired: false,
    postedUnacknowledged: false,
    postedAckNeeded: true,
  })
  const blocked = creditLine({
    correctionCandidates: [candidate({ blockedReason: '尚未入账' })],
    correction: null,
  })
  assert.equal(resolveSlhBillCreditBlock([blocked], createSlhBillCreditDraft([blocked], reason), true).linkRequired, true)
})

test('payload only carries corrections and the acknowledgment when they are needed', () => {
  const line = creditLine()
  const draft = createSlhBillCreditDraft([line], reason)
  const payload = buildSlhBillImportPayload({
    archive: { billName: '11 月账单', billMonth: '2026-11', remark: '' },
    corrections: buildSlhBillCorrections([line], draft),
    duplicateResolution: undefined,
    manualRate: null,
    mediaAssetId: 'media-1',
    postedCorrectionAcknowledged: true,
  })
  assert.equal(payload.corrections?.length, 1)
  assert.equal(payload.postedCorrectionAcknowledged, true)
  const normal = buildSlhBillImportPayload({
    archive: { billName: '11 月账单', billMonth: '2026-11', remark: '' },
    corrections: [],
    duplicateResolution: undefined,
    manualRate: null,
    mediaAssetId: 'media-1',
  })
  assert.equal('corrections' in normal, false)
  assert.equal('postedCorrectionAcknowledged' in normal, false)
})
