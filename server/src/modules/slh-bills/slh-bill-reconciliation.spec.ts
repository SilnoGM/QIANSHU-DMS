import {
  POSTED_BATCH_LINE_WHERE,
  resolveSlhBillLinePosted,
  resolveSlhBillLineReconciliationStatus,
  resolveSlhBillReconciliationStatus,
  type SlhBillLinePostedSettlement,
} from './slh-bill-reconciliation'

const POSTED_AT = new Date('2026-12-08T03:00:00.000Z')

function settlement(overrides: {
  readonly status?: string
  readonly fundPostedAt?: Date | null
  readonly completedAt?: Date | null
} = {}): SlhBillLinePostedSettlement {
  return {
    status: overrides.status ?? 'ACTIVE',
    batchLine: {
      fundPostedAt: overrides.fundPostedAt === undefined ? null : overrides.fundPostedAt,
      batch: { completedAt: overrides.completedAt === undefined ? null : overrides.completedAt },
    },
  }
}

describe('SLH bill reconciliation status', () => {
  it('derives the bill status from reconciled lines', () => {
    // 一条都没对 → 未对账；全对完 → 对账完成；中间 → 部分对账。
    expect(resolveSlhBillReconciliationStatus({ lineCount: 44, reconciledLineCount: 0 })).toBe('PENDING')
    expect(resolveSlhBillReconciliationStatus({ lineCount: 44, reconciledLineCount: 1 })).toBe('PARTIAL')
    expect(resolveSlhBillReconciliationStatus({ lineCount: 44, reconciledLineCount: 43 })).toBe('PARTIAL')
    expect(resolveSlhBillReconciliationStatus({ lineCount: 44, reconciledLineCount: 44 })).toBe('COMPLETED')
  })

  it('keeps the bill status valid on defensive inputs', () => {
    // 空账单按未对账处理，不影响「全部对账完成」的判定。
    expect(resolveSlhBillReconciliationStatus({ lineCount: 0, reconciledLineCount: 0 })).toBe('PENDING')
    // 脏数据（已对账行数超过总行数）按完成处理，不卡在部分对账。
    expect(resolveSlhBillReconciliationStatus({ lineCount: 3, reconciledLineCount: 5 })).toBe('COMPLETED')
    // 负数只作异常输入防御，不应被当成「部分对账」。
    expect(resolveSlhBillReconciliationStatus({ lineCount: 5, reconciledLineCount: -1 })).toBe('PENDING')
  })

  it('maps a line to two states by its reconciliation timestamp', () => {
    expect(resolveSlhBillLineReconciliationStatus(null)).toBe('PENDING')
    expect(resolveSlhBillLineReconciliationStatus(new Date('2026-09-27T00:00:00.000Z'))).toBe('RECONCILED')
  })
})

describe('SLH bill line posted status', () => {
  it('treats an early-posted active settlement as posted', () => {
    expect(resolveSlhBillLinePosted([settlement({ fundPostedAt: POSTED_AT })])).toBe(true)
  })

  it('treats a completed batch as posted even when fund_posted_at is empty', () => {
    // 完成批次正常入账的行不写 fund_posted_at：只认提前入账标记会漏掉这一半。
    expect(resolveSlhBillLinePosted([settlement({ completedAt: POSTED_AT })])).toBe(true)
  })

  it('keeps a reconciled line in progress unposted', () => {
    expect(resolveSlhBillLinePosted([settlement()])).toBe(false)
  })

  it('ignores superseded settlements and empty histories', () => {
    expect(resolveSlhBillLinePosted([])).toBe(false)
    expect(resolveSlhBillLinePosted([settlement({ status: 'SUPERSEDED', fundPostedAt: POSTED_AT })])).toBe(false)
  })

  it('posts when any active settlement of the line is posted', () => {
    expect(resolveSlhBillLinePosted([
      settlement({ status: 'SUPERSEDED', fundPostedAt: POSTED_AT }),
      settlement({ completedAt: POSTED_AT }),
    ])).toBe(true)
  })

  it('covers both posting paths and nothing else in the shared predicate', () => {
    expect(POSTED_BATCH_LINE_WHERE).toEqual({
      OR: [
        { fundPostedAt: { not: null } },
        { batch: { completedAt: { not: null } } },
      ],
    })
  })
})
