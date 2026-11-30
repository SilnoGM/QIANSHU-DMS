<script setup lang="ts">
import type {
  AnnouncementBannerDto,
  SalesPerformanceCurrentTargetsDto,
  SalesPerformanceLeaderboardDto,
} from '@/api/generated/types.gen'
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import { getApiClientFailureMessage } from '@/api/errors'
import announcementsApi from '@/api/modules/announcements'
import salesPerformanceApi from '@/api/modules/sales-performance'
import { useAppAuth } from '@/composables/app/auth'
import eventBus from '@/utils/eventBus'
import HomeBannerCarousel from './components/HomeBannerCarousel.vue'
import HomeOrderCalendar from './components/HomeOrderCalendar.vue'
import HomePersonalCard from './components/HomePersonalCard.vue'
import HomeRankingCard from './components/HomeRankingCard.vue'
import HomeTargetCard from './components/HomeTargetCard.vue'
import HomeTargetEditorModal from './components/HomeTargetEditorModal.vue'

defineOptions({ name: 'HomeDashboard' })

const { auth } = useAppAuth()
const canReadPerformance = computed(() => auth('sales-performance:read'))
const canViewTeamPerformance = computed(() => auth('sales-performance:read-team'))

const targets = ref<SalesPerformanceCurrentTargetsDto | null>(null)
const targetLoading = ref(false)
const targetError = ref<string | null>(null)
const targetEditorOpen = ref(false)

const leaderboard = ref<SalesPerformanceLeaderboardDto | null>(null)
const leaderboardPeriod = ref<'MONTH' | 'YEAR'>('MONTH')
const leaderboardLoading = ref(false)
const leaderboardError = ref<string | null>(null)

const banners = ref<AnnouncementBannerDto[]>([])
const bannerLoading = ref(false)
const bannerError = ref<string | null>(null)

const targetController = ref<AbortController | null>(null)
const leaderboardController = ref<AbortController | null>(null)
const bannerController = ref<AbortController | null>(null)
let leaderboardRefreshTimer: number | undefined

async function loadTargets(): Promise<void> {
  if (!canReadPerformance.value) {
    targets.value = null
    return
  }
  targetController.value?.abort()
  const controller = new AbortController()
  targetController.value = controller
  targetLoading.value = true
  targetError.value = null
  try {
    const response = await salesPerformanceApi.currentTargets(controller.signal)
    targets.value = response.data
  }
  catch (failure) {
    if (!controller.signal.aborted) {
      targetError.value = getApiClientFailureMessage(failure, '目标加载失败')
    }
  }
  finally {
    if (targetController.value === controller) {
      targetLoading.value = false
      targetController.value = null
    }
  }
}

async function loadLeaderboard(): Promise<void> {
  if (!canReadPerformance.value) {
    leaderboard.value = null
    return
  }
  leaderboardController.value?.abort()
  const controller = new AbortController()
  leaderboardController.value = controller
  leaderboardLoading.value = true
  leaderboardError.value = null
  try {
    const response = await salesPerformanceApi.leaderboard(leaderboardPeriod.value, controller.signal)
    leaderboard.value = response.data
  }
  catch (failure) {
    if (!controller.signal.aborted) {
      leaderboardError.value = getApiClientFailureMessage(failure, '排行榜加载失败')
    }
  }
  finally {
    if (leaderboardController.value === controller) {
      leaderboardLoading.value = false
      leaderboardController.value = null
    }
  }
}

async function loadBanners(): Promise<void> {
  bannerController.value?.abort()
  const controller = new AbortController()
  bannerController.value = controller
  bannerLoading.value = true
  bannerError.value = null
  try {
    const response = await announcementsApi.active(controller.signal)
    banners.value = response.data.items
  }
  catch (failure) {
    if (!controller.signal.aborted) {
      bannerError.value = getApiClientFailureMessage(failure, '公告加载失败')
    }
  }
  finally {
    if (bannerController.value === controller) {
      bannerLoading.value = false
      bannerController.value = null
    }
  }
}

function openTargetEditor(): void {
  if (
    targets.value?.isParticipant !== true
    || (targets.value.monthlySelfEditable !== true && targets.value.annualSelfEditable !== true)
  ) {
    return
  }
  targetEditorOpen.value = true
}

