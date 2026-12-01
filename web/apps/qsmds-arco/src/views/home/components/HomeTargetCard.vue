<script setup lang="ts">
import type { SalesPerformanceCurrentTargetsDto } from '@/api/generated/types.gen'
import { computed } from 'vue'
import { useI18n } from 'vue-i18n'
import {
  clampProgressPercent,
  formatPercent,
  formatTwdAmount,
  remainingAmount,
} from '../home.logic'

defineOptions({ name: 'HomeTargetCard' })

const props = withDefaults(defineProps<{
  targets: SalesPerformanceCurrentTargetsDto | null
  loading?: boolean
  error?: string | null
  canRead?: boolean
  canViewTeam?: boolean
  isParticipant?: boolean
}>(), {
  loading: false,
  error: null,
  canRead: true,
  canViewTeam: false,
  isParticipant: true,
})

const emit = defineEmits<{
  edit: []
  refresh: []
}>()

const { t } = useI18n()

const monthlyPercent = computed(() => clampProgressPercent(props.targets?.monthlyProgressPercent))
const annualPercent = computed(() => clampProgressPercent(props.targets?.annualProgressPercent))
const hasMonthlyPercent = computed(() => props.targets?.monthlyProgressPercent !== null && props.targets?.monthlyProgressPercent !== undefined)
const hasAnnualPercent = computed(() => props.targets?.annualProgressPercent !== null && props.targets?.annualProgressPercent !== undefined)

function formatPercentValue(percent: string | null | undefined): string {
  return formatPercent(percent).replace(/%$/u, '')
}
const monthlyTarget = computed(() => props.targets?.monthly?.targetAmount ?? null)
const annualTarget = computed(() => props.targets?.annual?.targetAmount ?? null)
const hasMonthlyTarget = computed(() => monthlyTarget.value !== null)
const hasAnnualTarget = computed(() => annualTarget.value !== null)
const monthlyAchieved = computed(() => props.targets?.monthlyAchievedAmount ?? '0.00')
const annualAchieved = computed(() => props.targets?.annualAchievedAmount ?? '0.00')
const monthlyRemaining = computed(() => remainingAmount(monthlyAchieved.value, monthlyTarget.value))
const annualRemaining = computed(() => remainingAmount(annualAchieved.value, annualTarget.value))
const monthlyOverachieved = computed(() => hasMonthlyTarget.value && Number(monthlyRemaining.value) < 0)
const annualOverachieved = computed(() => hasAnnualTarget.value && Number(annualRemaining.value) < 0)
// 运营参与人优先看本人；只有非参与人且持有 read-team 权限时才展示团队汇总。
const isTeamView = computed(() => !props.isParticipant && props.canViewTeam)
// 目标一旦设置即锁定；只有仍有未设置周期时保留自助入口。
const canEditTarget = computed(() => (
  props.canRead
  && props.isParticipant
  && (props.targets?.monthlySelfEditable === true || props.targets?.annualSelfEditable === true)
))
</script>

