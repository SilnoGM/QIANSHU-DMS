<script setup lang="ts">
import type {
  SalesOrderListItemDto,
  SalesOrderTerminationReversalContextDto,
} from '@/api/generated/types.gen'

import salesOrdersApi from '@/api/modules/sales-orders'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import { getSalesOrderApiFailure, isSalesOrderAbortError } from './sales-order-create.logic'

defineOptions({ name: 'SalesOrderTerminationReversalModal' })

const props = defineProps<{
  modelValue: boolean
  order: SalesOrderListItemDto | null
}>()

const emit = defineEmits<{
  'reversed': []
  'update:modelValue': [value: boolean]
}>()

const toast = useQsToast()
const account = useAppAccountStore()
const reason = ref('')
const confirmOrderNo = ref('')
const fieldError = ref('')
const actionError = ref('')
const submitting = ref(false)
const context = ref<SalesOrderTerminationReversalContextDto | null>(null)
const contextLoading = ref(false)
const contextError = ref('')
let controller: AbortController | null = null
let idempotencyKey = ''

const canSubmit = computed(() => {
  const current = context.value
  return current !== null
    && current.canApply
    && current.storageRecords.length > 0
    && confirmOrderNo.value.trim() === current.orderNo
    && reason.value.trim() !== ''
    && !submitting.value
})

function reset(): void {
  controller?.abort()
  controller = null
  reason.value = ''
  confirmOrderNo.value = ''
  fieldError.value = ''
  actionError.value = ''
  submitting.value = false
  context.value = null
  contextLoading.value = false
  contextError.value = ''
  idempotencyKey = ''
}

function setVisible(value: boolean): void {
  if (submitting.value) {
    return
  }
  if (!value) {
    reset()
  }
  emit('update:modelValue', value)
}

async function loadContext(signal: AbortSignal): Promise<void> {
  const order = props.order
  if (order === null) {
    return
  }
  contextLoading.value = true
  contextError.value = ''
  try {
    const response = await salesOrdersApi.terminationReversalContext(order.id, signal)
    if (signal.aborted) {
      return
    }
    context.value = response.data
  }
  catch (failure) {
    if (signal.aborted || isSalesOrderAbortError(failure)) {
      return
    }
    contextError.value = getSalesOrderApiFailure(failure).message
  }
  finally {
    if (!signal.aborted) {
      contextLoading.value = false
    }
  }
}

async function submit(): Promise<void> {
  const order = props.order
  const current = context.value
  if (order === null || current === null || submitting.value) {
    return
  }
  const trimmedReason = reason.value.trim()
  if (confirmOrderNo.value.trim() !== current.orderNo) {
    fieldError.value = '销售单号不一致'
    return
  }
  if (trimmedReason === '') {
    fieldError.value = '请填写撤销原因'
    return
  }
  fieldError.value = ''
  actionError.value = ''
  if (idempotencyKey === '') {
    idempotencyKey = globalThis.crypto.randomUUID()
  }
  const request = new AbortController()
  controller = request
  submitting.value = true
  try {
    await salesOrdersApi.reverseTermination(order.id, {
      expectedVersion: current.version,
      confirmOrderNo: current.orderNo,
      reason: trimmedReason,
      storageRecordIds: current.storageRecords.map(record => record.id),
    }, idempotencyKey, request.signal)
    if (request.signal.aborted) {
      return
    }
    toast.success('已撤销终止，请继续执行误建采购链纠正')
    emit('reversed')
    emit('update:modelValue', false)
    reset()
  }
  catch (failure) {
    if (request.signal.aborted || isSalesOrderAbortError(failure)) {
      return
    }
    const parsed = getSalesOrderApiFailure(failure)
    const suffix = parsed.unknownResult
      ? ' 结果未知，请刷新列表确认订单状态后再操作。'
      : ''
    actionError.value = parsed.requestId === undefined
      ? `${parsed.message}${suffix}`
      : `${parsed.message}${suffix}（requestId: ${parsed.requestId}）`
  }
  finally {
    if (controller === request) {
      controller = null
      submitting.value = false
    }
  }
}

watch(() => props.modelValue, (visible) => {
  reset()
  if (visible) {
    idempotencyKey = globalThis.crypto.randomUUID()
    const request = new AbortController()
    controller = request
    void loadContext(request.signal)
  }
})

watch(() => account.authEpoch, () => {
  if (props.modelValue) {
    reset()
    emit('update:modelValue', false)
  }
})

onDeactivated(() => {
  reset()
  emit('update:modelValue', false)
})
onBeforeUnmount(reset)
</script>

