<script setup lang="ts">
import type { SalesPerformanceTargetNoticeDto } from '@/api/generated/types.gen'
import { computed, ref, watch } from 'vue'
import { useI18n } from 'vue-i18n'
import { getApiClientFailureMessage } from '@/api/errors'
import salesPerformanceApi from '@/api/modules/sales-performance'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import { formatTwdFull } from '@/views/home/home.logic'

defineOptions({ name: 'HomeTargetUpdateNoticeModal' })

const props = defineProps<{
  modelValue: boolean
  notice: SalesPerformanceTargetNoticeDto | null
}>()

const emit = defineEmits<{
  'update:modelValue': [value: boolean]
  'acknowledged': []
  'stale': []
}>()

const { t } = useI18n()
const accountStore = useAppAccountStore()

const localOpen = ref(props.modelValue)
const submitting = ref(false)
const error = ref<string | null>(null)

const description = computed(() => {
  const notice = props.notice
  if (notice === null) {
    return ''
  }
  return t('home.targetNotice.description', {
    name: notice.changedByName,
    time: formatChangedAt(notice.changedAt),
  })
})

watch(() => props.modelValue, (open) => {
  localOpen.value = open
  if (open) {
    error.value = null
  }
})

watch(() => props.notice, () => {
  error.value = null
})

watch(localOpen, (open) => {
  emit('update:modelValue', open)
})

function formatChangedAt(value: string): string {
  const date = new Date(value)
  if (Number.isNaN(date.getTime())) {
    return '—'
  }
  return new Intl.DateTimeFormat('zh-TW', {
    timeZone: 'Asia/Shanghai',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
    hour12: false,
  }).format(date)
}

function periodLabel(periodType: 'MONTH' | 'YEAR', periodStart: string): string {
  const [year, month] = periodStart.split('-').map(Number)
  return periodType === 'YEAR'
    ? t('home.targetNotice.yearPeriod', { year })
    : t('home.targetNotice.monthPeriod', { year, month })
}

function previousLabel(value: string | null): string {
  return value === null ? t('home.targetNotice.unset') : formatTwdFull(value)
}

function currentLabel(value: string | null): string {
  return value === null ? t('home.targetNotice.cleared') : formatTwdFull(value)
}

function isStaleFailure(failure: unknown): boolean {
  if (typeof failure !== 'object' || failure === null || !('kind' in failure)) {
    return false
  }
  const error = failure as { kind: string, body?: { code?: string } }
  return error.kind === 'http' && error.body?.code === 'SALES_PERFORMANCE_TARGET_NOTICE_STALE'
}

async function acknowledge(): Promise<void> {
  if (submitting.value || props.notice === null) {
    return
  }
  submitting.value = true
  error.value = null
  const controller = new AbortController()
  try {
    await salesPerformanceApi.acknowledgeTargetNotice({ version: props.notice.version }, controller.signal)
    submitting.value = false
    emit('acknowledged')
    localOpen.value = false
  }
  catch (failure) {
    if (isStaleFailure(failure)) {
      error.value = t('home.targetNotice.stale')
      emit('stale')
    }
    else {
      error.value = getApiClientFailureMessage(failure, t('home.targetNotice.error'))
    }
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
    :title="t('home.targetNotice.title')"
    :description="description"
    size="sm"
    :closable="false"
    :dismiss-on-escape="false"
    :dismiss-on-overlay="false"
    :submitting="submitting"
  >
    <div class="flex flex-col gap-3">
      <div v-if="error" class="text-sm text-destructive px-3 py-2 border border-destructive/30 rounded-lg bg-destructive/5">
        {{ error }}
      </div>

      <div class="flex flex-col gap-2 max-h-[52vh] overflow-y-auto">
        <div
          v-for="change in notice?.changes ?? []"
          :key="`${change.periodType}:${change.periodStart}`"
          class="px-3 py-2 border border-border rounded-lg bg-muted/30 flex flex-col gap-1"
        >
          <span class="qs-type-form-label">
            {{ periodLabel(change.periodType, change.periodStart) }}
          </span>
          <div class="text-sm flex flex-wrap gap-2 items-baseline">
            <span class="text-muted-foreground line-through">{{ previousLabel(change.previousAmount) }}</span>
            <span class="text-muted-foreground" aria-hidden="true">→</span>
            <strong class="font-semibold">{{ currentLabel(change.newAmount) }}</strong>
          </div>
        </div>
      </div>

      <p class="qs-type-form-help m-0">
        {{ t('home.targetNotice.hint') }}
      </p>
    </div>

    <template #footer>
      <div class="flex flex-wrap gap-2 w-full items-center justify-end">
        <button
          type="button"
          class="text-xs text-muted-foreground p-0 border-0 bg-transparent hover:text-foreground"
          :disabled="submitting"
          @click="logout"
        >
          {{ t('home.targetPrompt.logout') }}
        </button>
        <FaButton :loading="submitting" @click="acknowledge">
          {{ submitting ? t('home.targetNotice.acknowledging') : t('home.targetNotice.acknowledge') }}
        </FaButton>
      </div>
    </template>
  </QsGenericModal>
</template>
