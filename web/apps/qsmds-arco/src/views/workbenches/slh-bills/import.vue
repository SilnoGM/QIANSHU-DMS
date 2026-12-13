<script setup lang="ts">
import type { FileItem } from '@fantastic-admin/components'
import type { SlhBillArchiveDraft, SlhBillCreditDraft, SlhBillDuplicateResolution } from './import.logic'
import type { SlhBillCreditCandidateDto, SlhBillImportPreviewDto, SlhBillPreviewLineDto } from '@/api/generated/types.gen'
import type { QsGenericTableColumn } from '@/components/business/QsGenericTable/logic'
import slhBillsApi from '@/api/modules/slh-bills'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import QsGenericTable from '@/components/business/QsGenericTable/index.vue'
import { XLSX_ACCEPT } from '@/utils/upload-policy'
import { containerFailure } from '../containers/use-container-resource'
import { collectSlhBillFlaggedRowNumbers, pageForSlhBillLine, SLH_BILL_FLAGGED_ROW_CLASS } from './comparison.logic'
import { formatSlhBillRate } from './display.logic'
import {
  buildSlhBillCorrections,
  buildSlhBillImportPayload,
  collectSlhBillLineErrors,
  countSlhBillImportIssues,
  createSlhBillCreditDraft,
  hasSlhBillChargeDifferences,
  listSlhBillCreditLines,
  needsSlhBillManualRate,
  resolveSlhBillCreditBlock,
  resolveSlhBillImportBlock,
  resolveSlhBillImportKeyAction,
  resolveSlhBillImportPhase,
  resolveSlhBillManualRate,
  slhBillCreditCandidateKey,
} from './import.logic'
import { buildSlhBillLineColumns } from './line-columns.logic'
import SlhBillCharges from './slh-bill-charges.vue'
import SlhBillComparison from './slh-bill-comparison.vue'
import SlhBillImportModal from './slh-bill-import-modal.vue'
import SlhBillOverflowText from './slh-bill-overflow-text.vue'
import SlhBillPricingBasisTag from './slh-bill-pricing-basis-tag.vue'
import SlhBillRecipient from './slh-bill-recipient.vue'
import SlhBillVolumeDifference from './slh-bill-volume-difference.vue'
import { useSlhBillImportRun } from './use-slh-bill-import-run'

