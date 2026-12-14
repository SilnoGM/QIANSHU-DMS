import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
// eslint-disable-next-line test/no-import-node-test -- 执行首页出单日历脚本，核实真实查询参数、日期选择与窄屏弹窗边界。
import test from 'node:test'
import { runInNewContext } from 'node:vm'
import ts from 'typescript'
import { computed, effectScope, nextTick, ref } from 'vue'
import { formatComparisonPercent } from '../../src/views/operations-report/personal-home/home.logic'

interface CalendarQuery {
  month: string
  date: string
}

function shanghaiTodayKey(): string {
  const parts = new Intl.DateTimeFormat('en-US', {
    timeZone: 'Asia/Shanghai',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).formatToParts(new Date())
  const part = (type: string): string => parts.find(item => item.type === type)?.value ?? ''
  return `${part('year')}-${part('month')}-${part('day')}`
}

function previousMonthKey(month: string): string {
  const [year, monthNumber] = month.split('-').map(Number)
  const previous = new Date(Date.UTC(year!, monthNumber! - 2, 1))
  return `${previous.getUTCFullYear()}-${String(previous.getUTCMonth() + 1).padStart(2, '0')}`
}

async function fixture(options: { management?: boolean, read?: boolean, narrow?: boolean } = {}) {
  const source = await readFile(new URL('../../src/views/operations-report/personal-home/components/HomeOrderCalendar.vue', import.meta.url), 'utf8')
  const script = source.split('<script setup lang="ts">')[1]!.split('</script>')[0]!.replace(/^import[\s\S]*?from ['"][^'"]+['"]\s*$/gm, '')
  const read = ref(options.read ?? true)
  const permissions = new Set<string>(read.value ? ['sales-orders:read'] : [])
  if (read.value && options.management === true) {
    permissions.add('sales-performance:read-team')
  }
  const calls: Array<{ query: CalendarQuery, signal: AbortSignal }> = []
  const lifecycle: Record<string, () => void> = {}
  const mediaListeners: Array<(event: { matches: boolean }) => void> = []
  const media = { matches: options.narrow ?? false }
  const todayKey = shanghaiTodayKey()
  const api = {
    calendar: async (query: CalendarQuery, signal: AbortSignal) => {
      calls.push({ query, signal })
      const month = query.month
      return {
        data: {
          month,
          currencyCode: 'TWD',
          summary: {
            orderCount: 2,
            salesAmount: '12500.00',
            averageOrderValue: '6250.00',
            salesAmountYearOverYearPercent: '12.34',
            salesAmountMonthOverMonthPercent: '-5.67',
            salesAmountPreviousMonthSamePeriodPercent: '3.21',
          },
          days: [
            { date: `${month}-04`, orderCount: 1, salesAmount: '10000.00' },
            { date: `${month}-05`, orderCount: 1, salesAmount: '2500.00' },
          ],
          dayComparisons: [
            {
              date: `${month}-04`,
              previousDayDate: `${month}-03`,
              salesAmountDayOverDayPercent: '50.00',
              previousMonthSameDayDate: `${previousMonthKey(month)}-04`,
              salesAmountPreviousMonthSameDayPercent: '-25.00',
            },
            {
              date: `${month}-05`,
              previousDayDate: `${month}-04`,
              salesAmountDayOverDayPercent: '-10.00',
              previousMonthSameDayDate: `${previousMonthKey(month)}-05`,
              salesAmountPreviousMonthSameDayPercent: null,
            },
          ],
          selectedDate: query.date,
          todayComparison: {
            date: todayKey,
            previousMonthDate: '2026-11-14',
            salesAmountMonthOverMonthPercent: '8.90',
          },
          orders: query.date === `${month}-04`
            ? [{
                id: 'order-1',
                orderNo: 'SO/20261104-00001',
                issuerName: '李广达',
                issuerAvatarUrl: 'https://dms.example.com/api/profile/avatars/11111111-1111-4111-8111-111111111111/content',
                customerName: '测试客户',
                occurredAt: '2026-11-04T03:53:00.000Z',
                amount: '10000.00',
              }]
            : [],
        },
      }
    },
  }
  const scope = effectScope()
  const state = scope.run(() => runInNewContext(ts.transpileModule(`${script}\n;({ todayKey, canRead, currentMonth, selectedDate, calendar, summary, calendarCells, orders, selectedDay, isNarrow, detailModalOpen, loadCalendar, shiftMonth, goToday, selectDate, formatAmount, heatClass, legendLabels, truncateCustomerName, salesAmountYearOverYearComparison, salesAmountComparison, salesAmountPreviousMonthSamePeriodComparison, selectedDayComparison, previousMonthSameDayComparison, previousDayComparison, previousDayHint, previousMonthSameDayHint })`, { compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.None } }).outputText, {
    AbortController,
    computed,
    ref,
    formatComparisonPercent,
    useI18n: () => ({ t: (key: string) => key }),
    useAppAuth: () => ({
      auth: (value: string | string[]) => {
        const values = Array.isArray(value) ? value : [value]
        return values.some(item => item === '' || permissions.has(item))
      },
    }),
    salesOrdersApi: api,
    getApiClientFailureMessage: (failure: unknown, fallback: string) => failure instanceof Error ? failure.message : fallback,
    window: {
      matchMedia: () => ({
        matches: media.matches,
        addEventListener: (_event: string, listener: (event: { matches: boolean }) => void) => mediaListeners.push(listener),
        removeEventListener: () => {},
      }),
    },
    defineOptions: () => {},
    onMounted: (callback: () => void) => lifecycle.mount = callback,
    onBeforeUnmount: (callback: () => void) => lifecycle.unmount = callback,
  })) as {
    todayKey: string
    canRead: { value: boolean }
    currentMonth: { value: string }
    selectedDate: { value: string }
    calendar: { value: any }
    summary: { value: any }
    calendarCells: { value: Array<{ date: string, heatClass: string, isSelected: boolean } | null> }
    orders: { value: Array<{ issuerName: string, issuerAvatarUrl: string | null, customerName: string, amount: string }> }
    selectedDay: { value: { orderCount: number, salesAmount: string } }
    isNarrow: { value: boolean }
    detailModalOpen: { value: boolean }
    loadCalendar: (mode?: 'month' | 'detail') => Promise<void>
    shiftMonth: (offset: number) => void
    goToday: () => void
    selectDate: (date: string) => void
    formatAmount: (value: string | null | undefined, compact?: boolean) => string
    heatClass: (amount: number) => string
    legendLabels: { value: { low: string, mid: string, high: string } }
    truncateCustomerName: (value: string) => string
    salesAmountYearOverYearComparison: { value: { direction: string, text: string } | null }
    salesAmountComparison: { value: { direction: string, text: string } | null }
    salesAmountPreviousMonthSamePeriodComparison: { value: { direction: string, text: string } | null }
    selectedDayComparison: { value: { date: string, previousDayDate: string, salesAmountDayOverDayPercent: string | null, previousMonthSameDayDate: string | null, salesAmountPreviousMonthSameDayPercent: string | null } | null }
    previousMonthSameDayComparison: { value: { direction: string, text: string } | null }
    previousDayComparison: { value: { direction: string, text: string } | null }
    previousDayHint: { value: string | null }
    previousMonthSameDayHint: { value: string | null }
  }
  lifecycle.mount!()
  await nextTick()
  await new Promise(resolve => setImmediate(resolve))
  return {
    state,
    read,
    calls,
    media,
    mediaListeners,
    dispose: () => {
      lifecycle.unmount!()
      scope.stop()
    },
  }
}

