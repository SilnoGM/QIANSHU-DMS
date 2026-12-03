<script setup lang="ts">
import type { PurchaseShipmentDetailDto, PurchaseShipmentListItemDto } from '@/api/generated/types.gen'
import { getApiClientFailureMessage } from '@/api/errors'
import purchaseShipmentsApi from '@/api/modules/purchase-shipments'
import DateTimeDisplay from '@/components/base/DateTimeDisplay/index.vue'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import QsPersonDisplay from '@/components/business/QsPersonDisplay/index.vue'
import { useDictionaryCatalog } from '@/dictionary-catalog/use-dictionary-catalog'
import { formatDestinationWarehouse } from './logic'

defineOptions({ name: 'ShipmentWarehouseMoveModal' })

const props = defineProps<{
  modelValue: boolean
  shipment: PurchaseShipmentListItemDto | null
}>()

const emit = defineEmits<{
  'update:modelValue': [value: boolean]
  'moved': []
}>()

const { t } = useI18n()
const toast = useQsToast()
const warehouseCatalog = useDictionaryCatalog('mainland.warehouse')
const detail = shallowRef<PurchaseShipmentDetailDto | null>(null)
const loading = ref(false)
const loadError = ref('')
const targetWarehouse = ref('')
const reason = ref('')
const submitting = ref(false)
// 同一内容重试复用请求键；后端按 actor + requestKey 做幂等重放。
const pendingSubmission = ref<{ key: string, signature: string } | null>(null)
let loadController: AbortController | null = null

const currentWarehouseValue = computed(() => detail.value?.destinationWarehouseValue
  ?? props.shipment?.destinationWarehouseValue
  ?? null)
const currentWarehouseLabel = computed(() => {
  if (detail.value !== null) {
    return formatDestinationWarehouse(detail.value, t)
  }
  return props.shipment === null ? '—' : formatDestinationWarehouse(props.shipment, t)
})
const targetOptions = computed(() => warehouseCatalog.selectableItems.value
  .filter(item => item.value !== currentWarehouseValue.value)
  .map(item => ({ value: item.value, label: item.label })))
const alreadyReceived = computed(() => (detail.value?.warehouseReceivedAt ?? props.shipment?.warehouseReceivedAt) != null)
const hasActivePackagingCost = computed(() => detail.value?.hasActivePackagingCost === true)
const canSubmit = computed(() => !submitting.value
  && !loading.value
  && currentWarehouseValue.value !== null
  && targetWarehouse.value !== ''
  && reason.value.trim() !== '')

async function loadDetail(): Promise<void> {
  const shipment = props.shipment
  if (shipment === null) {
    return
  }
  loadController?.abort()
  const controller = new AbortController()
  loadController = controller
  loading.value = true
  loadError.value = ''
  try {
    const response = await purchaseShipmentsApi.getById(shipment.id, controller.signal)
    if (!controller.signal.aborted) {
      detail.value = response.data
    }
  }
  catch (failure) {
    if (!controller.signal.aborted) {
      // 详情只用于木架提示与最新仓库校验；失败不阻塞移仓，提交时仍由 expectedWarehouseValue 兜底。
      loadError.value = getApiClientFailureMessage(failure, '货件详情加载失败')
    }
  }
  finally {
    if (loadController === controller) {
      loading.value = false
    }
  }
}

watch(() => props.modelValue, (open) => {
  if (!open) {
    loadController?.abort()
    return
  }
  detail.value = null
  loadError.value = ''
  targetWarehouse.value = ''
  reason.value = ''
  pendingSubmission.value = null
  void loadDetail()
})

onScopeDispose(() => loadController?.abort())

