import {
  hashOperatingMiscExpenseRequestFingerprint,
  hashOperatingMiscExpenseRequestKey,
  normalizeOperatingMiscExpenseDraft,
  normalizeOperatingMiscExpenseReason,
  normalizeOperatingMiscExpenseRemark,
  resolveOperatingMiscSettlementMode,
} from './operating-misc-expense.logic'
import {
  OPERATING_MISC_EXPENSE_CATEGORY_VALUES,
  OPERATING_MISC_EXPENSE_SETTLEMENT_MODE_VALUES,
} from './operating-misc-expense.contract'

const USER_A = '11111111-1111-4111-8111-111111111111'
const USER_B = '22222222-2222-4222-8222-222222222222'
const MEDIA_ID = '33333333-3333-4333-8333-333333333333'

describe('operating misc expense contract and logic', () => {
  it('declares all twelve categories and derives settlement mode except for OTHER', () => {
    expect(OPERATING_MISC_EXPENSE_CATEGORY_VALUES).toEqual([
      'AD_ACCOUNT_OPENING',
      'ACCOUNT_PAGE_BM_LINE',
      'UNBAN_CERTIFICATION',
      'REPAIR',
      'RENT_PROPERTY',
      'UTILITY_AIRCON_HEAT',
      'OFFICE_DRINKING_WATER',
      'PUBLIC_VPN',
      'TAIWAN_ACCOUNT_TRANSFER',
      'MACHINE_VIEWING_SHARED',
      'DMS_DEVELOPMENT_MAINTENANCE',
      'OTHER',
    ])
    expect(OPERATING_MISC_EXPENSE_SETTLEMENT_MODE_VALUES).toEqual([
      'USER_COMPANY_SHARE',
      'COMPANY_FULL',
      'USER_FULL',
    ])
    for (const category of [
      'AD_ACCOUNT_OPENING',
      'ACCOUNT_PAGE_BM_LINE',
      'UNBAN_CERTIFICATION',
      'REPAIR',
      'PUBLIC_VPN',
      'TAIWAN_ACCOUNT_TRANSFER',
      'MACHINE_VIEWING_SHARED',
    ] as const) {
      expect(resolveOperatingMiscSettlementMode(category, undefined)).toBe('USER_COMPANY_SHARE')
    }
    for (const category of [
      'RENT_PROPERTY',
      'UTILITY_AIRCON_HEAT',
      'OFFICE_DRINKING_WATER',
      'DMS_DEVELOPMENT_MAINTENANCE',
    ] as const) {
      expect(resolveOperatingMiscSettlementMode(category, undefined)).toBe('COMPANY_FULL')
    }
    expect(resolveOperatingMiscSettlementMode('OTHER', 'COMPANY_FULL')).toBe('COMPANY_FULL')
    expect(resolveOperatingMiscSettlementMode('OTHER', 'USER_FULL')).toBe('USER_FULL')
    expect(resolveOperatingMiscSettlementMode('OTHER', 'USER_COMPANY_SHARE')).toBe('USER_COMPANY_SHARE')
    expect(() => resolveOperatingMiscSettlementMode('OTHER', undefined)).toThrow(RangeError)
    expect(() => resolveOperatingMiscSettlementMode('OTHER', 'UNKNOWN')).toThrow(RangeError)
    expect(() => resolveOperatingMiscSettlementMode('REPAIR', 'USER_COMPANY_SHARE')).toThrow(RangeError)
    expect(() => resolveOperatingMiscSettlementMode('RENT_PROPERTY', 'COMPANY_FULL')).toThrow(RangeError)
    expect(() => resolveOperatingMiscSettlementMode('DMS_DEVELOPMENT_MAINTENANCE', 'COMPANY_FULL')).toThrow(RangeError)
    expect(() => resolveOperatingMiscSettlementMode('DMS_DEVELOPMENT_MAINTENANCE', undefined)).not.toThrow()
  })

  it('normalizes split drafts and requires exact item sum', () => {
    const draft = normalizeOperatingMiscExpenseDraft({
      category: 'REPAIR',
      totalAmountCny: '100',
      remark: '  更换零件  ',
      paymentProofMediaAssetId: MEDIA_ID.toUpperCase(),
      items: [
        { userId: USER_B.toUpperCase(), amount: '40.0' },
        { userId: USER_A, amount: '60' },
      ],
    })
    expect(draft).toEqual({
      category: 'REPAIR',
      settlementMode: 'USER_COMPANY_SHARE',
      totalAmountCny: '100.00',
      remark: '更换零件',
      paymentProofMediaAssetId: MEDIA_ID,
      items: [
        { userId: USER_B, amount: '40.00' },
        { userId: USER_A, amount: '60.00' },
      ],
    })
    expect(() => normalizeOperatingMiscExpenseDraft({
      category: 'REPAIR',
      totalAmountCny: '100.00',
      paymentProofMediaAssetId: MEDIA_ID,
      items: [
        { userId: USER_A, amount: '60.00' },
        { userId: USER_B, amount: '39.99' },
      ],
    })).toThrow(RangeError)
    expect(() => normalizeOperatingMiscExpenseDraft({
      category: 'REPAIR',
      totalAmountCny: '100.00',
      paymentProofMediaAssetId: MEDIA_ID,
      items: [
        { userId: USER_A, amount: '50.00' },
        { userId: USER_A.toUpperCase(), amount: '50.00' },
      ],
    })).toThrow(RangeError)
    expect(() => normalizeOperatingMiscExpenseDraft({
      category: 'REPAIR',
      totalAmountCny: '100.00',
      paymentProofMediaAssetId: MEDIA_ID,
      items: [{ userId: USER_A, amount: '100.001' }],
    })).toThrow(RangeError)
    expect(() => normalizeOperatingMiscExpenseDraft({
      category: 'REPAIR',
      totalAmountCny: '100.00',
      paymentProofMediaAssetId: MEDIA_ID,
      items: [],
    })).toThrow(RangeError)
  })

  it('requires no items for company-full modes and supports user-full only through OTHER', () => {
    const draft = normalizeOperatingMiscExpenseDraft({
      category: 'RENT_PROPERTY',
      totalAmountCny: '250.5',
      paymentProofMediaAssetId: MEDIA_ID,
      items: [],
    })
    expect(draft.settlementMode).toBe('COMPANY_FULL')
    expect(draft.totalAmountCny).toBe('250.50')
    expect(draft.items).toEqual([])
    expect(() => normalizeOperatingMiscExpenseDraft({
      category: 'RENT_PROPERTY',
      totalAmountCny: '250.50',
      paymentProofMediaAssetId: MEDIA_ID,
      items: [{ userId: USER_A, amount: '250.50' }],
    })).toThrow(RangeError)
    expect(() => normalizeOperatingMiscExpenseDraft({
      category: 'UTILITY_AIRCON_HEAT',
      totalAmountCny: '250.50',
      paymentProofMediaAssetId: MEDIA_ID,
    })).not.toThrow()
    const dmsMaintenance = normalizeOperatingMiscExpenseDraft({
      category: 'DMS_DEVELOPMENT_MAINTENANCE',
      totalAmountCny: '1200',
      paymentProofMediaAssetId: MEDIA_ID,
      items: [],
    })
    expect(dmsMaintenance).toMatchObject({
      category: 'DMS_DEVELOPMENT_MAINTENANCE',
      settlementMode: 'COMPANY_FULL',
      totalAmountCny: '1200.00',
      items: [],
    })
    expect(() => normalizeOperatingMiscExpenseDraft({
      category: 'DMS_DEVELOPMENT_MAINTENANCE',
      totalAmountCny: '1200.00',
      paymentProofMediaAssetId: MEDIA_ID,
      items: [{ userId: USER_A, amount: '1200.00' }],
    })).toThrow(RangeError)
    const userFull = normalizeOperatingMiscExpenseDraft({
      category: 'OTHER',
      settlementMode: 'USER_FULL',
      totalAmountCny: '50',
      remark: '',
      paymentProofMediaAssetId: MEDIA_ID,
      items: [{ userId: USER_A, amount: '50' }],
    })
    expect(userFull).toMatchObject({
      category: 'OTHER',
      settlementMode: 'USER_FULL',
      remark: null,
      items: [{ userId: USER_A, amount: '50.00' }],
    })
    expect(() => normalizeOperatingMiscExpenseDraft({
      category: 'OTHER',
      settlementMode: 'USER_FULL',
      totalAmountCny: '50',
      paymentProofMediaAssetId: MEDIA_ID,
    })).toThrow(RangeError)
  })

  it('normalizes optional remark and required void reason', () => {
    expect(normalizeOperatingMiscExpenseRemark(undefined)).toBeNull()
    expect(normalizeOperatingMiscExpenseRemark('   ')).toBeNull()
    expect(normalizeOperatingMiscExpenseRemark(' 说明 ')).toBe('说明')
    expect(() => normalizeOperatingMiscExpenseRemark('x'.repeat(501))).toThrow(RangeError)
    expect(normalizeOperatingMiscExpenseReason(' 金额填错 ')).toBe('金额填错')
    expect(() => normalizeOperatingMiscExpenseReason('   ')).toThrow(RangeError)
    expect(() => normalizeOperatingMiscExpenseReason('x'.repeat(501))).toThrow(RangeError)
  })

  it('keys idempotency fingerprints without item order and changes with content', () => {
    const base = normalizeOperatingMiscExpenseDraft({
      category: 'REPAIR',
      totalAmountCny: '100',
      paymentProofMediaAssetId: MEDIA_ID,
      items: [
        { userId: USER_A, amount: '60' },
        { userId: USER_B, amount: '40' },
      ],
    })
    const reordered = normalizeOperatingMiscExpenseDraft({
      category: 'REPAIR',
      totalAmountCny: '100.00',
      paymentProofMediaAssetId: MEDIA_ID,
      items: [
        { userId: USER_B, amount: '40.00' },
        { userId: USER_A, amount: '60.00' },
      ],
    })
    const changed = normalizeOperatingMiscExpenseDraft({
      category: 'REPAIR',
      totalAmountCny: '100',
      remark: '补充说明',
      paymentProofMediaAssetId: MEDIA_ID,
      items: [
        { userId: USER_A, amount: '60' },
        { userId: USER_B, amount: '40' },
      ],
    })
    expect(Buffer.from(hashOperatingMiscExpenseRequestFingerprint(USER_A, 'key-1', base)).equals(
      Buffer.from(hashOperatingMiscExpenseRequestFingerprint(USER_A, 'key-1', reordered)),
    )).toBe(true)
    expect(Buffer.from(hashOperatingMiscExpenseRequestFingerprint(USER_A, 'key-1', base)).equals(
      Buffer.from(hashOperatingMiscExpenseRequestFingerprint(USER_A, 'key-1', changed)),
    )).toBe(false)
    expect(hashOperatingMiscExpenseRequestKey('key-1')).toHaveLength(32)
    expect(hashOperatingMiscExpenseRequestKey('key-2')).not.toEqual(hashOperatingMiscExpenseRequestKey('key-1'))
  })
})