test('首页出单日历按当前月份与今天读取真实订单并渲染汇总与热力格', async (context) => {
  const f = await fixture()
  context.after(f.dispose)
  const todayKey = f.state.todayKey
  assert.equal(f.calls.length, 1)
  assert.equal(f.calls[0]!.query.month, todayKey.slice(0, 7))
  assert.equal(f.calls[0]!.query.date, todayKey)
  assert.equal(f.state.summary.value.orderCount, 2)
  assert.equal(f.state.summary.value.salesAmount, '12500.00')
  assert.equal(f.state.calendarCells.value.find(cell => cell?.date === `${todayKey.slice(0, 7)}-04`)?.heatClass, 'heat-low')
  assert.equal(f.state.calendarCells.value.find(cell => cell?.date === todayKey)?.isSelected, true)
})

test('本月指标展示同比、环比与较上月同期', async (context) => {
  const f = await fixture()
  context.after(f.dispose)
  assert.deepEqual(f.state.salesAmountYearOverYearComparison.value, { direction: 'up', text: '↑12.34%' })
  assert.deepEqual(f.state.salesAmountComparison.value, { direction: 'down', text: '↓5.67%' })
  assert.deepEqual(f.state.salesAmountPreviousMonthSamePeriodComparison.value, { direction: 'up', text: '↑3.21%' })
})

