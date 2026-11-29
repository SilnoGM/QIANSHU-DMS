<script setup lang="ts">
import type {
  SalesPerformanceLeaderboardDto,
  SalesPerformanceLeaderboardItemDto,
} from '@/api/generated/types.gen'
import { computed } from 'vue'
import { useI18n } from 'vue-i18n'
import { formatLeaderboardAmount } from '../home.logic'
import RankingMedal from './RankingMedal.vue'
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
    tone: 'gold',
    amount: 'text-amber-700 dark:text-amber-300',
  },
  2: {
    tone: 'silver',
    amount: 'text-foreground',
  },
  3: {
    tone: 'bronze',
    amount: 'text-foreground',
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
    <div class="px-3 pt-3 shrink-0">
      <div class="flex gap-2 items-center justify-between">
        <h2 class="text-lg leading-6 font-bold">
          {{ t('home.ranking.title') }}
        </h2>
        <span class="text-[11px] text-muted-foreground leading-4 inline-flex shrink-0 gap-1.5 items-center">
          <span class="rounded-full bg-primary size-1.5 animate-pulse motion-reduce:animate-none" aria-hidden="true" />
          {{ t('home.ranking.realtime') }}
        </span>
      </div>

      <div class="mt-2 border-b border-border/60 flex gap-3 items-end justify-between">
        <div class="flex gap-4 min-w-0" role="tablist" :aria-label="t('home.ranking.title')">
          <button
            v-for="option in [
              { value: 'MONTH', label: t('home.ranking.month') },
              { value: 'YEAR', label: t('home.ranking.year') },
            ]"
            :key="option.value"
            type="button"
            role="tab"
            class="text-xs leading-4 font-medium pb-2 border-0 bg-transparent cursor-pointer transition-colors relative focus-visible:outline-none focus-visible:rounded-sm focus-visible:ring-2 focus-visible:ring-primary/40"
            :class="period === option.value ? 'text-foreground font-semibold' : 'text-muted-foreground hover:text-foreground'"
            :aria-selected="period === option.value"
            @click="emit('update:period', option.value as 'MONTH' | 'YEAR')"
          >
            {{ option.label }}
            <span
              v-if="period === option.value"
              class="rounded-full bg-primary h-0.5 left-0 right-0 absolute -bottom-px"
              aria-hidden="true"
            />
          </button>
        </div>
        <p
          class="text-[10px] text-muted-foreground leading-4 pb-2 text-right shrink-0"
          :title="`${t('home.ranking.twdOnly')} · ${t('home.ranking.unit')}`"
        >
          {{ t('home.ranking.twdOnly') }} · NT$
        </p>
      </div>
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
      <div class="px-2 pb-1.5 pt-6 flex shrink-0 gap-2 items-end relative">
        <div
          v-for="slot in podiumSlots"
          :key="slot.rank"
          class="flex flex-1 flex-col min-w-0 items-center justify-end relative"
          role="group"
          :aria-label="`第 ${slot.rank} 名`"
        >
          <!-- 第一名背后加一层极浅金色柔光，强化奖章层级。 -->
          <div
            v-if="slot.rank === 1"
            class="rounded-full bg-amber-300/20 h-28 w-28 pointer-events-none left-1/2 top-4 absolute blur-2xl dark:bg-amber-400/10 -translate-x-1/2"
            aria-hidden="true"
          />

          <div class="flex flex-col w-full items-center relative z-10">
            <template v-if="slot.item">
              <RankingMedal
                :person-name="slot.item.displayName"
                :avatar-url="slot.item.avatarUrl"
                :rank="slot.rank"
                :tone="PODIUM_META[slot.rank].tone"
                :size="slot.rank === 1 ? 'xl' : 'md'"
              />
              <span class="mt-1.5 flex gap-1 max-w-full items-center">
                <span class="text-xs leading-4 font-medium text-center truncate">{{ slot.item.displayName }}</span>
                <span
                  v-if="slot.item.isCurrentUser"
                  class="text-[10px] text-primary leading-4 font-semibold px-1 rounded bg-primary/10 shrink-0"
                >
                  我
                </span>
              </span>
              <span
                class="text-[11px] leading-4 font-bold tabular-nums"
                :class="isZeroAmount(slot.item.amount) ? 'text-muted-foreground/60' : PODIUM_META[slot.rank].amount"
              >
                {{ formatLeaderboardAmount(slot.item.amount) }}
              </span>
            </template>
            <template v-else>
              <div class="rounded-full bg-muted/50 h-[72px] w-[72px]" aria-hidden="true" />
              <span class="text-xs text-muted-foreground leading-4 mt-1.5">—</span>
              <span class="text-[11px] text-muted-foreground/60 leading-4">—</span>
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
