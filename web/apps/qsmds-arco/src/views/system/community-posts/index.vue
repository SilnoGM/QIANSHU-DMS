<script setup lang="ts">
import type { CommunityAdminPostDto } from '@/api/generated/types.gen'
import type { CommunityCategory } from '@/views/operations-report/personal-home/home.logic'
import { computed, onMounted, ref, watch } from 'vue'
import { getApiClientFailureMessage } from '@/api/errors'
import communityApi from '@/api/modules/community'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import QsPersonDisplay from '@/components/business/QsPersonDisplay/index.vue'
import { useAppAuth } from '@/composables/app/auth'
import { communityCategoryLabel, relativeTime } from '@/views/operations-report/personal-home/home.logic'

defineOptions({ name: 'SystemCommunityPosts' })

type StatusFilter = 'ALL' | 'PUBLISHED' | 'HIDDEN' | 'DELETED'

const { auth } = useAppAuth()
const toast = useQsToast()
const canManage = computed(() => auth('community:manage'))

const items = ref<CommunityAdminPostDto[]>([])
const statusFilter = ref<StatusFilter>('ALL')
const page = ref(1)
const pageSize = 20
const total = ref(0)
const loading = ref(false)
const error = ref<string | null>(null)
let controller: AbortController | null = null

const actionPost = ref<CommunityAdminPostDto | null>(null)
const actionOpen = ref(false)
const actionSubmitting = ref(false)
const featuringId = ref<string | null>(null)
const actionError = ref<string | null>(null)

const totalPages = computed(() => Math.max(1, Math.ceil(total.value / pageSize)))
const statusOptions: { label: string, value: StatusFilter }[] = [
  { label: '全部', value: 'ALL' },
  { label: '已发布', value: 'PUBLISHED' },
  { label: '已隐藏', value: 'HIDDEN' },
  { label: '已删除', value: 'DELETED' },
]
const statusLabels: Record<'PUBLISHED' | 'HIDDEN' | 'DELETED', string> = {
  PUBLISHED: '已发布',
  HIDDEN: '已隐藏',
  DELETED: '已删除',
}

async function load(targetPage = page.value): Promise<void> {
  if (!canManage.value) {
    return
  }
  controller?.abort()
  const next = new AbortController()
  controller = next
  loading.value = true
  error.value = null
  try {
    const response = await communityApi.adminList(
      {
        ...(statusFilter.value === 'ALL' ? {} : { status: statusFilter.value }),
        page: targetPage,
        pageSize,
      },
      next.signal,
    )
    items.value = response.data.items
    total.value = response.data.total
    page.value = response.data.page
  }
  catch (failure) {
    if (!next.signal.aborted) {
      error.value = getApiClientFailureMessage(failure, '帖子列表加载失败')
    }
  }
  finally {
    if (controller === next) {
      loading.value = false
      controller = null
    }
  }
}

function requestAction(post: CommunityAdminPostDto): void {
  actionPost.value = post
  actionError.value = null
  actionOpen.value = true
}

async function confirmAction(): Promise<void> {
  if (actionSubmitting.value || actionPost.value === null) {
    return
  }
  const targetStatus = actionPost.value.status === 'PUBLISHED' ? 'HIDDEN' : 'PUBLISHED'
  actionSubmitting.value = true
  actionError.value = null
  const controller = new AbortController()
  try {
    await communityApi.updateStatus(actionPost.value.id, targetStatus, controller.signal)
    actionSubmitting.value = false
    actionOpen.value = false
    actionPost.value = null
    await load(page.value)
  }
  catch (failure) {
    actionError.value = getApiClientFailureMessage(failure, '操作失败')
  }
  finally {
    actionSubmitting.value = false
  }
}

async function toggleFeatured(post: CommunityAdminPostDto): Promise<void> {
  if (featuringId.value !== null) {
    return
  }
  featuringId.value = post.id
  try {
    await communityApi.setFeatured(post.id, !post.isFeatured, new AbortController().signal)
    toast.success(post.isFeatured ? '已取消精选' : '已设为精选')
    await load(page.value)
  }
  catch (failure) {
    toast.error(getApiClientFailureMessage(failure, '精选操作失败'))
  }
  finally {
    featuringId.value = null
  }
}

function actionLabel(post: CommunityAdminPostDto): string {
  if (post.status === 'PUBLISHED') {
    return '隐藏'
  }
  if (post.status === 'HIDDEN') {
    return '恢复'
  }
  return ''
}

function statusTone(status: CommunityAdminPostDto['status']): string {
  if (status === 'PUBLISHED') {
    return 'bg-primary/10 text-primary'
  }
  if (status === 'HIDDEN') {
    return 'bg-amber-500/10 text-amber-700 dark:text-amber-300'
  }
  return 'bg-muted text-muted-foreground'
}

watch(statusFilter, () => {
  void load(1)
})

onMounted(() => {
  void load(1)
})
</script>

