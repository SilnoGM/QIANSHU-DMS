<script setup lang="ts">
import type { CommunityPostDto } from '@/api/generated/types.gen'
import type { CommunityCategory } from '@/views/operations-report/personal-home/home.logic'
import { computed, onBeforeUnmount, ref, watch } from 'vue'
import { getApiClientFailureMessage } from '@/api/errors'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import { communityCategoryLabel } from '@/views/operations-report/personal-home/home.logic'
import CommunityRichContentView from './components/CommunityRichContentView.vue'
import CommunityRichTextEditor from './components/CommunityRichTextEditor.vue'
import { communityContentText, plainTextToHtml } from './content-text'

defineOptions({ name: 'CommunityPostEditor' })

const route = useRoute()
const router = useRouter()
const toast = useQsToast()

// 页面可能在应用启动期首次被路由懒加载；动态引入 API，避免 api/index 与账户 Store 的初始化环。
async function communityApiClient() {
  return (await import('@/api/modules/community')).default
}

const postId = computed(() => (
  typeof route.params.id === 'string' && route.params.id.length > 0 ? route.params.id : null
))
const editing = computed(() => postId.value !== null)
const category = ref<CommunityCategory>('EXPERIENCE')
const title = ref('')
const contentHtml = ref('')
const loading = ref(false)
const submitting = ref(false)
const error = ref<string | null>(null)
const loadError = ref<string | null>(null)
let controller: AbortController | null = null

const categoryOptions = computed(() => [
  { label: communityCategoryLabel('INDUSTRY_NEWS'), value: 'INDUSTRY_NEWS' },
  { label: communityCategoryLabel('EXPERIENCE'), value: 'EXPERIENCE' },
  { label: communityCategoryLabel('TIPS'), value: 'TIPS' },
  { label: communityCategoryLabel('CHATTER'), value: 'CHATTER' },
])
const textLength = computed(() => [...communityContentText(contentHtml.value)].length)
const previewTitle = computed(() => title.value.trim() || '帖子标题')
const previewCategory = computed(() => communityCategoryLabel(category.value))
const previewHasContent = computed(() => communityContentText(contentHtml.value).length > 0 || contentHtml.value.includes('data-community-asset-id'))

async function loadPost(): Promise<void> {
  controller?.abort()
  loadError.value = null
  error.value = null
  if (postId.value === null) {
    category.value = 'EXPERIENCE'
    title.value = ''
    contentHtml.value = ''
    loading.value = false
    return
  }
  const current = new AbortController()
  controller = current
  loading.value = true
  try {
    const api = await communityApiClient()
    const post: CommunityPostDto = (await api.get(postId.value, current.signal)).data
    if (current.signal.aborted) {
      return
    }
    if (!post.isOwn) {
      loadError.value = '只能编辑自己的帖子'
      return
    }
    category.value = post.category
    title.value = post.title
    contentHtml.value = post.contentHtml ?? plainTextToHtml(post.content)
  }
  catch (failure) {
    if (!current.signal.aborted) {
      loadError.value = getApiClientFailureMessage(failure, '帖子加载失败')
    }
  }
  finally {
    if (controller === current) {
      controller = null
      loading.value = false
    }
  }
}

async function submit(): Promise<void> {
  if (submitting.value) {
    return
  }
  const normalizedTitle = title.value.trim()
  const plainText = communityContentText(contentHtml.value)
  if (normalizedTitle === '') {
    error.value = '请输入标题'
    return
  }
  if (plainText === '') {
    error.value = '请输入正文'
    return
  }
  if ([...plainText].length > 5000) {
    error.value = '正文不能超过 5000 个字符'
    return
  }
  submitting.value = true
  error.value = null
  const current = new AbortController()
  try {
    const api = await communityApiClient()
    const body = {
      category: category.value,
      title: normalizedTitle,
      content: plainText,
      contentHtml: contentHtml.value,
    }
    const response = postId.value === null
      ? await api.create(body, current.signal)
      : await api.update(postId.value, body, current.signal)
    toast.success(postId.value === null ? '帖子已发布' : '帖子已更新')
    await router.replace({
      name: 'communityPostDetail',
      params: { id: response.data.id },
    })
  }
  catch (failure) {
    error.value = getApiClientFailureMessage(failure, '保存失败')
  }
  finally {
    submitting.value = false
  }
}

