<script setup lang="ts">
import type {
  CommunityAdminPostDto,
  CommunityCommentDto,
  CommunityPostDto,
  CommunityPostNeighborsDto,
} from '@/api/generated/types.gen'
import type { CommunityCategory } from '@/views/operations-report/personal-home/home.logic'
import { computed, nextTick, onBeforeUnmount, ref, watch } from 'vue'
import { getApiClientFailureMessage } from '@/api/errors'
import communityApi from '@/api/modules/community'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import QsPersonDisplay from '@/components/business/QsPersonDisplay/index.vue'
import HomeDeletePostModal from '@/views/operations-report/personal-home/components/HomeDeletePostModal.vue'
import HomePostEditorModal from '@/views/operations-report/personal-home/components/HomePostEditorModal.vue'
import {
  COMMUNITY_CATEGORY_LABELS,
} from '@/views/operations-report/personal-home/home.logic'
import CommunityCommentItem from './components/CommunityCommentItem.vue'
import { isCommunityPostNotFoundFailure } from './post-detail.logic'

defineOptions({ name: 'CommunityPostDetail' })

const route = useRoute()
const router = useRouter()
const { auth } = useAppAuth()
const { setCustomTitle } = useAppPage()
const toast = useQsToast()

const canManage = computed(() => auth('community:manage'))
const post = ref<CommunityPostDto | CommunityAdminPostDto | null>(null)
const loading = ref(false)
const error = ref<string | null>(null)
const editOpen = ref(false)
const deleteOpen = ref(false)
const commentDeleteOpen = ref(false)
const commentDeleteTarget = ref<CommunityCommentDto | null>(null)
const deletingComment = ref(false)
const liking = ref(false)
const commentText = ref('')
const submittingComment = ref(false)
const replyTarget = ref<CommunityCommentDto | null>(null)
const comments = ref<CommunityCommentDto[]>([])
const commentsLoading = ref(false)
const commentsLoadingMore = ref(false)
const commentPage = ref(1)
const commentRootTotal = ref(0)
const commentTotal = ref(0)
const commentSort = ref<'time' | 'hot'>('time')
const related = ref<CommunityPostDto[]>([])
const neighbors = ref<CommunityPostNeighborsDto>({ previous: null, next: null })
const postCardRef = ref<HTMLElement | null>(null)
const relatedCardRef = ref<HTMLElement | null>(null)
const commentsMaxHeight = ref(0)
let controller: AbortController | null = null
let commentsController: AbortController | null = null
let leftColumnObserver: ResizeObserver | null = null
const COMMENT_PAGE_SIZE = 20

const CATEGORY_TONES: Record<CommunityCategory, string> = {
  INDUSTRY_NEWS: 'tone-news',
  EXPERIENCE: 'tone-experience',
  TIPS: 'tone-tips',
  CHATTER: 'tone-chatter',
}

const postId = computed(() => String(route.params.id))
const status = computed<'PUBLISHED' | 'HIDDEN' | 'DELETED'>(() => {
  if (post.value !== null && 'status' in post.value) {
    return post.value.status
  }
  return 'PUBLISHED'
})
const isPublished = computed(() => status.value === 'PUBLISHED')
const categoryLabel = computed(() =>
  post.value === null ? '' : COMMUNITY_CATEGORY_LABELS[post.value.category],
)
const categoryTone = computed(() =>
  post.value === null ? 'tone-experience' : CATEGORY_TONES[post.value.category],
)
const publishedAtText = computed(() => {
  if (post.value === null) {
    return ''
  }
  return new Date(post.value.publishedAt).toLocaleString('zh-CN', {
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
    hour12: false,
  })
})
const commentDisplayCount = computed(() => commentTotal.value || post.value?.commentCount || 0)
const edited = computed(() => post.value?.editedAt != null)
const hasMoreComments = computed(() => commentPage.value * COMMENT_PAGE_SIZE < commentRootTotal.value)

function isNotFound(failure: unknown): boolean {
  return isCommunityPostNotFoundFailure(failure)
}

function setPost(next: CommunityPostDto | CommunityAdminPostDto): void {
  post.value = next
  setCustomTitle(next.title)
}

async function load(): Promise<void> {
  controller?.abort()
  const current = new AbortController()
  controller = current
  loading.value = true
  error.value = null
  comments.value = []
  related.value = []
  neighbors.value = { previous: null, next: null }
  commentPage.value = 1
  commentSort.value = 'time'
  try {
    let next: CommunityPostDto | CommunityAdminPostDto
    try {
      next = (await communityApi.get(postId.value, current.signal)).data
    }
    catch (failure) {
      if (!canManage.value || !isNotFound(failure)) {
        throw failure
      }
      next = (await communityApi.getManaged(postId.value, current.signal)).data
    }
    if (current.signal.aborted) {
      return
    }
    setPost(next)
    if (('status' in next ? next.status : 'PUBLISHED') === 'PUBLISHED') {
      void communityApi.recordView(postId.value, new AbortController().signal)
        .then((response) => {
          if (post.value?.id === postId.value) {
            post.value.viewCount = response.data.viewCount
          }
        })
        .catch(() => undefined)
      await Promise.all([
        loadComments(true),
        loadRelated(),
        loadNeighbors(),
      ])
    }
  }
  catch (failure) {
    if (!current.signal.aborted) {
      post.value = null
      error.value = isNotFound(failure) ? '贴文不存在或已被隐藏' : getApiClientFailureMessage(failure, '贴文加载失败')
    }
  }
  finally {
    if (controller === current) {
      controller = null
      loading.value = false
      void nextTick(() => {
        if (!current.signal.aborted) {
          observeLeftColumn()
        }
      })
    }
  }
}