<template>
  <FaPageHeader
    title="社群帖子"
    description="查看全部帖子，设置精选、隐藏或恢复已发布内容；作者删除的帖子为终态，不可恢复。"
  >
    <div class="flex flex-wrap gap-2 items-center">
      <FaSelect v-model="statusFilter" :options="statusOptions" class="w-32" />
      <FaButton variant="outline" :loading="loading" @click="load(page)">
        <FaIcon name="i-lucide:refresh-cw" class="size-4" aria-hidden="true" />
        刷新
      </FaButton>
    </div>
  </FaPageHeader>

  <FaPageMain main-class="min-w-0">
    <FaEmpty
      v-if="!canManage"
      icon="i-lucide:shield-x"
      title="没有权限"
      description="当前账号不能管理社群帖子。"
      class="min-h-64"
    />

    <div v-else class="flex flex-col gap-3 min-w-0">
      <div v-if="error" class="text-sm text-destructive px-3 py-2 border border-destructive/30 rounded-lg bg-destructive/5">
        {{ error }}
      </div>

      <div class="border border-border/70 rounded-lg overflow-x-auto">
        <table class="min-w-[900px] w-full border-collapse">
          <thead class="bg-muted/40">
            <tr>
              <th class="qs-type-table-header px-3 py-2 text-start">
                作者
              </th>
              <th class="qs-type-table-header px-3 py-2 text-start">
                分类
              </th>
              <th class="qs-type-table-header px-3 py-2 text-start">
                标题
              </th>
              <th class="qs-type-table-header px-3 py-2 text-start">
                状态
              </th>
              <th class="qs-type-table-header px-3 py-2 text-start">
                发布时间
              </th>
              <th class="qs-type-table-header px-3 py-2 text-end">
                操作
              </th>
            </tr>
          </thead>
          <tbody>
            <tr v-if="loading">
              <td colspan="6" class="px-3 py-6">
                <div class="flex flex-col gap-2" aria-busy="true">
                  <div v-for="index in 5" :key="index" class="rounded bg-muted/50 h-10 animate-pulse motion-reduce:animate-none" aria-hidden="true" />
                </div>
              </td>
            </tr>
            <tr v-else-if="items.length === 0">
              <td colspan="6" class="px-3 py-10">
                <FaEmpty icon="i-lucide:messages-square" title="暂无帖子" class="min-h-40" />
              </td>
            </tr>
            <template v-else>
              <tr v-for="post in items" :key="post.id" class="border-t border-border/60">
                <td class="px-3 py-2">
                  <QsPersonDisplay
                    :display-name="post.author.displayName"
                    :avatar-url="post.author.avatarUrl"
                    size="sm"
                  />
                </td>
                <td class="qs-type-body px-3 py-2">
                  {{ communityCategoryLabel(post.category as CommunityCategory) }}
                </td>
                <td class="px-3 py-2">
                  <div class="flex gap-2 max-w-[320px] items-center">
                    <span
                      v-if="post.isFeatured"
                      class="text-amber-700 qs-type-tag px-1.5 py-0.5 rounded bg-amber-500/10 shrink-0 dark:text-amber-300"
                    >
                      精选
                    </span>
                    <p class="qs-type-body-medium m-0 truncate">
                      {{ post.title }}
                    </p>
                  </div>
                  <p class="qs-type-meta m-0 max-w-[320px] truncate">
                    {{ post.content }}
                  </p>
                </td>
                <td class="px-3 py-2">
                  <span class="qs-type-tag px-1.5 py-0.5 rounded" :class="statusTone(post.status)">
                    {{ statusLabels[post.status] }}
                  </span>
                </td>
                <td class="qs-type-meta px-3 py-2">
                  {{ relativeTime(post.publishedAt) }}
                </td>
                <td class="px-3 py-2 text-end">
                  <div v-if="post.status !== 'DELETED'" class="flex flex-wrap gap-2 justify-end">
                    <FaButton
                      size="sm"
                      variant="outline"
                      :loading="featuringId === post.id"
                      :disabled="featuringId !== null && featuringId !== post.id"
                      @click="toggleFeatured(post)"
                    >
                      {{ post.isFeatured ? '取消精选' : '加精选' }}
                    </FaButton>
                    <FaButton
                      size="sm"
                      :variant="post.status === 'PUBLISHED' ? 'destructive' : 'outline'"
                      @click="requestAction(post)"
                    >
                      {{ actionLabel(post) }}
                    </FaButton>
                  </div>
                  <span v-else class="qs-type-meta">不可恢复</span>
                </td>
              </tr>
            </template>
          </tbody>
        </table>
      </div>

      <div class="flex flex-wrap gap-2 items-center justify-between">
        <span class="qs-type-meta">共 {{ total }} 条帖子</span>
        <div class="flex gap-2 items-center">
          <FaButton size="sm" variant="outline" :disabled="loading || page <= 1" @click="load(page - 1)">
            上一页
          </FaButton>
          <span class="qs-type-meta">{{ page }} / {{ totalPages }}</span>
          <FaButton size="sm" variant="outline" :disabled="loading || page >= totalPages" @click="load(page + 1)">
            下一页
          </FaButton>
        </div>
      </div>
    </div>
  </FaPageMain>

  <QsGenericModal
    v-model="actionOpen"
    :title="actionPost?.status === 'PUBLISHED' ? '隐藏帖子' : '恢复帖子'"
    :description="actionPost?.status === 'PUBLISHED'
      ? '隐藏后首页与社群列表不再展示，但管理员可以恢复。'
      : '恢复后帖子会重新出现在首页与社群列表。'"
    size="sm"
    :submitting="actionSubmitting"
  >
    <div v-if="actionError" class="text-sm text-destructive px-3 py-2 border border-destructive/30 rounded-lg bg-destructive/5">
      {{ actionError }}
    </div>
    <p v-else class="qs-type-body m-0">
      {{ actionPost?.title }}
    </p>
    <template #footer>
      <div class="flex gap-2 w-full items-center justify-end">
        <FaButton variant="outline" :disabled="actionSubmitting" @click="actionOpen = false">
          取消
        </FaButton>
        <FaButton
          :variant="actionPost?.status === 'PUBLISHED' ? 'destructive' : 'default'"
          :loading="actionSubmitting"
          @click="confirmAction"
        >
          {{ actionSubmitting ? '处理中…' : (actionPost?.status === 'PUBLISHED' ? '确认隐藏' : '确认恢复') }}
        </FaButton>
      </div>
    </template>
  </QsGenericModal>
</template>
