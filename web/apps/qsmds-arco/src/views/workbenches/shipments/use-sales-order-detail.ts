import type { Ref } from 'vue'
import type { SalesOrderDetailDto } from '../../../api/generated/types.gen'
import { onScopeDispose, ref, shallowRef, watch } from 'vue'
import { getApiClientFailureMessage } from '../../../api/errors'
import salesOrdersApi from '../../../api/modules/sales-orders'

/**
 * 货件列表只持有销售单摘要（id / 单号 / 客户），销售详情抽屉按 id 单独读取。
 * 关闭或撤权时立即取消在途请求，避免旧响应重新打开已关闭的抽屉。
 */
export function useSalesOrderDetail(
  enabled: Readonly<Ref<boolean>>,
  orderId: Readonly<Ref<string | null>>,
  api: Pick<typeof salesOrdersApi, 'getById'> = salesOrdersApi,
) {
  const detail = shallowRef<SalesOrderDetailDto | null>(null)
  const loading = ref(false)
  const error = ref<string | null>(null)
  let controller: AbortController | null = null
  let version = 0

  async function load(): Promise<void> {
    controller?.abort()
    controller = null
    const requestVersion = ++version
    const targetId = orderId.value
    detail.value = null
    error.value = null
    if (!enabled.value || targetId === null) {
      loading.value = false
      return
    }

    const request = new AbortController()
    controller = request
    loading.value = true
    try {
      const response = await api.getById(targetId, request.signal)
      if (requestVersion === version && !request.signal.aborted) {
        detail.value = response.data
      }
    }
    catch (failure) {
      if (requestVersion === version && !request.signal.aborted) {
        error.value = getApiClientFailureMessage(failure, '销售详情加载失败')
      }
    }
    finally {
      if (requestVersion === version) {
        loading.value = false
      }
    }
  }

  watch([enabled, orderId], () => {
    void load()
  }, { immediate: true })

  onScopeDispose(() => controller?.abort())

  return { detail, loading, error, load }
}