/**
 * 评论区最大高度跟随左列（贴文 + 同类推荐）的实际高度。
 * 两列在窄屏会上下排列，此时由 CSS 取消 max-height。
 */
function measureLeftColumn(): void {
  const article = postCardRef.value
  if (article === null) {
    commentsMaxHeight.value = 0
    return
  }
  const articleRect = article.getBoundingClientRect()
  const relatedRect = relatedCardRef.value?.getBoundingClientRect()
  commentsMaxHeight.value = Math.round(
    relatedRect === undefined ? articleRect.height : relatedRect.bottom - articleRect.top,
  )
}

function observeLeftColumn(): void {
  leftColumnObserver?.disconnect()
  leftColumnObserver = null
  const article = postCardRef.value
  if (article === null) {
    commentsMaxHeight.value = 0
    return
  }
  if (typeof ResizeObserver === 'undefined') {
    measureLeftColumn()
    return
  }
  leftColumnObserver = new ResizeObserver(() => measureLeftColumn())
  leftColumnObserver.observe(article)
  if (relatedCardRef.value !== null) {
    leftColumnObserver.observe(relatedCardRef.value)
  }
  measureLeftColumn()
}

async function loadComments(reset: boolean): Promise<void> {
  commentsController?.abort()
  const current = new AbortController()
  commentsController = current
  if (reset) {
    commentsLoading.value = true
    commentPage.value = 1
  }
  else {
    commentsLoadingMore.value = true
  }
  try {
    const response = await communityApi.comments(
      postId.value,
      commentPage.value,
      COMMENT_PAGE_SIZE,
      commentSort.value,
      current.signal,
    )
    if (current.signal.aborted) {
      return
    }
    comments.value = reset ? response.data.items : [...comments.value, ...response.data.items]
    commentRootTotal.value = response.data.rootTotal
    commentTotal.value = response.data.total
    if (post.value !== null) {
      post.value.commentCount = response.data.total
    }
  }
  catch (failure) {
    if (!current.signal.aborted) {
      toast.error(getApiClientFailureMessage(failure, '评论加载失败'))
    }
  }
  finally {
    if (commentsController === current) {
      commentsController = null
      commentsLoading.value = false
      commentsLoadingMore.value = false
    }
  }
}

async function loadRelated(): Promise<void> {
  try {
    related.value = (await communityApi.related(postId.value, new AbortController().signal)).data.items
  }
  catch {
    related.value = []
  }
}

async function loadNeighbors(): Promise<void> {
  const category = typeof route.query.category === 'string' ? route.query.category as CommunityCategory : undefined
  try {
    neighbors.value = (await communityApi.neighbors(postId.value, category, new AbortController().signal)).data
  }
  catch {
    neighbors.value = { previous: null, next: null }
  }
}

function loadMoreComments(): void {
  if (commentsLoadingMore.value || !hasMoreComments.value) {
    return
  }
  commentPage.value += 1
  void loadComments(false)
}

function changeCommentSort(next: 'time' | 'hot'): void {
  if (commentSort.value === next) {
    return
  }
  commentSort.value = next
  commentPage.value = 1
  void loadComments(true)
}

async function toggleLike(): Promise<void> {
  if (post.value === null || liking.value || !isPublished.value) {
    return
  }
  liking.value = true
  try {
    const response = post.value.likedByMe
      ? await communityApi.unlike(postId.value, new AbortController().signal)
      : await communityApi.like(postId.value, new AbortController().signal)
    post.value.likedByMe = response.data.liked
    post.value.likeCount = response.data.likeCount
  }
  catch (failure) {
    toast.error(getApiClientFailureMessage(failure, '点赞失败'))
  }
  finally {
    liking.value = false
  }
}

function replyTo(comment: CommunityCommentDto): void {
  replyTarget.value = comment
}

function cancelReply(): void {
  replyTarget.value = null
}

async function submitComment(): Promise<void> {
  const content = commentText.value.trim()
  if (content === '' || submittingComment.value || post.value === null) {
    return
  }
  submittingComment.value = true
  try {
    await communityApi.createComment(
      postId.value,
      {
        content,
        ...(replyTarget.value === null ? {} : { parentCommentId: replyTarget.value.id }),
      },
      new AbortController().signal,
    )
    commentText.value = ''
    replyTarget.value = null
    await loadComments(true)
    toast.success('评论已发布')
  }
  catch (failure) {
    toast.error(getApiClientFailureMessage(failure, '评论发布失败'))
  }
  finally {
    submittingComment.value = false
  }
}

function requestDeleteComment(comment: CommunityCommentDto): void {
  commentDeleteTarget.value = comment
  commentDeleteOpen.value = true
}

async function confirmDeleteComment(): Promise<void> {
  const target = commentDeleteTarget.value
  if (target === null || deletingComment.value) {
    return
  }
  deletingComment.value = true
  try {
    if (target.isOwn) {
      await communityApi.deleteComment(target.id, new AbortController().signal)
    }
    else {
      await communityApi.deleteManagedComment(target.id, new AbortController().signal)
    }
    commentDeleteOpen.value = false
    commentDeleteTarget.value = null
    await loadComments(true)
    toast.success('评论已删除')
  }
  catch (failure) {
    toast.error(getApiClientFailureMessage(failure, '评论删除失败'))
  }
  finally {
    deletingComment.value = false
  }
}