test('月涨跌幅放在图例行右侧，明细涨跌幅在当日记录下方', async () => {
  const source = await readFile(new URL('../../src/views/operations-report/personal-home/components/HomeOrderCalendar.vue', import.meta.url), 'utf8')
  const locale = JSON.parse(await readFile(new URL('../../src/locales/lang/home/zh-cn.json', import.meta.url), 'utf8')) as {
    home: { orderCalendar: Record<string, string> }
  }
  const headerStart = source.indexOf('<header class="calendar-head">')
  assert.ok(headerStart >= 0)
  const header = source.slice(headerStart, source.indexOf('</header>', headerStart))
  // 标题行只保留标题与月份切换器，月级涨跌幅移到图例行右侧。
  assert.doesNotMatch(header, /summary-trend/u)
  assert.equal(source.match(/class="summary-trend"/gu)?.length, 3)
  assert.match(source, /class="summary-trends"/u)
  assert.match(source, /trendYearOverYear/u)
  assert.match(source, /trendMonthOverMonth/u)
  assert.match(source, /trendPreviousMonthSamePeriod/u)
  assert.match(source, /trendPreviousMonthSamePeriodHint/u)
  // 同比提示需要带月份数字（较去年N月）。
  assert.match(source, /month: monthDate\.month/u)
  // 三组月统计与两处日统计（桌面 + 窄屏）都用 FaTooltip 解释含义，不再使用原生 title。
  assert.equal(source.match(/<FaTooltip/gu)?.length, 10)
  assert.doesNotMatch(source, /:title="t\('home\.orderCalendar\.trend/u)
  assert.doesNotMatch(source, /:title="previousMonthSameDayHint|:title="previousDayHint/u)
  // 图例在左、月涨跌幅在右，且不再显示「点击日期查看明细」提示。
  const legendStart = source.indexOf('<div class="calendar-legend">')
  assert.ok(legendStart >= 0)
  const legend = source.slice(legendStart, source.indexOf('</section>', legendStart))
  assert.ok(legend.indexOf('legend-items') < legend.indexOf('summary-trends'))
  assert.equal(locale.home.orderCalendar.clickHint, undefined)
  assert.equal(locale.home.orderCalendar.clickHintNarrow, undefined)
  assert.doesNotMatch(source, /class="metric-trend"/u)
  assert.doesNotMatch(source, /class="metric-label-row"/u)
  // 今天格子里不再挂涨跌幅，两行对比统一放到当日明细列表下方（桌面侧栏与窄屏弹窗各一份）。
  assert.doesNotMatch(source, /class="today-trend"/u)
  assert.equal(source.match(/class="detail-trend"/gu)?.length, 4)
  // 两行都必须带可见前缀，避免两个百分比无法区分。
  assert.equal(source.match(/class="detail-trend-prefix"/gu)?.length, 4)
  // 明细两行改用同比/环比标签，悬停提示继续说明对比对象与日期。
  assert.equal(source.match(/detail-trend-prefix">\{\{ t\('home\.orderCalendar\.trendYearOverYear'\)\s*\}\}/gu)?.length, 2)
  assert.equal(source.match(/detail-trend-prefix">\{\{ t\('home\.orderCalendar\.trendMonthOverMonth'\)\s*\}\}/gu)?.length, 2)
  assert.match(source, /trendLastMonthSameDayHint/u)
  assert.match(source, /trendPreviousDayHint/u)
  assert.match(source, /class="detail-trends modal-trends"/u)
  // 单日对比全部来自服务端 dayComparisons，任何选中日期都可以展示。
  assert.match(source, /dayComparisons/u)
  assert.match(source, /previousMonthSameDayComparison\.text/u)
  assert.match(source, /previousDayComparison\.text/u)
  assert.doesNotMatch(source, /todayComparisonValue|dayOverDayComparison/u)
  const footerStart = source.indexOf('<footer')
  assert.ok(footerStart >= 0)
  const footer = source.slice(footerStart, source.indexOf('</footer>', footerStart))
  assert.match(footer, /previousMonthSameDayComparison \|\| previousDayComparison/u)
  assert.doesNotMatch(footer, /isSelectedToday/u)
  // 原「已取消和已终止订单不再统计内」文案及其 i18n key 一并删除。
  assert.doesNotMatch(source, /footerTip/u)
})

test('选中日期展示前一日与上月同日涨跌幅', async (context) => {
  const f = await fixture()
  context.after(f.dispose)
  const month = f.state.todayKey.slice(0, 7)

  f.state.selectDate(`${month}-04`)
  await new Promise(resolve => setImmediate(resolve))
  assert.deepEqual(f.state.previousDayComparison.value, { direction: 'up', text: '↑50.00%' })
  assert.deepEqual(f.state.previousMonthSameDayComparison.value, { direction: 'down', text: '↓25.00%' })
  assert.equal(f.state.previousDayHint.value, 'home.orderCalendar.trendPreviousDayHint')
  assert.equal(f.state.previousMonthSameDayHint.value, 'home.orderCalendar.trendLastMonthSameDayHint')

  f.state.selectDate(`${month}-05`)
  await new Promise(resolve => setImmediate(resolve))
  assert.deepEqual(f.state.previousDayComparison.value, { direction: 'down', text: '↓10.00%' })
  // 上月同日基数为空时只剩前一日对比。
  assert.equal(f.state.previousMonthSameDayComparison.value, null)
})

test('选择日期只读取该日明细并更新右侧有效单量与销售额', async (context) => {
  const f = await fixture()
  context.after(f.dispose)
  const targetDate = `${f.state.todayKey.slice(0, 7)}-04` === f.state.todayKey
    ? `${f.state.todayKey.slice(0, 7)}-05`
    : `${f.state.todayKey.slice(0, 7)}-04`
  f.state.selectDate(targetDate)
  await new Promise(resolve => setImmediate(resolve))
  assert.equal(f.calls.at(-1)?.query.date, targetDate)
  assert.equal(f.state.selectedDate.value, targetDate)
  if (targetDate.endsWith('-04')) {
    assert.equal(f.state.orders.value[0]?.customerName, '测试客户')
    assert.equal(f.state.orders.value[0]?.issuerAvatarUrl, 'https://dms.example.com/api/profile/avatars/11111111-1111-4111-8111-111111111111/content')
    assert.equal(f.state.selectedDay.value.orderCount, 1)
    assert.equal(f.state.selectedDay.value.salesAmount, '10000.00')
  }
  else {
    assert.equal(f.state.orders.value.length, 0)
  }
  // 桌面端重复点击当前日期不重复请求。
  const callCount = f.calls.length
  f.state.selectDate(targetDate)
  assert.equal(f.calls.length, callCount)
})

test('切换月份选择当月首日，今天按钮恢复当前月与今天', async (context) => {
  const f = await fixture()
  context.after(f.dispose)
  const [year, month] = f.state.todayKey.split('-').map(Number)
  const previous = new Date(Date.UTC(year!, month! - 2, 1))
  const previousMonth = `${previous.getUTCFullYear()}-${String(previous.getUTCMonth() + 1).padStart(2, '0')}`
  f.state.shiftMonth(-1)
  await new Promise(resolve => setImmediate(resolve))
  assert.equal(f.state.currentMonth.value, previousMonth)
  assert.equal(f.state.selectedDate.value, `${previousMonth}-01`)
  assert.equal(f.calls.at(-1)?.query.month, previousMonth)
  assert.equal(f.calls.at(-1)?.query.date, `${previousMonth}-01`)
  f.state.goToday()
  await new Promise(resolve => setImmediate(resolve))
  assert.equal(f.state.currentMonth.value, f.state.todayKey.slice(0, 7))
  assert.equal(f.state.selectedDate.value, f.state.todayKey)
})

test('窄屏隐藏右侧明细，点击日期打开只读明细弹窗', async (context) => {
  const f = await fixture({ narrow: true })
  context.after(f.dispose)
  assert.equal(f.state.isNarrow.value, true)
  f.state.selectDate(`${f.state.todayKey.slice(0, 7)}-04`)
  assert.equal(f.state.detailModalOpen.value, true)
  // 再次点击当前日期仍可再次打开弹窗，不依赖日期变化。
  f.state.detailModalOpen.value = false
  f.state.selectDate(`${f.state.todayKey.slice(0, 7)}-04`)
  assert.equal(f.state.detailModalOpen.value, true)
})

test('无销售订单查看权限时不发请求，金额与热力档位保持首页口径', async (context) => {
  const f = await fixture({ read: false })
  context.after(f.dispose)
  assert.equal(f.state.canRead.value, false)
  assert.equal(f.calls.length, 0)
  assert.equal(f.state.formatAmount('9999.99', true), 'NT$9,999.99')
  assert.equal(f.state.formatAmount('10000.00', true), 'NT$1.00万')
  assert.equal(f.state.formatAmount('99994999.00', true), 'NT$9999.50万')
  assert.equal(f.state.formatAmount('99995000.00', true), 'NT$1亿')
  assert.equal(f.state.formatAmount('123456789.00', true), 'NT$1.235亿')
  assert.equal(f.state.heatClass(0), 'heat-none')
})

test('运营视角按 4 万/10 万分级并显示对应图例', async (context) => {
  const f = await fixture()
  context.after(f.dispose)
  assert.equal(f.state.legendLabels.value.low, 'home.orderCalendar.legendLowOperations')
  assert.equal(f.state.legendLabels.value.mid, 'home.orderCalendar.legendMidOperations')
  assert.equal(f.state.legendLabels.value.high, 'home.orderCalendar.legendHighOperations')
  assert.equal(f.state.legendLabels.value.gold, 'home.orderCalendar.legendGoldOperations')
  assert.equal(f.state.heatClass(39999.99), 'heat-low')
  assert.equal(f.state.heatClass(40000), 'heat-mid')
  assert.equal(f.state.heatClass(100000), 'heat-mid')
  assert.equal(f.state.heatClass(100000.01), 'heat-high')
  assert.equal(f.state.heatClass(200000), 'heat-high')
  assert.equal(f.state.heatClass(200000.01), 'heat-gold')
})

test('管理视角按 20 万/45 万分级并显示对应图例', async (context) => {
  const f = await fixture({ management: true })
  context.after(f.dispose)
  assert.equal(f.state.legendLabels.value.low, 'home.orderCalendar.legendLowManagement')
  assert.equal(f.state.legendLabels.value.mid, 'home.orderCalendar.legendMidManagement')
  assert.equal(f.state.legendLabels.value.high, 'home.orderCalendar.legendHighManagement')
  assert.equal(f.state.legendLabels.value.gold, 'home.orderCalendar.legendGoldManagement')
  assert.equal(f.state.heatClass(100000), 'heat-low')
  assert.equal(f.state.heatClass(199999.99), 'heat-low')
  assert.equal(f.state.heatClass(200000), 'heat-mid')
  assert.equal(f.state.heatClass(450000), 'heat-mid')
  assert.equal(f.state.heatClass(450000.01), 'heat-high')
  assert.equal(f.state.heatClass(800000), 'heat-high')
  assert.equal(f.state.heatClass(800000.01), 'heat-gold')
})

test('客户名最多显示三个字符，超出追加省略号', async (context) => {
  const f = await fixture()
  context.after(f.dispose)
  assert.equal(f.state.truncateCustomerName('王小明'), '王小明')
  assert.equal(f.state.truncateCustomerName('王小明大'), '王小明...')
  assert.equal(f.state.truncateCustomerName('😀😀😀😀'), '😀😀😀...')
  assert.equal(f.state.truncateCustomerName(''), '')
})

test('明细行以出单人为主标题，时间与客户名组成副标题', async () => {
  const source = await readFile(new URL('../../src/views/operations-report/personal-home/components/HomeOrderCalendar.vue', import.meta.url), 'utf8')
  // 桌面右侧与窄屏弹窗复用同一版式，两处都必须使用出单人姓名并保留时间与客户名。
  assert.equal(source.match(/class="order-name">\{\{ order\.issuerName \}\}/gu)?.length, 2)
  assert.equal(source.match(/order\.issuerAvatarUrl/gu)?.length, 2)
  assert.equal(source.match(/avatarTone\(order\.issuerName\)/gu)?.length, 2)
  assert.equal(source.match(/\{\{ formatTime\(order\.occurredAt\) \}\} · \{\{ truncateCustomerName\(order\.customerName\) \}\}/gu)?.length, 2)
})
