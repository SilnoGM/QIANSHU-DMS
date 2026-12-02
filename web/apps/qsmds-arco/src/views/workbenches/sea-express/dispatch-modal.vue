<script setup lang="ts">
import type { PurchaseShipmentListItemDto, SeaExpressRowDto } from '@/api/generated/types.gen'
import { getApiClientFailureMessage } from '@/api/errors'
import seaExpressApi from '@/api/modules/sea-express'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import { isYoujiSeaExpressWarehouse } from './logic'

defineOptions({ name: 'SeaExpressDispatchModal' })

const props = withDefaults(defineProps<{
  modelValue: boolean
  shipment: PurchaseShipmentListItemDto | null
  active?: boolean
}>(), { active: true })

const emit = defineEmits<{
  'dispatched': [row: SeaExpressRowDto]
  'update:modelValue': [value: boolean]
}>()

const { t } = useI18n()
const toast = useQsToast()
const grossWeightKg = ref('')
const freightAmountCny = ref('')
const warehouseReceiptReference = ref('')
const goodsName = ref('')
const submitting = ref(false)
const error = ref<string | null>(null)
// 父级在提交成功后立即清空 shipment；保留打开瞬间的快照，避免关闭动画期间
// 渠道判定退化成顺联航并渲染空货件编号。
const displayShipment = shallowRef<PurchaseShipmentListItemDto | null>(null)
let controller: AbortController | null = null

const isYouji = computed(() => isYoujiSeaExpressWarehouse(displayShipment.value?.destinationWarehouseValue))
const partLabel = computed(() => displayShipment.value === null
  ? '—'
  : `货件-${String(displayShipment.value.partNumber).padStart(2, '0')}`)
const summaryItems = computed<[string, string][]>(() => {
  const shipment = displayShipment.value
  if (shipment === null) {
    return []
  }
  return [
    [t('seaExpress.shipmentNo'), shipment.shipmentNo || t('purchaseShipments.unnumbered')],
    [t('seaExpress.purchaseOrder'), `${shipment.purchaseOrder.orderNo} · ${partLabel.value}`],
    [t('seaExpress.salesOrderNo'), shipment.salesSource?.orderNo ?? t('seaExpress.stockPurchase')],
    [t('seaExpress.customer'), shipment.salesSource?.customerName ?? '—'],
    [t('seaExpress.warehouse'), shipment.destinationWarehouse?.label ?? shipment.destinationWarehouseValue ?? '—'],
    [t('seaExpress.supplier'), shipment.supplier.label],
    [t('seaExpress.carrierMark'), shipment.shippingMarkText || '—'],
    [t('seaExpress.products'), shipment.lineSummary.previews
      .map(preview => preview.quantity > 1 ? `${preview.productName}×${preview.quantity}` : preview.productName)
      .join('、') || '—'],
  ]
})

watch(() => props.modelValue, (value) => {
  if (value) {
    displayShipment.value = props.shipment
    grossWeightKg.value = ''
    freightAmountCny.value = ''
    warehouseReceiptReference.value = props.shipment?.shipmentNo ?? ''
    goodsName.value = props.shipment?.lineSummary.previews.map(preview => preview.productName).join(' ') ?? ''
    error.value = null
  }
})

onBeforeUnmount(() => {
  controller?.abort()
})

function close(): void {
  controller?.abort()
  emit('update:modelValue', false)
}

const DECIMAL_PATTERN = /^(?:0|[1-9]\d{0,27})(?:\.\d{1,2})?$/u

function validate(): string | null {
  if (!isYouji.value) {
    return null
  }
  if (grossWeightKg.value.trim() === '' || freightAmountCny.value.trim() === ''
    || warehouseReceiptReference.value.trim() === '' || goodsName.value.trim() === '') {
    return t('seaExpress.validation.youjiRequired')
  }
  if (!DECIMAL_PATTERN.test(grossWeightKg.value.trim()) || Number(grossWeightKg.value) <= 0) {
    return t('seaExpress.validation.weightInvalid')
  }
  if (!DECIMAL_PATTERN.test(freightAmountCny.value.trim())) {
    return t('seaExpress.validation.freightInvalid')
  }
  return null
}