function onEdited(updated: CommunityPostDto): void {
  editOpen.value = false
  setPost(updated)
  toast.success('贴文已更新')
}

function onDeleted(): void {
  deleteOpen.value = false
  toast.success('贴文已删除')
  goBack()
}

async function toggleVisibility(): Promise<void> {
  if (post.value === null) {
    return
  }
  const next = status.value === 'PUBLISHED' ? 'HIDDEN' : 'PUBLISHED'
  try {
    await communityApi.updateStatus(postId.value, next, new AbortController().signal)
    toast.success(next === 'HIDDEN' ? '贴文已隐藏' : '贴文已恢复')
    await load()
  }
  catch (failure) {
    toast.error(getApiClientFailureMessage(failure, '状态更新失败'))
  }
}

async function copyLink(): Promise<void> {
  try {
    await navigator.clipboard.writeText(window.location.href)
    toast.success('链接已复制')
  }
  catch {
    toast.error('复制失败，请手动复制地址栏链接')
  }
}

function goBack(): void {
  const category = typeof route.query.category === 'string' ? route.query.category : undefined
  void router.push({
    path: '/',
    query: category === undefined ? undefined : { communityCategory: category },
  })
}

function openPost(id: string): void {
  void router.push({
    name: 'communityPostDetail',
    params: { id },
    query: route.query,
  })
}

watch(() => route.params.id, () => {
  void load()
}, { immediate: true })

onBeforeUnmount(() => {
  controller?.abort()
  commentsController?.abort()
  leftColumnObserver?.disconnect()
})
</script>

