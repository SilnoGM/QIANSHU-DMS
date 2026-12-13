<script setup lang="ts">
import type { BusinessDateParts, TargetProgressTone } from './target-progress.logic'
import type {
  SalesPerformanceAdminTargetUserDto,
  SalesPerformanceTargetAdminUpdateDto,
} from '@/api/generated/types.gen'
import { computed, onBeforeUnmount, onMounted, ref } from 'vue'
import { getApiClientFailureMessage } from '@/api/errors'
import salesPerformanceApi from '@/api/modules/sales-performance'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import QsPersonDisplay from '@/components/business/QsPersonDisplay/index.vue'
import { useAppAuth } from '@/composables/app/auth'
import { formatTwdAmount, formatTwdFull } from '@/views/operations-report/personal-home/home.logic'
import {

  resolveAnnualExpectedAmount,
  resolveMonthExpectedAmount,
  resolveShanghaiDateParts,
  resolveTargetProgressTone,

  targetProgressToneClass,
} from './target-progress.logic'

defineOptions({ name: 'SystemSalesPerformanceTargets' })

const AMOUNT_PATTERN = /^\d{1,12}(?:\.\d{1,2})?$/u
const MONTHS = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12] as const
const businessNow = ref<BusinessDateParts>(resolveShanghaiDateParts())
const currentYear = computed(() => businessNow.value.year)

const { auth } = useAppAuth()
const canManage = computed(() => auth('sales-performance:manage'))

const year = ref(businessNow.value.year)
const yearOptions = computed(() =>
  [currentYear.value - 1, currentYear.value, currentYear.value + 1].map(value => ({
    label: String(value),
    value,
  })),
)
const keyword = ref('')
const page = ref(1)
const pageSize = 20
const items = ref<SalesPerformanceAdminTargetUserDto[]>([])
const total = ref(0)
const loading = ref(false)
const error = ref<string | null>(null)
let controller: AbortController | null = null

const editOpen = ref(false)
const editUser = ref<SalesPerformanceAdminTargetUserDto | null>(null)
const editUsers = ref<SalesPerformanceAdminTargetUserDto[]>([])
const editUserId = ref('')
const editOptionsLoading = ref(false)
const editOptionsError = ref<string | null>(null)
const editAnnual = ref('')
const editMonths = ref<string[]>(Array.from<string>({ length: 12 }).fill(''))
const editError = ref<string | null>(null)
const editSubmitting = ref(false)
let editOptionsController: AbortController | null = null
let paceClockTimer: number | undefined

const editUserOptions = computed(() => editUsers.value.map(user => ({
  label: user.displayName,
  value: user.userId,
})))

const totalPages = computed(() => Math.max(1, Math.ceil(total.value / pageSize)))

function formatTargetNumber(value: string | null | undefined): string {
  return formatTwdAmount(value).replace(/^NT\$/u, '')
}

function targetPairLabel(achieved: string, target: string | null): string {
  return `${formatTargetNumber(achieved)}/${target === null ? '—' : formatTargetNumber(target)}`
}

function targetPairTitle(achieved: string, target: string | null): string {
  return `${formatTwdFull(achieved)} / ${target === null ? '—' : formatTwdFull(target)}`
}

function progressPercent(achieved: string, target: string | null): number | null {
  if (target === null) {
    return null
  }
  const targetValue = Number(target)
  const achievedValue = Number(achieved)
  if (!Number.isFinite(targetValue) || targetValue <= 0 || !Number.isFinite(achievedValue)) {
    return null
  }
  return Math.max(0, (achievedValue / targetValue) * 100)
}

function progressWidth(achieved: string, target: string | null): string {
  const percent = progressPercent(achieved, target)
  return `${percent === null ? 0 : Math.min(100, percent)}%`
}

function progressAriaValue(achieved: string, target: string | null): number {
  return Math.min(100, Math.round(progressPercent(achieved, target) ?? 0))
}

function annualExpectedAmount(user: SalesPerformanceAdminTargetUserDto): number | null {
  return resolveAnnualExpectedAmount({
    selectedYear: year.value,
    annualTargetAmount: user.annualTargetAmount,
    monthlyTargets: user.monthlyTargets,
    businessDate: businessNow.value,
  })
}

function annualTone(user: SalesPerformanceAdminTargetUserDto): TargetProgressTone {
  return resolveTargetProgressTone(user.annualAchievedAmount, annualExpectedAmount(user))
}

