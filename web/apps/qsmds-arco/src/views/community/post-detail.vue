<script setup lang="ts">
import type {
  CommunityAdminPostDto,
  CommunityCommentDto,
  CommunityPostDto,
  CommunityPostNeighborsDto,
} from '@/api/generated/types.gen'
import type { CommunityCategory } from '@/views/operations-report/personal-home/home.logic'
import { computed, onBeforeUnmount, ref, watch } from 'vue'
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
const related = ref<CommunityPostDto[]>([])
const neighbors = ref<CommunityPostNeighborsDto>({ previous: null, next: null })
let controller: AbortController | null = null
let commentsController: AbortController | null = null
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
const editedAtText = computed(() => {
  const raw = post.value?.editedAt
  if (raw == null) {
    return ''
  }
  return new Date(raw).toLocaleString('zh-CN', {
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
    }
  }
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
})
</script>

<template>
  <FaPageMain class="community-detail-page">
    <div class="detail-shell">
      <header class="detail-topbar">
        <div class="detail-topbar-left">
          <button type="button" class="back-link" @click="goBack">
            <FaIcon name="i-lucide:arrow-left" class="size-4" aria-hidden="true" />
            <span>返回主页</span>
          </button>
          <template v-if="post">
            <span class="topbar-separator" aria-hidden="true" />
            <span class="topbar-category" :class="categoryTone">
              <span class="topbar-category-dot" aria-hidden="true" />
              {{ categoryLabel }}
            </span>
          </template>
        </div>
        <div class="detail-topbar-actions">
          <button type="button" class="link-action" @click="copyLink">
            <FaIcon name="i-lucide:link" class="size-3.5" aria-hidden="true" />
            <span>复制链接</span>
          </button>
          <template v-if="post && isPublished">
            <template v-if="post.isOwn">
              <FaButton type="button" variant="outline" size="sm" @click="editOpen = true">
                编辑
              </FaButton>
              <FaButton type="button" variant="ghost" size="sm" class="text-destructive" @click="deleteOpen = true">
                删除
              </FaButton>
            </template>
            <FaButton
              v-if="canManage"
              type="button"
              variant="outline"
              size="sm"
              @click="toggleVisibility"
            >
              隐藏
            </FaButton>
          </template>
          <FaButton
            v-else-if="post && canManage"
            type="button"
            variant="outline"
            size="sm"
            @click="toggleVisibility"
          >
            恢复贴文
          </FaButton>
        </div>
      </header>

      <section v-if="loading" class="detail-skeleton" aria-busy="true" aria-label="贴文加载中">
        <div class="skeleton skeleton-topbar" />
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
          <article class="post-card" :class="categoryTone">
            <div class="post-accent" aria-hidden="true" />
            <div class="post-card-inner">
              <header class="post-header">
                <div class="post-author-line">
                  <QsPersonDisplay
                    :display-name="post.author.displayName"
                    :avatar-url="post.author.avatarUrl"
                    size="md"
                  />
                  <span v-if="post.isOwn" class="mine-badge">我的</span>
                  <span class="post-time">
                    {{ publishedAtText }}
                    <template v-if="edited"> · 已编辑</template>
                  </span>
                  <span class="category-pill">
                    <span class="category-pill-dot" aria-hidden="true" />
                    {{ categoryLabel }}
                  </span>
                </div>
                <h1 class="post-title">
                  {{ post.title }}
                </h1>
              </header>

              <div class="post-content">
                {{ post.content }}
              </div>

              <footer class="post-footer">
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
                <span class="post-stat">
                  <FaIcon name="i-lucide:eye" class="size-4" aria-hidden="true" />
                  {{ post.viewCount }} 阅读
                </span>
                <span class="post-stat">
                  <FaIcon name="i-lucide:message-circle" class="size-4" aria-hidden="true" />
                  {{ commentDisplayCount }} 评论
                </span>
              </footer>
            </div>
          </article>

          <section v-if="isPublished" class="comments-card" aria-label="评论区">
            <div class="comments-header">
              <div>
                <h2 class="section-title">
                  评论
                  <span class="count-pill">{{ commentDisplayCount }}</span>
                </h2>
                <p class="section-subtitle">
                  按时间排序
                </p>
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
          </section>

          <aside class="detail-aside">
            <section class="side-card">
              <div class="side-card-header">
                <h2 class="side-card-title">
                  本帖信息
                </h2>
              </div>
              <dl class="post-facts">
                <div class="fact-row">
                  <dt>分类</dt>
                  <dd>
                    <span class="fact-category" :class="categoryTone">
                      <span class="fact-category-dot" aria-hidden="true" />
                      {{ categoryLabel }}
                    </span>
                  </dd>
                </div>
                <div class="fact-row">
                  <dt>发布</dt>
                  <dd>{{ publishedAtText }}</dd>
                </div>
                <div v-if="edited" class="fact-row">
                  <dt>最后编辑</dt>
                  <dd>{{ editedAtText }}</dd>
                </div>
                <div class="fact-row">
                  <dt>阅读</dt>
                  <dd>{{ post.viewCount }}</dd>
                </div>
                <div class="fact-row">
                  <dt>互动</dt>
                  <dd>{{ post.likeCount }} 赞 · {{ commentDisplayCount }} 评论</dd>
                </div>
              </dl>
            </section>

            <section v-if="isPublished" class="side-card">
              <div class="side-card-header">
                <h2 class="side-card-title">
                  同分类推荐
                </h2>
                <span v-if="related.length > 0" class="side-card-count">{{ related.length }}</span>
              </div>
              <div v-if="related.length > 0" class="related-list">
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
              <p v-else class="side-empty">
                暂时没有同分类贴文
              </p>
            </section>

            <section v-if="isPublished && (neighbors.previous || neighbors.next)" class="side-card">
              <div class="side-card-header">
                <h2 class="side-card-title">
                  继续阅读
                </h2>
              </div>
              <div class="neighbor-list">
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
          </aside>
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
  </FaPageMain>
