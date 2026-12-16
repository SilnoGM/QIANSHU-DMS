import {
  daysInMonth,
  formatMachineViewingDate,
  hashMachineViewingRequestKey,
  MachineViewingValidationError,
  machineViewingChangeEntries,
  machineViewingChangedFields,
  normalizeMachineViewingCreate,
  normalizeMachineViewingOptionalText,
  normalizeMachineViewingStatusTransition,
  normalizeMachineViewingText,
  normalizeMachineViewingUpdate,
  parseMachineViewingDateOnly,
  requireMachineViewingRequestKey,
  resolveMachineViewingDate,
  resolveMachineViewingTransition,
  sameMachineViewingPayload,
  shanghaiCalendarDate,
  type MachineViewingCreateInput,
  type MachineViewingUpdateInput,
} from './machine-viewing.logic'

const CREATE_INPUT: MachineViewingCreateInput = {
  site: 'NEW_TAIPEI_LINKOU',
  machineType: 'MINI_TILLER',
  appointmentMonth: 11,
  appointmentDay: 5,
  period: 'PM',
  hour: 3,
  customerName: '陈先生',
  customerPhone: '0912-345-678',
  contactPerson: '李华',
}

function createInput(overrides: Partial<MachineViewingCreateInput> = {}): MachineViewingCreateInput {
  return { ...CREATE_INPUT, ...overrides }
}

describe('machine viewing calendar resolution', () => {
  it('reads the Shanghai calendar date, not the UTC date', () => {
    // 2026-11-05T16:30Z === 2026-11-06 00:30 上海
    expect(shanghaiCalendarDate(new Date('2026-11-05T16:30:00.000Z'))).toEqual({
      year: 2026,
      month: 11,
      day: 6,
    })
  })

  it('keeps the current year for today and later dates', () => {
    const now = new Date('2026-11-05T02:00:00.000Z')
    expect(formatMachineViewingDate(resolveMachineViewingDate(11, 5, now))).toBe('2026-11-05')
    expect(formatMachineViewingDate(resolveMachineViewingDate(11, 20, now))).toBe('2026-11-20')
    expect(formatMachineViewingDate(resolveMachineViewingDate(12, 31, now))).toBe('2026-12-31')
  })

  it('rolls an already-past month/day into the next year', () => {
    const now = new Date('2026-11-05T02:00:00.000Z')
    expect(formatMachineViewingDate(resolveMachineViewingDate(11, 4, now))).toBe('2027-11-04')
    expect(formatMachineViewingDate(resolveMachineViewingDate(1, 5, now))).toBe('2027-01-05')
  })

  it('rolls over at the Shanghai month/day boundary even when UTC is still the previous day', () => {
    // 上海已经是 11-06，UTC 仍是 11-05：月/日为 11-05 时必须顺延到 2027。
    const now = new Date('2026-11-05T16:30:00.000Z')
    expect(formatMachineViewingDate(resolveMachineViewingDate(11, 5, now))).toBe('2027-11-05')
  })

  it('validates the day against the resolved year, including leap day', () => {
    const leapYearNow = new Date('2028-01-10T02:00:00.000Z')
    expect(formatMachineViewingDate(resolveMachineViewingDate(2, 29, leapYearNow))).toBe('2028-02-29')

    // 2029 不是闰年：2/29 落到顺延后的年份时必须被拒绝。
    const afterLeapYear = new Date('2028-03-01T02:00:00.000Z')
    expect(() => resolveMachineViewingDate(2, 29, afterLeapYear)).toThrow(MachineViewingValidationError)
  })

  it('rejects impossible month and day values', () => {
    const now = new Date('2026-11-05T02:00:00.000Z')
    expect(() => resolveMachineViewingDate(0, 5, now)).toThrow(MachineViewingValidationError)
    expect(() => resolveMachineViewingDate(13, 5, now)).toThrow(MachineViewingValidationError)
    expect(() => resolveMachineViewingDate(2, 31, now)).toThrow(MachineViewingValidationError)
    expect(() => resolveMachineViewingDate(6, 31, now)).toThrow(MachineViewingValidationError)
    expect(() => resolveMachineViewingDate(4, 31, now)).toThrow(MachineViewingValidationError)
  })

  it('counts month days from a real calendar', () => {
    expect(daysInMonth(2026, 2)).toBe(28)
    expect(daysInMonth(2028, 2)).toBe(29)
    expect(daysInMonth(2026, 4)).toBe(30)
    expect(daysInMonth(2026, 12)).toBe(31)
  })
})