function monthTone(month: {
  month: number
  targetAmount: string | null
  achievedAmount: string
}): TargetProgressTone {
  return resolveTargetProgressTone(
    month.achievedAmount,
    resolveMonthExpectedAmount({
      selectedYear: year.value,
      month: month.month,
      targetAmount: month.targetAmount,
      businessDate: businessNow.value,
    }),
  )
}

async function load(targetPage = page.value): Promise<void> {
  if (!canManage.value) {
    return
  }
  controller?.abort()
  const next = new AbortController()
  controller = next
  loading.value = true
  error.value = null
  try {
    const response = await salesPerformanceApi.adminTargets(
      {
        year: year.value,
        ...(keyword.value.trim() === '' ? {} : { keyword: keyword.value.trim() }),
        page: targetPage,
        pageSize,
      },
      next.signal,
    )
    items.value = response.data.items
    total.value = response.data.total
    page.value = response.data.page
  }
  catch (failure) {
    if (!next.signal.aborted) {
      error.value = getApiClientFailureMessage(failure, '目标列表加载失败')
    }
  }
  finally {
    if (controller === next) {
      loading.value = false
      controller = null
    }
  }
}

function search(): void {
  void load(1)
}

async function loadEditUsers(): Promise<void> {
  editOptionsController?.abort()
  const next = new AbortController()
  editOptionsController = next
  editOptionsLoading.value = true
  editOptionsError.value = null
  try {
    const collected: SalesPerformanceAdminTargetUserDto[] = []
    let currentPage = 1
    let total = 0
    do {
      const response = await salesPerformanceApi.adminTargets(
        { year: year.value, page: currentPage, pageSize: 100 },
        next.signal,
      )
      if (next.signal.aborted) {
        return
      }
      collected.push(...response.data.items)
      total = response.data.total
      currentPage += 1
      if (response.data.items.length === 0) {
        break
      }
    } while (collected.length < total && currentPage <= 10)
    editUsers.value = collected
  }
  catch (failure) {
    if (!next.signal.aborted) {
      editOptionsError.value = getApiClientFailureMessage(failure, '运营人员加载失败')
    }
  }
  finally {
    if (editOptionsController === next) {
      editOptionsLoading.value = false
      editOptionsController = null
    }
  }
}

function openEditor(): void {
  editOpen.value = true
  editUserId.value = ''
  editUser.value = null
  editAnnual.value = ''
  editMonths.value = Array.from<string>({ length: 12 }).fill('')
  editError.value = null
  void loadEditUsers()
}

function onEditUserChange(value: unknown): void {
  const userId = typeof value === 'string' ? value : ''
  editUser.value = editUsers.value.find(user => user.userId === userId) ?? null
  if (editUser.value === null) {
    editAnnual.value = ''
    editMonths.value = Array.from<string>({ length: 12 }).fill('')
    return
  }
  editAnnual.value = editUser.value.annualTargetAmount ?? ''
  editMonths.value = editUser.value.monthlyTargets
    .slice()
    .sort((left, right) => left.month - right.month)
    .map(month => month.targetAmount ?? '')
}

function validateAmounts(): string | null {
  const annual = editAnnual.value.trim()
  if (annual !== '' && (!AMOUNT_PATTERN.test(annual) || Number(annual) <= 0)) {
    return '年度目标必须是大于 0 的金额，最多 2 位小数'
  }
  for (const [index, value] of editMonths.value.entries()) {
    const trimmed = value.trim()
    if (trimmed !== '' && (!AMOUNT_PATTERN.test(trimmed) || Number(trimmed) <= 0)) {
      return `${index + 1} 月目标必须是大于 0 的金额，最多 2 位小数`
    }
  }
  return null
}

async function saveEdit(): Promise<void> {
  if (editSubmitting.value) {
    return
  }
  if (editUser.value === null) {
    editError.value = '请先选择运营人员'
    return
  }
  const validation = validateAmounts()
  if (validation !== null) {
    editError.value = validation
    return
  }
  editSubmitting.value = true
  editError.value = null
  const payload: SalesPerformanceTargetAdminUpdateDto = {
    year: year.value,
    annualTargetAmount: editAnnual.value.trim() === '' ? null : editAnnual.value.trim(),
    monthlyTargets: MONTHS.map(month => ({
      month,
      targetAmount: editMonths.value[month - 1]?.trim() === ''
        ? null
        : editMonths.value[month - 1]?.trim() ?? null,
    })),
  }
  const abort = new AbortController()
  try {
    await salesPerformanceApi.updateUserTargets(editUser.value.userId, payload, abort.signal)
    editSubmitting.value = false
    editOpen.value = false
    await load(page.value)
  }
  catch (failure) {
    editError.value = getApiClientFailureMessage(failure, '目标保存失败')
  }
  finally {
    editSubmitting.value = false
  }
}