<template>
  <QsGenericModal
    :model-value="modelValue"
    title="撤销终止"
    description="把误终止的销售单退回待采购，并作废终止时释放的寄仓记录与成本退还。"
    size="lg"
    :submitting="submitting"
    @update:model-value="setVisible"
  >
    <template #header-leading>
      <FaIcon name="i-lucide:rotate-ccw" class="text-amber-600 size-4" aria-hidden="true" />
    </template>
    <div class="space-y-4">
      <FaAlert v-if="actionError" :description="actionError" variant="destructive" />
      <FaAlert v-if="contextError" :description="contextError" variant="destructive" />
      <FaAlert
        variant="default"
        icon="i-lucide:info"
        title="撤销终止不是取消订单"
        description="本操作会把销售单重开为已确认、待采购，并冲正寄仓成本退还。之后仍需执行「误建采购链纠正」作废采购付款、清空发货事实并取消采购单，最后再取消销售单。"
      />
      <div v-if="order" class="p-4 border border-border rounded-lg bg-muted/20 space-y-2">
        <div class="flex gap-3 items-center justify-between">
          <span class="text-sm text-muted-foreground">订单编号</span>
          <span class="font-mono font-semibold">{{ order.orderNo }}</span>
        </div>
        <div class="flex gap-3 items-center justify-between">
          <span class="text-sm text-muted-foreground">当前状态</span>
          <span class="font-medium">已终止</span>
        </div>
      </div>

      <div v-if="contextLoading" class="text-sm text-muted-foreground">
        正在检查寄仓记录与下游占用…
      </div>
      <template v-else-if="context">
        <FaAlert
          v-if="context.blockers.length > 0"
          variant="destructive"
          title="当前不能撤销终止"
        >
          <ul class="m-0 pl-4 space-y-1">
            <li v-for="blocker in context.blockers" :key="blocker.code + blocker.message">
              {{ blocker.message }}
            </li>
          </ul>
        </FaAlert>
        <FaAlert
          v-else
          variant="default"
          icon="i-lucide:circle-check"
          title="前置检查通过"
          :description="`共 ${context.storageRecords.length} 条寄仓记录，将冲正成本合计 CNY ${context.totalCostCny}。`"
        />

        <section v-if="context.storageRecords.length > 0">
          <h3 class="text-sm font-medium mb-2">
            将作废的寄仓记录
          </h3>
          <div class="flex flex-col gap-2">
            <div
              v-for="record in context.storageRecords"
              :key="record.id"
              class="p-3 border border-border rounded-lg bg-muted/10 space-y-1"
            >
              <div class="flex gap-2 items-center justify-between">
                <span class="text-sm font-mono">{{ record.shipmentNo ?? '未编号货件' }}</span>
                <span class="text-sm font-medium">CNY {{ record.costCny }}</span>
              </div>
              <div class="text-xs text-muted-foreground">
                唛头：{{ record.shippingMarkText ?? '—' }} · 仓库：{{ record.warehouseLabel ?? record.warehouseValue }}
              </div>
            </div>
          </div>
        </section>

        <div>
          <label for="sales-order-termination-reversal-confirm" class="text-sm font-medium">
            输入销售单号确认 <span class="text-destructive" aria-hidden="true">*</span>
          </label>
          <FaInput
            id="sales-order-termination-reversal-confirm"
            v-model="confirmOrderNo"
            class="mt-2"
            :maxlength="64"
            :placeholder="`请输入 ${context.orderNo}`"
            :disabled="submitting"
          />
          <p class="text-xs text-muted-foreground m-0 mt-1">
            必须与上方销售单号完全一致。
          </p>
        </div>

        <div>
          <label for="sales-order-termination-reversal-reason" class="text-sm font-medium">
            撤销原因 <span class="text-destructive" aria-hidden="true">*</span>
          </label>
          <FaTextarea
            id="sales-order-termination-reversal-reason"
            v-model="reason"
            class="mt-2"
            :rows="3"
            :maxlength="500"
            placeholder="例如：重复补录，作废重复采购链"
            :disabled="submitting"
          />
        </div>
        <p v-if="fieldError" class="text-xs text-destructive m-0">
          {{ fieldError }}
        </p>
      </template>
    </div>
    <template #footer>
      <FaButton type="button" variant="outline" :disabled="submitting" @click="setVisible(false)">
        返回
      </FaButton>
      <FaButton type="button" variant="destructive" :loading="submitting" :disabled="!canSubmit" @click="submit">
        确认撤销终止
      </FaButton>
    </template>
  </QsGenericModal>
</template>
