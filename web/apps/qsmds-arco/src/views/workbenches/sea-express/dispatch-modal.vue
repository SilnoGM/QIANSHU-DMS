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
const shipmentLabel = computed(() => displayShipment.value === null ? '' : displayShipment.value.shipmentNo || t('purchaseShipments.unnumbered'))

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
    :model-value="modelValue" :title="t('seaExpress.dispatchTitle')"
    :description="isYouji ? t('seaExpress.dispatchYoujiHint') : t('seaExpress.dispatchConfirm')"
    size="md" :submitting="submitting" @update:model-value="close"
  >
    <template #header-leading>
      <FaIcon name="i-lucide:send" class="text-primary size-5" />
    </template>
    <FaAlert v-if="error" variant="destructive" :title="t('seaExpress.operationFailed')" :description="error" class="mb-4" role="alert" />
    <div class="mb-4 px-3 py-2.5 rounded-md bg-muted/40 flex gap-3 items-center justify-between">
      <span class="qs-type-meta text-muted-foreground">{{ t('seaExpress.shipmentNo') }}</span>
      <span class="qs-type-data-emphasis">{{ shipmentLabel }}</span>
    </div>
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