function cancel(): void {
  void router.push('/')
}

watch(postId, () => {
  void loadPost()
}, { immediate: true })

onBeforeUnmount(() => {
  controller?.abort()
})
</script>

<template>
  <div class="post-editor-page">
    <div class="editor-shell">
      <header class="editor-page-header">
        <div>
          <h1 class="editor-heading">
            {{ editing ? '编辑帖子' : '新建帖子' }}
          </h1>
          <p class="editor-subtitle">
            {{ editing ? '修改后保存即可更新帖子' : '编辑内容并实时查看右侧预览' }}
          </p>
        </div>
        <div class="editor-actions">
          <FaButton type="button" variant="outline" :disabled="submitting" @click="cancel">
            取消
          </FaButton>
          <FaButton type="button" :loading="submitting" @click="submit">
            {{ editing ? '保存修改' : '发布帖子' }}
          </FaButton>
        </div>
      </header>

      <section v-if="loading" class="editor-state">
        帖子加载中…
      </section>

      <section v-else-if="loadError" class="editor-state" role="alert">
        <FaIcon name="i-lucide:circle-alert" class="text-destructive size-6" aria-hidden="true" />
        <p>{{ loadError }}</p>
        <FaButton type="button" variant="outline" size="sm" @click="cancel">
          返回主页
        </FaButton>
      </section>

      <div v-else class="editor-grid">
        <section class="editor-card" aria-label="帖子编辑区">
          <div v-if="error" class="editor-error" role="alert">
            {{ error }}
          </div>

          <div class="editor-field">
            <label class="editor-label">分类</label>
            <FaSelect v-model="category" :options="categoryOptions" :disabled="submitting" />
          </div>

          <div class="editor-field">
            <label for="community-post-title" class="editor-label">标题</label>
            <FaInput
              id="community-post-title"
              v-model="title"
              maxlength="120"
              placeholder="一句话概括这条帖子"
              :disabled="submitting"
            />
          </div>

          <div class="editor-field">
            <label class="editor-label">正文</label>
            <CommunityRichTextEditor v-model="contentHtml" :disabled="submitting" />
            <div class="editor-count">
              {{ textLength }} / 5000
            </div>
          </div>
        </section>

        <aside class="preview-card" aria-label="帖子预览">
          <div class="preview-label">
            实时预览
          </div>
          <article class="preview-article">
            <div class="preview-meta">
              <span class="preview-category">{{ previewCategory }}</span>
            </div>
            <h2 class="preview-title">
              {{ previewTitle }}
            </h2>
            <CommunityRichContentView
              v-if="previewHasContent"
              :html="contentHtml"
              class="preview-content"
            />
            <p v-else class="preview-empty">
              正文内容会显示在这里
            </p>
          </article>
        </aside>
      </div>
    </div>
  </div>
</template>

<style scoped>
.post-editor-page {
  min-height: 100%;
  padding: 12px;
  background: radial-gradient(900px 320px at 50% -80px, color-mix(in oklab, oklch(var(--primary)) 6%, transparent), transparent 70%);
}

.editor-shell {
  width: 100%;
}

.editor-page-header {
  display: flex;
  flex-wrap: wrap;
  gap: 12px 20px;
  align-items: center;
  justify-content: space-between;
  padding: 16px 20px;
  margin-bottom: 16px;
  background: oklch(var(--card));
  border: 1px solid color-mix(in oklab, oklch(var(--border)) 82%, transparent);
  border-radius: 18px;
  box-shadow: 0 1px 2px rgb(18 32 24 / 4%), 0 16px 40px rgb(18 32 24 / 5%);
}

.editor-heading {
  margin: 0;
  font-size: 20px;
  font-weight: 700;
  letter-spacing: -0.02em;
}

.editor-subtitle {
  margin: 4px 0 0;
  font-size: 12px;
  color: oklch(var(--muted-foreground));
}

