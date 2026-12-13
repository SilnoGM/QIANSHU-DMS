<script setup lang="ts">
import type { CommunityPostDto } from '@/api/generated/types.gen'
import type { CommunityCategory } from '@/views/operations-report/personal-home/home.logic'
import { computed, nextTick, onBeforeUnmount, onMounted, ref, useTemplateRef } from 'vue'
import { getApiClientFailureMessage } from '@/api/errors'
import communityApi from '@/api/modules/community'
import QsPersonDisplay from '@/components/business/QsPersonDisplay/index.vue'
import HomeDeletePostModal from '@/views/operations-report/personal-home/components/HomeDeletePostModal.vue'
import {
  COMMUNITY_CATEGORY_LABELS,
  relativeTime,
} from '@/views/operations-report/personal-home/home.logic'

defineOptions({ name: 'HomeCommunityFeed' })

type Filter = 'ALL' | 'FEATURED' | CommunityCategory

const PAGE_SIZE = 10
const CATEGORY_TONES: Record<CommunityCategory, string> = {
  INDUSTRY_NEWS: 'cat-news',
  EXPERIENCE: 'cat-experience',
  TIPS: 'cat-tips',
  CHATTER: 'cat-chatter',
}
const FILTERS: Array<{ value: Filter, label: string }> = [
  { value: 'ALL', label: '全部' },
  { value: 'FEATURED', label: '精选帖子' },
  { value: 'INDUSTRY_NEWS', label: COMMUNITY_CATEGORY_LABELS.INDUSTRY_NEWS },
  { value: 'EXPERIENCE', label: COMMUNITY_CATEGORY_LABELS.EXPERIENCE },
  { value: 'TIPS', label: COMMUNITY_CATEGORY_LABELS.TIPS },
  { value: 'CHATTER', label: COMMUNITY_CATEGORY_LABELS.CHATTER },
]

const route = useRoute()
const router = useRouter()

function resolveInitialFilter(value: unknown): Filter {
  if (value === 'FEATURED') {
    return 'FEATURED'
  }
  if (typeof value === 'string' && Object.hasOwn(COMMUNITY_CATEGORY_LABELS, value)) {
    return value as CommunityCategory
  }
  return 'ALL'
}

const initialFilter = resolveInitialFilter(route.query.communityCategory)
const filter = ref<Filter>(initialFilter)
const page = ref(1)
const items = ref<CommunityPostDto[]>([])
const total = ref(0)
const loading = ref(false)
const loadingMore = ref(false)
const error = ref<string | null>(null)
const deleteTarget = ref<CommunityPostDto | null>(null)
const likingPostIds = ref<Set<string>>(new Set())
const feedRef = useTemplateRef<HTMLElement>('feedRef')
const SCROLL_STORAGE_KEY = 'community-feed-scroll'
let controller: AbortController | null = null

const hasMore = computed(() => items.value.length < total.value)

function categoryLabel(category: CommunityCategory): string {
  return COMMUNITY_CATEGORY_LABELS[category]
}

async function load(reset: boolean): Promise<void> {
  controller?.abort()
  const current = new AbortController()
  controller = current
  if (reset) {
    loading.value = true
    page.value = 1
  }
  else {
    loadingMore.value = true
  }
  error.value = null
  try {
    const response = await communityApi.list(
      {
        ...(filter.value === 'ALL'
          ? {}
          : filter.value === 'FEATURED'
            ? { featured: true }
            : { category: filter.value }),
        page: page.value,
        pageSize: PAGE_SIZE,
      },
      current.signal,
    )
    if (reset) {
      items.value = response.data.items
    }
    else {
      items.value = [...items.value, ...response.data.items]
    }
    total.value = response.data.total
  }
  catch (failure) {
    if (!current.signal.aborted) {
      error.value = getApiClientFailureMessage(failure, '社群帖子加载失败')
    }
  }
  finally {
    if (controller === current) {
      controller = null
      loading.value = false
      loadingMore.value = false
    }
  }
}

function changeFilter(next: Filter): void {
  if (filter.value === next) {
    return
  }
  filter.value = next
  sessionStorage.removeItem(SCROLL_STORAGE_KEY)
  if (feedRef.value) {
    feedRef.value.scrollTop = 0
  }
  void load(true)
}

function loadMore(): void {
  if (loadingMore.value || !hasMore.value) {
    return
  }
  page.value += 1
  void load(false)
}

function saveScroll(): void {
  if (feedRef.value) {
    sessionStorage.setItem(SCROLL_STORAGE_KEY, String(feedRef.value.scrollTop))
  }
}

function restoreScroll(): void {
  const raw = sessionStorage.getItem(SCROLL_STORAGE_KEY)
  if (raw !== null && feedRef.value) {
    const value = Number(raw)
    if (Number.isFinite(value)) {
      feedRef.value.scrollTop = value
    }
  }
}

