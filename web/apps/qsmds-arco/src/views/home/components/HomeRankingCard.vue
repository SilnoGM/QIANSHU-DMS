<script setup lang="ts">
import type {
  SalesPerformanceLeaderboardDto,
  SalesPerformanceLeaderboardItemDto,
} from '@/api/generated/types.gen'
import { computed } from 'vue'
import { useI18n } from 'vue-i18n'
import { formatLeaderboardAmount } from '../home.logic'
import RankingPerson from './RankingPerson.vue'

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
const restItems = computed(() => items.value.slice(3))
const participantCount = computed(() => props.leaderboard?.participantCount ?? items.value.length)
const teamTotalAmount = computed(() => props.leaderboard?.teamTotalAmount ?? '0.00')

const PODIUM_META = {
  1: {
    card: 'border-amber-200 bg-gradient-to-b from-amber-100/80 to-amber-50 dark:border-amber-800 dark:from-amber-900/20 dark:to-amber-900/5',
    person: 'bg-amber-500/15 text-amber-700 dark:text-amber-300 border-2 border-amber-400',
    amount: 'text-amber-700 dark:text-amber-300',
    ribbon: 'bg-gradient-to-r from-amber-300 to-amber-400 text-amber-950 dark:from-amber-500 dark:to-amber-600 dark:text-amber-50',
    height: 'h-[150px]',
  },
  2: {
    card: 'border-slate-200 bg-slate-50 dark:border-slate-700 dark:bg-slate-800/40',
    person: 'bg-slate-500/10 text-slate-600 dark:text-slate-300 border-2 border-slate-300 dark:border-slate-600',
    amount: 'text-foreground',
    ribbon: 'bg-gradient-to-r from-slate-200 to-slate-300 text-slate-700 dark:from-slate-500 dark:to-slate-600 dark:text-slate-50',
    height: 'h-[142px]',
  },
  3: {
    card: 'border-orange-200 bg-orange-50 dark:border-orange-900 dark:bg-orange-900/20',
    person: 'bg-orange-500/10 text-orange-700 dark:text-orange-300 border-2 border-orange-300 dark:border-orange-800',
    amount: 'text-foreground',
    ribbon: 'bg-gradient-to-r from-orange-300 to-orange-400 text-orange-950 dark:from-orange-500 dark:to-orange-600 dark:text-orange-50',
    height: 'h-[134px]',
  },
} as const

type PodiumRank = keyof typeof PODIUM_META
interface PodiumSlot {
  readonly rank: PodiumRank
  readonly item: SalesPerformanceLeaderboardItemDto | null
}

const podiumSlots = computed<PodiumSlot[]>(() => [
  { rank: 2, item: items.value[1] ?? null },
  { rank: 1, item: items.value[0] ?? null },
  { rank: 3, item: items.value[2] ?? null },
])

const currentUserOutsideTop = computed(() => {
  const current = props.leaderboard?.currentUser
  if (current === null || current === undefined) {
    return null
  }
  return items.value.some(item => item.userId === current.userId) ? null : current
})

function isZeroAmount(amount: string): boolean {
  return Number(amount) === 0
}
</script>

