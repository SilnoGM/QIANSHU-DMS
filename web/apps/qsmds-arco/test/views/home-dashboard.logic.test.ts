import assert from 'node:assert/strict'
// eslint-disable-next-line test/no-import-node-test -- 首页纯函数使用 Node.js 内置 runner 校验金额、进度与版本摘要。
import test from 'node:test'
import {
  clampProgressPercent,
  formatComparisonPercent,
  formatLeaderboardAmount,
  formatPercent,
  formatTwdAmount,
  formatTwdFull,
  relativeTime,
  remainingAmount,
  versionCategoryLabel,
  versionPrimaryCategory,
  versionSummary,
} from '../../src/views/operations-report/personal-home/home.logic'

test('首页台币金额按万/亿缩写，完整金额保留两位小数', () => {
  assert.equal(formatTwdAmount('500000.00'), 'NT$50万')
  assert.equal(formatTwdAmount('86500.00'), 'NT$8.7万')
  assert.equal(formatTwdAmount('10000000.00'), 'NT$1,000万')
  assert.equal(formatTwdAmount('99999000.00'), 'NT$9,999.9万')
  assert.equal(formatTwdAmount('99999999.00'), 'NT$1亿')
  assert.equal(formatTwdAmount('100000000.00'), 'NT$1亿')
  assert.equal(formatTwdAmount('162200100.00'), 'NT$1.622亿')
  assert.equal(formatTwdAmount('1234.00'), 'NT$1,234')
  assert.equal(formatTwdAmount('0.00'), 'NT$0')
  assert.equal(formatTwdAmount(null), '—')
  assert.equal(formatTwdFull('500000.00'), 'NT$500,000.00')
  assert.equal(formatTwdFull(null), '—')
})

test('排行榜金额使用万并保留一位小数，零值显示 NT$0', () => {
  assert.equal(formatLeaderboardAmount('7105000.00'), 'NT$710.5 万')
  assert.equal(formatLeaderboardAmount('5070000.00'), 'NT$507.0 万')
  assert.equal(formatLeaderboardAmount('0.00'), 'NT$0')
  assert.equal(formatLeaderboardAmount('1.00'), 'NT$1')
  assert.equal(formatLeaderboardAmount(null), 'NT$0')
})

test('完成率、进度环与差额使用同一口径', () => {
  assert.equal(formatPercent('78.5'), '78.5%')
  assert.equal(formatPercent(null), '—')
  assert.equal(clampProgressPercent('78.5'), 78.5)
  assert.equal(clampProgressPercent('120.0'), 100)
  assert.equal(clampProgressPercent('-5'), 0)
  assert.equal(clampProgressPercent(null), 0)
  assert.equal(remainingAmount('392500.00', '500000.00'), '107500.00')
  assert.equal(remainingAmount('600000.00', '500000.00'), '-100000.00')
  assert.equal(remainingAmount('1.00', null), '—')
})

test('涨跌幅按方向格式化，零值与空基数使用中性展示', () => {
  assert.deepEqual(formatComparisonPercent('12.3456'), { direction: 'up', text: '↑12.35%' })
  assert.deepEqual(formatComparisonPercent('-5.6'), { direction: 'down', text: '↓5.60%' })
  assert.deepEqual(formatComparisonPercent('0.006'), { direction: 'up', text: '↑0.01%' })
  assert.deepEqual(formatComparisonPercent('-0.004'), { direction: 'flat', text: '→0.00%' })
  assert.deepEqual(formatComparisonPercent('0.00'), { direction: 'flat', text: '→0.00%' })
  assert.equal(formatComparisonPercent(null), null)
  assert.equal(formatComparisonPercent(undefined), null)
  assert.equal(formatComparisonPercent(''), null)
  assert.equal(formatComparisonPercent('abc'), null)
})

test('相对时间覆盖刚刚、分钟、小时与日期', () => {
  const now = new Date('2026-11-29T12:00:00.000Z')
  assert.equal(relativeTime('2026-11-29T11:59:30.000Z', now), '刚刚')
  assert.equal(relativeTime('2026-11-29T11:35:00.000Z', now), '25 分钟前')
  assert.equal(relativeTime('2026-11-29T10:00:00.000Z', now), '2 小时前')
  assert.equal(relativeTime('2026-11-27T10:00:00.000Z', now), '11-27')
  assert.equal(relativeTime('2025-12-31T10:00:00.000Z', now), '2025-12-31')
})

test('版本分类与摘要使用短标签并剥离角色前缀', () => {
  assert.equal(versionCategoryLabel('功能新增'), '功能')
  assert.equal(versionCategoryLabel('功能优化'), '优化')
  assert.equal(versionCategoryLabel('缺陷修复'), '修复')
  assert.equal(versionCategoryLabel('已知问题'), '问题')
  assert.equal(versionCategoryLabel('对账'), '变更')

  const entry = {
    version: '1.8.3',
    sections: [
      { title: '缺陷修复', items: ['【系统管理员】修复 A', '【运营人员】修复 B'] },
      { title: '功能新增', items: ['新功能 C'] },
    ],
  }
  assert.equal(versionPrimaryCategory(entry), '修复')
  assert.deepEqual(versionSummary(entry, 2), ['修复 A', '修复 B'])
  assert.deepEqual(versionSummary(entry, 3), ['修复 A', '修复 B', '新功能 C'])

  const emptyEntry = { version: '2.2.12', sections: [] }
  assert.equal(versionPrimaryCategory(emptyEntry), '维护')
  assert.deepEqual(versionSummary(emptyEntry), [])
})