<template>
  <div class="community-detail-page">
    <div class="detail-shell">
      <section v-if="loading" class="detail-skeleton" aria-busy="true" aria-label="贴文加载中">
        <div class="skeleton-grid">
          <div class="skeleton-card">
            <div class="skeleton-author">
              <span class="skeleton skeleton-avatar" />
              <span class="skeleton skeleton-name" />
            </div>
            <span class="skeleton skeleton-title" />
            <span class="skeleton skeleton-line" />
            <span class="skeleton skeleton-line" />
            <span class="skeleton skeleton-line skeleton-line-short" />
          </div>
          <div class="skeleton skeleton-side" />
        </div>
      </section>

      <section v-else-if="error" class="state-card" role="alert">
        <span class="state-icon">
          <FaIcon name="i-lucide:circle-alert" class="size-5" aria-hidden="true" />
        </span>
        <h1 class="state-title">
          无法打开贴文
        </h1>
        <p class="state-message">
          {{ error }}
        </p>
        <FaButton type="button" variant="outline" size="sm" @click="load">
          重新加载
        </FaButton>
      </section>

      <template v-else-if="post">
        <div v-if="status !== 'PUBLISHED'" class="status-banner">
          <span class="status-banner-dot" aria-hidden="true" />
          {{ status === 'HIDDEN' ? '该贴文已被隐藏，仅管理员可见' : '该贴文已删除，仅管理员可见' }}
        </div>

        <div class="detail-grid">
          <article ref="postCardRef" class="post-card" :class="categoryTone">
            <div class="post-accent" aria-hidden="true" />
            <div class="post-card-inner">
              <header class="post-header">
                <div class="post-title-row">
                  <h1 class="post-title">
                    {{ post.title }}
                  </h1>
                  <div v-if="(isPublished && post.isOwn) || canManage" class="post-title-actions">
                    <button
                      v-if="isPublished && post.isOwn"
                      type="button"
                      class="icon-action"
                      aria-label="编辑贴文"
                      title="编辑贴文"
                      @click="editOpen = true"
                    >
                      <FaIcon name="i-lucide:pencil" class="size-4" aria-hidden="true" />
                    </button>
                    <button
                      v-if="isPublished && post.isOwn"
                      type="button"
                      class="icon-action is-danger"
                      aria-label="删除贴文"
                      title="删除贴文"
                      @click="deleteOpen = true"
                    >
                      <FaIcon name="i-lucide:trash-2" class="size-4" aria-hidden="true" />
                    </button>
                    <button
                      v-if="isPublished && canManage"
                      type="button"
                      class="icon-action"
                      aria-label="隐藏贴文"
                      title="隐藏贴文"
                      @click="toggleVisibility"
                    >
                      <FaIcon name="i-lucide:eye-off" class="size-4" aria-hidden="true" />
                    </button>
                    <button
                      v-else-if="!isPublished && canManage"
                      type="button"
                      class="icon-action"
                      aria-label="恢复贴文"
                      title="恢复贴文"
                      @click="toggleVisibility"
                    >
                      <FaIcon name="i-lucide:eye" class="size-4" aria-hidden="true" />
                    </button>
                  </div>
                </div>
                <div class="post-meta-row">
                  <div class="post-author-line">
                    <QsPersonDisplay
                      :display-name="post.author.displayName"
                      :avatar-url="post.author.avatarUrl"
                      size="md"
                    />
                    <span class="post-time">
                      发布于：{{ publishedAtText }}
                      <template v-if="edited"> · 已编辑</template>
                    </span>
                  </div>
                  <div class="post-badges">
                    <span v-if="post.isOwn" class="mine-badge">我的</span>
                    <span class="category-pill">
                      <span class="category-pill-dot" aria-hidden="true" />
                      {{ categoryLabel }}
                    </span>
                  </div>
                </div>
              </header>

              <div class="post-content">
                {{ post.content }}
              </div>

              <footer class="post-footer">
                <div class="post-stats">
                  <span class="post-stat">
                    <FaIcon name="i-lucide:eye" class="size-4" aria-hidden="true" />
                    {{ post.viewCount }} 阅读
                  </span>
                  <span class="post-stat">
                    <FaIcon name="i-lucide:message-circle" class="size-4" aria-hidden="true" />
                    {{ commentDisplayCount }} 评论
                  </span>
                </div>
                <div class="post-engagement">
                  <button
                    type="button"
                    class="share-button"
                    aria-label="分享贴文"
                    title="分享贴文"
                    @click="copyLink"
                  >
                    <FaIcon name="i-lucide:share-2" class="size-4" aria-hidden="true" />
                    <span>分享</span>
                  </button>
                  <button
                    type="button"
                    class="like-button"
                    :class="{ active: post.likedByMe }"
                    :disabled="liking || !isPublished"
                    :aria-pressed="post.likedByMe"
                    :aria-label="`${post.likedByMe ? '取消点赞' : '点赞'} ${post.title}`"
                    @click="toggleLike"
                  >
                    <FaIcon name="i-lucide:heart" class="size-4" aria-hidden="true" />
                    <span>{{ post.likedByMe ? '已赞' : '点赞' }}</span>
                    <span class="like-count">{{ post.likeCount }}</span>
                  </button>
                </div>
              </footer>
            </div>
          </article>

          <section
            v-if="isPublished"
            class="comments-card"
            aria-label="评论区"
            :style="{ '--comments-max-height': commentsMaxHeight > 0 ? `${commentsMaxHeight}px` : 'none' }"
          >
            <div class="comments-header">
              <h2 class="section-title">
                评论
                <span class="count-pill">{{ commentDisplayCount }}</span>
              </h2>
              <div class="comment-sort" role="group" aria-label="评论排序">
                <button
                  type="button"
                  class="comment-sort-button"
                  :class="{ active: commentSort === 'time' }"
                  :aria-pressed="commentSort === 'time'"
                  @click="changeCommentSort('time')"
                >
                  按时间
                </button>
                <button
                  type="button"
                  class="comment-sort-button"
                  :class="{ active: commentSort === 'hot' }"
                  :aria-pressed="commentSort === 'hot'"
                  title="按热度排序（讨论回复量）"
                  @click="changeCommentSort('hot')"
                >
                  按热度
                </button>
              </div>
            </div>

            <div class="comment-composer" :class="{ 'is-replying': replyTarget !== null }">
              <div v-if="replyTarget" class="reply-context">
                <span>正在回复 <strong>@{{ replyTarget.author.displayName }}</strong></span>
                <button type="button" class="reply-cancel" @click="cancelReply">
                  取消
                </button>
              </div>
              <FaTextarea
                v-model="commentText"
                :rows="3"
                maxlength="1000"
                :placeholder="replyTarget ? `回复 @${replyTarget.author.displayName}` : '写下你的评论…'"
                :disabled="submittingComment"
              />
              <div class="composer-footer">
                <span class="composer-count">{{ [...commentText].length }} / 1000</span>
                <FaButton type="button" size="sm" :loading="submittingComment" :disabled="commentText.trim() === ''" @click="submitComment">
                  发布评论
                </FaButton>
              </div>
            </div>

            <div class="comments-scroll">
              <div v-if="commentsLoading" class="comments-state">
                评论加载中…
              </div>
              <div v-else-if="comments.length === 0" class="comments-empty">
                <span class="comments-empty-icon">
                  <FaIcon name="i-lucide:message-circle" class="size-5" aria-hidden="true" />
                </span>
                <div>
                  <p class="comments-empty-title">
                    还没有评论
                  </p>
                  <p class="comments-empty-text">
                    成为第一个参与讨论的人
                  </p>
                </div>
              </div>
              <div v-else class="comment-list">
                <div v-for="comment in comments" :key="comment.id" class="comment-thread">
                  <CommunityCommentItem
                    :comment="comment"
                    :can-manage="canManage"
                    @reply="replyTo"
                    @delete="requestDeleteComment"
                  />
                </div>
                <button
                  v-if="hasMoreComments"
                  type="button"
                  class="load-more"
                  :disabled="commentsLoadingMore"
                  @click="loadMoreComments"
                >
                  <FaIcon name="i-lucide:chevron-down" class="size-4" aria-hidden="true" />
                  {{ commentsLoadingMore ? '加载中…' : '查看更多评论' }}
                </button>
              </div>
            </div>
          </section>

          <section v-if="isPublished" ref="relatedCardRef" class="related-card" aria-label="同类贴文推荐">
            <div class="related-header">
              <div>
                <h2 class="section-title">
                  同类贴文推荐
                </h2>
                <p class="section-subtitle">
                  同一分类下的其他分享
                </p>
              </div>
              <span v-if="related.length > 0" class="related-count">{{ related.length }}</span>
            </div>
            <div v-if="related.length > 0" class="related-grid">
              <button
                v-for="item in related"
                :key="item.id"
                type="button"
                class="related-item"
                @click="openPost(item.id)"
              >
                <span class="related-title">{{ item.title }}</span>
                <span class="related-meta">
                  {{ COMMUNITY_CATEGORY_LABELS[item.category] }} · {{ item.likeCount }} 赞 · {{ item.commentCount }} 评论
                </span>
              </button>
            </div>
            <p v-else class="related-empty">
              暂时没有同分类贴文
            </p>

            <div v-if="neighbors.previous || neighbors.next" class="related-neighbors">
              <button
                type="button"
                class="neighbor-item"
                :disabled="!neighbors.previous"
                @click="neighbors.previous && openPost(neighbors.previous.id)"
              >
                <span class="neighbor-label">
                  <FaIcon name="i-lucide:chevron-left" class="size-3.5" aria-hidden="true" />
                  上一篇
                </span>
                <span class="neighbor-title">{{ neighbors.previous?.title ?? '没有了' }}</span>
              </button>
              <button
                type="button"
                class="neighbor-item"
                :disabled="!neighbors.next"
                @click="neighbors.next && openPost(neighbors.next.id)"
              >
                <span class="neighbor-label">
                  下一篇
                  <FaIcon name="i-lucide:chevron-right" class="size-3.5" aria-hidden="true" />
                </span>
                <span class="neighbor-title">{{ neighbors.next?.title ?? '没有了' }}</span>
              </button>
            </div>
          </section>
        </div>
      </template>
    </div>

    <HomePostEditorModal v-model="editOpen" :post="post" @saved="onEdited" />
    <HomeDeletePostModal v-model="deleteOpen" :post="post" @deleted="onDeleted" />
    <QsGenericModal
      v-model="commentDeleteOpen"
      title="删除评论"
      size="sm"
      :submitting="deletingComment"
    >
      <p class="text-sm text-muted-foreground m-0">
        删除后，该评论下的全部回复也会一并删除，且无法恢复。
      </p>
      <template #footer>
        <div class="flex gap-2 w-full items-center justify-end">
          <FaButton type="button" variant="outline" :disabled="deletingComment" @click="commentDeleteOpen = false">
            取消
          </FaButton>
          <FaButton type="button" variant="destructive" :loading="deletingComment" @click="confirmDeleteComment">
            确认删除
          </FaButton>
        </div>
      </template>
    </QsGenericModal>
  </div>