function openCreate(): void {
  void router.push({ name: 'communityPostCreate' })
}

function onDeleted(postId: string): void {
  items.value = items.value.filter(post => post.id !== postId)
  total.value = Math.max(0, total.value - 1)
  deleteTarget.value = null
}

function openDetail(post: CommunityPostDto): void {
  saveScroll()
  void router.push({
    name: 'communityPostDetail',
    params: { id: post.id },
    query: {
      from: 'feed',
      ...(filter.value === 'ALL' ? {} : { category: filter.value }),
    },
  })
}

async function toggleLike(post: CommunityPostDto): Promise<void> {
  if (likingPostIds.value.has(post.id)) {
    return
  }
  const next = new Set(likingPostIds.value)
  next.add(post.id)
  likingPostIds.value = next
  try {
    const response = post.likedByMe
      ? await communityApi.unlike(post.id, new AbortController().signal)
      : await communityApi.like(post.id, new AbortController().signal)
    post.likedByMe = response.data.liked
    post.likeCount = response.data.likeCount
  }
  catch {
    // 点赞失败保留原状态，不打断阅读。
  }
  finally {
    const remaining = new Set(likingPostIds.value)
    remaining.delete(post.id)
    likingPostIds.value = remaining
  }
}

onMounted(() => {
  void load(true).then(() => nextTick(() => restoreScroll()))
})
onBeforeUnmount(() => {
  controller?.abort()
  saveScroll()
})
</script>

<template>
  <section class="home-card home-community" aria-label="社群帖子">
    <header class="home-card-head">
      <div class="home-card-head-left">
        <h2 class="home-card-title">
          社群帖子
        </h2>
        <span class="home-card-sub">最新分享</span>
      </div>
      <button type="button" class="home-text-btn" @click="openCreate">
        发布帖子
      </button>
    </header>

    <div class="home-community-tabs" role="tablist" aria-label="贴文分类">
      <button
        v-for="entry in FILTERS"
        :key="entry.value"
        type="button"
        role="tab"
        class="home-community-tab"
        :class="{ active: filter === entry.value }"
        :aria-selected="filter === entry.value"
        @click="changeFilter(entry.value)"
      >
        <FaTextShiny v-if="entry.value === 'FEATURED'" class="home-featured-tab-label">
          {{ entry.label }}
        </FaTextShiny>
        <template v-else>
          {{ entry.label }}
        </template>
      </button>
    </div>

    <div v-if="loading" class="home-feed" aria-busy="true">
      <div v-for="index in 4" :key="index" class="home-post home-post-skeleton">
        <div class="home-post-head">
          <span class="home-post-avatar" />
          <div class="flex flex-col gap-1.5">
            <span class="home-skeleton-line w-24" />
            <span class="home-skeleton-line w-16" />
          </div>
        </div>
        <span class="home-skeleton-line mt-3 w-48" />
        <span class="home-skeleton-line mt-2 w-full" />
      </div>
    </div>

    <div v-else-if="error" class="home-empty">
      <FaIcon name="i-lucide:circle-alert" class="size-6" aria-hidden="true" />
      <p>{{ error }}</p>
      <button type="button" class="home-text-btn" @click="load(true)">
        重试
      </button>
    </div>

    <div v-else-if="items.length === 0" class="home-empty">
      <FaIcon name="i-lucide:message-square" class="size-6" aria-hidden="true" />
      <p>{{ filter === 'FEATURED' ? '还没有精选帖子' : '这个分类还没有贴文' }}<br>发布第一条分享吧</p>
    </div>

    <div v-else ref="feedRef" class="home-feed" @scroll.passive="saveScroll">
      <article v-for="post in items" :key="post.id" class="home-post">
        <div class="home-post-head">
          <QsPersonDisplay
            :display-name="post.author.displayName"
            :avatar-url="post.author.avatarUrl"
            size="sm"
          />
          <div class="home-post-meta">
            <div class="home-post-author-row">
              <span class="home-post-time">{{ relativeTime(post.publishedAt) }}</span>
              <span v-if="post.isOwn" class="home-post-own">我的</span>
            </div>
          </div>
          <button
            v-if="post.isOwn"
            type="button"
            class="home-post-delete"
            aria-label="删除贴文"
            @click="deleteTarget = post"
          >
            <FaIcon name="i-lucide:trash-2" class="size-3.5" aria-hidden="true" />
          </button>
        </div>
        <h3 class="home-post-title" :class="{ 'is-featured': post.isFeatured }">
          <template v-if="post.isFeatured">
            <span class="home-featured-tag">
              <FaTextShiny class="home-featured-shiny">精选</FaTextShiny>
            </span>
            <FaTextShiny class="home-featured-title">
              {{ post.title }}
            </FaTextShiny>
          </template>
          <template v-else>
            {{ post.title }}
          </template>
        </h3>
        <p class="home-post-content">
          {{ post.content }}
        </p>
        <div class="home-post-foot">
          <span class="home-category-tag" :class="CATEGORY_TONES[post.category]">
            {{ categoryLabel(post.category) }}
          </span>
          <div class="home-post-actions">
            <button
              type="button"
              class="home-post-like"
              :class="{ active: post.likedByMe }"
              :disabled="likingPostIds.has(post.id)"
              :aria-pressed="post.likedByMe"
              :aria-label="`${post.likedByMe ? '取消点赞' : '点赞'} ${post.title}`"
              @click="toggleLike(post)"
            >
              <FaIcon name="i-lucide:heart" class="size-3.5" aria-hidden="true" />
              {{ post.likeCount }}
            </button>
            <span class="home-post-count" :aria-label="`${post.commentCount} 条评论`">
              <FaIcon name="i-lucide:message-circle" class="size-3.5" aria-hidden="true" />
              {{ post.commentCount }}
            </span>
            <button type="button" class="home-text-btn" @click="openDetail(post)">
              查看详情
            </button>
          </div>
        </div>
      </article>

      <button
        v-if="hasMore"
        type="button"
        class="home-feed-more"
        :disabled="loadingMore"
        @click="loadMore"
      >
        {{ loadingMore ? '加载中…' : '加载更多贴文' }}
      </button>
    </div>

    <HomeDeletePostModal
      :model-value="deleteTarget !== null"
      :post="deleteTarget"
      @update:model-value="value => { if (!value) deleteTarget = null }"
      @deleted="onDeleted"
    />
  </section>
