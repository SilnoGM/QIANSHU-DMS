import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
// eslint-disable-next-line test/no-import-node-test -- 执行首页出单日历脚本，核实真实查询参数、日期选择与窄屏弹窗边界。
import test from 'node:test'
import { runInNewContext } from 'node:vm'
import ts from 'typescript'
import { computed, effectScope, nextTick, ref } from 'vue'
import {
  computeComparisonPercent,
  formatComparisonPercent,
  resolveDayOverDayComparison,
} from '../../src/views/operations-report/personal-home/home.logic'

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

function previousDateKey(dateKey: string): string {
  const date = new Date(`${dateKey}T00:00:00.000Z`)
  date.setUTCDate(date.getUTCDate() - 1)
  return date.toISOString().slice(0, 10)
}

async function fixture(options: { management?: boolean, read?: boolean, narrow?: boolean, dayOverDaySample?: boolean } = {}) {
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
            orderCountYearOverYearPercent: '12.34',
            salesAmountMonthOverMonthPercent: '-5.67',
          },
          days: [
            { date: `${month}-04`, orderCount: 1, salesAmount: '10000.00' },
            { date: `${month}-05`, orderCount: 1, salesAmount: '2500.00' },
            ...(options.dayOverDaySample === true
              ? [
                  { date: previousDateKey(todayKey), orderCount: 1, salesAmount: '10000.00' },
                  { date: todayKey, orderCount: 2, salesAmount: '15000.00' },
                ]
              : []),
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
  const state = scope.run(() => runInNewContext(ts.transpileModule(`${script}\n;({ todayKey, canRead, currentMonth, selectedDate, calendar, summary, calendarCells, orders, selectedDay, isNarrow, detailModalOpen, loadCalendar, shiftMonth, goToday, selectDate, formatAmount, heatClass, legendLabels, truncateCustomerName, orderCountComparison, salesAmountComparison, todayComparison, todayComparisonValue, dayOverDayComparison })`, { compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.None } }).outputText, {
    AbortController,
    computed,
    ref,
    formatComparisonPercent,
    resolveDayOverDayComparison,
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
    orderCountComparison: { value: { direction: string, text: string } | null }
    salesAmountComparison: { value: { direction: string, text: string } | null }
    todayComparison: { value: { date: string, previousMonthDate: string | null, salesAmountMonthOverMonthPercent: string | null } | null }
    todayComparisonValue: { value: { direction: string, text: string } | null }
    dayOverDayComparison: { value: { direction: string, text: string, previousDate: string } | null }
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

test('本月指标展示同比与环比，今天格子展示较上月同日涨跌幅', async (context) => {
  const f = await fixture()
  context.after(f.dispose)
  assert.deepEqual(f.state.orderCountComparison.value, { direction: 'up', text: '↑12.34%' })
  assert.deepEqual(f.state.salesAmountComparison.value, { direction: 'down', text: '↓5.67%' })
  assert.deepEqual(f.state.todayComparisonValue.value, { direction: 'up', text: '↑8.90%' })
  assert.equal(f.state.todayComparison.value?.date, f.state.todayKey)
})

test('涨跌幅挂在出单日历标题右侧与当日出单记录下方', async () => {
  const source = await readFile(new URL('../../src/views/operations-report/personal-home/components/HomeOrderCalendar.vue', import.meta.url), 'utf8')
  const headerStart = source.indexOf('<header class="calendar-head">')
  assert.ok(headerStart >= 0)
  const header = source.slice(headerStart, source.indexOf('</header>', headerStart))
  assert.match(header, /class="title-trend"/u)
  assert.match(header, /trendYearOverYear/u)
  assert.match(header, /trendMonthOverMonth/u)
  assert.doesNotMatch(source, /class="metric-trend"/u)
  assert.doesNotMatch(source, /class="metric-label-row"/u)
  // 今天格子里不再挂涨跌幅，两行对比统一放到当日明细列表下方（桌面侧栏与窄屏弹窗各一份）。
  assert.doesNotMatch(source, /class="today-trend"/u)
  assert.equal(source.match(/class="detail-trend"/gu)?.length, 4)
  assert.match(source, /class="detail-trends modal-trends"/u)
  assert.match(source, /todayComparisonValue/u)
  assert.match(source, /dayOverDayComparison\.text/u)
  // 只在选中今天时展示，切到其他日期不出现「今日」口径的对比。
  const footerStart = source.indexOf('<footer')
  assert.ok(footerStart >= 0)
  assert.match(source.slice(footerStart, source.indexOf('</footer>', footerStart)), /isSelectedToday/u)
  // 原「已取消和已终止订单不再统计内」文案及其 i18n key 一并删除。
  assert.doesNotMatch(source, /footerTip/u)
})

test('今日比昨日只在昨日同月且基期非零时提供百分比', () => {
  const days = new Map([
    ['2026-12-14', { salesAmount: '15000.00' }],
    ['2026-12-13', { salesAmount: '10000.00' }],
  ])
  assert.deepEqual(resolveDayOverDayComparison('2026-12-14', '2026-12', days), {
    direction: 'up',
    text: '↑50.00%',
    previousDate: '2026-12-13',
  })
  // 今天 0、昨日非 0 是唯一会出现 -100% 的情形。
  assert.deepEqual(resolveDayOverDayComparison(
    '2026-12-14',
    '2026-12',
    new Map([['2026-12-13', { salesAmount: '5000.00' }]]),
  ), {
    direction: 'down',
    text: '↓100.00%',
    previousDate: '2026-12-13',
  })
  // 昨日缺行或金额为 0 时不提供比率，避免除零。
  assert.equal(resolveDayOverDayComparison('2026-12-14', '2026-12', new Map()), null)
  assert.equal(resolveDayOverDayComparison(
    '2026-12-14',
    '2026-12',
    new Map([['2026-12-13', { salesAmount: '0.00' }]]),
  ), null)
  // 每月 1 号昨日属于上个月，出单日历接口不返回上月最后一天，因此不展示。
  assert.equal(resolveDayOverDayComparison(
    '2026-12-01',
    '2026-12',
    new Map([['2026-11-30', { salesAmount: '8000.00' }]]),
  ), null)
  // 非当前月视图没有今天格子。
  assert.equal(resolveDayOverDayComparison('2026-12-14', '2026-11', days), null)
})

test('今日比昨日按两位小数四舍五入，与服务端 Decimal 口径一致', () => {
  // 0.125% 必须向上进到 0.13%，不能因浮点误差落成 0.12%。
  assert.equal(computeComparisonPercent('801.00', '800.00'), '0.13')
  assert.equal(computeComparisonPercent('1.00', '800.00'), '-99.88')
  assert.equal(computeComparisonPercent('30000.00', '30000.00'), '0.00')
  assert.equal(computeComparisonPercent('100.00', '0.00'), null)
  assert.equal(computeComparisonPercent(null, '100.00'), null)
})

test('当日明细展示今日比昨日涨跌幅', async (context) => {
  const f = await fixture({ dayOverDaySample: true })
  context.after(f.dispose)
  assert.deepEqual(f.state.dayOverDayComparison.value, {
    direction: 'up',
    text: '↑50.00%',
    previousDate: previousDateKey(f.state.todayKey),
  })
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
