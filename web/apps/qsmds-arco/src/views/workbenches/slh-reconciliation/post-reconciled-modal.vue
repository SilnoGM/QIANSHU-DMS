<script setup lang="ts">
import type {
  SlhReconciliationPostGroupDto,
  SlhReconciliationPostReconciledResultDto,
} from '@/api/generated/types.gen'
import type { QsStatusTagTone } from '@/utils/status-tag-tone'
import slhReconciliationBatchesApi from '@/api/modules/slh-reconciliation-batches'
import AmountDisplay from '@/components/base/AmountDisplay/index.vue'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import { useCurrencyCatalog } from '@/currency-catalog/use-currency-catalog'
import { resolveStatusTagToneClass } from '@/utils/status-tag-tone'
import { containerFailure } from '../containers/use-container-resource'
import { buildSlhReconciliationCompleteSteps } from './detail.logic'

/**
 * 入账已核对项：打开先 dryRun 预检，确认后按订单组提前入账并回填 COD。
 * 入账成功会从详情切换器隐藏；若所有成员都已入账，服务端同事务完成批次。
 */
defineOptions({ name: 'SlhReconciliationPostReconciledModal' })

const props = defineProps<{
  readonly modelValue: boolean
  readonly batchId: string
}>()
const emit = defineEmits<{
  'completed': []
  'update:modelValue': [value: boolean]
}>()

const { t } = useI18n()
const toast = useQsToast()
const currencyCatalog = useCurrencyCatalog()

const visible = computed({
  get: () => props.modelValue,
  set: value => emit('update:modelValue', value),
})
const loading = ref(false)
const postingLoading = ref(false)
const error = ref('')
const executed = ref(false)
const result = shallowRef<SlhReconciliationPostReconciledResultDto | null>(null)
let controller: AbortController | null = null
let postingController: AbortController | null = null
/** 加载器成功后重开弹窗展示结果时不再触发 dryRun 预检。 */
let restoringResult = false

/** 失败提示比默认停留更久，与完成批次保持一致。 */
const ACTION_ERROR_TOAST_DURATION = 8_000

const postingSteps = computed(() => buildSlhReconciliationCompleteSteps(t, runPosting))

const readyGroups = computed(() => (result.value?.groups ?? []).filter(group => group.status === 'READY'))
const readyMemberCount = computed(() => readyGroups.value.reduce((sum, group) => sum + group.memberCount, 0))
const canExecute = computed(() => !loading.value && !postingLoading.value && readyGroups.value.length > 0)

async function preview(): Promise<void> {
  controller?.abort()
  const current = new AbortController()
  controller = current
  loading.value = true
  error.value = ''
  result.value = null
  executed.value = false
  try {
    const response = await slhReconciliationBatchesApi.postReconciled(
      props.batchId,
      { dryRun: true },
      current.signal,
    )
    if (!current.signal.aborted) {
      result.value = response.data
    }
  }
  catch (failure) {
    if (!current.signal.aborted) {
      error.value = containerFailure(failure).message || t('slhReconciliation.postReconciled.previewFailed')
    }
  }
  finally {
    if (controller === current) {
      loading.value = false
    }
  }
}

/**
 * 点「执行」：先同步关掉预检弹窗，再交给多步加载器。
 *
 * 弹窗必须在请求前关完：`QsGenericModal` 的契约是提交期间拒绝一切关闭方式，
 * 请求在途时再让父级把 `modelValue` 改成 false 会被守卫顶回 true。
 */
function requestExecute(): void {
  if (!canExecute.value) {
    return
  }
  visible.value = false
  postingLoading.value = true
}

/** 加载器最后一步的真实请求：这一次入账本身，失败由加载器转成 @error。 */
async function runPosting(): Promise<void> {
  postingController?.abort()
  const current = new AbortController()
  postingController = current
  const response = await slhReconciliationBatchesApi.postReconciled(
    props.batchId,
    { dryRun: false },
    current.signal,
  )
  result.value = response.data
  executed.value = true
  emit('completed')
  toast.success(t('slhReconciliation.postReconciled.executedToast', {
    groups: response.data.postedGroupCount,
    members: response.data.postedMemberCount,
    skipped: response.data.skippedGroupCount,
  }))
  if (response.data.autoCompleted) {
    toast.success(t('slhReconciliation.postReconciled.autoCompletedToast'))
  }
}

/** 加载器完成：收起遮罩并重开弹窗到结果视图（保留逐组跳过原因）。 */
function postingFinished(): void {
  postingLoading.value = false
  restoringResult = true
  visible.value = true
}

/** 加载器失败：立刻收起遮罩（失败不等最短展示时长），弹窗已关只能用长提示交代。 */
function postingFailed(failure: unknown): void {
  postingLoading.value = false
  if (postingController?.signal.aborted) {
    return
  }
  toast.error(containerFailure(failure).message || t('slhReconciliation.postReconciled.executeFailed'), {
    duration: ACTION_ERROR_TOAST_DURATION,
  })
}

function groupTone(group: SlhReconciliationPostGroupDto): QsStatusTagTone {
  if (group.status === 'POSTED') {
    return 'success'
  }
  return group.status === 'READY' ? 'info' : 'neutral'
}

function groupStatusLabel(group: SlhReconciliationPostGroupDto): string {
  return t(`slhReconciliation.postReconciled.status.${group.status}`)
}

function groupReasonLabel(group: SlhReconciliationPostGroupDto): string {
  return group.reason === null || group.reason === undefined
    ? ''
    : t(`slhReconciliation.postReconciled.reason.${group.reason}`)
}