</template>

<style scoped>
.home-card {
  display: flex;
  flex-direction: column;
  min-height: 0;
  overflow: hidden;
  background: var(--home-card);
  border: 1px solid var(--home-border);
  border-radius: 16px;
  box-shadow: var(--home-shadow);
}

.home-card-head {
  display: flex;
  flex: 0 0 auto;
  gap: 10px;
  align-items: center;
  justify-content: space-between;
  min-height: 50px;
  padding: 0 20px;
  border-bottom: 1px solid color-mix(in oklab, var(--home-border) 78%, transparent);
}

.home-card-head-left {
  display: flex;
  gap: 8px;
  align-items: center;
  min-width: 0;
}

.home-card-title {
  margin: 0;
  font-size: 15px;
  font-weight: 650;
  letter-spacing: 0.1px;
  white-space: nowrap;
}

.home-card-sub {
  overflow: hidden;
  text-overflow: ellipsis;
  font-size: 12px;
  color: var(--home-muted);
  white-space: nowrap;
}

.home-community-tabs {
  display: flex;
  flex: 0 0 auto;
  gap: 4px;
  align-items: center;
  padding: 6px 20px 10px;
  overflow-x: auto;
  scrollbar-width: none;
  border-bottom: 1px solid color-mix(in oklab, var(--home-border) 78%, transparent);
}
.home-community-tabs::-webkit-scrollbar { display: none; }

.home-community-tab {
  height: 30px;
  padding: 0 9px;
  font-size: 12.5px;
  font-weight: 600;
  color: var(--home-muted);
  white-space: nowrap;
  background: transparent;
  border: 1px solid transparent;
  border-radius: 7px;
}

.home-community-tab:hover {
  color: var(--home-text);
  background: color-mix(in oklab, var(--home-muted) 8%, transparent);
}

.home-community-tab.active {
  color: var(--home-primary);
  background: var(--home-primary-soft);
  border-color: color-mix(in oklab, var(--home-primary) 18%, transparent);
}

.home-featured-tab-label {
  font-weight: 700;
  color: var(--home-amber);
}

.home-feed {
  flex: 1 1 auto;
  min-height: 0;
  padding: 4px 18px 12px;
  overflow-y: auto;
  overscroll-behavior: contain;
  scrollbar-color: var(--home-border) transparent;
  scrollbar-width: thin;
}

.home-post {
  padding: 11px 2px 10px;
  border-bottom: 1px solid color-mix(in oklab, var(--home-border) 70%, transparent);
}
.home-post:last-of-type { border-bottom: 0; }

.home-post-head {
  display: flex;
  gap: 8px;
  align-items: center;
}

.home-post-meta {
  flex: 1 1 auto;
  min-width: 0;
}

.home-post-author-row {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
  align-items: center;
}

.home-post-time {
  font-size: 12px;
  color: var(--home-muted);
}