describe('machine viewing input normalization', () => {
  it('trims required text and rejects blank values', () => {
    expect(normalizeMachineViewingText('  陈先生 ', 128, '客户姓名')).toBe('陈先生')
    expect(() => normalizeMachineViewingText('   ', 128, '客户姓名')).toThrow(MachineViewingValidationError)
    expect(() => normalizeMachineViewingText('陈'.repeat(129), 128, '客户姓名')).toThrow(MachineViewingValidationError)
  })

  it('treats a blank optional phone as not provided', () => {
    expect(normalizeMachineViewingOptionalText('  ', 64, '客户电话')).toBeNull()
    expect(normalizeMachineViewingOptionalText(undefined, 64, '客户电话')).toBeNull()
    expect(normalizeMachineViewingOptionalText(' 0912-345-678 ', 64, '客户电话')).toBe('0912-345-678')
  })

  it('accepts an omitted hour and rejects an out-of-range hour', () => {
    const now = new Date('2026-11-05T02:00:00.000Z')
    const withoutHour = normalizeMachineViewingCreate(createInput({ hour: undefined }), now)
    expect(withoutHour.hour).toBeNull()

    for (const hour of [0, 13, 1.5, Number.NaN]) {
      expect(() => normalizeMachineViewingCreate(createInput({ hour }), now)).toThrow(MachineViewingValidationError)
    }
    expect(normalizeMachineViewingCreate(createInput({ hour: 12 }), now).hour).toBe(12)
  })

  it('rejects an unknown site, machine type or period', () => {
    const now = new Date('2026-11-05T02:00:00.000Z')
    expect(() => normalizeMachineViewingCreate(createInput({ site: 'TAIPEI' }), now)).toThrow(MachineViewingValidationError)
    expect(() => normalizeMachineViewingCreate(createInput({ machineType: 'TRACTOR' }), now)).toThrow(MachineViewingValidationError)
    expect(() => normalizeMachineViewingCreate(createInput({ period: 'NOON' }), now)).toThrow(MachineViewingValidationError)
  })

  it('stores the resolved date, not the raw month/day', () => {
    const now = new Date('2026-11-05T02:00:00.000Z')
    const normalized = normalizeMachineViewingCreate(createInput({ appointmentMonth: 1, appointmentDay: 5 }), now)
    expect(formatMachineViewingDate(normalized.appointmentDate)).toBe('2027-01-05')
  })
})

describe('machine viewing idempotency helpers', () => {
  it('accepts a uuid request key and lowercases it', () => {
    expect(requireMachineViewingRequestKey('3F2504E0-4F89-41D3-9A0C-0305E82C3301'))
      .toBe('3f2504e0-4f89-41d3-9a0c-0305e82c3301')
    expect(() => requireMachineViewingRequestKey('not-a-uuid')).toThrow(MachineViewingValidationError)
    expect(() => requireMachineViewingRequestKey(undefined)).toThrow(MachineViewingValidationError)
    expect(() => requireMachineViewingRequestKey(42)).toThrow(MachineViewingValidationError)
  })

  it('hashes the request key into 32 bytes', () => {
    expect(hashMachineViewingRequestKey('abc')).toHaveLength(32)
  })

  it('requires every immutable field to match on replay', () => {
    const now = new Date('2026-11-05T02:00:00.000Z')
    const normalized = normalizeMachineViewingCreate(createInput(), now)
    const previous = {
      site: normalized.site,
      machineType: normalized.machineType,
      appointmentDate: normalized.appointmentDate,
      period: normalized.period,
      hour: normalized.hour,
      customerName: normalized.customerName,
      customerPhone: normalized.customerPhone,
      contactPerson: normalized.contactPerson,
      remark: normalized.remark,
      photos: normalized.photos,
    }
    expect(sameMachineViewingPayload(previous, normalized)).toBe(true)
    expect(sameMachineViewingPayload({ ...previous, customerName: '林小姐' }, normalized)).toBe(false)
    expect(sameMachineViewingPayload({ ...previous, hour: null }, normalized)).toBe(false)
    expect(sameMachineViewingPayload({ ...previous, appointmentDate: new Date('2026-11-06T00:00:00.000Z') }, normalized)).toBe(false)
    expect(sameMachineViewingPayload({ ...previous, remark: '客户改口' }, normalized)).toBe(false)
    expect(sameMachineViewingPayload({
      ...previous,
      photos: [{ sourceMediaAssetId: '11111111-1111-4111-8111-111111111111', canTestRun: false }],
    }, normalized)).toBe(false)
  })
})

