<script setup lang="ts">
import type {
  AnnouncementCreateDto,
  AnnouncementDto,
  AnnouncementUpdateDto,
} from '@/api/generated/types.gen'
import { computed, onMounted, reactive, ref } from 'vue'
import { getApiClientFailureMessage } from '@/api/errors'
import announcementsApi from '@/api/modules/announcements'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import { useAppAuth } from '@/composables/app/auth'

defineOptions({ name: 'SystemAnnouncements' })

type AnnouncementTheme = 'GREEN' | 'BLUE' | 'PURPLE' | 'AMBER'

const THEME_OPTIONS: { label: string, value: AnnouncementTheme }[] = [
  { label: '品牌绿', value: 'GREEN' },
  { label: '蓝色', value: 'BLUE' },
  { label: '紫色', value: 'PURPLE' },
  { label: '琥珀', value: 'AMBER' },
]
const THEME_LABELS = Object.fromEntries(THEME_OPTIONS.map(item => [item.value, item.label])) as Record<AnnouncementTheme, string>

const { auth } = useAppAuth()
const canManage = computed(() => auth('announcements:manage'))

const items = ref<AnnouncementDto[]>([])
const loading = ref(false)
const error = ref<string | null>(null)
let controller: AbortController | null = null

const modalOpen = ref(false)
const editingId = ref<string | null>(null)
const submitting = ref(false)
const formError = ref<string | null>(null)
const form = reactive({
  title: '',
  subtitle: '',
  badgeText: '',
  ctaLabel: '',
  linkUrl: '',
  theme: 'GREEN' as AnnouncementTheme,
  sortOrder: '0',
  enabled: true,
  startsAt: '',
  endsAt: '',
})

const deleting = ref<AnnouncementDto | null>(null)
const deleteOpen = ref(false)
const deleteSubmitting = ref(false)
const deleteError = ref<string | null>(null)

async function load(): Promise<void> {
  if (!canManage.value) {
    return
  }
  controller?.abort()
  const next = new AbortController()
  controller = next
  loading.value = true
  error.value = null
  try {
    const response = await announcementsApi.list(next.signal)
    items.value = response.data.items
  }
  catch (failure) {
    if (!next.signal.aborted) {
      error.value = getApiClientFailureMessage(failure, '公告加载失败')
    }
  }
  finally {
    if (controller === next) {
      loading.value = false
      controller = null
    }
  }
}

function toLocalInput(value: string | null): string {
  if (value === null) {
    return ''
  }
  const date = new Date(value)
  if (Number.isNaN(date.getTime())) {
    return ''
  }
  const offset = date.getTimezoneOffset() * 60_000
  return new Date(date.getTime() - offset).toISOString().slice(0, 16)
}

function toIsoOrNull(value: string): string | null {
  if (value.trim() === '') {
    return null
  }
  const date = new Date(value)
  return Number.isNaN(date.getTime()) ? null : date.toISOString()
}

function openCreate(): void {
  editingId.value = null
  formError.value = null
  form.title = ''
  form.subtitle = ''
  form.badgeText = ''
  form.ctaLabel = ''
  form.linkUrl = ''
  form.theme = 'GREEN'
  form.sortOrder = '0'
  form.enabled = true
  form.startsAt = ''
  form.endsAt = ''
  modalOpen.value = true
}

function openEdit(item: AnnouncementDto): void {
  editingId.value = item.id
  formError.value = null
  form.title = item.title
  form.subtitle = item.subtitle ?? ''
  form.badgeText = item.badgeText ?? ''
  form.ctaLabel = item.ctaLabel ?? ''
  form.linkUrl = item.linkUrl ?? ''
  form.theme = item.theme
  form.sortOrder = String(item.sortOrder)
  form.enabled = item.enabled
  form.startsAt = toLocalInput(item.startsAt)
  form.endsAt = toLocalInput(item.endsAt)
  modalOpen.value = true
}

function buildPayload(): AnnouncementCreateDto | AnnouncementUpdateDto | null {
  const title = form.title.trim()
  if (title === '') {
    formError.value = '标题不能为空'
    return null
  }
  const sortOrder = Number(form.sortOrder)
  if (!Number.isInteger(sortOrder) || sortOrder < 0) {
    formError.value = '排序值必须是非负整数'
    return null
  }
  return {
    title,
    subtitle: form.subtitle.trim() || null,
    badgeText: form.badgeText.trim() || null,
    ctaLabel: form.ctaLabel.trim() || null,
    linkUrl: form.linkUrl.trim() || null,
    theme: form.theme,
    sortOrder,
    enabled: form.enabled,
    startsAt: toIsoOrNull(form.startsAt),
    endsAt: toIsoOrNull(form.endsAt),
  }
}