async function submit(): Promise<void> {
  const shipment = props.shipment
  const expectedWarehouseValue = currentWarehouseValue.value
  if (shipment === null || expectedWarehouseValue === null) {
    return
  }
  if (targetWarehouse.value === '') {
    toast.warning('请选择目标仓库')
    return
  }
  if (reason.value.trim() === '') {
    toast.warning('请填写移仓原因')
    return
  }
  submitting.value = true
  const payload = {
    warehouseValue: targetWarehouse.value,
    expectedWarehouseValue,
    reason: reason.value.trim(),
  }
  const signature = JSON.stringify(payload)
  const requestKey = pendingSubmission.value?.signature === signature
    ? pendingSubmission.value.key
    : crypto.randomUUID()
  pendingSubmission.value = { key: requestKey, signature }
  const request = new AbortController()
  try {
    await purchaseShipmentsApi.moveWarehouse(shipment.id, { ...payload, requestKey }, request.signal)
    pendingSubmission.value = null
    const targetLabel = targetOptions.value.find(item => item.value === targetWarehouse.value)?.label
      ?? targetWarehouse.value
    toast.success(`货件已移到${targetLabel}`)
    emit('moved')
  }
  catch (failure) {
    toast.error(getApiClientFailureMessage(failure, '移仓失败'))
  }
  finally {
    submitting.value = false
  }
}
</script>

<template>
  <FaModal
    :model-value="modelValue"
    title="货件移仓"
    size="md"
    @update:model-value="emit('update:modelValue', $event)"
  >
    <div class="flex flex-col gap-4">
      <div class="p-3 border border-border rounded-lg">
        <p class="qs-type-meta text-muted-foreground m-0">
          货件
        </p>
        <p class="mb-0 mt-1">
          {{ shipment?.shipmentNo ?? '未编号' }} · {{ shipment?.shippingMarkText ?? '无唛头' }}
        </p>
        <p class="qs-type-meta text-muted-foreground mb-0 mt-2">
          当前目的地仓库
        </p>
        <p class="mb-0 mt-1 flex gap-2 items-center">
          <span>{{ currentWarehouseLabel }}</span>
          <span v-if="loading" class="qs-type-meta text-muted-foreground">读取中…</span>
        </p>
      </div>

      <div v-if="loadError" class="p-3 border border-destructive/40 rounded-lg bg-destructive/5">
        <p class="qs-type-meta text-destructive m-0">
          {{ loadError }}
        </p>
        <p class="qs-type-meta text-muted-foreground mb-0 mt-1">
          提交时服务端会再次核对当前仓库；如已被其他操作改变，会提示刷新。
        </p>
      </div>

      <div v-if="alreadyReceived" class="p-3 border border-sky-500/40 rounded-lg bg-sky-500/10">
        <p class="qs-type-meta m-0">
          该货件已到仓。移仓会改变当前仓库归属，原到仓时间与操作人保留，移仓记录会显示在货件详情中。
        </p>
      </div>

      <div v-if="hasActivePackagingCost" class="p-3 border border-amber-500/40 rounded-lg bg-amber-500/10">
        <p class="qs-type-meta m-0">
          该货件已有木架提报（待付款或已付款）。移仓不会取消或修改原提报，请确认后继续。
        </p>
      </div>

      <label class="flex flex-col gap-1">
        <span class="text-sm">目标仓库</span>
        <FaSelect v-model="targetWarehouse" :options="targetOptions" placeholder="选择内地仓库" />
      </label>

      <label class="flex flex-col gap-1">
        <span class="text-sm">移仓原因</span>
        <FaInput v-model="reason" maxlength="500" placeholder="例如：客户要求改送瑞达仓" />
      </label>

      <div v-if="detail?.warehouseMoves.length" class="p-3 border border-border rounded-lg">
        <p class="qs-type-meta text-muted-foreground m-0 mb-2">
          最近移仓记录
        </p>
        <ul class="m-0 p-0 list-none flex flex-col gap-2">
          <li v-for="move in detail.warehouseMoves" :key="move.id" class="qs-type-meta flex flex-wrap gap-x-2 gap-y-1 items-center">
            <span>{{ move.fromWarehouseLabel ?? move.fromWarehouseValue }} → {{ move.toWarehouseLabel ?? move.toWarehouseValue }}</span>
            <DateTimeDisplay :value="move.occurredAt" />
            <QsPersonDisplay :display-name="move.actor.displayName" size="sm" :avatar-url="move.actor.avatarUrl" />
          </li>
        </ul>
      </div>
    </div>

    <template #footer>
      <div class="flex gap-2 justify-end">
        <FaButton variant="outline" :disabled="submitting" @click="emit('update:modelValue', false)">
          取消
        </FaButton>
        <FaButton :loading="submitting" :disabled="!canSubmit" @click="submit">
          确认移仓
        </FaButton>
      </div>
    </template>
  </FaModal>
</template>