</template>

<style scoped>
.community-detail-page {
  min-height: 100%;
  padding: 12px;
  background: radial-gradient(900px 320px at 50% -80px, color-mix(in oklab, oklch(var(--primary)) 6%, transparent), transparent 70%);
}

.detail-shell {
  --detail-card: oklch(var(--card));
  --detail-text: oklch(var(--foreground));
  --detail-muted: oklch(var(--muted-foreground));
  --detail-border: oklch(var(--border));
  --detail-primary: oklch(var(--primary));
  --detail-shadow: 0 1px 2px rgb(18 32 24 / 4%), 0 16px 40px rgb(18 32 24 / 5%);

  width: 100%;
}

.tone-news {
  --tone: #7c3aed;
  --tone-soft: #f3eefe;
  --tone-border: #ddd0fb;
}

.tone-experience {
  --tone: var(--detail-primary);
  --tone-soft: color-mix(in oklab, var(--detail-primary) 10%, var(--detail-card));
  --tone-border: color-mix(in oklab, var(--detail-primary) 24%, var(--detail-card));
}

.tone-tips {
  --tone: #0369a1;
  --tone-soft: #e8f4fb;
  --tone-border: #c8e5f5;
}

.tone-chatter {
  --tone: #be123c;
  --tone-soft: #fdecef;
  --tone-border: #f6cdd6;
}

:global(.dark) .detail-shell {
  --detail-shadow: 0 1px 2px rgb(0 0 0 / 20%), 0 18px 44px rgb(0 0 0 / 24%);
}