watch(() => props.modelValue, (open) => {
  if (open) {
    // 加载器完成后重开只展示结果，不重新 dryRun 覆盖已入账结果。
    if (restoringResult) {
      restoringResult = false
      return
    }
    void preview()
  }
  else {
    controller?.abort()
  }
})

onBeforeUnmount(() => {
  controller?.abort()
  postingController?.abort()
})
</script>

<template>
  <QsGenericModal
    v-model="visible"
    :title="t('slhReconciliation.postReconciled.title')"
    :description="t('slhReconciliation.postReconciled.description')"
    size="2xl"
  >
    <template #header-leading>
      <FaIcon name="i-lucide:landmark" class="size-5" aria-hidden="true" />
    </template>

    <div v-if="loading" class="py-4 gap-4 grid" role="status" aria-live="polite">
      <div class="rounded-md bg-muted h-5 w-2/5 animate-pulse" />
      <div class="rounded-md bg-muted h-24 w-full animate-pulse" />
      <span class="sr-only">{{ t('slhReconciliation.postReconciled.previewing') }}</span>
    </div>

    <div v-else-if="error !== ''" class="gap-3 grid">
      <FaAlert variant="destructive" role="alert" :title="error" />
      <FaButton variant="outline" @click="preview">
        {{ t('slhBill.retry') }}
      </FaButton>
    </div>

    <div v-else-if="result" class="min-w-0 space-y-5">
      <section class="p-4 border border-border rounded-xl bg-muted/25">
        <p class="text-sm m-0">
          {{
            executed
              ? t('slhReconciliation.postReconciled.resultSummary', {
                groups: result.postedGroupCount,
                members: result.postedMemberCount,
                skipped: result.skippedGroupCount,
              })
              : t('slhReconciliation.postReconciled.previewSummary', {
                groups: readyGroups.length,
                members: readyMemberCount,
                skipped: result.groups.length - readyGroups.length,
              })
          }}
        </p>
        <p v-if="executed && result.autoCompleted" class="qs-type-meta text-emerald-700 m-0 mt-1 dark:text-emerald-300">
          {{ t('slhReconciliation.postReconciled.autoCompletedHint') }}
        </p>
      </section>

      <section v-if="result.groups.length === 0" class="py-8 text-center">
        <FaEmpty icon="i-lucide:landmark" :title="t('slhReconciliation.postReconciled.empty')" />
      </section>

      <section v-else class="min-w-0">
        <h3 class="qs-type-body-medium m-0">
          {{ t('slhReconciliation.postReconciled.groupsTitle') }}
        </h3>
        <ul class="m-0 mt-3 p-0 list-none gap-2 grid">
          <li
            v-for="group in result.groups"
            :key="group.salesOrderId ?? `missing-${group.memberIds[0] ?? 'unknown'}`"
            class="p-3 border border-border rounded-lg bg-card min-w-0"
          >
            <div class="flex flex-wrap gap-2 min-w-0 items-center">
              <span class="text-sm font-medium font-mono">
                {{ group.salesOrderNo ?? t('slhReconciliation.postReconciled.sourceMissing') }}
              </span>
              <FaTag variant="outline" class="qs-type-status-tag" :class="resolveStatusTagToneClass(groupTone(group))">
                {{ groupStatusLabel(group) }}
              </FaTag>
              <span class="qs-type-meta text-muted-foreground">
                {{ t('slhReconciliation.postReconciled.memberCount', { count: group.memberCount }) }}
              </span>
            </div>
            <div class="qs-type-meta text-muted-foreground mt-2 flex flex-wrap gap-x-4 gap-y-1 items-center">
              <span>
                {{ t('slhReconciliation.postReconciled.shippingMarks', {
                  marks: group.shippingMarkTexts.length > 0
                    ? group.shippingMarkTexts.join('、')
                    : t('slhBill.valueMissing'),
                }) }}
              </span>
              <span class="inline-flex gap-1 items-center">
                {{ t('slhReconciliation.postReconciled.settlementAmount') }}
                <AmountDisplay
                  :value="group.settlementAmountCny"
                  currency="CNY"
                  :currencies="currencyCatalog.currencies.value"
                  class="!text-xs !font-medium"
                />
              </span>
            </div>
            <p v-if="group.reason" class="qs-type-meta text-muted-foreground m-0 mt-2">
              {{ groupReasonLabel(group) }}
            </p>
          </li>
        </ul>
      </section>
    </div>

    <template #footer>
      <FaButton v-if="executed" type="button" class="px-7 min-h-11" @click="visible = false">
        {{ t('slhReconciliation.postReconciled.close') }}
      </FaButton>
      <template v-else>
        <FaButton type="button" variant="outline" class="px-7 min-h-11" @click="visible = false">
          {{ t('slhReconciliation.postReconciled.cancel') }}
        </FaButton>
        <FaButton type="button" class="px-7 min-h-11" :disabled="!canExecute" @click="requestExecute">
          {{ t('slhReconciliation.postReconciled.execute') }}
        </FaButton>
      </template>
    </template>
  </QsGenericModal>

  <!-- 全屏多步加载器：与完成批次同款；最短展示与失败收尾都由组件负责。 -->
  <FaMultiStepLoader
    :loading="postingLoading"
    :steps="postingSteps"
    prevent-close
    @complete="postingFinished"
    @error="postingFailed"
  />
</template>