defineOptions({ name: 'QsFinanceBillReconciliationSlhBillImport' })
const { t } = useI18n()
const router = useRouter()
const { auth } = useAppAuth()
const accountStore = useAppAccountStore()
const toast = useQsToast()
const canImport = computed(() => auth('slh-bills:create'))
const files = ref<FileItem[]>([])
const preview = shallowRef<SlhBillImportPreviewDto | null>(null)
const submitting = ref(false)
const archiveModalOpen = ref(false)
// 名称冲突时给弹窗一个非零的非ce，让它自动补日期后缀；同一个会话里可能连续冲突。
const nameConflictNonce = ref(0)
const archiveFieldErrors = ref<Record<string, string>>({})
const parseError = ref('')
const submitError = ref('')
const manualRateDraft = ref('')
// 命中重复时用户必须二选一（并存 / 取代），不预选，避免误把取代当成默认动作。
const duplicateResolution = ref<SlhBillDuplicateResolution | undefined>(undefined)
// 费用拆解与票面列不一致时，用户必须显式确认后才能入库；确认会一起提交给服务端。
const chargeDifferencesAcknowledged = ref(false)
// 红字行必须逐行选择原账单行并填写原因；原行已按代收回填入账时还要显式确认作废收款。
const creditDraft = ref<SlhBillCreditDraft>({})
const postedCorrectionAcknowledged = ref(false)
const creditLines = computed(() => listSlhBillCreditLines(preview.value?.lines ?? []))
const creditBlock = computed(() => resolveSlhBillCreditBlock(creditLines.value, creditDraft.value, postedCorrectionAcknowledged.value))
const creditOptions = computed(() => new Map(creditLines.value.map(line => [
  line.lineNumber,
  line.correctionCandidates?.map(candidate => ({
    disabled: candidate.blockedReason !== null,
    label: creditCandidateLabel(candidate),
    value: slhBillCreditCandidateKey(candidate),
  })) ?? [],
])))
function creditCandidateLabel(candidate: SlhBillCreditCandidateDto): string {
  const source = candidate.source === 'SAME_BILL'
    ? t('slhBill.credit.sameBill')
    : candidate.billNo ?? '—'
  const suffix = candidate.requiresPostedReversalAck ? `（${t('slhBill.credit.postedShort')}）` : ''
  return `${t('slhBill.credit.candidate', { bill: source, line: candidate.lineNumber, cod: candidate.codAmountTwd ?? '—' })}${suffix}`
}
function selectCreditCandidate(line: SlhBillPreviewLineDto, candidateKey: string): void {
  const candidate = line.correctionCandidates?.find(item => slhBillCreditCandidateKey(item) === candidateKey) ?? null
  creditDraft.value = {
    ...creditDraft.value,
    [line.lineNumber]: {
      candidateKey,
      reason: candidate === null
        ? ''
        : t('slhBill.credit.defaultReason', {
            bill: candidate.source === 'SAME_BILL' ? t('slhBill.credit.sameBill') : candidate.billNo ?? '—',
            line: candidate.lineNumber,
          }),
    },
  }
}
function setCreditReason(lineNumber: number, reason: string): void {
  const current = creditDraft.value[lineNumber]
  if (current === undefined) {
    return
  }
  creditDraft.value = { ...creditDraft.value, [lineNumber]: { ...current, reason } }
}
const previewPage = ref(1)
// 一张账单通常 30–50 行，默认 50 条一页，避免核对时频繁翻页。
const previewPageSize = ref(50)
// 提交请求自己一个 controller；上传与解析的取消由加载器编排负责，两者不再互相打断。
let controller: AbortController | null = null
// 幂等键与提交内容配对：内容变化必须换键，结果未知时必须复用同一个键。
let pendingKey: string | null = null
let pendingSignature: string | null = null
// 等待本次导入结果的文件项；加载器结束时连同结果一起 settle。
let settleUpload: { reject: (failure: unknown) => void, resolve: () => void } | null = null
const run = useSlhBillImportRun({
  epoch: computed(() => accountStore.authEpoch),
  parse: async (mediaAssetId, signal) => (await slhBillsApi.importPreview({ mediaAssetId }, signal)).data,
  upload: async (file, signal) => (await slhBillsApi.uploadSourceFile(file, signal)).data,
})
const { complete: completeImport, fail: failImport, loading: importLoading, reset: resetImport, staged, start: startImport, startParseOnly, steps: importSteps } = run
const phase = computed(() => resolveSlhBillImportPhase({ mediaAssetId: staged.value?.mediaAssetId ?? null, parsing: importLoading.value, preview: preview.value }))
const issues = computed(() => preview.value === null
  ? { differences: 0, lineErrors: 0, warnings: 0 }
  : countSlhBillImportIssues(preview.value))
const lineErrors = computed(() => collectSlhBillLineErrors(preview.value?.lines ?? []))
const manualRateNeeded = computed(() => preview.value !== null && needsSlhBillManualRate(preview.value))
const manualRate = computed(() => preview.value === null
  ? { error: null, value: null } as const
  : resolveSlhBillManualRate(preview.value, manualRateDraft.value))
const chargeDifferences = computed(() => preview.value !== null && hasSlhBillChargeDifferences(preview.value.findings))
/** 两个选项都必须说清后果：并存会多一张账单，取代会让原账单失效。 */
const duplicateOptions = computed(() => [
  { description: t('slhBill.duplicate.acknowledgeHint'), label: t('slhBill.duplicate.acknowledge'), value: 'acknowledge' as const },
  { description: t('slhBill.duplicate.supersedeHint'), label: t('slhBill.duplicate.supersede'), value: 'supersede' as const },
])
const blockReason = computed(() => preview.value === null
  ? null
  : resolveSlhBillImportBlock({
      chargeDifferencesAcknowledged: chargeDifferencesAcknowledged.value,
      creditLinkRequired: creditBlock.value.linkRequired,
      creditPostedUnacknowledged: creditBlock.value.postedUnacknowledged,
      duplicateResolution: duplicateResolution.value,
      manualRateError: manualRate.value.error,
      preview: preview.value,
    }))
