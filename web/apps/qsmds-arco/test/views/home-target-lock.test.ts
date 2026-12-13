import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
// eslint-disable-next-line test/no-import-node-test -- 执行全局目标提示脚本，核实锁定与管理员调整确认的弹窗优先级。
import test from 'node:test'
import { runInNewContext } from 'node:vm'
import ts from 'typescript'
import { computed, effectScope, reactive, ref, watch } from 'vue'

const NOTICE = {
  version: 2,
  changedAt: '2026-11-30T01:00:00.000Z',
  changedByName: '管理员甲',
  changes: [{
    periodType: 'MONTH',
    periodStart: '2026-11-01',
    previousAmount: '400000.00',
    newAmount: '500000.00',
  }],
}

async function fixture(options: {
  notice?: typeof NOTICE | null
  monthlyMissing?: boolean
} = {}) {
  const source = await readFile(new URL('../../src/components/AppSalesTargetPrompt/index.vue', import.meta.url), 'utf8')
  const script = source.split('<script setup lang="ts">')[1]!.split('</script>')[0]!.replace(/^import[\s\S]*?from ['"][^'"]+['"]\s*$/gm, '')
  const account = reactive({
    authState: 'authenticated' as const,
    userId: 'ops-1',
  })
  let pendingNotice = options.notice ?? null
  const calls = { current: 0, notice: 0 }
  const targets = {
    monthStart: '2026-11-01',
    yearStart: '2026-01-01',
    monthly: null,
    annual: null,
    monthlyAchievedAmount: '0.00',
    annualAchievedAmount: '0.00',
    monthlyProgressPercent: null,
    annualProgressPercent: null,
    isParticipant: true,
    shouldPromptMonthly: options.monthlyMissing ?? true,
    monthlySelfEditable: true,
    annualSelfEditable: true,
    pendingTargetUpdate: null as typeof NOTICE | null,
  }
  const api = {
    currentTargets: async () => {
      calls.current += 1
      return { data: { ...targets, pendingTargetUpdate: pendingNotice } }
    },
    targetNotice: async () => {
      calls.notice += 1
      return { data: { notice: pendingNotice } }
    },
  }
  const lifecycle: Record<string, () => void> = {}
  const events: string[] = []
  const scope = effectScope()
  const compiled = ts.transpileModule(`${script}\n;({ targets, promptOpen, notice, noticeOpen, check, pollNotice, onNoticeAcknowledged, onNoticeStale, applyTargets })`, {
    compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.None },
  }).outputText
  const state = scope.run(() => runInNewContext(compiled, {
    AbortController,
    computed,
    ref,
    watch,
    defineOptions: () => {},
    onMounted: (callback: () => void) => lifecycle.mount = callback,
    onBeforeUnmount: (callback: () => void) => lifecycle.unmount = callback,
    useAppAccountStore: () => account,
    useAppAuth: () => ({ auth: () => true }),
    salesPerformanceApi: api,
    eventBus: { emit: (name: string) => events.push(name) },
    document: { visibilityState: 'visible' },
    window: {
      setInterval: () => 1,
      clearInterval: () => {},
    },
  })) as {
    targets: { value: typeof targets | null }
    promptOpen: { value: boolean }
    notice: { value: typeof NOTICE | null }
    noticeOpen: { value: boolean }
    check: () => Promise<void>
    pollNotice: () => Promise<void>
    onNoticeAcknowledged: () => Promise<void>
    onNoticeStale: () => Promise<void>
    applyTargets: (next: typeof targets & { pendingTargetUpdate: typeof NOTICE | null }) => void
  }
  lifecycle.mount!()
  await new Promise(resolve => setImmediate(resolve))
  return {
    state,
    calls,
    events,
    poll: () => state.pollNotice(),
    setNotice: (next: typeof NOTICE | null) => {
      pendingNotice = next
    },
    dispose: () => {
      lifecycle.unmount?.()
      scope.stop()
    },
  }
}

test('管理员调整提醒优先于月度设置弹窗', async (context) => {
  const f = await fixture({ notice: NOTICE })
  context.after(f.dispose)
  assert.equal(f.state.noticeOpen.value, true)
  assert.equal(f.state.promptOpen.value, false)
  assert.equal(f.state.notice.value?.version, 2)
  assert.equal(f.state.targets.value?.isParticipant, true)
})