onMounted(() => {
  void load(1)
  // 页面跨天保持时重新计算上海业务日期对应的年度/月度节奏。
  paceClockTimer = window.setInterval(() => {
    businessNow.value = resolveShanghaiDateParts()
  }, 60_000)
})

onBeforeUnmount(() => {
  editOptionsController?.abort()
  editOptionsController = null
  if (paceClockTimer !== undefined) {
    window.clearInterval(paceClockTimer)
    paceClockTimer = undefined
  }
})
</script>

<template>
  <FaPageHeader
    title="业绩目标配置"
    description="按自然年维护运营人员的年度与月度台币业绩目标；运营首次可自助设置，设置后只能由管理员调整，调整后运营需在首页确认。"
  >
    <FaButton v-if="canManage" @click="openEditor">
      编辑业绩目标
    </FaButton>
  </FaPageHeader>

  <FaPageMain main-class="min-w-0">
    <FaEmpty
      v-if="!canManage"
      icon="i-lucide:shield-x"
      title="没有权限"
      description="当前账号不能配置业绩目标。"
      class="min-h-64"
    />

    <div v-else class="flex flex-col gap-3 min-w-0">
      <div class="flex flex-wrap gap-2 items-center">
        <FaSelect v-model="year" :options="yearOptions" class="w-28" @change="search" />
        <FaInput
          v-model="keyword"
          placeholder="搜索姓名或用户名"
          class="w-56"
          @keyup.enter="search"
        />
        <FaButton variant="outline" :loading="loading" @click="search">
          <FaIcon name="i-lucide:search" class="size-4" aria-hidden="true" />
          查询
        </FaButton>
      </div>

      <div v-if="error" class="text-sm text-destructive px-3 py-2 border border-destructive/30 rounded-lg bg-destructive/5">
        {{ error }}
      </div>

      <div class="border border-border/70 rounded-lg overflow-x-auto">
        <table class="min-w-[1558px] w-full border-collapse">
          <thead class="bg-muted/40">
            <tr>
              <th class="qs-type-table-header px-3 py-2 text-start border-r border-border/60 bg-muted w-[170px] left-0 sticky z-20">
                用户
              </th>
              <th
                v-for="month in MONTHS"
                :key="month"
                class="qs-type-table-header px-1.5 py-2 text-center w-[104px]"
              >
                {{ month }}月
              </th>
              <th class="qs-type-table-header px-2 py-2 text-start border-l border-border/60 bg-muted w-[140px] right-0 sticky z-20">
                年度目标
              </th>
            </tr>
          </thead>
          <tbody>
            <tr v-if="loading">
              <td colspan="14" class="px-3 py-6">
                <div class="flex flex-col gap-2" aria-busy="true">
                  <div v-for="index in 5" :key="index" class="rounded bg-muted/50 h-10 animate-pulse motion-reduce:animate-none" aria-hidden="true" />
                </div>
              </td>
            </tr>
            <tr v-else-if="items.length === 0">
              <td colspan="14" class="px-3 py-10">
                <FaEmpty icon="i-lucide:target" title="暂无用户" class="min-h-40" />
              </td>
            </tr>
            <template v-else>
              <tr
                v-for="user in items"
                :key="user.userId"
                class="border-t border-border/60"
              >
                <td class="px-3 py-3 border-r border-border/60 bg-background left-0 sticky z-10">
                  <div class="min-w-0">
                    <QsPersonDisplay
                      :display-name="user.displayName"
                      :avatar-url="user.avatarUrl"
                      size="lg"
                    />
                  </div>
                </td>
                <td v-for="month in user.monthlyTargets" :key="month.month" class="px-1.5 py-3">
                  <div class="min-w-0">
                    <span class="text-[10px] qs-type-data block whitespace-nowrap text-ellipsis overflow-hidden" :title="targetPairTitle(month.achievedAmount, month.targetAmount)">
                      {{ targetPairLabel(month.achievedAmount, month.targetAmount) }}
                    </span>
                    <div
                      class="mt-1.5 rounded-full bg-muted h-1.5 overflow-hidden"
                      role="progressbar"
                      :aria-label="month.targetAmount === null ? `${month.month} 月未设置目标` : `${month.month} 月完成进度`"
                      aria-valuemin="0"
                      aria-valuemax="100"
                      :aria-valuenow="progressAriaValue(month.achievedAmount, month.targetAmount)"
                    >
                      <div
                        class="rounded-full h-full"
                        :class="targetProgressToneClass(monthTone(month))"
                        :style="{ width: progressWidth(month.achievedAmount, month.targetAmount) }"
                      />
                    </div>
                  </div>
                </td>
                <td class="px-2 py-3 border-l border-border/60 bg-background right-0 sticky z-10">
                  <div class="min-w-0">
                    <span class="text-[10px] qs-type-data block whitespace-nowrap text-ellipsis overflow-hidden" :title="targetPairTitle(user.annualAchievedAmount, user.annualTargetAmount)">
                      {{ targetPairLabel(user.annualAchievedAmount, user.annualTargetAmount) }}
                    </span>
                    <div
                      class="mt-1.5 rounded-full bg-muted h-1.5 overflow-hidden"
                      role="progressbar"
                      :aria-label="user.annualTargetAmount === null ? '年度未设置目标' : '年度完成进度'"
                      aria-valuemin="0"
                      aria-valuemax="100"
                      :aria-valuenow="progressAriaValue(user.annualAchievedAmount, user.annualTargetAmount)"
                    >
                      <div
                        class="rounded-full h-full"
                        :class="targetProgressToneClass(annualTone(user))"
                        :style="{ width: progressWidth(user.annualAchievedAmount, user.annualTargetAmount) }"
                      />
                    </div>
                  </div>
                </td>
              </tr>
            </template>
          </tbody>
        </table>
      </div>

      <div class="flex flex-wrap gap-2 items-center justify-between">
        <span class="qs-type-meta">共 {{ total }} 位用户</span>
        <div class="flex gap-2 items-center">
          <FaButton
            size="sm"
            variant="outline"
            :disabled="loading || page <= 1"
            @click="load(page - 1)"
          >
            上一页
          </FaButton>
          <span class="qs-type-meta">{{ page }} / {{ totalPages }}</span>
          <FaButton
            size="sm"
            variant="outline"
            :disabled="loading || page >= totalPages"
            @click="load(page + 1)"
          >
            下一页
          </FaButton>
        </div>
      </div>
    </div>
  </FaPageMain>

  <QsGenericModal
    v-model="editOpen"
    title="编辑业绩目标"
    :description="`设置 ${year} 年业绩目标。`"
    size="2xl"
    :submitting="editSubmitting"
  >
    <div class="flex flex-col gap-4">
      <div v-if="editError" class="text-sm text-destructive px-3 py-2 border border-destructive/30 rounded-lg bg-destructive/5">
        {{ editError }}
      </div>

      <div class="flex flex-col gap-1.5">
        <label for="admin-target-user" class="qs-type-form-label">运营人员</label>
        <FaSelect
          id="admin-target-user"
          v-model="editUserId"
          :options="editUserOptions"
          placeholder="请选择运营人员"
          :disabled="editSubmitting || editOptionsLoading"
          @change="onEditUserChange"
        />
        <p v-if="editOptionsLoading" class="qs-type-form-help m-0">
          正在加载运营人员…
        </p>
        <p v-if="editOptionsError" class="qs-type-form-help text-destructive m-0">
          {{ editOptionsError }}
        </p>
      </div>

      <template v-if="editUser">
        <div class="flex flex-col gap-1.5">
          <label for="admin-annual-target" class="qs-type-form-label">年度目标（台币）</label>
          <FaInput
            id="admin-annual-target"
            v-model="editAnnual"
            inputmode="decimal"
            placeholder="输入台币金额"
            :disabled="editSubmitting"
          />
        </div>

        <div class="gap-3 grid sm:grid-cols-3">
          <div v-for="month in MONTHS" :key="month" class="flex flex-col gap-1.5">
            <label :for="`admin-month-${month}`" class="qs-type-form-label">{{ month }} 月</label>
            <FaInput
              :id="`admin-month-${month}`"
              v-model="editMonths[month - 1]"
              inputmode="decimal"
              placeholder="输入台币金额"
              :disabled="editSubmitting"
            />
          </div>
        </div>
      </template>

      <p v-else class="qs-type-meta m-0">
        选择运营人员后，可编辑其年度和月度目标。
      </p>
    </div>

    <template #footer>
      <div class="flex gap-2 w-full items-center justify-end">
        <FaButton variant="outline" :disabled="editSubmitting" @click="editOpen = false">
          取消
        </FaButton>
        <FaButton :loading="editSubmitting" :disabled="editUser === null" @click="saveEdit">
          {{ editSubmitting ? '保存中…' : '保存' }}
        </FaButton>
      </div>
    </template>
  </QsGenericModal>
</template>