async function save(): Promise<void> {
  if (submitting.value) {
    return
  }
  const payload = buildPayload()
  if (payload === null) {
    return
  }
  submitting.value = true
  formError.value = null
  const controller = new AbortController()
  try {
    if (editingId.value === null) {
      await announcementsApi.create(payload as AnnouncementCreateDto, controller.signal)
    }
    else {
      await announcementsApi.update(editingId.value, payload as AnnouncementUpdateDto, controller.signal)
    }
    submitting.value = false
    modalOpen.value = false
    await load()
  }
  catch (failure) {
    formError.value = getApiClientFailureMessage(failure, '公告保存失败')
  }
  finally {
    submitting.value = false
  }
}

function requestDelete(item: AnnouncementDto): void {
  deleting.value = item
  deleteError.value = null
  deleteOpen.value = true
}

async function confirmDelete(): Promise<void> {
  if (deleteSubmitting.value || deleting.value === null) {
    return
  }
  deleteSubmitting.value = true
  deleteError.value = null
  const controller = new AbortController()
  try {
    await announcementsApi.remove(deleting.value.id, controller.signal)
    deleteSubmitting.value = false
    deleteOpen.value = false
    deleting.value = null
    await load()
  }
  catch (failure) {
    deleteError.value = getApiClientFailureMessage(failure, '公告删除失败')
  }
  finally {
    deleteSubmitting.value = false
  }
}

function formatWindow(item: AnnouncementDto): string {
  if (item.startsAt === null && item.endsAt === null) {
    return '长期'
  }
  const format = (value: string | null): string => value === null ? '不限' : new Date(value).toLocaleString('zh-CN', { hour12: false })
  return `${format(item.startsAt)} ~ ${format(item.endsAt)}`
}

onMounted(() => {
  void load()
})
</script>

