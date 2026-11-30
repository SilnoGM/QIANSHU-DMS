import assert from 'node:assert/strict'
// eslint-disable-next-line test/no-import-node-test -- 目标进度色阶是纯函数，使用 Node.js 内置 runner 校验边界。
import test from 'node:test'
import {
  completedDays,
  daysInMonth,
  resolveAnnualExpectedAmount,
  resolveMonthExpectedAmount,
  resolveShanghaiDateParts,
  resolveTargetProgressTone,
  targetProgressToneClass,
} from '../../src/views/system/sales-performance/target-progress.logic'

const NOVEMBER_30 = { year: 2026, month: 11, day: 30 }

test('业务日期按上海时区跨 UTC 边界解析', () => {
  assert.deepEqual(resolveShanghaiDateParts(new Date('2026-11-30T16:30:00.000Z')), {
    year: 2026,
    month: 12,
    day: 1,
  })
  assert.equal(daysInMonth(2026, 2), 28)
  assert.equal(daysInMonth(2024, 2), 29)
  assert.equal(completedDays(1), 0)
  assert.equal(completedDays(30), 29)
})

test('当前年年度应完成按年度均摊加本月已过完整天数', () => {
  const expected = resolveAnnualExpectedAmount({
    selectedYear: 2026,
    annualTargetAmount: '12000000.00',
    monthlyTargets: [{ month: 11, targetAmount: '1000000.00' }],
    businessDate: NOVEMBER_30,
  })
  assert.ok(expected !== null)
  assert.ok(Math.abs(expected - 10966666.666666666) < 0.000001)
})

test('本月目标为空时年度公式回退年度均摊', () => {
  const expected = resolveAnnualExpectedAmount({
    selectedYear: 2026,
    annualTargetAmount: '12000000.00',
    monthlyTargets: [],
    businessDate: NOVEMBER_30,
  })
  assert.ok(expected !== null)
  assert.ok(Math.abs(expected - 10966666.666666666) < 0.000001)
})

test('上一年按完整年度目标，未来年份不判色', () => {
  assert.equal(resolveAnnualExpectedAmount({
    selectedYear: 2025,
    annualTargetAmount: '12000000.00',
    monthlyTargets: [],
    businessDate: NOVEMBER_30,
  }), 12000000)
  assert.equal(resolveAnnualExpectedAmount({
    selectedYear: 2027,
    annualTargetAmount: '12000000.00',
    monthlyTargets: [],
    businessDate: NOVEMBER_30,
  }), null)
  assert.equal(resolveAnnualExpectedAmount({
    selectedYear: 2026,
    annualTargetAmount: null,
    monthlyTargets: [],
    businessDate: NOVEMBER_30,
  }), null)
})

test('月度应完成按已过月份整月、当前月完整天数折算', () => {
  assert.equal(resolveMonthExpectedAmount({
    selectedYear: 2026,
    month: 10,
    targetAmount: '1000000.00',
    businessDate: NOVEMBER_30,
  }), 1000000)
  const current = resolveMonthExpectedAmount({
    selectedYear: 2026,
    month: 11,
    targetAmount: '1000000.00',
    businessDate: NOVEMBER_30,
  })
  assert.ok(current !== null)
  assert.ok(Math.abs(current - 966666.6666666666) < 0.000001)
  assert.equal(resolveMonthExpectedAmount({
    selectedYear: 2026,
    month: 12,
    targetAmount: '1000000.00',
    businessDate: NOVEMBER_30,
  }), null)
  assert.equal(resolveMonthExpectedAmount({
    selectedYear: 2026,
    month: 1,
    targetAmount: null,
    businessDate: NOVEMBER_30,
  }), null)
})

test('上一年月份按整月目标判断', () => {
  assert.equal(resolveMonthExpectedAmount({
    selectedYear: 2025,
    month: 3,
    targetAmount: '1000000.00',
    businessDate: NOVEMBER_30,
  }), 1000000)
})

test('色阶边界：90% 琥珀、90% 以上绿色、80% 琥珀、80% 以下红色', () => {
  assert.equal(resolveTargetProgressTone('90.00', 100), 'warning')
  assert.equal(resolveTargetProgressTone('90.01', 100), 'success')
  assert.equal(resolveTargetProgressTone('100.00', 100), 'success')
  assert.equal(resolveTargetProgressTone('80.00', 100), 'warning')
  assert.equal(resolveTargetProgressTone('79.99', 100), 'danger')
  assert.equal(resolveTargetProgressTone('0.00', 100), 'danger')
  assert.equal(resolveTargetProgressTone('0.00', 0), 'neutral')
  assert.equal(resolveTargetProgressTone('0.00', null), 'neutral')
})

test('色阶映射到主题进度条类名', () => {
  assert.equal(targetProgressToneClass('success'), 'bg-primary')
  assert.equal(targetProgressToneClass('warning'), 'bg-amber-500')
  assert.equal(targetProgressToneClass('danger'), 'bg-destructive')
  assert.equal(targetProgressToneClass('neutral'), 'bg-muted-foreground')
})