test('没有管理员调整时沿用月度缺失提示', async (context) => {
  const f = await fixture({ notice: null, monthlyMissing: true })
  context.after(f.dispose)
  assert.equal(f.state.noticeOpen.value, false)
  assert.equal(f.state.promptOpen.value, true)
})

test('轮询发现新 notice 时打开不可关闭提醒并收起月度弹窗', async (context) => {
  const f = await fixture({ notice: null, monthlyMissing: true })
  context.after(f.dispose)
  assert.equal(f.state.promptOpen.value, true)
  f.setNotice(NOTICE)
  await f.poll()
  assert.equal(f.state.noticeOpen.value, true)
  assert.equal(f.state.promptOpen.value, false)
  assert.equal(f.calls.notice, 1)
})

test('确认后重新读取目标并恢复月度提示判断', async (context) => {
  const f = await fixture({ notice: NOTICE })
  context.after(f.dispose)
  f.setNotice(null)
  await f.state.onNoticeAcknowledged()
  assert.equal(f.state.noticeOpen.value, false)
  assert.equal(f.state.notice.value, null)
  assert.equal(f.calls.current, 2)
  assert.ok(f.events.includes('sales-performance-target-updated'))
})

test('确认版本过期时触发重新读取', async (context) => {
  const f = await fixture({ notice: NOTICE })
  context.after(f.dispose)
  await f.state.onNoticeStale()
  assert.equal(f.calls.current, 2)
})

test('目标编辑器和提醒弹窗保留锁定与强制确认约束', async () => {
  const prompt = await readFile(new URL('../../src/components/AppSalesTargetPrompt/index.vue', import.meta.url), 'utf8')
  assert.match(prompt, /60_000/u)
  assert.match(prompt, /salesPerformanceApi\.targetNotice/u)
  assert.match(prompt, /pendingTargetUpdate/u)

  const editor = await readFile(new URL('../../src/views/operations-report/personal-home/components/HomeTargetEditorModal.vue', import.meta.url), 'utf8')
  assert.match(editor, /monthlySelfEditable/u)
  assert.match(editor, /annualSelfEditable/u)
  assert.match(editor, /disabled="submitting \|\| !monthlyEditable"/u)
  assert.match(editor, /home\.target\.lockedHint/u)
  assert.match(editor, /if \(monthlyEditable\.value\)/u)

  const notice = await readFile(new URL('../../src/views/operations-report/personal-home/components/HomeTargetUpdateNoticeModal.vue', import.meta.url), 'utf8')
  assert.match(notice, /:closable="false"/u)
  assert.match(notice, /:dismiss-on-escape="false"/u)
  assert.match(notice, /:dismiss-on-overlay="false"/u)
  assert.match(notice, /acknowledgeTargetNotice/u)
  assert.match(notice, /home\.targetNotice\.acknowledge/u)
  assert.match(notice, /home\.targetNotice\.stale/u)

  const card = await readFile(new URL('../../src/views/operations-report/personal-home/components/HomeTargetCard.vue', import.meta.url), 'utf8')
  assert.match(card, /monthlySelfEditable === true/u)
  assert.match(card, /annualSelfEditable === true/u)
  assert.match(card, /v-if="canEditTarget && !loading"/u)

  const admin = await readFile(new URL('../../src/views/system/sales-performance/index.vue', import.meta.url), 'utf8')
  assert.match(admin, /v-for="month in MONTHS"/u)
  assert.match(admin, /v-for="month in user\.monthlyTargets"/u)
  assert.match(admin, /annualAchievedAmount/u)
  assert.match(admin, /achievedAmount/u)
  assert.match(admin, /progressWidth/u)
  assert.match(admin, /role="progressbar"/u)
  assert.match(admin, /编辑业绩目标/u)
  assert.match(admin, /left-0/u)
  assert.match(admin, /right-0/u)
  assert.match(admin, /sticky/u)
  assert.match(admin, /formatTargetNumber/u)
  assert.match(admin, /size="lg"/u)
  assert.match(admin, /targetProgressToneClass\(annualTone\(user\)\)/u)
  assert.match(admin, /targetProgressToneClass\(monthTone\(month\)\)/u)
  assert.doesNotMatch(admin, /\{\{ user\.username \}\}/u)
  assert.match(admin, /v-for="month in user\.monthlyTargets"[\s\S]*?user\.annualAchievedAmount/u)
  assert.match(admin, /请选择运营人员/u)
  assert.doesNotMatch(admin, /@click="openEdit\(user\)/u)
})
