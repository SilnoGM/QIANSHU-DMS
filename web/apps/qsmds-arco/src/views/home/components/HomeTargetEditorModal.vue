<script setup lang="ts">
import type { SalesPerformanceCurrentTargetsDto } from '@/api/generated/types.gen'
import { computed, ref, watch } from 'vue'
import { useI18n } from 'vue-i18n'
import { getApiClientFailureMessage } from '@/api/errors'
import salesPerformanceApi from '@/api/modules/sales-performance'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'

defineOptions({ name: 'HomeTargetEditorModal' })

const props = withDefaults(defineProps<{
  modelValue: boolean
  targets: SalesPerformanceCurrentTargetsDto | null
  mandatory?: boolean
}>(), {
  mandatory: false,
})

const emit = defineEmits<{
  'update:modelValue': [value: boolean]
  'saved': [targets: SalesPerformanceCurrentTargetsDto]
}>()

const { t } = useI18n()
const accountStore = useAppAccountStore()

const localOpen = ref(props.modelValue)
const submitting = ref(false)
const error = ref<string | null>(null)
const monthlyAmount = ref('')
const annualAmount = ref('')

const AMOUNT_PATTERN = /^\d{1,12}(?:\.\d{1,2})?$/u

const monthNumber = computed(() => {
  const start = props.targets?.monthStart
  const month = start === undefined ? new Date().getMonth() + 1 : Number(start.slice(5, 7))
  return Number.isFinite(month) && month >= 1 && month <= 12 ? month : new Date().getMonth() + 1
})

const annualTargetAmount = computed(() => props.targets?.annual?.targetAmount ?? null)
const monthlyEditable = computed(() => props.targets === null ? true : props.targets.monthlySelfEditable)
const annualEditable = computed(() => props.targets === null ? true : props.targets.annualSelfEditable)
const suggestedMonthly = computed(() => {
  if (annualTargetAmount.value === null) {
    return null
  }
  const value = Number(annualTargetAmount.value) / 12
  return Number.isFinite(value) ? value.toFixed(2) : null
})

const title = computed(() => props.mandatory ? t('home.targetPrompt.title') : t('home.target.setTarget'))
const description = computed(() => props.mandatory ? t('home.targetPrompt.description') : '')

watch(() => props.modelValue, (open) => {
  localOpen.value = open
  if (open) {
    error.value = null
    monthlyAmount.value = props.targets?.monthly?.targetAmount ?? ''
    annualAmount.value = props.targets?.annual?.targetAmount ?? ''
  }
})

watch(localOpen, (open) => {
  emit('update:modelValue', open)
})

function normalizedAmount(value: string): string | null {
  const trimmed = value.trim()
  return trimmed === '' ? null : trimmed
}

function validate(): string | null {
  const monthly = normalizedAmount(monthlyAmount.value)
  if (monthlyEditable.value) {
    if (monthly !== null && !AMOUNT_PATTERN.test(monthly)) {
      return t('home.targetPrompt.validation')
    }
    if (props.mandatory && (monthly === null || Number(monthly) <= 0)) {
      return t('home.targetPrompt.validation')
    }
    if (monthly !== null && Number(monthly) <= 0) {
      return t('home.targetPrompt.validation')
    }
  }
  const annual = normalizedAmount(annualAmount.value)
  if (!props.mandatory && annualEditable.value && annual !== null && (!AMOUNT_PATTERN.test(annual) || Number(annual) <= 0)) {
    return t('home.targetPrompt.validation')
  }
  return null
}