<template>
  <FaPageHeader
    title="通知公告"
    description="维护首页 Banner 轮播公告；一期使用渐变主题，不配置图片。"
  >
    <FaButton :disabled="!canManage" @click="openCreate">
      <FaIcon name="i-lucide:plus" class="size-4" aria-hidden="true" />
      新建公告
    </FaButton>
  </FaPageHeader>

  <FaPageMain main-class="min-w-0">
    <FaEmpty
      v-if="!canManage"
      icon="i-lucide:shield-x"
      title="没有权限"
      description="当前账号不能维护首页公告。"
      class="min-h-64"
    />

    <div v-else class="flex flex-col gap-3 min-w-0">
      <div v-if="error" class="text-sm text-destructive px-3 py-2 border border-destructive/30 rounded-lg bg-destructive/5">
        {{ error }}
      </div>

      <div class="border border-border/70 rounded-lg overflow-x-auto">
        <table class="min-w-[860px] w-full border-collapse">
          <thead class="bg-muted/40">
            <tr>
              <th class="qs-type-table-header px-3 py-2 text-start">
                标题
              </th>
              <th class="qs-type-table-header px-3 py-2 text-start">
                主题
              </th>
              <th class="qs-type-table-header px-3 py-2 text-end">
                排序
              </th>
              <th class="qs-type-table-header px-3 py-2 text-start">
                状态
              </th>
              <th class="qs-type-table-header px-3 py-2 text-start">
                生效时间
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
                <FaEmpty icon="i-lucide:megaphone" title="暂无公告" class="min-h-40" />
              </td>
            </tr>
            <template v-else>
              <tr v-for="item in items" :key="item.id" class="border-t border-border/60">
                <td class="px-3 py-2">
                  <p class="qs-type-body-medium m-0 max-w-[280px] truncate">
                    {{ item.title }}
                  </p>
                  <p v-if="item.subtitle" class="qs-type-meta m-0 max-w-[280px] truncate">
                    {{ item.subtitle }}
                  </p>
                </td>
                <td class="qs-type-body px-3 py-2">
                  {{ THEME_LABELS[item.theme] }}
                </td>
                <td class="qs-type-data px-3 py-2 text-end">
                  {{ item.sortOrder }}
                </td>
                <td class="px-3 py-2">
                  <span
                    class="qs-type-tag px-1.5 py-0.5 rounded"
                    :class="item.enabled ? 'bg-primary/10 text-primary' : 'bg-muted text-muted-foreground'"
                  >
                    {{ item.enabled ? '启用' : '停用' }}
                  </span>
                </td>
                <td class="qs-type-meta px-3 py-2">
                  {{ formatWindow(item) }}
                </td>
                <td class="px-3 py-2 text-end">
                  <div class="flex gap-2 justify-end">
                    <FaButton size="sm" variant="outline" @click="openEdit(item)">
                      编辑
                    </FaButton>
                    <FaButton size="sm" variant="destructive" @click="requestDelete(item)">
                      删除
                    </FaButton>
                  </div>
                </td>
              </tr>
            </template>
          </tbody>
        </table>
      </div>
    </div>
  </FaPageMain>

  <QsGenericModal
    v-model="modalOpen"
    :title="editingId === null ? '新建公告' : '编辑公告'"
    size="2xl"
    :submitting="submitting"
  >
    <div class="flex flex-col gap-4">
      <div v-if="formError" class="text-sm text-destructive px-3 py-2 border border-destructive/30 rounded-lg bg-destructive/5">
        {{ formError }}
      </div>

      <div class="gap-3 grid sm:grid-cols-2">
        <div class="flex flex-col gap-1.5 sm:col-span-2">
          <label for="announcement-title" class="qs-type-form-label">标题</label>
          <FaInput id="announcement-title" v-model="form.title" maxlength="120" :disabled="submitting" />
        </div>
        <div class="flex flex-col gap-1.5 sm:col-span-2">
          <label for="announcement-subtitle" class="qs-type-form-label">副标题</label>
          <FaInput id="announcement-subtitle" v-model="form.subtitle" maxlength="240" :disabled="submitting" />
        </div>
        <div class="flex flex-col gap-1.5">
          <label for="announcement-badge" class="qs-type-form-label">角标文案</label>
          <FaInput id="announcement-badge" v-model="form.badgeText" maxlength="32" :disabled="submitting" />
        </div>
        <div class="flex flex-col gap-1.5">
          <label for="announcement-cta" class="qs-type-form-label">按钮文案</label>
          <FaInput id="announcement-cta" v-model="form.ctaLabel" maxlength="32" :disabled="submitting" />
        </div>
        <div class="flex flex-col gap-1.5 sm:col-span-2">
          <label for="announcement-link" class="qs-type-form-label">跳转链接</label>
          <FaInput id="announcement-link" v-model="form.linkUrl" placeholder="https://… 或 /站内路径" :disabled="submitting" />
        </div>
        <div class="flex flex-col gap-1.5">
          <label class="qs-type-form-label">渐变主题</label>
          <FaSelect v-model="form.theme" :options="THEME_OPTIONS" :disabled="submitting" />
        </div>
        <div class="flex flex-col gap-1.5">
          <label for="announcement-sort" class="qs-type-form-label">排序值</label>
          <FaInput id="announcement-sort" v-model="form.sortOrder" inputmode="numeric" :disabled="submitting" />
        </div>
        <div class="flex flex-col gap-1.5">
          <label for="announcement-starts" class="qs-type-form-label">开始时间</label>
          <FaInput id="announcement-starts" v-model="form.startsAt" type="datetime-local" :disabled="submitting" />
        </div>
        <div class="flex flex-col gap-1.5">
          <label for="announcement-ends" class="qs-type-form-label">结束时间</label>
          <FaInput id="announcement-ends" v-model="form.endsAt" type="datetime-local" :disabled="submitting" />
        </div>
        <div class="flex gap-2 items-center sm:col-span-2">
          <FaSwitch v-model="form.enabled" :disabled="submitting" />
          <span class="qs-type-body">启用</span>
        </div>
      </div>
    </div>

    <template #footer>
      <div class="flex gap-2 w-full items-center justify-end">
        <FaButton variant="outline" :disabled="submitting" @click="modalOpen = false">
          取消
        </FaButton>
        <FaButton :loading="submitting" @click="save">
          {{ submitting ? '保存中…' : '保存' }}
        </FaButton>
      </div>
    </template>
  </QsGenericModal>

  <QsGenericModal
    v-model="deleteOpen"
    title="删除公告"
    description="删除后不可恢复，确认删除这条公告吗？"
    size="sm"
    :submitting="deleteSubmitting"
  >
    <div v-if="deleteError" class="text-sm text-destructive px-3 py-2 border border-destructive/30 rounded-lg bg-destructive/5">
      {{ deleteError }}
    </div>
    <p v-else class="qs-type-body m-0">
      {{ deleting?.title }}
    </p>
    <template #footer>
      <div class="flex gap-2 w-full items-center justify-end">
        <FaButton variant="outline" :disabled="deleteSubmitting" @click="deleteOpen = false">
          取消
        </FaButton>
        <FaButton variant="destructive" :loading="deleteSubmitting" @click="confirmDelete">
          {{ deleteSubmitting ? '删除中…' : '确认删除' }}
        </FaButton>
      </div>
    </template>
  </QsGenericModal>
</template>