async function submit(): Promise<void> {
  if (!props.active || props.shipment === null || submitting.value) {
    return
  }
  const validation = validate()
  if (validation !== null) {
    error.value = validation
    return
  }
  const request = new AbortController()
  controller = request
  submitting.value = true
  error.value = null
  let completed = false
  try {
    const response = await seaExpressApi.dispatch(isYouji.value
      ? {
          shipmentId: props.shipment.id,
          grossWeightKg: grossWeightKg.value.trim(),
          freightAmountCny: freightAmountCny.value.trim(),
          warehouseReceiptReference: warehouseReceiptReference.value.trim(),
          goodsName: goodsName.value.trim(),
        }
      : { shipmentId: props.shipment.id }, request.signal)
    if (request.signal.aborted) {
      return
    }
    toast.success(t('seaExpress.dispatchSuccess'))
    completed = true
    // QsGenericModal 在 submitting 为 true 时拒绝受控关闭，必须先释放再关窗。
    submitting.value = false
    emit('dispatched', response.data)
    emit('update:modelValue', false)
  }
  catch (cause) {
    if (!request.signal.aborted) {
      error.value = getApiClientFailureMessage(cause, t('seaExpress.requestFailed'))
    }
  }
  finally {
    if (!completed) {
      submitting.value = false
    }
    controller = null
  }
}
</script>

<template>
  <QsGenericModal
    :model-value="modelValue"
    :title="isYouji ? t('seaExpress.dispatchYoujiTitle') : t('seaExpress.dispatchSlhTitle')"
    :description="isYouji ? t('seaExpress.dispatchYoujiHint') : t('seaExpress.dispatchConfirm')"
    size="lg" :submitting="submitting" @update:model-value="close"
  >
    <template #header-leading>
      <FaIcon name="i-lucide:send" class="text-primary size-5" />
    </template>
    <FaAlert v-if="error" variant="destructive" :title="t('seaExpress.operationFailed')" :description="error" class="mb-4" role="alert" />
    <div class="flex flex-col gap-4">
      <dl class="m-0 p-3 border border-border rounded-lg bg-muted/30 gap-x-4 gap-y-3 grid grid-cols-1 sm:grid-cols-2">
        <div v-for="[label, value] in summaryItems" :key="label" class="min-w-0">
          <dt class="qs-type-meta text-muted-foreground">
            {{ label }}
          </dt>
          <dd class="qs-type-data m-0 mt-0.5 [overflow-wrap:anywhere]">
            {{ value }}
          </dd>
        </div>
      </dl>
      <div v-if="isYouji" class="space-y-3">
        <label class="block space-y-1">
          <span class="qs-type-meta text-muted-foreground">{{ t('seaExpress.fields.grossWeightKg') }}</span>
          <FaInput v-model="grossWeightKg" class="w-full" inputmode="decimal" :placeholder="t('seaExpress.fields.grossWeightKgPlaceholder')" :disabled="submitting" />
        </label>
        <label class="block space-y-1">
          <span class="qs-type-meta text-muted-foreground">{{ t('seaExpress.fields.freightAmountCny') }}</span>
          <FaInput v-model="freightAmountCny" class="w-full" inputmode="decimal" :placeholder="t('seaExpress.fields.freightAmountCnyPlaceholder')" :disabled="submitting" />
        </label>
        <label class="block space-y-1">
          <span class="qs-type-meta text-muted-foreground">{{ t('seaExpress.fields.warehouseReceiptReference') }}</span>
          <FaInput v-model="warehouseReceiptReference" class="w-full" :placeholder="t('seaExpress.fields.warehouseReceiptReferencePlaceholder')" :disabled="submitting" />
        </label>
        <label class="block space-y-1">
          <span class="qs-type-meta text-muted-foreground">{{ t('seaExpress.fields.goodsName') }}</span>
          <FaInput v-model="goodsName" class="w-full" :placeholder="t('seaExpress.fields.goodsNamePlaceholder')" :disabled="submitting" />
        </label>
      </div>
    </div>
    <template #footer>
      <FaButton variant="outline" :disabled="submitting" @click="close">
        {{ t('seaExpress.cancel') }}
      </FaButton>
      <FaButton :disabled="submitting" @click="submit">
        {{ t('seaExpress.dispatchSubmit') }}
      </FaButton>
    </template>
  </QsGenericModal>
</template>