async function save(): Promise<void> {
  if (submitting.value) {
    return
  }
  const validation = validate()
  if (validation !== null) {
    error.value = validation
    return
  }

  const payload: { monthlyTargetAmount?: string | null, annualTargetAmount?: string | null } = {}
  if (props.mandatory) {
    payload.monthlyTargetAmount = normalizedAmount(monthlyAmount.value)
  }
  else {
    if (monthlyEditable.value) {
      payload.monthlyTargetAmount = normalizedAmount(monthlyAmount.value)
    }
    if (annualEditable.value) {
      payload.annualTargetAmount = normalizedAmount(annualAmount.value)
    }
  }
  if (Object.keys(payload).length === 0) {
    localOpen.value = false
    return
  }

  submitting.value = true
  error.value = null
  const controller = new AbortController()
  try {
    const response = await salesPerformanceApi.updateSelf(payload, controller.signal)
    emit('saved', response.data)
    // QsGenericModal 在 submitting 期间拒绝受控关闭，必须先释放再关窗。
    submitting.value = false
    localOpen.value = false
  }
  catch (failure) {
    error.value = getApiClientFailureMessage(failure, t('home.targetPrompt.error'))
  }
  finally {
    submitting.value = false
  }
}

async function logout(): Promise<void> {
  await accountStore.logout()
}
</script>

<template>
  <QsGenericModal
    v-model="localOpen"
    :title="title"
    :description="description || undefined"
    size="sm"
    :closable="!mandatory"
    :dismiss-on-escape="!mandatory"
    :dismiss-on-overlay="!mandatory"
    :submitting="submitting"
  >
    <div class="flex flex-col gap-4">
      <div v-if="error" class="text-sm text-destructive px-3 py-2 border border-destructive/30 rounded-lg bg-destructive/5">
        {{ error }}
      </div>

      <div class="flex flex-col gap-1.5">
        <label for="home-target-monthly" class="qs-type-form-label">
          {{ t('home.targetPrompt.monthLabel', { month: monthNumber }) }}
        </label>
        <FaInput
          id="home-target-monthly"
          v-model="monthlyAmount"
          inputmode="decimal"
          :placeholder="t('home.targetPrompt.placeholder')"
          :disabled="submitting || !monthlyEditable"
        >
          <template #start>
            <span class="text-muted-foreground">NT$</span>
          </template>
        </FaInput>
        <p v-if="!monthlyEditable" class="qs-type-form-help m-0">
          {{ t('home.target.lockedHint') }}
        </p>
        <p v-if="suggestedMonthly" class="qs-type-form-help m-0">
          {{ t('home.targetPrompt.annualHint', {
            amount: annualTargetAmount,
            suggested: suggestedMonthly,
          }) }}
        </p>
      </div>

      <div v-if="!mandatory" class="flex flex-col gap-1.5">
        <label for="home-target-annual" class="qs-type-form-label">
          {{ t('home.target.annualTarget') }}
        </label>
        <FaInput
          id="home-target-annual"
          v-model="annualAmount"
          inputmode="decimal"
          :placeholder="t('home.targetPrompt.placeholder')"
          :disabled="submitting || !annualEditable"
        >
          <template #start>
            <span class="text-muted-foreground">NT$</span>
          </template>
        </FaInput>
        <p v-if="!annualEditable" class="qs-type-form-help m-0">
          {{ t('home.target.lockedHint') }}
        </p>
        <p class="qs-type-form-help m-0">
          {{ t('home.targetPrompt.description') }}
        </p>
      </div>
    </div>

    <template #footer>
      <div class="flex flex-wrap gap-2 w-full items-center justify-end">
        <button
          v-if="mandatory"
          type="button"
          class="text-xs text-muted-foreground p-0 border-0 bg-transparent hover:text-foreground"
          :disabled="submitting"
          @click="logout"
        >
          {{ t('home.targetPrompt.logout') }}
        </button>
        <FaButton
          v-if="!mandatory"
          variant="outline"
          :disabled="submitting"
          @click="localOpen = false"
        >
          {{ t('home.posts.cancel') }}
        </FaButton>
        <FaButton :loading="submitting" @click="save">
          {{ submitting ? t('home.targetPrompt.saving') : t('home.targetPrompt.save') }}
        </FaButton>
      </div>
    </template>
  </QsGenericModal>
</template>