describe('machine viewing remark and photos normalization', () => {
  const SOURCE_A = '11111111-1111-4111-8111-111111111111'
  const SOURCE_B = '22222222-2222-4222-8222-222222222222'
  const SOURCE_C = '33333333-3333-4333-8333-333333333333'
  const SOURCE_D = '44444444-4444-4444-8444-444444444444'

  it('normalizes optional remark and defaults photo testability to false', () => {
    const normalized = normalizeMachineViewingCreate(createInput({
      remark: ' 客户想看两台 ',
      photos: [{ sourceMediaAssetId: SOURCE_A.toUpperCase() }, { sourceMediaAssetId: SOURCE_B, canTestRun: true }],
    }), NOW)
    expect(normalized.remark).toBe('客户想看两台')
    expect(normalized.photos).toEqual([
      { sourceMediaAssetId: SOURCE_A, canTestRun: false },
      { sourceMediaAssetId: SOURCE_B, canTestRun: true },
    ])

    const blank = normalizeMachineViewingCreate(createInput({ remark: '   ', photos: [] }), NOW)
    expect(blank.remark).toBeNull()
    expect(blank.photos).toEqual([])
  })

  it('rejects more than three photos, duplicates and malformed asset ids', () => {
    expect(() => normalizeMachineViewingCreate(createInput({
      photos: [SOURCE_A, SOURCE_B, SOURCE_C, SOURCE_D].map(sourceMediaAssetId => ({ sourceMediaAssetId })),
    }), NOW)).toThrow('照片最多上传 3 张')
    expect(() => normalizeMachineViewingCreate(createInput({
      photos: [{ sourceMediaAssetId: SOURCE_A }, { sourceMediaAssetId: SOURCE_A.toUpperCase() }],
    }), NOW)).toThrow('照片不能重复')
    expect(() => normalizeMachineViewingCreate(createInput({
      photos: [{ sourceMediaAssetId: 'not-a-uuid' }],
    }), NOW)).toThrow(MachineViewingValidationError)
  })

  it('rejects remarks longer than 100 code points', () => {
    expect(() => normalizeMachineViewingCreate(createInput({ remark: '字'.repeat(101) }), NOW))
      .toThrow('备注不能超过 100 个字符')
    expect(normalizeMachineViewingCreate(createInput({ remark: '字'.repeat(100) }), NOW).remark)
      .toBe('字'.repeat(100))
  })

  it('tracks remark and photo changes including order and testability toggles', () => {
    const normalized = normalizeMachineViewingUpdate(updateInput({
      remark: ' 新备注 ',
      photos: [
        { sourceMediaAssetId: SOURCE_B, canTestRun: true },
        { sourceMediaAssetId: SOURCE_A, canTestRun: false },
      ],
    }), NOW)
    const previous = {
      site: 'NEW_TAIPEI_LINKOU',
      machineType: 'MINI_TILLER',
      appointmentDate: new Date('2026-11-20T00:00:00.000Z'),
      period: 'PM',
      hour: 3,
      customerName: '陈先生',
      customerPhone: '0912-345-678',
      contactPerson: '李华',
      remark: '旧备注',
      photos: [
        { sourceMediaAssetId: SOURCE_A, canTestRun: false },
        { sourceMediaAssetId: SOURCE_B, canTestRun: false },
      ],
    }
    expect(machineViewingChangedFields(previous, normalized)).toEqual(['remark', 'photos'])
    expect(machineViewingChangeEntries(previous, normalized)).toEqual([
      { field: 'remark', from: '旧备注', to: '新备注' },
      { field: 'photos', from: `${SOURCE_A}:0,${SOURCE_B}:0`, to: `${SOURCE_B}:1,${SOURCE_A}:0` },
    ])
  })
})

const UPDATE_INPUT: MachineViewingUpdateInput = {
  site: 'NEW_TAIPEI_LINKOU',
  machineType: 'MINI_TILLER',
  appointmentDate: '2026-11-20',
  period: 'PM',
  hour: 3,
  customerName: '陈先生',
  customerPhone: '0912-345-678',
  contactPerson: '李华',
}

function updateInput(overrides: Partial<MachineViewingUpdateInput> = {}): MachineViewingUpdateInput {
  return { ...UPDATE_INPUT, ...overrides }
}

const NOW = new Date('2026-11-05T02:00:00.000Z')

