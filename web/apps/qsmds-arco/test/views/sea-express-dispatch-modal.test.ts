import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
// eslint-disable-next-line test/no-import-node-test -- 执行弹窗脚本，验证提交成功后的关闭顺序与货件摘要。
import test from 'node:test'
import { runInNewContext } from 'node:vm'
import ts from 'typescript'
import { computed, effectScope, nextTick, reactive, ref, shallowRef, watch } from 'vue'
import * as logic from '../../src/views/workbenches/sea-express/logic'

const shipment = {
  id: 'part-1',
  shipmentNo: 'PKG/20261029-00423',
  partNumber: 1,
  destinationWarehouseValue: 'SLH.SZ.BA.SJJD.HSNP.B5',
  destinationWarehouse: { value: 'SLH.SZ.BA.SJJD.HSNP.B5', label: '顺联航-深圳南浦科技园B5仓', known: true, effectiveEnabled: true },
  purchaseOrder: { orderNo: 'PO/20261029-00405' },
  supplier: { label: '凤栖湾工厂' },
  salesSource: { id: 'so-1', orderNo: 'SO/20261029-00410', customerName: '测试客户', issuerPrefix: null },
  shippingMarkText: 'FSL/20261029-0186',
  lineSummary: {
    lineCount: 1,
    totalQuantity: 2,
    previews: [{ lineId: 'line-1', lineNumber: 1, productNo: null, productName: '1号炉', quantity: 2, mainImage: null }],
  },
}

interface DispatchModalState {
  displayShipment: { value: unknown }
  summaryItems: { value: Array<[string, string]> }
  submit: () => Promise<void>
  submitting: { value: boolean }
  warehouseReceiptReference: { value: string }
  goodsName: { value: string }
}

async function fixture(dispatchResult: 'resolve' | 'reject' = 'resolve') {
  const source = await readFile(new URL('../../src/views/workbenches/sea-express/dispatch-modal.vue', import.meta.url), 'utf8')
  const script = source.split('<script setup lang="ts">')[1]!.split('</script>')[0]!.replace(/^import[\s\S]*?from ['"][^'"]+['"]\s*$/gm, '')
  const props = reactive({ modelValue: false, shipment, active: true })
  const events: Array<{ name: string, payload: unknown, submittingAtEmit: boolean }> = []
  const toasts: string[] = []
  let stateRef: DispatchModalState | null = null
  const scope = effectScope()
  const state: DispatchModalState = scope.run(() => runInNewContext(ts.transpileModule(`${script}\n;({ displayShipment, summaryItems, submit, submitting, warehouseReceiptReference, goodsName })`, {
    compilerOptions: { target: ts.ScriptTarget.ES2022, module: ts.ModuleKind.None },
  }).outputText, {
    ...logic,
    AbortController,
    computed,
    ref,
    shallowRef,
    watch,
    defineProps: () => props,
    withDefaults: (value: unknown) => value,
    defineOptions: () => {},
    defineEmits: () => (name: string, payload: unknown) => {
      events.push({ name, payload, submittingAtEmit: stateRef?.submitting.value ?? true })
    },
    useI18n: () => ({ t: (key: string) => key }),
    useQsToast: () => ({ success: (message: string) => toasts.push(message) }),
    getApiClientFailureMessage: (failure: unknown, fallback: string) => failure instanceof Error ? failure.message : fallback,
    seaExpressApi: {
      dispatch: async () => {
        if (dispatchResult === 'reject') {
          throw new Error('dispatch failed')
        }
        return { data: { id: 'row-1', status: 'DISPATCHED' } }
      },
    },
    onBeforeUnmount: () => {},
  })) as DispatchModalState
  stateRef = state
  props.modelValue = true
  await nextTick()
  return { state, props, events, toasts, dispose: () => scope.stop() }
}

test('顺联航发海快弹窗展示货件摘要，提交成功后先释放 submitting 再关窗', async (context) => {
  const f = await fixture()
  context.after(f.dispose)

  const summaries = new Map(f.state.summaryItems.value)
  assert.equal(summaries.get('seaExpress.shipmentNo'), 'PKG/20261029-00423')
  assert.equal(summaries.get('seaExpress.purchaseOrder'), 'PO/20261029-00405 · 货件-01')
  assert.equal(summaries.get('seaExpress.warehouse'), '顺联航-深圳南浦科技园B5仓')
  assert.equal(summaries.get('seaExpress.customer'), '测试客户')
  assert.equal(summaries.get('seaExpress.products'), '1号炉×2')

  await f.state.submit()

  assert.equal(f.state.submitting.value, false)
  assert.deepEqual(f.events.map(event => event.name), ['dispatched', 'update:modelValue'])
  assert.equal(f.events[1]?.payload, false)
  assert.equal(f.events[1]?.submittingAtEmit, false)
  assert.deepEqual(f.toasts, ['seaExpress.dispatchSuccess'])
})

test('发海快失败时保持弹窗打开并释放提交态', async (context) => {
  const f = await fixture('reject')
  context.after(f.dispose)

  await f.state.submit()

  assert.equal(f.state.submitting.value, false)
  assert.deepEqual(f.events.map(event => event.name), [])
})

test('打开出货弹窗不预填入仓单号与货物品名', async (context) => {
  const f = await fixture()
  context.after(f.dispose)

  assert.equal(f.state.warehouseReceiptReference.value, '')
  assert.equal(f.state.goodsName.value, '')
})
