<script setup lang="ts">
import type { InvoiceAutoReviewSettingDto } from '@/api/generated/types.gen'
import invoiceRequestsApi from '@/api/modules/invoice-requests'
import DateTimeDisplay from '@/components/base/DateTimeDisplay/index.vue'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import { useAppAuth } from '@/composables/app/auth'
import { resolveInvoiceFailureKey } from '../invoice-failure.logic'

/**
 * 开票审核自动托管设置弹窗：开关与采购独立，只影响此后提交或重新提交的开票申请。
 * 开启后系统自动执行审核并转为「已通知开票」，待审核通知仍会照常发送给审核人。
 */
const props = defineProps<{
  modelValue: boolean
  setting: InvoiceAutoReviewSettingDto | null
}>()
const emit = defineEmits<{
  'update:modelValue': [value: boolean]
  'updated': [setting: InvoiceAutoReviewSettingDto]
}>()

const { t } = useI18n()
const { auth } = useAppAuth()
const toast = useQsToast()
const submitting = ref(false)
const actionError = ref('')
let controller: AbortController | null = null
const canManage = computed(() => auth('invoice-requests:auto-review'))
const targetEnabled = computed(() => props.setting !== null && !props.setting.enabled)

function setVisible(value: boolean): void {
  if (!submitting.value) {
    emit('update:modelValue', value)
  }
}

function isAbortError(error: unknown): boolean {
  return typeof error === 'object' && error !== null && 'code' in error
    && (error as { code?: unknown }).code === 'ERR_CANCELED'
}

async function submit(): Promise<void> {
  const setting = props.setting
  if (setting === null || submitting.value || !canManage.value) {
    return
  }
  const request = new AbortController()
  controller = request
  submitting.value = true
  actionError.value = ''
  try {
    const response = await invoiceRequestsApi.updateAutoReviewSetting({
      enabled: !setting.enabled,
      expectedVersion: setting.version,
    }, request.signal)
    emit('updated', response.data)
    toast.success(t(response.data.enabled
      ? 'invoiceRequest.autoReview.enabledToast'
      : 'invoiceRequest.autoReview.disabledToast'))
    // 先释放提交态再关窗：QsGenericModal 在 submitting 期间拒绝受控关闭。
    submitting.value = false
    emit('update:modelValue', false)
  }
  catch (failure) {
    if (!isAbortError(failure)) {
      actionError.value = t(resolveInvoiceFailureKey(failure))
    }
  }
  finally {
    if (controller === request) {
      controller = null
    }
    submitting.value = false
  }
}

onBeforeUnmount(() => {
  controller?.abort()
})
</script>

<template>
  <QsGenericModal
    :model-value="modelValue"
    :title="t('invoiceRequest.autoReview.settingTitle')"
    :description="t('invoiceRequest.autoReview.settingDescription')"
    size="md"
    :submitting="submitting"
    @update:model-value="setVisible"
  >
    <template #header-leading>
      <FaIcon name="i-lucide:workflow" class="text-primary size-4" aria-hidden="true" />
    </template>
    <div class="space-y-4">
      <FaAlert v-if="actionError" :description="actionError" variant="destructive" />

      <div class="text-sm space-y-1">
        <p class="font-medium">
          {{ setting?.enabled ? t('invoiceRequest.autoReview.statusEnabled') : t('invoiceRequest.autoReview.statusDisabled') }}
        </p>
        <p v-if="setting?.updatedAt" class="text-muted-foreground">
          {{ t('invoiceRequest.autoReview.updatedBy', { name: setting.updatedBy?.displayName ?? '—' }) }}
          · <DateTimeDisplay :value="setting.updatedAt" />
        </p>
        <p v-else class="text-muted-foreground">
          {{ t('invoiceRequest.autoReview.neverUpdated') }}
        </p>
      </div>

      <div>
        <p class="text-sm font-medium mb-2">
          {{ t('invoiceRequest.autoReview.impactTitle') }}
        </p>
        <ul class="text-sm text-muted-foreground pl-5 list-disc space-y-1">
          <li>{{ t('invoiceRequest.autoReview.impactReview') }}</li>
          <li>{{ t('invoiceRequest.autoReview.impactNotify') }}</li>
          <li>{{ t('invoiceRequest.autoReview.impactPendingNotice') }}</li>
          <li>{{ t('invoiceRequest.autoReview.impactFallback') }}</li>
        </ul>
      </div>

      <FaAlert v-if="targetEnabled" :description="t('invoiceRequest.autoReview.enableHint')" />
      <FaAlert v-else variant="destructive" :description="t('invoiceRequest.autoReview.disableHint')" />
    </div>
    <template #footer>
      <FaButton type="button" variant="outline" :disabled="submitting" @click="setVisible(false)">
        {{ t('invoiceRequest.autoReview.cancel') }}
      </FaButton>
      <FaButton
        type="button"
        :variant="targetEnabled ? 'default' : 'destructive'"
        :disabled="!canManage || setting === null || submitting"
        :loading="submitting"
        data-testid="invoice-auto-review-confirm"
        @click="submit"
      >
        {{ targetEnabled ? t('invoiceRequest.autoReview.enable') : t('invoiceRequest.autoReview.disable') }}
      </FaButton>
    </template>
  </QsGenericModal>
</template>