describe('machine viewing update normalization', () => {
  it('parses only real calendar dates', () => {
    expect(formatMachineViewingDate(parseMachineViewingDateOnly('2026-11-20', '预约日期'))).toBe('2026-11-20')
    for (const value of ['2026-02-31', '2026-13-01', '2026-1-1', '20261120', '2026-11-20T00:00:00Z']) {
      expect(() => parseMachineViewingDateOnly(value, '预约日期')).toThrow(MachineViewingValidationError)
    }
  })

  it('keeps an unchanged cross-year date and rejects past dates', () => {
    const normalized = normalizeMachineViewingUpdate(updateInput({ appointmentDate: '2027-01-05' }), NOW)
    expect(formatMachineViewingDate(normalized.appointmentDate)).toBe('2027-01-05')

    expect(() => normalizeMachineViewingUpdate(updateInput({ appointmentDate: '2026-11-04' }), NOW))
      .toThrow('预约日期不能早于今天')
    // 只允许今年或明年，避免手工请求写入远期预约。
    expect(() => normalizeMachineViewingUpdate(updateInput({ appointmentDate: '2028-01-05' }), NOW))
      .toThrow('预约日期只能选择今年或明年')
  })

  it('re-derives changed fields from before/after values', () => {
    const normalized = normalizeMachineViewingUpdate(
      updateInput({ customerName: ' 林小姐 ', hour: undefined }),
      NOW,
    )
    const previous = {
      site: 'NEW_TAIPEI_LINKOU',
      machineType: 'MINI_TILLER',
      appointmentDate: new Date('2026-11-20T00:00:00.000Z'),
      period: 'PM',
      hour: 3,
      customerName: '陈先生',
      customerPhone: '0912-345-678',
      contactPerson: '李华',
      remark: null,
      photos: [],
    }
    expect(machineViewingChangedFields(previous, normalized)).toEqual(['hour', 'customerName'])
    expect(machineViewingChangeEntries(previous, normalized)).toEqual([
      { field: 'hour', from: '3', to: null },
      { field: 'customerName', from: '陈先生', to: '林小姐' },
    ])
  })
})

describe('machine viewing status transitions', () => {
  it('requires feedback for FEEDBACK_GIVEN and rejects cross-field noise', () => {
    expect(normalizeMachineViewingStatusTransition({ status: 'FEEDBACK_GIVEN', feedback: ' 客户已到场 ' }))
      .toEqual({ status: 'FEEDBACK_GIVEN', feedback: '客户已到场', cancelReason: null })

    expect(() => normalizeMachineViewingStatusTransition({ status: 'FEEDBACK_GIVEN' }))
      .toThrow('反馈内容不能为空')
    expect(() => normalizeMachineViewingStatusTransition({ status: 'FEEDBACK_GIVEN', feedback: 'ok', cancelReason: '不想看' }))
      .toThrow(MachineViewingValidationError)
    expect(() => normalizeMachineViewingStatusTransition({ status: 'APPOINTED', feedback: 'ok' }))
      .toThrow(MachineViewingValidationError)
    expect(() => normalizeMachineViewingStatusTransition({ status: 'CANCELLED', feedback: 'ok' }))
      .toThrow(MachineViewingValidationError)
    expect(() => normalizeMachineViewingStatusTransition({ status: 'PENDING_APPOINTMENT' }))
      .toThrow('预约状态无效')
    expect(normalizeMachineViewingStatusTransition({ status: 'CANCELLED', cancelReason: '   ' }))
      .toEqual({ status: 'CANCELLED', feedback: null, cancelReason: null })
  })

  it('allows only the strict forward path and cancellation before feedback', () => {
    expect(resolveMachineViewingTransition('PENDING_APPOINTMENT', 'APPOINTED')).toBe('TRANSITION')
    expect(resolveMachineViewingTransition('APPOINTED', 'FEEDBACK_GIVEN')).toBe('TRANSITION')
    expect(resolveMachineViewingTransition('PENDING_APPOINTMENT', 'CANCELLED')).toBe('TRANSITION')
    expect(resolveMachineViewingTransition('APPOINTED', 'CANCELLED')).toBe('TRANSITION')
    expect(resolveMachineViewingTransition('FEEDBACK_GIVEN', 'FEEDBACK_GIVEN')).toBe('FEEDBACK_EDIT')
    expect(resolveMachineViewingTransition('APPOINTED', 'APPOINTED')).toBe('NOOP')
    expect(resolveMachineViewingTransition('CANCELLED', 'CANCELLED')).toBe('NOOP')

    expect(resolveMachineViewingTransition('PENDING_APPOINTMENT', 'FEEDBACK_GIVEN')).toBe('INVALID')
    expect(resolveMachineViewingTransition('CANCELLED', 'APPOINTED')).toBe('INVALID')
    expect(resolveMachineViewingTransition('FEEDBACK_GIVEN', 'CANCELLED')).toBe('INVALID')
    expect(resolveMachineViewingTransition('FEEDBACK_GIVEN', 'APPOINTED')).toBe('INVALID')
  })
})