.home-post-own {
  display: inline-flex;
  align-items: center;
  height: 19px;
  padding: 0 5px;
  font-size: 12px;
  font-weight: 700;
  color: var(--home-primary);
  background: var(--home-primary-soft);
  border-radius: 4px;
}

.home-post-delete {
  display: grid;
  flex: 0 0 auto;
  place-items: center;
  width: 28px;
  height: 28px;
  color: var(--home-muted);
  background: transparent;
  border: 0;
  border-radius: 6px;
}

.home-post-delete:hover {
  color: var(--home-rose);
  background: var(--home-rose-soft);
}

.home-post-title {
  margin: 7px 0 0;
  font-size: 14.5px;
  font-weight: 650;
  line-height: 1.45;
  letter-spacing: 0.05px;
}

.home-post-title.is-featured {
  display: flex;
  flex-wrap: wrap;
  gap: 6px;
  align-items: center;
}

.home-featured-tag {
  display: inline-flex;
  align-items: center;
  padding: 1px 6px;
  font-size: 11px;
  font-weight: 700;
  color: var(--home-amber);
  background: var(--home-amber-soft);
  border-radius: 4px;
}

.home-featured-title {
  min-width: 0;
  max-width: 100%;
  color: var(--home-amber);
}

.home-post-content {
  display: -webkit-box;
  margin: 4px 0 0;
  overflow: hidden;
  -webkit-line-clamp: 2;
  font-size: 14px;
  line-height: 1.65;
  color: var(--home-muted);
  white-space: pre-line;
  -webkit-box-orient: vertical;
}

.home-post-foot {
  display: flex;
  gap: 8px;
  align-items: center;
  justify-content: space-between;
  margin-top: 6px;
}

.home-post-actions {
  display: inline-flex;
  gap: 8px;
  align-items: center;
}

.home-post-like,
.home-post-count {
  display: inline-flex;
  gap: 3px;
  align-items: center;
  min-height: 24px;
  padding: 0 2px;
  font-size: 12px;
  font-variant-numeric: tabular-nums;
  color: var(--home-muted);
  background: transparent;
  border: 0;
}

.home-post-like {
  cursor: pointer;
}

.home-post-like:hover,
.home-post-like.active {
  color: var(--home-primary);
}

.home-post-like:disabled {
  cursor: default;
  opacity: 0.6;
}

.home-category-tag {
  display: inline-flex;
  align-items: center;
  height: 21px;
  padding: 0 6px;
  font-size: 12px;
  font-weight: 650;
  color: var(--tone-fg, var(--home-muted));
  background: var(--tone-bg, color-mix(in oklab, var(--home-muted) 8%, transparent));
  border-radius: 5px;
}

.cat-news {
  --tone-bg: var(--home-violet-soft);
  --tone-fg: var(--home-violet);
}

.cat-experience {
  --tone-bg: var(--home-primary-soft);
  --tone-fg: var(--home-primary);
}

.cat-tips {
  --tone-bg: var(--home-blue-soft);
  --tone-fg: var(--home-blue);
}

.cat-chatter {
  --tone-bg: var(--home-rose-soft);
  --tone-fg: var(--home-rose);
}

.home-text-btn {
  display: inline-flex;
  align-items: center;
  min-height: 24px;
  padding: 0 2px;
  font-size: 12.5px;
  font-weight: 600;
  color: var(--home-primary);
  background: transparent;
  border: 0;
}
.home-text-btn:hover { text-decoration: underline; }

.home-feed-more {
  width: 100%;
  height: 32px;
  margin-top: 8px;
  font-size: 13px;
  font-weight: 600;
  color: var(--home-muted);
  background: transparent;
  border: 1px dashed var(--home-border);
  border-radius: 8px;
}

.home-feed-more:hover {
  color: var(--home-text);
  background: color-mix(in oklab, var(--home-muted) 6%, transparent);
}

.home-empty {
  display: flex;
  flex: 1 1 auto;
  flex-direction: column;
  gap: 7px;
  align-items: center;
  justify-content: center;
  min-height: 120px;
  padding: 18px;
  color: var(--home-muted);
  text-align: center;
}

.home-empty p {
  margin: 0;
  font-size: 12.5px;
  line-height: 1.6;
}
.home-post-skeleton { pointer-events: none; }

.home-post-skeleton .home-post-avatar {
  flex: 0 0 auto;
  width: 24px;
  height: 24px;
  background: var(--home-primary-soft);
  border-radius: 999px;
}

.home-skeleton-line {
  display: block;
  height: 8px;
  background: color-mix(in oklab, var(--home-muted) 16%, transparent);
  border-radius: 4px;
}
.home-skeleton-line.w-16 { width: 64px; }
.home-skeleton-line.w-24 { width: 96px; }
.home-skeleton-line.w-48 { width: 192px; }
.home-skeleton-line.w-full { width: 100%; }
</style>