const blockMessage = computed(() => {
  switch (blockReason.value) {
    case 'manualRateRequired':
      return t('slhBill.manualRate.required')
    case 'manualRateFormat':
      return t('slhBill.manualRate.format')
    case 'lineErrors':
      return t('slhBill.lineErrorsBlocked', { count: issues.value.lineErrors })
    case 'duplicateUnresolved':
      return preview.value?.duplicate
        ? t('slhBill.duplicate.notice', { billNo: preview.value.duplicate.slhBillNo, period: `${preview.value.duplicate.periodStart} ~ ${preview.value.duplicate.periodEnd}` })
        : ''
    case 'chargeDifferencesUnresolved':
      return t('slhBill.chargeDifferences.notice')
    case 'creditLinkRequired':
      return t('slhBill.credit.linkRequired')
    case 'creditPostedUnacknowledged':
      return t('slhBill.credit.postedUnacknowledged')
    default:
      return ''
  }
})
const previewLines = computed(() => preview.value?.lines ?? [])
const pagedLines = computed(() => previewLines.value.slice((previewPage.value - 1) * previewPageSize.value, previewPage.value * previewPageSize.value))
const columns = computed<QsGenericTableColumn<SlhBillPreviewLineDto>[]>(() => [
  ...buildSlhBillLineColumns<SlhBillPreviewLineDto>(t),
  // 行内提示与账单级分组来自同一份 findings，只是这里按行过滤。
  { id: 'lineIssues', title: t('slhBill.previewIssues'), accessorFn: (line: SlhBillPreviewLineDto) => [...line.errors, ...line.findings.map(finding => finding.message)].join('；'), minWidth: 280, width: 320 },
])
/** 差异项按行号跳到明细表对应页；预览表是前端分页，直接切页即可。 */
const flaggedRowNumbers = computed(() => collectSlhBillFlaggedRowNumbers(preview.value?.findings ?? []))
/** 有差异或告警的明细行标黄，便于在表里直接找到问题行。 */
function lineRowClass(row: { original: SlhBillPreviewLineDto }): string {
  return flaggedRowNumbers.value.has(row.original.sourceRowNumber) ? SLH_BILL_FLAGGED_ROW_CLASS : ''
}
function jumpToLine(lineNumber: number): void {
  previewPage.value = pageForSlhBillLine(lineNumber, previewPageSize.value)
}
const busy = computed(() => importLoading.value || submitting.value)
/** 入库前先收集归档信息；阻断项仍在页面上处理，不进入弹窗。 */
function openArchiveModal(): void {
  if (preview.value === null || staged.value === null || submitting.value || blockReason.value !== null) {
    return
  }
  submitError.value = ''
  archiveFieldErrors.value = {}
  archiveModalOpen.value = true
}
function back(): void {
  void router.push({ name: 'qsFinanceBillReconciliationSlhBillManagement' })
}
function validate(file: File): boolean {
  const valid = /\.xlsx$/iu.test(file.name) && file.size > 0 && file.size <= 50 * 1024 * 1024
  parseError.value = valid ? '' : t('slhBill.upload.invalidFile')
  return valid
}
function importLabels() {
  return {
    parse: t('slhBill.importSteps.parse'),
    review: t('slhBill.importSteps.review'),
    upload: t('slhBill.importSteps.upload'),
  }
}
/** FaFileUpload 的 http-request 契约：整个导入过程结束才 settle，失败时 reject 让它标记该文件失败。 */
function upload({ file }: { file: File }): Promise<unknown> | null {
  if (busy.value || !validate(file)) {
    return null
  }
  parseError.value = ''
  const settled = new Promise((resolve, reject) => {
    settleUpload = { reject, resolve: () => resolve(undefined) }
  })
  startImport({ file, labels: importLabels() })
  return settled
}
/** 加载器完成：把预览落进页面状态。 */
function importComplete(): void {
  const result = completeImport()
  settleUpload?.resolve()
  settleUpload = null
  if (result === null) {
    return
  }
  preview.value = result
  previewPage.value = 1
  duplicateResolution.value = undefined
  chargeDifferencesAcknowledged.value = false
  postedCorrectionAcknowledged.value = false
  creditDraft.value = createSlhBillCreditDraft(result.lines, (_, candidate) => t('slhBill.credit.defaultReason', {
    bill: candidate.source === 'SAME_BILL' ? t('slhBill.credit.sameBill') : candidate.billNo ?? '—',
    line: candidate.lineNumber,
  }))
  // 默认填系统汇率的两小数展示值；用户不改动时不提交手填汇率，服务端按 SYSTEM 冻结。
  manualRateDraft.value = formatSlhBillRate(result.systemForeignUnitsPerCny) ?? ''
}
/** 加载器失败：关遮罩、报错并留在上传段，用户可重试。失败不等待最短展示时长。 */
function importFailed(failure: unknown): void {
  const message = failImport(failure)
  settleUpload?.reject(failure)
  settleUpload = null
  if (message !== null) {
    parseError.value = message
  }
}
function resetUpload(): void {
  archiveModalOpen.value = false
  archiveFieldErrors.value = {}
  resetImport()
  settleUpload = null
  files.value = []
  staged.value = null
  preview.value = null
  parseError.value = ''
  submitError.value = ''
  manualRateDraft.value = ''
  duplicateResolution.value = undefined
  chargeDifferencesAcknowledged.value = false
  postedCorrectionAcknowledged.value = false
  creditDraft.value = {}
  previewPage.value = 1
  pendingKey = null
  pendingSignature = null
}
function retryParse(): void {
  const current = staged.value
  if (current === null) {
    return
  }
  // 原件已在服务端暂存，重试不再上传，避免多留一份媒体资产。
  parseError.value = ''
  startParseOnly({ labels: importLabels(), mediaAssetId: current.mediaAssetId })
}
async function submit(archive: SlhBillArchiveDraft): Promise<void> {
  if (preview.value === null || staged.value === null || submitting.value) {
    return
  }
  const payload = buildSlhBillImportPayload({
    archive,
    chargeDifferencesAcknowledged: chargeDifferencesAcknowledged.value,
    corrections: buildSlhBillCorrections(preview.value.lines, creditDraft.value),
    duplicateResolution: duplicateResolution.value,
    manualRate: manualRate.value.value,
    mediaAssetId: staged.value.mediaAssetId,
    postedCorrectionAcknowledged: postedCorrectionAcknowledged.value && creditBlock.value.postedAckNeeded,
    // 只在取代时使用；选并存或没有重复时服务端不会读它。
    supersedesBillId: preview.value.duplicate?.billId,
  })
  const signature = JSON.stringify(payload)
  if (resolveSlhBillImportKeyAction({ pendingSignature, settled: 'pending', signature }) === 'mine') {
    pendingKey = crypto.randomUUID()
    pendingSignature = signature
  }
  const key = pendingKey
  if (key === null) {
    return
  }
  const request = new AbortController()
  controller = request
  submitting.value = true
  submitError.value = ''
  try {
    const response = await slhBillsApi.create(payload, key, request.signal)
    if (request.signal.aborted) {
      return
    }
    const action = resolveSlhBillImportKeyAction({ pendingSignature, settled: 'created', signature })
    if (action === 'drop') {
      pendingKey = null
      pendingSignature = null
    }
    archiveModalOpen.value = false
    toast.success(t('slhBill.importSuccess', { billNo: response.data.slhBillNo }))
    // 入库后回账单列表：列表页没有保活，返回时会重新挂载并请求，新账单一律可见。
    await router.push({ name: 'qsFinanceBillReconciliationSlhBillManagement' })
  }
  catch (failure) {
    if (request.signal.aborted) {
      return
    }
    const parsed = containerFailure(failure)
    submitError.value = parsed.message
    // 名称被占用时补上日期后缀并把字段错误交回弹窗，让用户就地改或直接重提。
    const nameError = parsed.fieldErrors.billName
    if (nameError !== undefined) {
      archiveFieldErrors.value = { billName: nameError }
      nameConflictNonce.value += 1
      return
    }
    // 结果未知时保留原键，人工重试仍能恢复到同一张账单。
    const action = resolveSlhBillImportKeyAction({ pendingSignature, settled: parsed.unknownResult ? 'unknown' : 'rejected', signature })
    if (action === 'drop') {
      pendingKey = null
      pendingSignature = null
    }
  }
  finally {
    if (controller === request) {
      submitting.value = false
    }
  }
}
watch(() => accountStore.authEpoch, () => resetUpload())
onBeforeUnmount(() => controller?.abort())
</script>

