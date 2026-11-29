<script setup lang="ts">
import type {
  SalesPerformanceLeaderboardDto,
  SalesPerformanceLeaderboardItemDto,
} from '@/api/generated/types.gen'
import { computed } from 'vue'
import { useI18n } from 'vue-i18n'
import QsPersonDisplay from '@/components/business/QsPersonDisplay/index.vue'
import { formatTwdAmount, formatTwdFull } from '../home.logic'

defineOptions({ name: 'HomeRankingCard' })

const props = withDefaults(defineProps<{
  leaderboard: SalesPerformanceLeaderboardDto | null
  period: 'MONTH' | 'YEAR'
  loading?: boolean
  error?: string | null
  canRead?: boolean
}>(), {
  loading: false,
  error: null,
  canRead: true,
})

const emit = defineEmits<{
  'update:period': [period: 'MONTH' | 'YEAR']
  'refresh': []
}>()

const { t } = useI18n()

const items = computed(() => props.leaderboard?.items ?? [])
const currentUserOutsideTop = computed(() => {
  const current = props.leaderboard?.currentUser
  if (current === null || current === undefined) {
    return null
  }
  return items.value.some(item => item.userId === current.userId) ? null : current
})

function rankClass(rank: number | null): string {
  if (rank === 1) {
    return 'bg-amber-400/20 text-amber-700 dark:text-amber-300'
  }
  if (rank === 2) {
    return 'bg-slate-300/30 text-slate-600 dark:text-slate-300'
  }
  if (rank === 3) {
    return 'bg-orange-400/20 text-orange-700 dark:text-orange-300'
  }
  return 'bg-muted text-muted-foreground'
}

function displayAmount(item: SalesPerformanceLeaderboardItemDto): string {
  return formatTwdAmount(item.amount)
}
</script>

<template>
  <FaCard class="py-0 gap-0 min-h-0" content-class="flex min-h-0 flex-1 flex-col p-0">
    <div class="px-4 pb-2 pt-3 border-b border-border/60 shrink-0">
      <div class="flex flex-wrap gap-2 items-center justify-between">
        <div class="min-w-0">
          <h2 class="qs-type-component-title truncate">
            {{ t('home.ranking.title') }}
          </h2>
          <p class="qs-type-meta mt-0.5">
            {{ t('home.ranking.twdOnly') }}
          </p>
        </div>
        <div class="p-0.5 rounded-lg bg-muted inline-flex" role="tablist" :aria-label="t('home.ranking.title')">
          <button
            v-for="option in [
              { value: 'MONTH', label: t('home.ranking.month') },
              { value: 'YEAR', label: t('home.ranking.year') },
            ]"
            :key="option.value"
            type="button"
            role="tab"
            class="qs-type-action px-2.5 py-1 border-0 rounded-md bg-transparent transition-colors"
            :class="period === option.value ? 'bg-card text-foreground shadow-sm' : 'text-muted-foreground hover:text-foreground'"
            :aria-selected="period === option.value"
            @click="emit('update:period', option.value as 'MONTH' | 'YEAR')"
          >
            {{ option.label }}
          </button>
        </div>
      </div>
    </div>

    <div class="px-2 py-2 overscroll-contain flex-1 min-h-0 overflow-y-auto" tabindex="0" :aria-label="t('home.ranking.title')">
      <div v-if="!canRead" class="px-4 text-center flex flex-col gap-2 h-full items-center justify-center">
        <FaIcon name="i-lucide:shield-x" class="text-muted-foreground size-8" aria-hidden="true" />
        <p class="qs-type-meta m-0">
          {{ t('home.ranking.noPermission') }}
        </p>
      </div>

      <div v-else-if="loading" class="p-2 flex flex-col gap-2" aria-busy="true">
        <span class="sr-only">{{ t('home.ranking.title') }}</span>
        <div v-for="index in 8" :key="index" class="rounded-lg bg-muted/50 h-10 animate-pulse motion-reduce:animate-none" aria-hidden="true" />
      </div>

      <div v-else-if="error !== null" class="px-4 text-center flex flex-col gap-3 h-full items-center justify-center">
        <FaIcon name="i-lucide:circle-alert" class="text-destructive size-8" aria-hidden="true" />
        <p class="qs-type-body m-0">
          {{ error }}
        </p>
        <FaButton size="sm" variant="outline" @click="emit('refresh')">
          {{ t('home.ranking.retry') }}
        </FaButton>
      </div>

      <FaEmpty
        v-else-if="items.length === 0"
        icon="i-lucide:trophy"
        :title="t('home.ranking.empty')"
        class="min-h-64"
      />

      <div v-else class="flex flex-col gap-0.5">
        <div
          v-for="item in items"
          :key="item.userId"
          class="px-2 py-1.5 rounded-lg flex gap-2 items-center"
          :class="item.isCurrentUser ? 'bg-primary/5' : ''"
        >
          <span
            class="font-semibold qs-type-tag rounded-full flex shrink-0 size-6 items-center justify-center tabular-nums"
            :class="rankClass(item.rank)"
          >
            {{ item.rank }}
          </span>
          <div class="flex flex-1 gap-1 min-w-0 items-center">
            <QsPersonDisplay
              :display-name="item.displayName"
              :avatar-url="item.avatarUrl"
              size="sm"
            />
            <span
              v-if="item.isCurrentUser"
              class="text-[10px] text-primary leading-4 font-semibold px-1 rounded bg-primary/10 shrink-0"
            >
              我
            </span>
          </div>
          <FaTooltip :text="formatTwdFull(item.amount)">
            <span class="qs-type-data-emphasis shrink-0">
              {{ displayAmount(item) }}
            </span>
          </FaTooltip>
        </div>

        <template v-if="currentUserOutsideTop !== null">
          <div class="my-1 border-t border-border/70 border-dashed" aria-hidden="true" />
          <div class="px-2 py-1.5 rounded-lg bg-primary/5 flex gap-2 items-center">
            <span class="text-primary font-semibold qs-type-tag rounded-full bg-primary/10 flex shrink-0 size-6 items-center justify-center tabular-nums">
              {{ currentUserOutsideTop.rank ?? '—' }}
            </span>
            <FaAvatar
              :src="currentUserOutsideTop.avatarUrl ?? ''"
              :fallback="currentUserOutsideTop.displayName.slice(0, 2)"
              class="text-[11px] text-muted-foreground font-medium rounded-full bg-muted shrink-0 size-7"
            />
            <div class="flex-1 min-w-0">
              <div class="flex gap-1 min-w-0 items-center">
                <span class="qs-type-body-medium truncate">
                  {{ t('home.ranking.myRank') }}
                </span>
                <span class="text-[10px] text-primary leading-4 font-semibold px-1 rounded bg-primary/10 shrink-0">
                  {{ currentUserOutsideTop.rank === null ? t('home.ranking.notRanked') : `#${currentUserOutsideTop.rank}` }}
                </span>
              </div>
            </div>
            <FaTooltip :text="formatTwdFull(currentUserOutsideTop.amount)">
              <span class="qs-type-data-emphasis shrink-0">
                {{ displayAmount(currentUserOutsideTop) }}
              </span>
            </FaTooltip>
          </div>
        </template>
      </div>
    </div>
  </FaCard>
</template>
