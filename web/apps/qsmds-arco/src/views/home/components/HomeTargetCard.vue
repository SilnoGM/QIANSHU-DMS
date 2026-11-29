<script setup lang="ts">
import type { SalesPerformanceCurrentTargetsDto } from '@/api/generated/types.gen'
import { computed } from 'vue'
import { useI18n } from 'vue-i18n'
import {
  clampProgressPercent,
  formatPercent,
  formatTwdAmount,
  formatTwdFull,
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

const monthNumber = computed(() => {
  const start = props.targets?.monthStart
  const month = start === undefined ? new Date().getMonth() + 1 : Number(start.slice(5, 7))
  return Number.isFinite(month) && month >= 1 && month <= 12 ? month : new Date().getMonth() + 1
})
const progress = computed(() => clampProgressPercent(props.targets?.monthlyProgressPercent))
const circumference = 2 * Math.PI * 52
const dashOffset = computed(() => circumference * (1 - progress.value / 100))
const hasMonthlyTarget = computed(() => props.targets?.monthly !== null && props.targets?.monthly !== undefined)
const achieved = computed(() => props.targets?.monthlyAchievedAmount ?? '0.00')
const targetAmount = computed(() => props.targets?.monthly?.targetAmount ?? null)
const remaining = computed(() => remainingAmount(achieved.value, targetAmount.value))
const isOverachieved = computed(() => Number(remaining.value) < 0)
const annualTarget = computed(() => props.targets?.annual?.targetAmount ?? null)
// 运营参与人优先看本人；只有非参与人且持有 read-team 权限时才展示团队汇总。
const isTeamView = computed(() => !props.isParticipant && props.canViewTeam)
const noMonthlyTargetText = computed(() => isTeamView.value
  ? t('home.target.teamNoMonthlyTarget')
  : t('home.target.noMonthlyTarget'))
const noAnnualTargetText = computed(() => isTeamView.value
  ? t('home.target.teamNoAnnualTarget')
  : t('home.target.noAnnualTarget'))
</script>

<template>
  <FaCard class="py-0 gap-0 min-h-0" content-class="flex min-h-0 flex-1 flex-col p-0">
    <div class="px-4 py-3 border-b border-border/60 flex shrink-0 gap-2 items-center justify-between">
      <div class="min-w-0">
        <div class="flex gap-1.5 min-w-0 items-center">
          <h2 class="qs-type-component-title truncate">
            {{ t('home.target.title') }}
          </h2>
          <span
            v-if="isTeamView"
            class="text-[10px] text-primary leading-4 font-semibold px-1.5 py-0.5 rounded bg-primary/10 shrink-0"
          >
            {{ t('home.target.teamScope') }}
          </span>
        </div>
        <p v-if="isParticipant || isTeamView" class="qs-type-meta mt-0.5">
          {{ t('home.target.monthProgress', { month: monthNumber }) }}
        </p>
      </div>
      <FaButton
        v-if="canRead && isParticipant && !loading"
        size="sm"
        variant="outline"
        @click="emit('edit')"
      >
        {{ t('home.target.setTarget') }}
      </FaButton>
    </div>

    <div class="px-4 py-4 overscroll-contain flex-1 min-h-0 overflow-y-auto" tabindex="0" :aria-label="t('home.target.title')">
      <div v-if="!canRead" class="text-center flex flex-col gap-2 h-full items-center justify-center">
        <FaIcon name="i-lucide:shield-x" class="text-muted-foreground size-8" aria-hidden="true" />
        <p class="qs-type-meta m-0">
          {{ t('home.target.noPermission') }}
        </p>
      </div>

      <div v-else-if="loading" class="flex flex-col gap-4" aria-busy="true">
        <span class="sr-only">{{ t('home.target.title') }}</span>
        <div class="mx-auto rounded-full bg-muted/50 size-24 animate-pulse 2xl:size-40 motion-reduce:animate-none" aria-hidden="true" />
        <div class="gap-2 grid grid-cols-2">
          <div class="rounded-lg bg-muted/50 h-16 animate-pulse motion-reduce:animate-none" aria-hidden="true" />
          <div class="rounded-lg bg-muted/50 h-16 animate-pulse motion-reduce:animate-none" aria-hidden="true" />
        </div>
        <div class="rounded-lg bg-muted/50 h-12 animate-pulse motion-reduce:animate-none" aria-hidden="true" />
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

      <div v-else class="flex flex-col h-full">
        <div class="flex flex-1 flex-col justify-center">
          <div v-if="hasMonthlyTarget" class="flex flex-col items-center">
            <div class="relative" role="img" :aria-label="`${t('home.target.monthProgress', { month: monthNumber })} ${formatPercent(targets?.monthlyProgressPercent)}`">
              <svg class="size-24 2xl:size-40 -rotate-90" viewBox="0 0 120 120" aria-hidden="true">
                <circle cx="60" cy="60" r="52" fill="none" stroke="currentColor" stroke-width="10" class="text-muted/70" />
                <circle
                  cx="60"
                  cy="60"
                  r="52"
                  fill="none"
                  stroke="currentColor"
                  stroke-width="10"
                  stroke-linecap="round"
                  class="transition-[stroke-dashoffset] text-primary duration-500 motion-reduce:transition-none"
                  :stroke-dasharray="circumference"
                  :stroke-dashoffset="dashOffset"
                />
              </svg>
              <div class="flex flex-col items-center inset-0 justify-center absolute">
                <span class="text-2xl qs-type-data-emphasis font-semibold 2xl:text-3xl">
                  {{ formatPercent(targets?.monthlyProgressPercent) }}
                </span>
                <span class="qs-type-meta mt-0.5">{{ t('home.target.achieved') }}</span>
              </div>
            </div>
          </div>

          <div v-else class="text-center flex flex-1 flex-col gap-2 items-center justify-center">
            <span class="text-2xl qs-type-data-emphasis text-muted-foreground">—</span>
            <p class="qs-type-meta m-0">
              {{ noMonthlyTargetText }}
            </p>
          </div>

          <dl class="mt-2 gap-1.5 grid grid-cols-2">
            <div class="px-2 py-1.5 border border-border/70 rounded-lg bg-muted/30">
              <dt class="text-[11px] text-muted-foreground leading-4">
                {{ t('home.target.monthlyTarget') }}
              </dt>
              <dd class="text-sm qs-type-data-emphasis mt-0.5">
                {{ formatTwdAmount(targetAmount) }}
              </dd>
            </div>
            <div class="px-2 py-1.5 border border-border/70 rounded-lg bg-muted/30">
              <dt class="text-[11px] text-muted-foreground leading-4">
                {{ t('home.target.achieved') }}
              </dt>
              <dd class="text-sm qs-type-data-emphasis mt-0.5">
                {{ formatTwdAmount(achieved) }}
              </dd>
            </div>
          </dl>

          <div
            v-if="hasMonthlyTarget"
            class="mt-1.5 px-2 py-1.5 border rounded-lg flex gap-2 items-center justify-between"
            :class="isOverachieved ? 'border-primary/30 bg-primary/5' : 'border-amber-500/30 bg-amber-500/5'"
          >
            <span class="text-[11px] text-muted-foreground leading-4">
              {{ isOverachieved ? t('home.target.overachieved') : t('home.target.remaining') }}
            </span>
            <span class="qs-type-data-emphasis" :class="isOverachieved ? 'text-primary' : 'text-amber-700 dark:text-amber-300'">
              {{ formatTwdAmount(remaining) }}
            </span>
          </div>
        </div>

        <div class="mt-auto pt-2 border-t border-border/60">
          <div class="flex flex-wrap gap-1 items-center justify-between">
            <span class="qs-type-meta">
              {{ t('home.target.annualTarget') }}
            </span>
            <FaTooltip v-if="annualTarget !== null" :text="formatTwdFull(annualTarget)">
              <span class="qs-type-data">{{ formatTwdAmount(annualTarget) }}</span>
            </FaTooltip>
            <span v-else class="qs-type-data">{{ noAnnualTargetText }}</span>
          </div>
          <div class="mt-1 flex flex-wrap gap-1 items-center justify-between">
            <span class="qs-type-meta">{{ t('home.target.annualAchieved') }}</span>
            <span class="qs-type-data">
              {{ formatPercent(targets?.annualProgressPercent) }}
            </span>
          </div>
        </div>
      </div>
    </div>
  </FaCard>
</template>