:global(.dark) .tone-news {
  --tone: #c4b5fd;
  --tone-soft: color-mix(in oklab, #a78bfa 16%, var(--detail-card));
  --tone-border: color-mix(in oklab, #a78bfa 28%, var(--detail-card));
}

:global(.dark) .tone-tips {
  --tone: #7dd3fc;
  --tone-soft: color-mix(in oklab, #38bdf8 16%, var(--detail-card));
  --tone-border: color-mix(in oklab, #38bdf8 28%, var(--detail-card));
}

:global(.dark) .tone-chatter {
  --tone: #fda4af;
  --tone-soft: color-mix(in oklab, #fb7185 16%, var(--detail-card));
  --tone-border: color-mix(in oklab, #fb7185 28%, var(--detail-card));
}

.category-pill-dot {
  width: 5px;
  height: 5px;
  background: var(--tone);
  border-radius: 50%;
}

.detail-grid {
  display: grid;
  grid-template-areas:
    "article comments"
    "related comments";
  grid-template-columns: minmax(0, 7fr) minmax(0, 3fr);
  gap: 16px;
  align-items: start;
}

.post-card,
.comments-card,
.related-card {
  background: var(--detail-card);
  border: 1px solid color-mix(in oklab, var(--detail-border) 82%, transparent);
  border-radius: 18px;
  box-shadow: var(--detail-shadow);
}

.post-card {
  position: relative;
  grid-area: article;
  overflow: hidden;
}

.post-accent {
  height: 4px;
  background: linear-gradient(90deg, var(--tone), color-mix(in oklab, var(--tone) 22%, transparent) 55%, transparent);
}

.post-card-inner {
  padding: 26px 30px 20px;
}

.post-title-row {
  display: flex;
  gap: 16px;
  align-items: flex-start;
  justify-content: space-between;
}

.post-title-actions {
  display: flex;
  flex-shrink: 0;
  flex-wrap: wrap;
  gap: 8px;
  align-items: center;
}

.icon-action {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 34px;
  height: 34px;
  color: var(--detail-muted);
  cursor: pointer;
  background: transparent;
  border: 1px solid var(--detail-border);
  border-radius: 50%;
  transition: color 160ms ease, background-color 160ms ease, border-color 160ms ease;
}

.icon-action:hover {
  color: var(--tone);
  background: var(--tone-soft);
  border-color: var(--tone-border);
}

.icon-action.is-danger:hover {
  color: oklch(var(--destructive));
  background: color-mix(in oklab, oklch(var(--destructive)) 8%, var(--detail-card));
  border-color: color-mix(in oklab, oklch(var(--destructive)) 30%, var(--detail-border));
}

.post-meta-row {
  display: flex;
  flex-wrap: wrap;
  gap: 10px 16px;
  align-items: center;
  justify-content: space-between;
  margin-top: 16px;
}

.post-author-line {
  display: flex;
  flex-wrap: wrap;
  gap: 6px 10px;
  align-items: center;
}

.post-badges {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
  align-items: center;
  margin-left: auto;
}

.post-time {
  font-size: 12px;
  color: var(--detail-muted);
}

.mine-badge {
  display: inline-flex;
  align-items: center;
  padding: 2px 8px;
  font-size: 11px;
  font-weight: 600;
  line-height: 1.4;
  color: var(--detail-primary);
  background: color-mix(in oklab, var(--detail-primary) 10%, var(--detail-card));
  border: 1px solid color-mix(in oklab, var(--detail-primary) 24%, var(--detail-card));
  border-radius: 999px;
}

.category-pill {
  display: inline-flex;
  gap: 5px;
  align-items: center;
  padding: 2px 8px;
  font-size: 11px;
  font-weight: 600;
  line-height: 1.4;
  color: var(--tone);
  background: var(--tone-soft);
  border: 1px solid var(--tone-border);
  border-radius: 999px;
}

.post-title {
  flex: 1;
  min-width: 0;
  margin: 0;
  font-size: clamp(24px, 2.3vw, 32px);
  font-weight: 700;
  line-height: 1.36;
  letter-spacing: -0.025em;
}

.post-content {
  margin-top: 18px;
  font-size: 15px;
  line-height: 1.9;
  color: color-mix(in oklab, var(--detail-text) 92%, transparent);
  overflow-wrap: anywhere;
  white-space: pre-wrap;
}

.post-footer {
  display: flex;
  flex-wrap: wrap;
  gap: 14px 20px;
  align-items: center;
  justify-content: space-between;
  padding-top: 18px;
  margin-top: 26px;
  border-top: 1px solid color-mix(in oklab, var(--detail-border) 74%, transparent);
}

.post-stats,
.post-engagement {
  display: flex;
  flex-wrap: wrap;
  gap: 10px 16px;
  align-items: center;
}

.post-engagement {
  gap: 8px;
  margin-left: auto;
}

.share-button,
.like-button {
  display: inline-flex;
  gap: 7px;
  align-items: center;
  min-height: 34px;
  padding: 0 12px;
  font-size: 13px;
  font-weight: 500;
  color: var(--detail-muted);
  cursor: pointer;
  background: transparent;
  border: 1px solid var(--detail-border);
  border-radius: 999px;
  transition: color 160ms ease, background-color 160ms ease, border-color 160ms ease;
}

.share-button:hover,
.like-button:hover:not(:disabled) {
  color: var(--tone);
  border-color: var(--tone-border);
}

.share-button:hover {
  background: var(--tone-soft);
}

.like-button.active {
  color: var(--tone);
  background: var(--tone-soft);
  border-color: var(--tone-border);
}

.like-button:disabled {
  cursor: default;
  opacity: 0.6;
}

.like-count {
  font-variant-numeric: tabular-nums;
}

.post-stat {
  display: inline-flex;
  gap: 6px;
  align-items: center;
  font-size: 13px;
  font-variant-numeric: tabular-nums;
  color: var(--detail-muted);
}

.comments-card {
  display: flex;
  flex-direction: column;
  grid-area: comments;
  max-height: var(--comments-max-height, none);
  padding: 24px 30px 28px;
  overflow: hidden;
}

.comments-header,
.comment-composer {
  flex-shrink: 0;
}

.comments-scroll {
  flex: 1 1 auto;
  min-height: 0;
  overflow-y: auto;
  overscroll-behavior: contain;
  scrollbar-width: none;
}

.comments-scroll::-webkit-scrollbar {
  display: none;
  width: 0;
  height: 0;
}

.comments-header {
  display: flex;
  gap: 16px;
  align-items: center;
  justify-content: space-between;
  padding-bottom: 16px;
  border-bottom: 1px solid color-mix(in oklab, var(--detail-border) 70%, transparent);
}

.section-title {
  display: flex;
  gap: 8px;
  align-items: center;
  margin: 0;
  font-size: 17px;
  font-weight: 650;
}

.count-pill {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  min-width: 22px;
  height: 20px;
  padding: 0 7px;
  font-size: 12px;
  font-weight: 600;
  color: var(--detail-primary);
  background: color-mix(in oklab, var(--detail-primary) 10%, var(--detail-card));
  border-radius: 999px;
}

.section-subtitle {
  margin: 4px 0 0;
  font-size: 12px;
  color: var(--detail-muted);
}

.comment-sort {
  display: inline-flex;
  flex-shrink: 0;
  gap: 2px;
  padding: 2px;
  background: color-mix(in oklab, var(--detail-muted) 7%, var(--detail-card));
  border-radius: 999px;
}

.comment-sort-button {
  padding: 3px 9px;
  font-size: 11px;
  font-weight: 500;
  color: var(--detail-muted);
  cursor: pointer;
  background: transparent;
  border: 0;
  border-radius: 999px;
  transition: color 160ms ease, background-color 160ms ease, box-shadow 160ms ease;
}

.comment-sort-button:hover {
  color: var(--detail-text);
}

.comment-sort-button.active {
  color: var(--detail-primary);
  background: var(--detail-card);
  box-shadow: 0 1px 2px rgb(18 32 24 / 8%);
}

.comment-composer {
  padding: 14px;
  margin-top: 18px;
  background: color-mix(in oklab, var(--detail-muted) 8%, var(--detail-card));
  border: 1px solid color-mix(in oklab, var(--detail-border) 78%, transparent);
  border-radius: 14px;
  transition: border-color 160ms ease, background-color 160ms ease;
}

.comment-composer.is-replying {
  background: color-mix(in oklab, var(--detail-primary) 4%, var(--detail-card));
  border-color: color-mix(in oklab, var(--detail-primary) 24%, var(--detail-border));
}

.comment-composer :deep(textarea) {
  background: var(--detail-card);
  border-radius: 14px;
}

.reply-context {
  display: flex;
  gap: 8px;
  align-items: center;
  justify-content: space-between;
  margin-bottom: 10px;
  font-size: 12px;
  color: var(--detail-primary);
}

.reply-context strong {
  font-weight: 600;
}

.reply-cancel {
  padding: 0;
  font-size: 12px;
  color: var(--detail-muted);
  cursor: pointer;
  background: transparent;
  border: 0;
}

.reply-cancel:hover {
  color: var(--detail-text);
}

.composer-footer {
  display: flex;
  gap: 12px;
  align-items: center;
  justify-content: space-between;
  margin-top: 10px;
}

.composer-count {
  font-size: 12px;
  font-variant-numeric: tabular-nums;
  color: var(--detail-muted);
}

.comments-state {
  padding: 28px 0;
  font-size: 13px;
  color: var(--detail-muted);
  text-align: center;
}

.comments-empty {
  display: flex;
  gap: 12px;
  align-items: center;
  justify-content: center;
  padding: 26px 16px;
  margin-top: 18px;
  background: color-mix(in oklab, var(--detail-muted) 5%, var(--detail-card));
  border: 1px dashed var(--detail-border);
  border-radius: 14px;
}

.comments-empty-icon {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 38px;
  height: 38px;
  color: var(--detail-muted);
  background: var(--detail-card);
  border: 1px solid var(--detail-border);
  border-radius: 50%;
}

.comments-empty-title {
  margin: 0;
  font-size: 13px;
  font-weight: 600;
}

.comments-empty-text {
  margin: 3px 0 0;
  font-size: 12px;
  color: var(--detail-muted);
}

.comment-list {
  margin-top: 8px;
}

.comment-thread {
  padding: 18px 0;
}

.comment-thread + .comment-thread {
  border-top: 1px solid color-mix(in oklab, var(--detail-border) 66%, transparent);
}

.load-more {
  display: inline-flex;
  gap: 4px;
  align-items: center;
  justify-content: center;
  width: 100%;
  padding: 10px 0 2px;
  font-size: 13px;
  color: var(--detail-primary);
  cursor: pointer;
  background: transparent;
  border: 0;
}

.load-more:disabled {
  cursor: default;
  opacity: 0.6;
}

.related-card {
  grid-area: related;
  padding: 22px 24px 24px;
}

.related-header {
  display: flex;
  gap: 16px;
  align-items: flex-start;
  justify-content: space-between;
  padding-bottom: 14px;
  border-bottom: 1px solid color-mix(in oklab, var(--detail-border) 68%, transparent);
}

.related-count {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  min-width: 24px;
  height: 22px;
  padding: 0 8px;
  font-size: 11px;
  font-variant-numeric: tabular-nums;
  color: var(--detail-muted);
  background: color-mix(in oklab, var(--detail-muted) 8%, var(--detail-card));
  border-radius: 999px;
}

.related-grid {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 10px;
  margin-top: 14px;
}

.related-item {
  display: flex;
  flex-direction: column;
  gap: 6px;
  padding: 13px 14px;
  text-align: left;
  cursor: pointer;
  background: color-mix(in oklab, var(--detail-muted) 4%, var(--detail-card));
  border: 1px solid color-mix(in oklab, var(--detail-border) 72%, transparent);
  border-radius: 12px;
  transition: background-color 160ms ease, border-color 160ms ease;
}

.related-item:hover {
  background: color-mix(in oklab, var(--detail-muted) 7%, var(--detail-card));
  border-color: color-mix(in oklab, var(--detail-primary) 30%, var(--detail-border));
}

.related-title {
  display: -webkit-box;
  overflow: hidden;
  -webkit-line-clamp: 2;
  font-size: 13px;
  font-weight: 600;
  line-height: 1.5;
  -webkit-box-orient: vertical;
}

.related-meta {
  font-size: 11px;
  color: var(--detail-muted);
}

.related-empty {
  padding: 18px;
  margin: 16px 0 0;
  font-size: 12px;
  color: var(--detail-muted);
  text-align: center;
  background: color-mix(in oklab, var(--detail-muted) 4%, var(--detail-card));
  border: 1px dashed var(--detail-border);
  border-radius: 12px;
}

.related-neighbors {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 10px;
  padding-top: 16px;
  margin-top: 16px;
  border-top: 1px solid color-mix(in oklab, var(--detail-border) 68%, transparent);
}

.neighbor-item {
  display: flex;
  flex-direction: column;
  gap: 4px;
  padding: 10px 12px;
  text-align: left;
  cursor: pointer;
  background: transparent;
  border: 1px solid color-mix(in oklab, var(--detail-border) 78%, transparent);
  border-radius: 10px;
  transition: border-color 160ms ease, background-color 160ms ease;
}

.neighbor-item:hover:not(:disabled) {
  background: color-mix(in oklab, var(--detail-muted) 6%, transparent);
  border-color: color-mix(in oklab, var(--detail-primary) 30%, var(--detail-border));
}

.neighbor-item:disabled {
  cursor: default;
  opacity: 0.45;
}

.neighbor-label {
  display: inline-flex;
  gap: 3px;
  align-items: center;
  font-size: 11px;
  color: var(--detail-muted);
}

.neighbor-title {
  overflow: hidden;
  text-overflow: ellipsis;
  font-size: 12px;
  font-weight: 500;
  white-space: nowrap;
}

.status-banner {
  display: flex;
  gap: 8px;
  align-items: center;
  padding: 10px 14px;
  margin-bottom: 16px;
  font-size: 13px;
  color: #92400e;
  background: #fffbeb;
  border: 1px solid #f59e0b33;
  border-radius: 12px;
}

.status-banner-dot {
  width: 6px;
  height: 6px;
  background: #f59e0b;
  border-radius: 50%;
}

:global(.dark) .status-banner {
  color: #fcd34d;
  background: #78350f33;
}

.state-card {
  display: flex;
  flex-direction: column;
  gap: 10px;
  align-items: center;
  padding: 56px 24px;
  text-align: center;
  background: var(--detail-card);
  border: 1px solid var(--detail-border);
  border-radius: 18px;
  box-shadow: var(--detail-shadow);
}

.state-icon {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 44px;
  height: 44px;
  color: var(--detail-muted);
  background: color-mix(in oklab, var(--detail-muted) 8%, var(--detail-card));
  border-radius: 50%;
}

.state-title {
  margin: 2px 0 0;
  font-size: 17px;
  font-weight: 650;
}

.state-message {
  margin: 0;
  font-size: 13px;
  color: var(--detail-muted);
}

.detail-skeleton {
  display: flex;
  flex-direction: column;
  gap: 18px;
}

.skeleton {
  display: block;
  background:
    linear-gradient(
      90deg,
      color-mix(in oklab, var(--detail-muted) 10%, var(--detail-card)) 25%,
      color-mix(in oklab, var(--detail-muted) 5%, var(--detail-card)) 37%,
      color-mix(in oklab, var(--detail-muted) 10%, var(--detail-card)) 63%
    );
  background-size: 400% 100%;
  border-radius: 8px;
  animation: detail-skeleton-shimmer 1.8s ease infinite;
}

.skeleton-grid {
  display: grid;
  grid-template-columns: minmax(0, 7fr) minmax(0, 3fr);
  gap: 16px;
}

.skeleton-card {
  display: flex;
  flex-direction: column;
  gap: 14px;
  padding: 30px;
  background: var(--detail-card);
  border: 1px solid var(--detail-border);
  border-radius: 18px;
}

.skeleton-author {
  display: flex;
  gap: 10px;
  align-items: center;
}

.skeleton-avatar {
  width: 32px;
  height: 32px;
  border-radius: 50%;
}

.skeleton-name {
  width: 120px;
  height: 14px;
}

.skeleton-title {
  width: min(70%, 420px);
  height: 30px;
  margin-top: 10px;
}

.skeleton-line {
  height: 13px;
}

.skeleton-line-short {
  width: 60%;
}

.skeleton-side {
  height: 420px;
  border-radius: 18px;
}

@keyframes detail-skeleton-shimmer {
  0% { background-position: 100% 50%; }
  100% { background-position: 0 50%; }
}

@media (width <= 1279px) {
  .detail-grid {
    grid-template-areas:
      "article"
      "comments"
      "related";
    grid-template-columns: minmax(0, 1fr);
  }

  .comments-card {
    max-height: none;
  }

  .skeleton-grid {
    grid-template-columns: minmax(0, 1fr);
  }

  .skeleton-side {
    display: none;
  }
}

@media (width <= 639px) {
  .community-detail-page {
    padding: 8px;
  }

  .post-card-inner {
    padding: 20px 18px 16px;
  }

  .comments-card,
  .related-card {
    padding: 20px 18px 22px;
  }

  .post-author-line {
    gap: 6px 8px;
  }

  .post-meta-row {
    gap: 8px;
  }

  .post-badges {
    margin-left: 0;
  }

  .post-title {
    font-size: 23px;
  }

  .post-content {
    font-size: 14px;
    line-height: 1.85;
  }

  .post-stats {
    gap: 10px 14px;
    width: 100%;
  }

  .post-engagement {
    width: 100%;
    margin-left: 0;
  }

  .related-grid,
  .related-neighbors {
    grid-template-columns: minmax(0, 1fr);
  }

  .comment-thread {
    padding: 16px 0;
  }
}

@media (prefers-reduced-motion: reduce) {
  .skeleton {
    animation: none;
  }

  .like-button,
  .share-button,
  .icon-action,
  .comment-sort-button,
  .reply-cancel,
  .related-item,
  .neighbor-item {
    transition: none;
  }
}
</style>