<template>
  <div class="min-w-0">
    <FaPageHeader :title="t('slhBill.importTitle')" :description="t('slhBill.importDescription')">
      <!-- 上传与解析都是可重试的只读动作，离开页面即取消；只有入库期间禁止离开。 -->
      <FaButton variant="outline" :disabled="submitting" @click="back">
        <FaIcon name="i-lucide:arrow-left" aria-hidden="true" />{{ t('slhBill.back') }}
      </FaButton>
    </FaPageHeader>
    <FaPageMain v-if="!canImport">
      <FaEmpty icon="i-lucide:shield-alert" :title="t('slhBill.noPermission')" class="py-12" />
    </FaPageMain>
    <template v-else>
      <FaPageMain v-if="phase !== 'preview'">
        <div v-if="staged" class="p-4 border border-border rounded-lg bg-muted/20 flex flex-wrap gap-4 items-center justify-between">
          <div class="flex gap-3 min-w-0 items-center">
            <div class="text-primary rounded-md bg-primary/10 flex shrink-0 size-10 items-center justify-center dark:text-foreground">
              <FaIcon name="i-lucide:file-spreadsheet" class="size-6" aria-hidden="true" />
            </div>
            <div class="min-w-0">
              <p class="qs-type-body-medium m-0 [overflow-wrap:anywhere]">
                {{ staged.fileName }}
              </p>
              <p class="qs-type-meta text-muted-foreground m-0 mt-1">
                {{ t('slhBill.sourceFile') }}
              </p>
            </div>
          </div>
          <div class="flex flex-wrap gap-2">
            <FaButton variant="outline" :disabled="busy" @click="retryParse">
              {{ t('slhBill.retry') }}
            </FaButton>
            <FaButton variant="outline" :disabled="busy" @click="resetUpload">
              {{ t('slhBill.upload.reupload') }}
            </FaButton>
          </div>
        </div>
        <FaFileUpload
          v-else
          v-model="files"
          :accept="XLSX_ACCEPT"
          :max="1"
          :disabled="busy"
          :before-upload="validate"
          :http-request="upload"
          :description="t('slhBill.upload.label')"
          class="[&>button]:px-4 [&>button]:py-6 [&>button]:border [&>button]:h-auto"
        >
          <div class="flex flex-wrap gap-x-3 gap-y-1 items-center justify-center">
            <span class="qs-type-body-medium flex gap-2 items-center">
              <FaIcon name="i-lucide:upload" class="size-4" aria-hidden="true" />{{ t('slhBill.upload.label') }}
            </span>
            <span class="qs-type-meta text-muted-foreground">{{ t('slhBill.upload.hint') }}</span>
          </div>
        </FaFileUpload>
        <FaAlert v-if="parseError" class="mt-4" variant="destructive" :title="t('slhBill.parseFailed')">
          <template #description>
            <p class="m-0">
              {{ parseError }}
            </p>
          </template>
        </FaAlert>
      </FaPageMain>
      <template v-else-if="preview">
        <FaPageMain>
          <dl class="m-0 gap-x-6 gap-y-4 grid lg:grid-cols-4 sm:grid-cols-2">
            <div>
              <dt class="qs-type-meta text-muted-foreground">
                {{ t('slhBill.sourceFile') }}
              </dt>
              <dd class="qs-type-body m-0 mt-1.5 [overflow-wrap:anywhere]">
                {{ staged?.fileName ?? '—' }}
              </dd>
            </div>
            <div>
              <dt class="qs-type-meta text-muted-foreground">
                {{ t('slhBill.periodRange') }}
              </dt>
              <dd class="qs-type-data m-0 mt-1.5">
                {{ preview.periodStart }} ~ {{ preview.periodEnd }}
              </dd>
            </div>
            <div>
              <dt class="qs-type-meta text-muted-foreground">
                {{ t('slhBill.column.lineCount') }}
              </dt>
              <dd class="qs-type-data-emphasis m-0 mt-1.5">
                {{ preview.lineCount }}
              </dd>
            </div>
            <div>
              <dt class="qs-type-meta text-muted-foreground">
                {{ t('slhBill.column.containerBatchCount') }}
              </dt>
              <dd class="qs-type-data-emphasis m-0 mt-1.5">
                {{ preview.containerBatchCount }}
              </dd>
            </div>
          </dl>
          <div class="mt-4 pt-4 border-t border-border">
            <p class="qs-type-meta text-muted-foreground m-0 mb-2">
              {{ t('slhBill.containerBatches') }}
            </p>
            <div class="flex flex-wrap gap-2">
              <FaTag v-for="name in preview.containerBatchNames" :key="name" variant="outline" class="qs-type-data max-w-full whitespace-normal break-words">
                {{ name }}
              </FaTag>
            </div>
          </div>
        </FaPageMain>
        <FaPageMain>
          <SlhBillComparison
            :totals="preview.totals"
            :reported="preview.reported"
            :embedded-foreign-units-per-cny="preview.reported.embeddedForeignUnitsPerCny ?? null"
            :findings="preview.findings"
            :line-count="preview.lineCount"
            @jump-to-line="jumpToLine"
          />
          <FaAlert v-if="lineErrors.length" class="mt-6" variant="destructive" :title="t('slhBill.lineErrors')">
            <template #description>
              <ul class="m-0 p-0 list-none gap-1 grid">
                <li v-for="message in lineErrors" :key="message">
                  {{ message }}
                </li>
              </ul>
            </template>
          </FaAlert>
        </FaPageMain>
        <FaPageMain v-if="manualRateNeeded || preview.duplicate || chargeDifferences || creditLines.length">
          <section v-if="manualRateNeeded" class="min-w-0" :aria-label="t('slhBill.manualRate.label')">
            <FaLabel for="slh-bill-manual-rate" class="qs-type-body-medium mb-2 block">
              {{ t('slhBill.manualRate.label') }}
            </FaLabel>
            <FaInput id="slh-bill-manual-rate" v-model="manualRateDraft" type="text" inputmode="decimal" class="w-full sm:max-w-60" :disabled="submitting" />
            <p class="qs-type-meta text-muted-foreground m-0 mt-2">
              {{ t('slhBill.manualRate.hint') }}
            </p>
            <p v-if="manualRate.error" role="alert" class="qs-type-meta text-destructive m-0 mt-2">
              {{ t(manualRate.error === 'required' ? 'slhBill.manualRate.required' : 'slhBill.manualRate.format') }}
            </p>
          </section>
          <section v-if="preview.duplicate" role="alert" class="mt-6 p-4 border border-destructive/40 rounded-lg bg-destructive/10 min-w-0">
            <div class="text-destructive flex gap-2 min-w-0 items-start">
              <FaIcon name="i-lucide:copy-x" class="mt-0.5 shrink-0 size-4" aria-hidden="true" />
              <p class="qs-type-body-medium m-0 min-w-0 [overflow-wrap:anywhere]">
                {{ t('slhBill.duplicate.notice', { billNo: preview.duplicate.slhBillNo, period: `${preview.duplicate.periodStart} ~ ${preview.duplicate.periodEnd}` }) }}
              </p>
            </div>
            <p class="qs-type-meta m-0 mb-3 mt-1.5">
              {{ t('slhBill.duplicate.choose') }}
            </p>
            <FaRadioGroup
              v-model="duplicateResolution"
              :options="duplicateOptions"
              :disabled="submitting"
              :aria-label="t('slhBill.duplicate.choose')"
              class="gap-2 grid"
              option-class="min-w-0 rounded-lg border border-border bg-background p-3"
            />
          </section>
          <section v-if="chargeDifferences" role="alert" class="mt-6 p-4 border border-amber-300/60 rounded-lg bg-amber-50/60 min-w-0 dark:bg-amber-950/20">
            <div class="flex gap-2 min-w-0 items-start">
              <FaIcon name="i-lucide:triangle-alert" class="text-amber-600 mt-0.5 shrink-0 size-4" aria-hidden="true" />
              <div class="min-w-0">
                <p class="qs-type-body-medium m-0">
                  {{ t('slhBill.chargeDifferences.title') }}
                </p>
                <p class="qs-type-meta text-muted-foreground m-0 mt-1">
                  {{ t('slhBill.chargeDifferences.notice') }}
                </p>
              </div>
            </div>
            <FaCheckbox v-model="chargeDifferencesAcknowledged" class="mt-3" :disabled="submitting">
              {{ t('slhBill.chargeDifferences.acknowledge') }}
            </FaCheckbox>
          </section>
          <section v-if="creditLines.length" class="mt-6 min-w-0" :aria-label="t('slhBill.credit.title')">
            <div class="flex gap-2 items-start">
              <FaIcon name="i-lucide:undo-2" class="text-destructive mt-0.5 shrink-0 size-4" aria-hidden="true" />
              <div class="min-w-0">
                <p class="qs-type-body-medium m-0">
                  {{ t('slhBill.credit.title') }}
                </p>
                <p class="qs-type-meta text-muted-foreground m-0 mt-1">
                  {{ t('slhBill.credit.notice') }}
                </p>
              </div>
            </div>
            <div class="mt-3 gap-3 grid">
              <div v-for="line in creditLines" :key="line.lineNumber" class="p-3 border border-border rounded-lg min-w-0">
                <p class="qs-type-body m-0">
                  {{ t('slhBill.credit.line', { line: line.lineNumber, row: line.sourceRowNumber }) }}
                  <span class="qs-type-meta text-muted-foreground">· {{ t('slhBill.credit.amount', { cod: line.codAmountTwd ?? t('slhBill.valueMissing') }) }}</span>
                </p>
                <div class="mt-2 gap-3 grid md:grid-cols-2">
                  <div class="min-w-0">
                    <FaLabel class="qs-type-meta mb-1 block">
                      {{ t('slhBill.credit.original') }}
                    </FaLabel>
                    <FaSelect
                      :model-value="creditDraft[line.lineNumber]?.candidateKey ?? ''"
                      :options="creditOptions.get(line.lineNumber) ?? []"
                      :placeholder="t('slhBill.credit.chooseOriginal')"
                      :disabled="submitting"
                      class="w-full"
                      @update:model-value="(value: unknown) => selectCreditCandidate(line, typeof value === 'string' ? value : '')"
                    />
                    <p v-if="(creditDraft[line.lineNumber]?.candidateKey ?? '') === ''" class="qs-type-meta text-destructive m-0 mt-1">
                      {{ t('slhBill.credit.linkRequired') }}
                    </p>
                  </div>
                  <div class="min-w-0">
                    <FaLabel class="qs-type-meta mb-1 block">
                      {{ t('slhBill.credit.reason') }}
                    </FaLabel>
                    <FaInput
                      :model-value="creditDraft[line.lineNumber]?.reason ?? ''"
                      :disabled="submitting"
                      :placeholder="t('slhBill.credit.reasonPlaceholder')"
                      class="w-full"
                      @update:model-value="(value: string | undefined) => setCreditReason(line.lineNumber, value ?? '')"
                    />
                  </div>
                </div>
              </div>
            </div>
            <div v-if="creditBlock.postedAckNeeded" class="mt-3 p-3 border border-amber-300/60 rounded-lg bg-amber-50/60 min-w-0 dark:bg-amber-950/20">
              <p class="qs-type-meta m-0">
                {{ t('slhBill.credit.postedWarning') }}
              </p>
              <FaCheckbox v-model="postedCorrectionAcknowledged" class="mt-2" :disabled="submitting">
                {{ t('slhBill.credit.postedAck') }}
              </FaCheckbox>
            </div>
          </section>
        </FaPageMain>
        <FaPageMain>
          <h2 class="qs-type-section-title m-0">
            {{ t('slhBill.previewLines') }}
          </h2>
          <p class="qs-type-meta text-muted-foreground m-0 mb-4 mt-1.5">
            {{ t('slhBill.chargesHint') }}
          </p>
          <QsGenericTable
            v-model:page="previewPage"
            v-model:page-size="previewPageSize"
            row-key="lineNumber"
            table-class="w-max min-w-full"
            :row-class="lineRowClass"
            :show-row-number="true"
            :columns="columns"
            :data="pagedLines"
            :total="previewLines.length"
            :addable="false"
            :searchable="false"
            :page-size-options="[20, 50, 100]"
            :empty-title="t('slhBill.empty')"
          >
            <template #cell-charges="{ row }">
              <SlhBillCharges :charges="row.original.charges" />
            </template>
            <template #cell-recipientInfo="{ row }">
              <SlhBillRecipient
                :name="row.original.recipientName ?? null"
                :phones="row.original.recipientPhones ?? null"
                :address="row.original.recipientAddress ?? null"
              />
            </template>
            <template #cell-warehouseReceiptReference="{ row }">
              <SlhBillOverflowText :text="row.original.warehouseReceiptReference ?? t('slhBill.valueMissing')" />
            </template>
            <template #cell-volumeDifferenceCai="{ row }">
              <SlhBillVolumeDifference :line="row.original" />
            </template>
            <template #cell-pricingBasis="{ row }">
              <SlhBillPricingBasisTag :basis="row.original.pricingBasis ?? null" />
            </template>
          </QsGenericTable>
        </FaPageMain>
        <FaFixedBar position="bottom" class="pb-[max(1rem,env(safe-area-inset-bottom))] border-t border-border">
          <div class="space-y-3">
            <FaAlert v-if="submitError" variant="destructive" :title="submitError">
              <template #description>
                <p class="m-0 mt-1">
                  {{ t('slhBill.retry') }}
                </p>
              </template>
            </FaAlert>
            <p v-else-if="blockReason" role="alert" class="qs-type-body-medium text-destructive m-0">
              {{ blockMessage }}
            </p>
            <div class="flex flex-col gap-3 md:flex-row md:items-center md:justify-between">
              <p class="qs-type-meta text-muted-foreground m-0">
                {{ t('slhBill.parsingHint') }}
              </p>
              <div class="gap-3 grid grid-cols-2 md:flex md:shrink-0">
                <FaButton variant="outline" :disabled="submitting" @click="back">
                  {{ t('slhBill.cancel') }}
                </FaButton>
                <FaButton :disabled="submitting || blockReason !== null" @click="openArchiveModal">
                  {{ t('slhBill.confirm') }}
                </FaButton>
              </div>
            </div>
          </div>
        </FaFixedBar>
      </template>
    </template>
    <!-- 选好文件即开始：加载器自己保证最短展示时长，两个请求挂在对应步骤里。 -->
    <FaMultiStepLoader :loading="importLoading" :steps="importSteps" prevent-close @complete="importComplete" @error="importFailed" />
    <SlhBillImportModal
      v-model="archiveModalOpen"
      :preview="preview"
      :attachment-name="staged?.fileName ?? ''"
      :attachment-size-bytes="staged?.sizeBytes ?? 0"
      :submitting="submitting"
      :error="submitError || null"
      :field-errors="archiveFieldErrors"
      :name-conflict-nonce="nameConflictNonce"
      @submit="submit"
    />
  </div>
</template>