.editor-actions {
  display: flex;
  gap: 8px;
  align-items: center;
}

.editor-grid {
  display: grid;
  grid-template-columns: minmax(0, 7fr) minmax(0, 3fr);
  gap: 16px;
  align-items: start;
}

.editor-card,
.preview-card {
  background: oklch(var(--card));
  border: 1px solid color-mix(in oklab, oklch(var(--border)) 82%, transparent);
  border-radius: 18px;
  box-shadow: 0 1px 2px rgb(18 32 24 / 4%), 0 16px 40px rgb(18 32 24 / 5%);
}

.editor-card {
  display: flex;
  flex-direction: column;
  gap: 16px;
  padding: 24px 26px;
}

.editor-field {
  display: flex;
  flex-direction: column;
  gap: 8px;
}

.editor-field :deep([data-slot="select-trigger"]),
.editor-field :deep([data-slot="input-group"]) {
  width: 100%;
}

.editor-label {
  font-size: 12px;
  font-weight: 600;
  color: oklch(var(--muted-foreground));
}

.editor-count {
  font-size: 11px;
  font-variant-numeric: tabular-nums;
  color: oklch(var(--muted-foreground));
  text-align: right;
}

.editor-error {
  padding: 10px 12px;
  font-size: 13px;
  color: oklch(var(--destructive));
  background: color-mix(in oklab, oklch(var(--destructive)) 8%, oklch(var(--card)));
  border: 1px solid color-mix(in oklab, oklch(var(--destructive)) 28%, oklch(var(--border)));
  border-radius: 10px;
}

.editor-state {
  display: flex;
  flex-direction: column;
  gap: 10px;
  align-items: center;
  padding: 56px 24px;
  text-align: center;
  background: oklch(var(--card));
  border: 1px solid oklch(var(--border));
  border-radius: 18px;
}

.editor-state p {
  margin: 0;
  font-size: 13px;
  color: oklch(var(--muted-foreground));
}

.preview-card {
  position: sticky;
  top: 12px;
  max-height: calc(100dvh - 24px);
  padding: 20px 22px;
  overflow: auto;
}

.preview-label {
  padding-bottom: 12px;
  margin-bottom: 14px;
  font-size: 11px;
  font-weight: 600;
  color: oklch(var(--muted-foreground));
  letter-spacing: 0.08em;
  border-bottom: 1px solid oklch(var(--border));
}

.preview-article {
  min-width: 0;
}

.preview-meta {
  display: flex;
  align-items: center;
}

.preview-category {
  padding: 2px 8px;
  font-size: 11px;
  font-weight: 600;
  color: oklch(var(--primary));
  background: color-mix(in oklab, oklch(var(--primary)) 10%, oklch(var(--card)));
  border: 1px solid color-mix(in oklab, oklch(var(--primary)) 24%, oklch(var(--card)));
  border-radius: 999px;
}

.preview-title {
  margin: 12px 0 0;
  font-size: 22px;
  font-weight: 700;
  line-height: 1.4;
  overflow-wrap: anywhere;
}

.preview-content {
  margin-top: 14px;
}

.preview-empty {
  padding: 24px 12px;
  margin: 14px 0 0;
  font-size: 12px;
  color: oklch(var(--muted-foreground));
  text-align: center;
  border: 1px dashed oklch(var(--border));
  border-radius: 12px;
}

@media (width <= 1279px) {
  .editor-grid {
    grid-template-columns: minmax(0, 1fr);
  }

  .preview-card {
    position: static;
    max-height: none;
  }
}

@media (width <= 639px) {
  .post-editor-page {
    padding: 8px;
  }

  .editor-card,
  .preview-card {
    padding: 18px;
  }

  .editor-page-header {
    padding: 14px 16px;
  }

  .editor-actions {
    width: 100%;
  }

  .editor-heading {
    font-size: 18px;
  }

  .preview-title {
    font-size: 20px;
  }
}

@media (prefers-reduced-motion: reduce) {
  .editor-card,
  .preview-card {
    transition: none;
  }
}
</style>
