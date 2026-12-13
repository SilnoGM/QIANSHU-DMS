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
  INDUSTRY_NEWS: 'bg-violet-500/10 text-violet-700 dark:text-violet-300',
  EXPERIENCE: 'bg-primary/10 text-primary',
  TIPS: 'bg-sky-500/10 text-sky-700 dark:text-sky-300',
  CHATTER: 'bg-rose-500/10 text-rose-700 dark:text-rose-300',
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
const publishedAtText = computed(() => {
  if (post.value === null) {
    return ''
  }
  return new Date(post.value.publishedAt).toLocaleString('zh-CN', { hour12: false })
})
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
  <FaPageMain class="min-w-0">
    <div class="mx-auto flex flex-col gap-4 max-w-3xl">
      <div class="flex flex-wrap gap-2 items-center justify-between">
        <div class="flex flex-wrap gap-2 items-center">
          <FaButton type="button" variant="outline" size="sm" @click="goBack">
            <FaIcon name="i-lucide:arrow-left" class="size-3.5" aria-hidden="true" />
            返回主页
          </FaButton>
          <FaButton type="button" variant="ghost" size="sm" @click="copyLink">
            <FaIcon name="i-lucide:link" class="size-3.5" aria-hidden="true" />
            复制链接
          </FaButton>
        </div>
        <div v-if="post && isPublished" class="flex flex-wrap gap-2 items-center">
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
        </div>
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

      <div v-if="loading" class="text-sm text-muted-foreground p-8 text-center border border-border rounded-2xl bg-background">
        贴文加载中…
      </div>

      <div v-else-if="error" class="p-8 border border-border rounded-2xl bg-background flex flex-col gap-3 items-center">
        <FaIcon name="i-lucide:circle-alert" class="text-destructive size-6" aria-hidden="true" />
        <p class="text-sm text-muted-foreground m-0">
          {{ error }}
        </p>
        <FaButton type="button" variant="outline" size="sm" @click="load">
          重试
        </FaButton>
      </div>

      <template v-else-if="post">
        <div
          v-if="status !== 'PUBLISHED'"
          class="text-sm text-amber-800 px-4 py-3 border border-amber-500/30 rounded-xl bg-amber-500/10 dark:text-amber-200"
        >
          {{ status === 'HIDDEN' ? '该贴文已被隐藏，仅管理员可见' : '该贴文已删除，仅管理员可见' }}
        </div>

        <article class="p-5 border border-border rounded-2xl bg-background shadow-sm sm:p-7">
          <div class="flex gap-3 items-start">
            <QsPersonDisplay
              :display-name="post.author.displayName"
              :avatar-url="post.author.avatarUrl"
              size="sm"
            />
            <div class="flex-1 min-w-0">
              <div class="flex flex-wrap gap-2 items-center">
                <span class="text-sm font-semibold">{{ post.author.displayName }}</span>
                <span v-if="post.isOwn" class="text-xs text-primary px-1.5 py-0.5 rounded bg-primary/10">
                  我的
                </span>
              </div>
              <p class="text-xs text-muted-foreground m-0 mt-0.5">
                {{ publishedAtText }}
                <span v-if="edited"> · 已编辑</span>
              </p>
            </div>
            <span
              class="text-xs font-medium px-2 py-1 rounded-md shrink-0"
              :class="CATEGORY_TONES[post.category]"
            >
              {{ categoryLabel }}
            </span>
          </div>

          <h1 class="text-xl leading-snug font-bold mb-0 mt-5">
            {{ post.title }}
          </h1>
          <p class="text-sm text-foreground leading-7 mb-0 mt-4 whitespace-pre-wrap">
            {{ post.content }}
          </p>

          <div class="mt-6 pt-4 border-t border-border flex flex-wrap gap-4 items-center">
            <button
              type="button"
              class="px-2.5 py-1.5 border rounded-full inline-flex gap-1.5 transition-colors items-center"
              :class="post.likedByMe ? 'border-primary/30 text-primary bg-primary/10' : 'border-border text-muted-foreground hover:text-primary hover:border-primary/30'"
              :disabled="liking || !isPublished"
              :aria-pressed="post.likedByMe"
              @click="toggleLike"
            >
              <FaIcon name="i-lucide:heart" class="size-4" aria-hidden="true" />
              {{ post.likeCount }}
            </button>
            <span class="text-sm text-muted-foreground inline-flex gap-1.5 items-center">
              <FaIcon name="i-lucide:eye" class="size-4" aria-hidden="true" />
              {{ post.viewCount }}
            </span>
            <span class="text-sm text-muted-foreground inline-flex gap-1.5 items-center">
              <FaIcon name="i-lucide:message-circle" class="size-4" aria-hidden="true" />
              {{ post.commentCount }}
            </span>
          </div>
        </article>

        <section v-if="isPublished" class="p-5 border border-border rounded-2xl bg-background sm:p-7" aria-label="评论区">
          <div class="flex gap-2 items-center justify-between">
            <h2 class="text-base font-semibold m-0">
              评论 <span class="text-sm text-muted-foreground font-normal">{{ commentTotal }}</span>
            </h2>
          </div>

          <div class="mt-4 flex flex-col gap-2">
            <div v-if="replyTarget" class="text-xs text-primary flex gap-2 items-center">
              回复 @{{ replyTarget.author.displayName }}
              <button type="button" class="text-muted-foreground underline" @click="cancelReply">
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
            <div class="flex gap-2 items-center justify-between">
              <span class="text-xs text-muted-foreground tabular-nums">{{ [...commentText].length }} / 1000</span>
              <FaButton type="button" size="sm" :loading="submittingComment" :disabled="commentText.trim() === ''" @click="submitComment">
                发布评论
              </FaButton>
            </div>
          </div>

          <div v-if="commentsLoading" class="text-sm text-muted-foreground py-6 text-center">
            评论加载中…
          </div>
          <div v-else-if="comments.length === 0" class="text-sm text-muted-foreground py-6 text-center">
            还没有评论，来说两句吧。
          </div>
          <div v-else class="mt-5 flex flex-col gap-4">
            <CommunityCommentItem
              v-for="comment in comments"
              :key="comment.id"
              :comment="comment"
              :can-manage="canManage"
              @reply="replyTo"
              @delete="requestDeleteComment"
            />
            <button
              v-if="hasMoreComments"
              type="button"
              class="text-sm text-primary py-1 border-0 bg-transparent"
              :disabled="commentsLoadingMore"
              @click="loadMoreComments"
            >
              {{ commentsLoadingMore ? '加载中…' : '查看更多评论' }}
            </button>
          </div>
        </section>

        <section v-if="isPublished && related.length > 0" class="p-5 border border-border rounded-2xl bg-background sm:p-7" aria-label="相关贴文">
          <h2 class="text-base font-semibold m-0">
            相关贴文
          </h2>
          <div class="mt-3 flex flex-col gap-2">
            <button
              v-for="item in related"
              :key="item.id"
              type="button"
              class="px-3 py-2 text-left border border-border/70 rounded-lg bg-transparent hover:border-primary/30"
              @click="openPost(item.id)"
            >
              <p class="text-sm font-medium m-0 truncate">
                {{ item.title }}
              </p>
              <p class="text-xs text-muted-foreground m-0 mt-1">
                {{ COMMUNITY_CATEGORY_LABELS[item.category] }} · {{ item.likeCount }} 赞 · {{ item.commentCount }} 评论
              </p>
            </button>
          </div>
        </section>

        <div v-if="isPublished && (neighbors.previous || neighbors.next)" class="gap-2 grid sm:grid-cols-2">
          <button
            type="button"
            class="px-3 py-2 text-left border border-border rounded-lg bg-background disabled:opacity-50"
            :disabled="!neighbors.previous"
            @click="neighbors.previous && openPost(neighbors.previous.id)"
          >
            <span class="text-xs text-muted-foreground">上一篇</span>
            <span class="text-sm mt-0.5 block truncate">{{ neighbors.previous?.title ?? '没有了' }}</span>
          </button>
          <button
            type="button"
            class="px-3 py-2 text-left border border-border rounded-lg bg-background sm:text-right disabled:opacity-50"
            :disabled="!neighbors.next"
            @click="neighbors.next && openPost(neighbors.next.id)"
          >
            <span class="text-xs text-muted-foreground">下一篇</span>
            <span class="text-sm mt-0.5 block truncate">{{ neighbors.next?.title ?? '没有了' }}</span>
          </button>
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