<template>
  <FaCard class="py-0 gap-0 min-h-0 relative" content-class="flex min-h-0 flex-1 flex-col p-0">
    <span
      v-if="isTeamView"
      class="text-[10px] text-primary leading-4 font-semibold px-1.5 py-0.5 rounded-full bg-primary/10 start-2 top-2 absolute z-20 dark:text-emerald-300 dark:bg-emerald-900/30"
    >
      {{ t('home.target.teamScope') }}
    </span>
    <button
      v-if="canEditTarget && !loading"
      type="button"
      class="text-muted-foreground/50 rounded-md flex size-7 transition-colors items-center end-2 top-2 justify-center absolute z-20 dark:text-muted-foreground/60 hover:text-muted-foreground focus-visible:outline-none hover:bg-muted focus-visible:ring-2 focus-visible:ring-primary/40 dark:hover:text-foreground"
      :aria-label="t('home.target.setTarget')"
      :title="t('home.target.setTarget')"
      @click="emit('edit')"
    >
      <FaIcon name="i-mdi:cog" class="size-4" aria-hidden="true" />
    </button>

    <div class="px-4 pb-2 pt-2 overscroll-contain flex-1 min-h-0 overflow-y-auto" tabindex="0" :aria-label="t('home.target.title')">
      <div v-if="!canRead" class="text-center flex flex-col gap-2 h-full items-center justify-center">
        <FaIcon name="i-lucide:shield-x" class="text-muted-foreground size-8" aria-hidden="true" />
        <p class="qs-type-meta m-0">
          {{ t('home.target.noPermission') }}
        </p>
      </div>

      <div v-else-if="loading" class="flex flex-col gap-3" aria-busy="true">
        <span class="sr-only">{{ t('home.target.title') }}</span>
        <div class="mx-auto rounded-full bg-muted/50 size-44 animate-pulse 2xl:size-48 motion-reduce:animate-none" aria-hidden="true" />
        <div class="gap-2 grid grid-cols-2">
          <div class="rounded-lg bg-muted/50 h-7 animate-pulse motion-reduce:animate-none" aria-hidden="true" />
          <div class="rounded-lg bg-muted/50 h-7 animate-pulse motion-reduce:animate-none" aria-hidden="true" />
        </div>
        <div v-for="index in 3" :key="index" class="rounded-xl bg-muted/40 h-24 animate-pulse motion-reduce:animate-none" aria-hidden="true" />
      </div>

      <div v-else-if="error !== null" class="text-center flex flex-col gap-3 h-full items-center justify-center">
        <FaIcon name="i-lucide:circle-alert" class="text-destructive size-8" aria-hidden="true" />
        <p class="qs-type-body m-0">
          {{ error }}
        </p>
        <FaButton size="sm" variant="outline" @click="emit('refresh')">
          {{ t('home.target.retry') }}
        </FaButton>
      </div>

      <div v-else-if="!isParticipant && !isTeamView" class="text-center flex flex-col gap-2 h-full items-center justify-center">
        <FaIcon name="i-lucide:shield-check" class="text-muted-foreground size-8" aria-hidden="true" />
        <p class="qs-type-meta m-0">
          {{ t('home.target.participantOnly') }}
        </p>
      </div>

      <div v-else class="flex flex-col gap-3">
        <div class="flex flex-col items-center">
          <div
            class="size-44 relative 2xl:size-48"
            role="img"
            :aria-label="`${t('home.target.monthLabel')} ${formatPercent(targets?.monthlyProgressPercent)} / ${t('home.target.yearLabel')} ${formatPercent(targets?.annualProgressPercent)}`"
          >
            <svg class="size-full" viewBox="0 0 120 120" aria-hidden="true">
              <circle
                cx="60"
                cy="60"
                r="52"
                fill="none"
                stroke="currentColor"
                stroke-width="8"
                class="text-slate-200/90 dark:text-slate-700/70"
              />
              <circle
                cx="60"
                cy="60"
                r="40"
                fill="none"
                stroke="currentColor"
                stroke-width="8"
                class="text-slate-200/90 dark:text-slate-700/70"
              />
              <circle
                v-if="monthlyPercent > 0"
                cx="60"
                cy="60"
                r="40"
                pathLength="100"
                fill="none"
                stroke="currentColor"
                stroke-width="8"
                stroke-linecap="round"
                :stroke-dasharray="`${monthlyPercent} 100`"
                transform="translate(120 0) scale(-1 1) rotate(-90 60 60)"
                class="transition-[stroke-dasharray] text-primary duration-500 dark:text-emerald-300 motion-reduce:transition-none"
              />
              <circle
                v-if="annualPercent > 0"
                cx="60"
                cy="60"
                r="52"
                pathLength="100"
                fill="none"
                stroke="currentColor"
                stroke-width="8"
                stroke-linecap="round"
                :stroke-dasharray="`${annualPercent} 100`"
                transform="translate(120 0) scale(-1 1) rotate(-90 60 60)"
                class="transition-[stroke-dasharray] text-blue-600 duration-500 dark:text-blue-400 motion-reduce:transition-none"
              />
            </svg>
            <div class="flex flex-col gap-1 items-center inset-0 justify-center absolute">
              <p class="text-xl text-primary leading-none tracking-tight font-bold tabular-nums 2xl:text-[22px] dark:text-emerald-300">
                {{ formatPercentValue(targets?.monthlyProgressPercent) }}<span v-if="hasMonthlyPercent" class="text-[11px] align-baseline">%</span>
              </p>
              <span class="bg-border h-px w-9" aria-hidden="true" />
              <p class="text-xl text-blue-600 leading-none tracking-tight font-bold tabular-nums 2xl:text-[22px] dark:text-blue-400">
                {{ formatPercentValue(targets?.annualProgressPercent) }}<span v-if="hasAnnualPercent" class="text-[11px] align-baseline">%</span>
              </p>
            </div>
          </div>
        </div>

        <div class="flex flex-col gap-1.5">
          <div class="p-1 rounded-xl bg-muted/30 2xl:p-2">
            <div class="px-0.5 pb-1.5 flex gap-2 items-center">
              <span class="text-slate-600 rounded-md bg-slate-100 flex shrink-0 size-6 items-center justify-center dark:text-slate-300 dark:bg-slate-800">
                <FaIcon name="i-lucide:target" class="size-3.5" aria-hidden="true" />
              </span>
              <h3 class="text-xs font-semibold">
                {{ t('home.target.title') }}
              </h3>
            </div>
            <div class="border border-border/70 rounded-lg bg-card grid grid-cols-2">
              <div class="px-2 py-2 border-e border-border/60 2xl:px-2.5">
                <p class="text-[10px] text-muted-foreground flex gap-1 items-center">
                  <span class="rounded-full bg-blue-500 size-1" aria-hidden="true" />
                  {{ t('home.target.yearLabel') }}
                </p>
                <p class="text-[12px] leading-5 tracking-tight font-semibold mt-1 truncate tabular-nums 2xl:text-[15px]" :class="hasAnnualTarget ? 'text-foreground' : 'text-muted-foreground'">
                  {{ formatTwdAmount(annualTarget) }}
                </p>
              </div>
              <div class="px-2 py-2 2xl:px-2.5">
                <p class="text-[10px] text-muted-foreground flex gap-1 items-center">
                  <span class="rounded-full bg-emerald-500 size-1" aria-hidden="true" />
                  {{ t('home.target.monthLabel') }}
                </p>
                <p class="text-[12px] leading-5 tracking-tight font-semibold mt-1 truncate tabular-nums 2xl:text-[15px]" :class="hasMonthlyTarget ? 'text-foreground' : 'text-muted-foreground'">
                  {{ formatTwdAmount(monthlyTarget) }}
                </p>
              </div>
            </div>
          </div>

          <div class="p-1 rounded-xl bg-muted/30 2xl:p-2">
            <div class="px-0.5 pb-1.5 flex gap-2 items-center">
              <span class="text-emerald-700 rounded-md bg-emerald-100 flex shrink-0 size-6 items-center justify-center dark:text-emerald-300 dark:bg-emerald-900/30">
                <FaIcon name="i-lucide:circle-check" class="size-3.5" aria-hidden="true" />
              </span>
              <h3 class="text-xs font-semibold">
                {{ t('home.target.achieved') }}
              </h3>
            </div>
            <div class="border border-border/70 rounded-lg bg-card grid grid-cols-2">
              <div class="px-2 py-2 border-e border-border/60 2xl:px-2.5">
                <p class="text-[10px] text-muted-foreground flex gap-1 items-center">
                  <span class="rounded-full bg-blue-500 size-1" aria-hidden="true" />
                  {{ t('home.target.yearLabel') }}
                </p>
                <p class="text-[12px] text-blue-600 leading-5 tracking-tight font-semibold mt-1 truncate tabular-nums 2xl:text-[15px] dark:text-blue-400">
                  {{ formatTwdAmount(annualAchieved) }}
                </p>
              </div>
              <div class="px-2 py-2 2xl:px-2.5">
                <p class="text-[10px] text-muted-foreground flex gap-1 items-center">
                  <span class="rounded-full bg-emerald-500 size-1" aria-hidden="true" />
                  {{ t('home.target.monthLabel') }}
                </p>
                <p class="text-[12px] text-primary leading-5 tracking-tight font-semibold mt-1 truncate tabular-nums 2xl:text-[15px] dark:text-emerald-300">
                  {{ formatTwdAmount(monthlyAchieved) }}
                </p>
              </div>
            </div>
          </div>

          <div class="p-1 rounded-xl bg-muted/30 2xl:p-2">
            <div class="px-0.5 pb-1.5 flex gap-2 items-center">
              <span class="text-amber-700 rounded-md bg-amber-100 flex shrink-0 size-6 items-center justify-center dark:text-amber-300 dark:bg-amber-900/30">
                <FaIcon name="i-lucide:flag" class="size-3.5" aria-hidden="true" />
              </span>
              <h3 class="text-xs font-semibold">
                {{ t('home.target.difference') }}
              </h3>
            </div>
            <div class="border border-border/70 rounded-lg bg-card grid grid-cols-2">
              <div class="px-2 py-2 border-e border-border/60 2xl:px-2.5">
                <p class="text-[10px] text-muted-foreground flex gap-1 items-center">
                  <span class="rounded-full bg-blue-500 size-1" aria-hidden="true" />
                  {{ t('home.target.yearLabel') }}
                </p>
                <p
                  class="text-[12px] leading-5 tracking-tight font-semibold mt-1 truncate tabular-nums 2xl:text-[15px]"
                  :class="!hasAnnualTarget ? 'text-muted-foreground' : annualOverachieved ? 'text-primary dark:text-emerald-300' : 'text-amber-700 dark:text-amber-300'"
                >
                  {{ annualOverachieved ? t('home.target.overachieved') : formatTwdAmount(annualRemaining) }}
                </p>
              </div>
              <div class="px-2 py-2 2xl:px-2.5">
                <p class="text-[10px] text-muted-foreground flex gap-1 items-center">
                  <span class="rounded-full bg-emerald-500 size-1" aria-hidden="true" />
                  {{ t('home.target.monthLabel') }}
                </p>
                <p
                  class="text-[12px] leading-5 tracking-tight font-semibold mt-1 truncate tabular-nums 2xl:text-[15px]"
                  :class="!hasMonthlyTarget ? 'text-muted-foreground' : monthlyOverachieved ? 'text-primary dark:text-emerald-300' : 'text-amber-700 dark:text-amber-300'"
                >
                  {{ monthlyOverachieved ? t('home.target.overachieved') : formatTwdAmount(monthlyRemaining) }}
                </p>
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>
  </FaCard>
</template>
