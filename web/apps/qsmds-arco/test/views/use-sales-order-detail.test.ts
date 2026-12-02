import type { SalesOrderDetailDto } from '../../src/api/generated/types.gen'
import assert from 'node:assert/strict'
// eslint-disable-next-line test/no-import-node-test -- 销售详情读取只验证 composable 生命周期，不需要浏览器。
import test from 'node:test'
import { effectScope, ref } from 'vue'
import { useSalesOrderDetail } from '../../src/views/workbenches/shipments/use-sales-order-detail'

const detail = { id: 'so-1', orderNo: 'SO/1' } as SalesOrderDetailDto

test('销售详情按 id 读取，关闭时清空并中止在途请求', async (context) => {
  const enabled = ref(true)
  const orderId = ref<string | null>('so-1')
  let signal: AbortSignal | undefined
  const scope = effectScope()
  const state = scope.run(() => useSalesOrderDetail(enabled, orderId, {
    getById: async (_id, requestSignal) => {
      signal = requestSignal
      return { data: detail }
    },
  }))!
  context.after(() => scope.stop())

  await new Promise<void>(resolve => setImmediate(resolve))
  assert.equal(state.detail.value, detail)
  assert.equal(state.loading.value, false)

  const activeSignal = signal!
  orderId.value = null
  await new Promise<void>(resolve => setImmediate(resolve))
  assert.equal(activeSignal.aborted, true)
  assert.equal(state.detail.value, null)
})

test('销售详情读取失败保留可重试错误，撤权后不再请求', async (context) => {
  const enabled = ref(true)
  const orderId = ref<string | null>('so-1')
  let calls = 0
  const scope = effectScope()
  const state = scope.run(() => useSalesOrderDetail(enabled, orderId, {
    getById: async () => {
      calls += 1
      throw new Error('销售订单读取失败')
    },
  }))!
  context.after(() => scope.stop())

  await new Promise<void>(resolve => setImmediate(resolve))
  assert.equal(state.error.value, '销售订单读取失败')
  assert.equal(calls, 1)

  enabled.value = false
  await new Promise<void>(resolve => setImmediate(resolve))
  assert.equal(state.error.value, null)
  assert.equal(calls, 1)
})
