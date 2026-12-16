<script setup lang="ts">
import type { ProductReportStatisticsChoice } from './product-batch-statistics.logic'
import type { ProductListItemViewModel } from './product-list.logic'

import productsApi from '@/api/modules/products'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import {
  buildProductBatchStatisticsRequest,
  countProductBatchStatisticsChanges,
  summarizeProductBatchStatistics,
} from './product-batch-statistics.logic'
import {
  getProductListApiFailure,
  isProductListAbortError,
} from './product-list.logic'

interface ProductBatchStatisticsModalProps {
  modelValue: boolean
  products: readonly ProductListItemViewModel[]
}

defineOptions({ name: 'ProductBatchStatisticsModal' })

const props = defineProps<ProductBatchStatisticsModalProps>()
const emit = defineEmits<{
  'closed': [changed: boolean]
  'update:modelValue': [value: boolean]
}>()

const toast = useQsToast()
const choice = ref<ProductReportStatisticsChoice | null>(null)
const submitting = ref(false)
const errorMessage = ref('')
const requestId = ref<string>()
const changed = ref(false)
const controller = shallowRef<AbortController | null>(null)

const summary = computed(() => summarizeProductBatchStatistics(props.products))
const changeCount = computed(() => choice.value === null
  ? 0
  : countProductBatchStatisticsChanges(props.products, choice.value))
const skipCount = computed(() => summary.value.selectedCount - changeCount.value)
const description = computed(() => (
  `已选 ${summary.value.selectedCount} 个产品：参与统计 ${summary.value.participatingCount} 个，不参与统计 ${summary.value.excludedCount} 个。`
))
const canSubmit = computed(() => (
  !submitting.value
  && choice.value !== null
  && changeCount.value > 0
))
const footerSummary = computed(() => {
  if (choice.value === null) {
    return '请选择要设置的目标状态'
  }
  if (changeCount.value === 0) {
    return '所选产品已是该状态，无需修改'
  }
  return `将更新 ${changeCount.value} 个，跳过 ${skipCount.value} 个已一致产品`
})

watch(() => props.modelValue, (value) => {
  if (value) {
    initialize()
  }
}, { immediate: true })

onBeforeUnmount(() => {
  abortRequest()
})

function initialize(): void {
  abortRequest()
  choice.value = null
  submitting.value = false
  errorMessage.value = ''
  requestId.value = undefined
  changed.value = false
}

function abortRequest(): void {
  controller.value?.abort()
  controller.value = null
}

function choose(next: ProductReportStatisticsChoice): void {
  if (submitting.value) {
    return
  }
  choice.value = next
  errorMessage.value = ''
  requestId.value = undefined
}

function closeModal(): void {
  if (submitting.value) {
    return
  }
  emit('update:modelValue', false)
}

function handleModelUpdate(value: boolean): void {
  if (!value && submitting.value) {
    return
  }
  emit('update:modelValue', value)
}

function handleClosed(): void {
  // 关闭动画结束前用户可能已经重新打开；此时不能清空新一轮状态。
  if (props.modelValue) {
    return
  }
  abortRequest()
  const didChange = changed.value
  submitting.value = false
  errorMessage.value = ''
  requestId.value = undefined
  choice.value = null
  changed.value = false
  emit('closed', didChange)
}

async function submit(): Promise<void> {
  if (!canSubmit.value || choice.value === null || submitting.value) {
    return
  }
  abortRequest()
  const runController = new AbortController()
  controller.value = runController
  submitting.value = true
  errorMessage.value = ''
  requestId.value = undefined
  try {
    const response = await productsApi.batchUpdateReportStatistics(
      buildProductBatchStatisticsRequest(props.products, choice.value),
      runController.signal,
    )
    if (runController.signal.aborted) {
      return
    }
    const result = response.data
    changed.value = true
    toast.success('批量设置完成', {
      description: result.updatedCount > 0
        ? `已更新 ${result.updatedCount} 个产品，跳过 ${result.unchangedCount} 个已一致产品`
        : '所选产品已是目标状态，无需修改',
    })
    emit('update:modelValue', false)
  }
  catch (error) {
    if (runController.signal.aborted || isProductListAbortError(error)) {
      return
    }
    const failure = getProductListApiFailure(error)
    errorMessage.value = failure.message
    requestId.value = failure.requestId
  }
  finally {
    if (controller.value === runController) {
      controller.value = null
      submitting.value = false
    }
  }
}
</script>

<template>
  <QsGenericModal
    :model-value="modelValue"
    title="批量设置是否统计"
    :description="description"
    size="sm"
    :submitting="submitting"
    @closed="handleClosed"
    @update:model-value="handleModelUpdate"
  >
    <div class="flex flex-col gap-3 min-w-0">
      <FaAlert
        v-if="errorMessage"
        variant="destructive"
        title="批量设置失败"
        role="alert"
      >
        <template #description>
          <p class="m-0">
            {{ errorMessage }}
          </p>
          <code v-if="requestId" class="text-xs font-mono mt-2 block break-all">
            requestId: {{ requestId }}
          </code>
        </template>
      </FaAlert>

      <div
        class="p-1 border border-border rounded-lg bg-muted/30 flex gap-1"
        role="radiogroup"
        aria-label="报表统计设置"
      >
        <button
          type="button"
          role="radio"
          :aria-checked="choice === 'participate'"
          :disabled="submitting"
          class="text-sm px-2 py-2 rounded-md flex-1 transition-colors focus-visible:outline-none disabled:opacity-50 focus-visible:ring-2 focus-visible:ring-primary/40"
          :class="choice === 'participate'
            ? 'bg-background text-foreground shadow-sm'
            : 'text-muted-foreground hover:text-foreground'"
          @click="choose('participate')"
        >
          参与报表统计
        </button>
        <button
          type="button"
          role="radio"
          :aria-checked="choice === 'exclude'"
          :disabled="submitting"
          class="text-sm px-2 py-2 rounded-md flex-1 transition-colors focus-visible:outline-none disabled:opacity-50 focus-visible:ring-2 focus-visible:ring-primary/40"
          :class="choice === 'exclude'
            ? 'bg-background text-foreground shadow-sm'
            : 'text-muted-foreground hover:text-foreground'"
          @click="choose('exclude')"
        >
          不参与报表统计
        </button>
      </div>

      <p class="qs-type-meta text-muted-foreground m-0">
        参与会保留在销售报表、采购报表的「产品 Top 10」；不参与会从这些排行中排除，订单数、销售额、采购额及其他维度统计不受影响。
      </p>
      <p class="qs-type-meta m-0" aria-live="polite">
        {{ footerSummary }}
      </p>
    </div>

    <template #footer>
      <div class="flex flex-col gap-2 w-full sm:flex-row sm:items-center sm:justify-end">
        <FaButton
          type="button"
          variant="outline"
          class="min-h-11 w-full sm:min-h-9 sm:w-auto"
          :disabled="submitting"
          @click="closeModal"
        >
          取消
        </FaButton>
        <FaButton
          type="button"
          class="min-h-11 w-full sm:min-h-9 sm:w-auto"
          :disabled="!canSubmit"
          :loading="submitting"
          @click="submit"
        >
          确认设置
        </FaButton>
      </div>
    </template>
  </QsGenericModal>
</template>