<template>
  <FaCard class="py-0 gap-0 min-h-0" content-class="flex min-h-0 flex-1 flex-col p-0">
    <div class="px-3 pb-2 pt-3 shrink-0">
      <div class="flex flex-wrap gap-2 items-center justify-between">
        <div class="flex gap-1.5 min-w-0 items-center">
          <h2 class="text-lg leading-6 font-bold">
            {{ t('home.ranking.title') }}
          </h2>
          <span class="text-[10px] text-amber-700 leading-4 font-medium px-2 py-0.5 border border-amber-500/30 rounded-full bg-amber-500/10 dark:text-amber-300">
            {{ t('home.ranking.realtime') }}
          </span>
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
            class="text-xs font-medium px-2.5 py-1 border-0 rounded-md bg-transparent transition-colors"
            :class="period === option.value ? 'bg-card text-foreground shadow-sm' : 'text-muted-foreground hover:text-foreground'"
            :aria-selected="period === option.value"
            @click="emit('update:period', option.value as 'MONTH' | 'YEAR')"
          >
            {{ option.label }}
          </button>
        </div>
      </div>
      <p class="text-[11px] text-muted-foreground leading-4 mt-0.5">
        {{ t('home.ranking.twdOnly') }} · {{ t('home.ranking.unit') }}
      </p>
    </div>

    <div v-if="!canRead" class="px-4 text-center flex flex-1 flex-col gap-2 items-center justify-center">
      <FaIcon name="i-lucide:shield-x" class="text-muted-foreground size-8" aria-hidden="true" />
      <p class="qs-type-meta m-0">
        {{ t('home.ranking.noPermission') }}
      </p>
    </div>

    <div v-else-if="loading" class="p-3 flex flex-1 flex-col gap-2" aria-busy="true">
      <span class="sr-only">{{ t('home.ranking.title') }}</span>
      <div class="rounded-xl bg-muted/40 h-36 animate-pulse motion-reduce:animate-none" aria-hidden="true" />
      <div v-for="index in 5" :key="index" class="rounded-lg bg-muted/40 h-11 animate-pulse motion-reduce:animate-none" aria-hidden="true" />
    </div>

    <div v-else-if="error !== null" class="px-4 text-center flex flex-1 flex-col gap-3 items-center justify-center">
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
      class="flex-1"
    />

    <template v-else>
      <div class="px-2 pt-1 shrink-0 gap-1.5 grid grid-cols-3 items-end">
        <div
          v-for="slot in podiumSlots"
          :key="slot.rank"
          class="pb-2 border-x border-t rounded-t-xl flex flex-col overflow-hidden"
          :class="[PODIUM_META[slot.rank].card, PODIUM_META[slot.rank].height]"
          role="group"
          :aria-label="`第 ${slot.rank} 名`"
        >
          <div
            class="text-[10px] leading-none tracking-wider font-bold flex shrink-0 gap-1 h-6 items-center justify-center"
            :class="PODIUM_META[slot.rank].ribbon"
          >
            <FaIcon
              v-if="slot.rank === 1"
              name="i-lucide:crown"
              class="size-3"
              aria-hidden="true"
            />
            <span>NO.{{ slot.rank }}</span>
          </div>

          <div class="px-1 flex flex-1 flex-col min-h-0 items-center justify-between">
            <template v-if="slot.item">
              <RankingPerson
                :person-name="slot.item.displayName"
                :avatar-url="slot.item.avatarUrl"
                layout="vertical"
                :size="slot.rank === 1 ? 'xl' : 'lg'"
                :person-tone="PODIUM_META[slot.rank].person"
                :is-current-user="slot.item.isCurrentUser"
              />
              <span
                class="text-[11px] leading-4 font-bold mt-1.5 tabular-nums"
                :class="isZeroAmount(slot.item.amount) ? 'text-muted-foreground/60' : PODIUM_META[slot.rank].amount"
              >
                {{ formatLeaderboardAmount(slot.item.amount) }}
              </span>
            </template>
            <template v-else>
              <div class="text-xs text-muted-foreground rounded-full bg-muted/50 flex size-12 items-center justify-center" aria-hidden="true">
                —
              </div>
              <span class="text-[11px] text-muted-foreground mt-1">—</span>
            </template>
          </div>
        </div>
      </div>

      <div class="overscroll-contain border-t border-border/60 flex-1 min-h-0 [scrollbar-width:none] overflow-y-auto [&::-webkit-scrollbar]:hidden" tabindex="0" :aria-label="t('home.ranking.title')">
        <div
          v-for="item in restItems"
          :key="item.userId"
          class="px-3 py-2.5 border-b border-border/50 flex gap-2 items-center"
          :class="item.isCurrentUser ? 'bg-primary/5' : ''"
        >
          <span class="text-sm text-muted-foreground font-semibold text-center shrink-0 w-6 tabular-nums">
            {{ item.rank }}
          </span>
          <RankingPerson
            :person-name="item.displayName"
            :avatar-url="item.avatarUrl"
            layout="horizontal"
            size="md"
            class="flex-1"
            :is-current-user="item.isCurrentUser"
          />
          <span
            class="text-sm font-semibold shrink-0 tabular-nums"
            :class="isZeroAmount(item.amount) ? 'text-muted-foreground/60' : 'text-foreground'"
          >
            {{ formatLeaderboardAmount(item.amount) }}
          </span>
        </div>

        <div
          v-if="currentUserOutsideTop !== null"
          class="px-3 py-2.5 border-b border-border/50 bg-primary/5 flex gap-2 items-center"
        >
          <span class="text-sm text-primary font-semibold text-center shrink-0 w-6 tabular-nums">
            {{ currentUserOutsideTop.rank ?? '—' }}
          </span>
          <RankingPerson
            :person-name="currentUserOutsideTop.displayName"
            :avatar-url="currentUserOutsideTop.avatarUrl"
            layout="horizontal"
            size="md"
            class="flex-1"
            is-current-user
          />
          <span
            class="text-sm font-semibold shrink-0 tabular-nums"
            :class="isZeroAmount(currentUserOutsideTop.amount) ? 'text-muted-foreground/60' : 'text-foreground'"
          >
            {{ formatLeaderboardAmount(currentUserOutsideTop.amount) }}
          </span>
        </div>
      </div>
    </template>

    <div
      v-if="canRead && !loading && error === null"
      class="text-xs text-muted-foreground px-3 py-2.5 border-t border-border/60 bg-muted/30 flex shrink-0 flex-wrap gap-1 items-center justify-between"
    >
      <span>{{ t('home.ranking.memberCount', { count: participantCount }) }}</span>
      <span>
        {{ t('home.ranking.teamTotal') }}
        <span class="text-foreground font-semibold">{{ formatLeaderboardAmount(teamTotalAmount) }}</span>
      </span>
    </div>
  </FaCard>
</template>