</template>

<style scoped>
.community-detail-page {
  min-height: 100%;
  background: radial-gradient(900px 320px at 50% -80px, color-mix(in oklab, oklch(var(--primary)) 6%, transparent), transparent 70%);
}

.detail-shell {
  --detail-card: oklch(var(--card));
  --detail-text: oklch(var(--foreground));
  --detail-muted: oklch(var(--muted-foreground));
  --detail-border: oklch(var(--border));
  --detail-primary: oklch(var(--primary));
  --detail-shadow: 0 1px 2px rgb(18 32 24 / 4%), 0 16px 40px rgb(18 32 24 / 5%);

  max-width: 1180px;
  margin: 0 auto;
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

.detail-topbar {
  display: flex;
  flex-wrap: wrap;
  gap: 12px;
  align-items: center;
  justify-content: space-between;
  margin-bottom: 18px;
}

.detail-topbar-left,
.detail-topbar-actions {
  display: flex;
  flex-wrap: wrap;
  gap: 10px;
  align-items: center;
}

.back-link,
.link-action {
  display: inline-flex;
  gap: 6px;
  align-items: center;
  padding: 6px 8px;
  font-size: 13px;
  font-weight: 500;
  color: var(--detail-muted);
  cursor: pointer;
  background: transparent;
  border: 0;
  border-radius: 8px;
  transition: color 160ms ease, background-color 160ms ease;
}

.back-link:hover,
.link-action:hover {
  color: var(--detail-text);
  background: color-mix(in oklab, var(--detail-muted) 10%, transparent);
}

.topbar-separator {
  width: 1px;
  height: 14px;
  background: var(--detail-border);
}

.topbar-category {
  display: inline-flex;
  gap: 6px;
  align-items: center;
  font-size: 12px;
  font-weight: 600;
  color: var(--tone);
}

.topbar-category-dot,
.category-pill-dot,
.fact-category-dot {
  width: 6px;
  height: 6px;
  background: var(--tone);
  border-radius: 50%;
}

.detail-grid {
  display: grid;
  grid-template-areas:
    "article aside"
    "comments aside";
  grid-template-columns: minmax(0, 1fr) 300px;
  gap: 20px;
  align-items: start;
}

.post-card,
.comments-card,
.side-card {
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
  padding: 26px 30px 28px;
}

.post-author-line {
  display: flex;
  flex-wrap: wrap;
  gap: 8px 10px;
  align-items: center;
}

.post-time {
  font-size: 12px;
  color: var(--detail-muted);
}

.mine-badge {
  padding: 2px 7px;
  font-size: 11px;
  font-weight: 600;
  color: var(--detail-primary);
  background: color-mix(in oklab, var(--detail-primary) 10%, var(--detail-card));
  border-radius: 999px;
}

.category-pill {
  display: inline-flex;
  gap: 6px;
  align-items: center;
  padding: 4px 9px;
  margin-left: auto;
  font-size: 12px;
  font-weight: 600;
  color: var(--tone);
  background: var(--tone-soft);
  border: 1px solid var(--tone-border);
  border-radius: 999px;
}

.post-title {
  margin: 20px 0 0;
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
  gap: 12px 20px;
  align-items: center;
  padding-top: 18px;
  margin-top: 26px;
  border-top: 1px solid color-mix(in oklab, var(--detail-border) 74%, transparent);
}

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

.like-button:hover:not(:disabled) {
  color: var(--tone);
  border-color: var(--tone-border);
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
  padding: 24px 30px 28px;
}

.comments-header {
  display: flex;
  gap: 16px;
  align-items: flex-end;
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

.detail-aside {
  position: sticky;
  top: 16px;
  display: flex;
  flex-direction: column;
  grid-area: aside;
  gap: 14px;
  align-self: start;
}

.side-card {
  padding: 18px;
  border-radius: 16px;
}

.side-card-header {
  display: flex;
  gap: 8px;
  align-items: center;
  justify-content: space-between;
  padding-bottom: 10px;
  border-bottom: 1px solid color-mix(in oklab, var(--detail-border) 68%, transparent);
}

.side-card-title {
  margin: 0;
  font-size: 13px;
  font-weight: 650;
}

.side-card-count {
  font-size: 11px;
  font-variant-numeric: tabular-nums;
  color: var(--detail-muted);
}

.post-facts {
  display: flex;
  flex-direction: column;
  margin: 4px 0 0;
}

.fact-row {
  display: flex;
  gap: 16px;
  align-items: center;
  justify-content: space-between;
  padding: 9px 0;
  border-bottom: 1px dashed color-mix(in oklab, var(--detail-border) 72%, transparent);
}

.fact-row:last-child {
  border-bottom: 0;
}

.fact-row dt {
  font-size: 12px;
  color: var(--detail-muted);
}

.fact-row dd {
  margin: 0;
  font-size: 12px;
  font-weight: 500;
  text-align: right;
}

.fact-category {
  display: inline-flex;
  gap: 6px;
  align-items: center;
  font-weight: 600;
  color: var(--tone);
}

.related-list {
  display: flex;
  flex-direction: column;
  gap: 2px;
  margin-top: 6px;
}

.related-item {
  display: flex;
  flex-direction: column;
  gap: 4px;
  width: 100%;
  padding: 9px;
  text-align: left;
  cursor: pointer;
  background: transparent;
  border: 0;
  border-radius: 10px;
  transition: background-color 160ms ease;
}

.related-item:hover {
  background: color-mix(in oklab, var(--detail-muted) 8%, transparent);
}

.related-title {
  display: -webkit-box;
  overflow: hidden;
  -webkit-line-clamp: 2;
  font-size: 13px;
  font-weight: 500;
  line-height: 1.45;
  -webkit-box-orient: vertical;
}

.related-meta {
  font-size: 11px;
  color: var(--detail-muted);
}

.side-empty {
  margin: 12px 0 0;
  font-size: 12px;
  color: var(--detail-muted);
  text-align: center;
}

.neighbor-list {
  display: flex;
  flex-direction: column;
  gap: 8px;
  margin-top: 10px;
}

.neighbor-item {
  display: flex;
  flex-direction: column;
  gap: 4px;
  padding: 9px 11px;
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

.skeleton-topbar {
  width: 200px;
  height: 28px;
}

.skeleton-grid {
  display: grid;
  grid-template-columns: minmax(0, 1fr) 300px;
  gap: 20px;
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
  height: 220px;
  border-radius: 16px;
}

@keyframes detail-skeleton-shimmer {
  0% { background-position: 100% 50%; }
  100% { background-position: 0 50%; }
}

@media (width <= 1199px) {
  .detail-grid {
    grid-template-areas:
      "article"
      "aside"
      "comments";
    grid-template-columns: minmax(0, 1fr);
  }

  .detail-aside {
    position: static;
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(240px, 1fr));
    align-items: start;
  }

  .skeleton-grid {
    grid-template-columns: minmax(0, 1fr);
  }

  .skeleton-side {
    display: none;
  }
}

@media (width <= 639px) {
  .post-card-inner {
    padding: 20px 18px 22px;
  }

  .comments-card {
    padding: 20px 18px 22px;
  }

  .post-author-line {
    gap: 6px 8px;
  }

  .post-time {
    order: 3;
    width: 100%;
  }

  .post-title {
    margin-top: 16px;
    font-size: 23px;
  }

  .post-content {
    font-size: 14px;
    line-height: 1.85;
  }

  .detail-topbar-actions {
    width: 100%;
  }

  .detail-topbar-actions .link-action {
    margin-right: auto;
  }

  .comment-thread {
    padding: 16px 0;
  }
}

@media (prefers-reduced-motion: reduce) {
  .skeleton {
    animation: none;
  }

  .back-link,
  .link-action,
  .like-button,
  .reply-cancel,
  .related-item,
  .neighbor-item {
    transition: none;
  }
}
</style>