function onTargetSaved(next: SalesPerformanceCurrentTargetsDto): void {
  targets.value = next
}

watch(leaderboardPeriod, () => {
  void loadLeaderboard()
})

onMounted(() => {
  void Promise.all([
    loadTargets(),
    loadLeaderboard(),
    loadBanners(),
  ])
  eventBus.on('sales-performance-target-updated', loadTargets)
  // 排行榜标注“实时”，页面可见时每分钟刷新一次；隐藏标签页不发请求。
  leaderboardRefreshTimer = window.setInterval(() => {
    if (document.visibilityState === 'visible') {
      void loadLeaderboard()
    }
  }, 60_000)
})

onBeforeUnmount(() => {
  targetController.value?.abort()
  leaderboardController.value?.abort()
  bannerController.value?.abort()
  if (leaderboardRefreshTimer !== undefined) {
    window.clearInterval(leaderboardRefreshTimer)
    leaderboardRefreshTimer = undefined
  }
  eventBus.off('sales-performance-target-updated', loadTargets)
})
</script>

<template>
  <div class="home-page p-3 overflow-hidden">
    <div class="home-layout gap-3 grid h-full min-h-0">
      <div class="flex flex-col gap-3 min-h-0">
        <HomePersonalCard class="home-hero shrink-0" />
        <HomeTargetCard
          class="flex-1 min-h-0"
          :targets="targets"
          :loading="targetLoading"
          :error="targetError"
          :can-read="canReadPerformance"
          :can-view-team="canViewTeamPerformance"
          :is-participant="targets?.isParticipant ?? false"
          @edit="openTargetEditor"
          @refresh="loadTargets"
        />
      </div>

      <div class="flex flex-col gap-3 min-h-0">
        <div class="home-hero shrink-0">
          <HomeBannerCarousel
            :items="banners"
            :loading="bannerLoading"
            :error="bannerError"
            @refresh="loadBanners"
          />
        </div>
        <HomeOrderCalendar class="home-calendar flex-1 min-h-0" />
      </div>

      <div class="home-ranking flex min-h-0">
        <HomeRankingCard
          class="flex-1 min-h-0"
          :leaderboard="leaderboard"
          :period="leaderboardPeriod"
          :loading="leaderboardLoading"
          :error="leaderboardError"
          :can-read="canReadPerformance"
          @update:period="leaderboardPeriod = $event"
          @refresh="loadLeaderboard"
        />
      </div>
    </div>

    <HomeTargetEditorModal
      v-model="targetEditorOpen"
      :targets="targets"
      @saved="onTargetSaved"
    />
  </div>
</template>

<style scoped>
/*
 * 固定视口驾驶舱：页面本身不滚动，桌面两/三列各自在卡片内部滚动。
 * 高度变量与版本日志页一致，扣掉固定头部、页签、工具栏和底部插槽。
 */
.home-page {
  --home-page-height: calc(100dvh - var(--g-slots-layout-top-height, 0px) - var(--g-header-actual-height, 0px) - var(--g-topbar-actual-height, 0px) - var(--g-main-container-padding-top, 0px) - var(--g-slots-layout-bottom-height, 0px) - var(--g-main-container-padding-bottom, 0px));

  height: var(--home-page-height);
}

/*
 * 个人信息卡与 Banner 共用同一高度，保证首行对齐。
 * 210px 配合个人信息卡内部间距收紧，把更多高度留给左侧业绩目标卡。
 */
.home-hero {
  height: 210px;
}

.home-calendar {
  min-height: 0;
}

/*
 * 保留二级侧边栏后，内容宽度比视口少约 220px。
 * 三列使用百分比而不是固定最大宽度，1280 视口下中间列仍能容纳 Banner。
 */
.home-layout {
  grid-template-columns: minmax(220px, 18%) minmax(0, 1fr) minmax(260px, 22%);
}

@media (width < 1280px) {
  .home-layout {
    grid-template-columns: minmax(200px, 280px) minmax(0, 1fr);
  }

  .home-ranking {
    display: none;
  }
}

@media (width <= 1023px) {
  .home-layout {
    display: flex;
    flex-direction: column;
    overflow-y: auto;
    overscroll-behavior: contain;
  }

  .home-layout > * {
    flex: none;
  }

  .home-calendar {
    flex: none;
    height: 620px;
  }
}
</style>
