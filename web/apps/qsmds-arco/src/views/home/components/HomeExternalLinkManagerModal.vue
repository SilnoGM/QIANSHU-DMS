<script setup lang="ts">
import type { ExternalLinkDto } from '@/api/generated/types.gen'
import { ref, watch } from 'vue'
import { getApiClientFailureMessage } from '@/api/errors'
import externalLinksApi from '@/api/modules/external-links'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'

defineOptions({ name: 'HomeExternalLinkManagerModal' })

const props = defineProps<{
  modelValue: boolean
}>()

const emit = defineEmits<{
  'update:modelValue': [value: boolean]
  'changed': []
}>()

const toast = useQsToast()
const localOpen = ref(props.modelValue)
const links = ref<ExternalLinkDto[]>([])
const loading = ref(false)
const error = ref<string | null>(null)
const submitting = ref(false)
const formError = ref<string | null>(null)
const confirmingDeleteId = ref<string | null>(null)
const deletingId = ref<string | null>(null)
const failedIcons = ref<Record<string, boolean>>({})

interface LinkForm {
  id: string | null
  name: string
  url: string
  description: string
  iconKey: ExternalLinkDto['iconKey']
  sortOrder: number
  enabled: boolean
}

const form = ref<LinkForm | null>(null)

watch(() => props.modelValue, (open) => {
  localOpen.value = open
  if (open) {
    form.value = null
    confirmingDeleteId.value = null
    void load()
  }
})
watch(localOpen, open => emit('update:modelValue', open))
watch(() => links.value, () => {
  failedIcons.value = {}
})

/** 管理列表与首页卡片使用同一 favicon 规则，加载失败时回退到通用链接图标。 */
function faviconUrl(url: string): string {
  try {
    return `${new URL(url).origin}/favicon.ico`
  }
  catch {
    return ''
  }
}

function markIconFailed(id: string): void {
  failedIcons.value = { ...failedIcons.value, [id]: true }
}

async function load(): Promise<void> {
  loading.value = true
  error.value = null
  const controller = new AbortController()
  try {
    const response = await externalLinksApi.list(controller.signal)
    links.value = response.data.items
  }
  catch (failure) {
    error.value = getApiClientFailureMessage(failure, '常用外链加载失败')
  }
  finally {
    loading.value = false
  }
}

function startCreate(): void {
  formError.value = null
  form.value = {
    id: null,
    name: '',
    url: '',
    description: '',
    iconKey: 'link',
    sortOrder: links.value.length * 10,
    enabled: true,
  }
}

function startEdit(item: ExternalLinkDto): void {
  formError.value = null
  form.value = {
    id: item.id,
    name: item.name,
    url: item.url,
    description: item.description ?? '',
    iconKey: item.iconKey,
    sortOrder: item.sortOrder,
    enabled: item.enabled,
  }
}

async function save(): Promise<void> {
  if (form.value === null || submitting.value) {
    return
  }
  const name = form.value.name.trim()
  const url = form.value.url.trim()
  const description = form.value.description.trim()
  if (name === '' || url === '') {
    formError.value = '名称与链接地址为必填项'
    return
  }

  submitting.value = true
  formError.value = null
  const controller = new AbortController()
  try {
    if (form.value.id === null) {
      await externalLinksApi.create(
        {
          name,
          url,
          description: description === '' ? null : description,
          iconKey: form.value.iconKey,
          sortOrder: form.value.sortOrder,
          enabled: form.value.enabled,
        },
        controller.signal,
      )
      toast.success('外链已新增')
    }
    else {
      await externalLinksApi.update(
        form.value.id,
        {
          name,
          url,
          description: description === '' ? null : description,
          iconKey: form.value.iconKey,
          sortOrder: form.value.sortOrder,
          enabled: form.value.enabled,
        },
        controller.signal,
      )
      toast.success('外链已更新')
    }
    submitting.value = false
    form.value = null
    await load()
    emit('changed')
  }
  catch (failure) {
    formError.value = getApiClientFailureMessage(failure, '保存常用外链失败')
  }
  finally {
    submitting.value = false
  }
}

async function remove(item: ExternalLinkDto): Promise<void> {
  if (deletingId.value !== null) {
    return
  }
  deletingId.value = item.id
  const controller = new AbortController()
  try {
    await externalLinksApi.remove(item.id, controller.signal)
    confirmingDeleteId.value = null
    await load()
    emit('changed')
    toast.success('外链已删除')
  }
  catch (failure) {
    toast.error(getApiClientFailureMessage(failure, '删除常用外链失败'))
  }
  finally {
    deletingId.value = null
  }
}
</script>

<template>
  <QsGenericModal
    v-model="localOpen"
    title="管理常用外链"
    description="这里的配置对所有登录用户可见；停用的链接不会出现在首页。"
    size="lg"
  >
    <div class="flex flex-col gap-4">
      <div v-if="form === null" class="flex gap-3 items-center justify-between">
        <p class="qs-type-form-help m-0">
          建议按使用频率排序，首页按排序值升序展示前 12 个启用链接。
        </p>
        <FaButton size="sm" @click="startCreate">
          <FaIcon name="i-lucide:plus" class="size-3.5" aria-hidden="true" />
          新增外链
        </FaButton>
      </div>

      <form v-else class="p-3 border border-border rounded-xl bg-muted/20 flex flex-col gap-3" @submit.prevent="save">
        <div class="gap-3 grid sm:grid-cols-2">
          <label class="flex flex-col gap-1.5">
            <span class="qs-type-form-label">名称 <span class="text-destructive">*</span></span>
            <FaInput v-model="form.name" maxlength="60" placeholder="例如：顺联航账单" :disabled="submitting" />
          </label>
          <label class="flex flex-col gap-1.5">
            <span class="qs-type-form-label">链接地址 <span class="text-destructive">*</span></span>
            <FaInput v-model="form.url" maxlength="2048" placeholder="https://" :disabled="submitting" />
          </label>
        </div>
        <label class="flex flex-col gap-1.5">
          <span class="qs-type-form-label">描述</span>
          <FaInput
            v-model="form.description"
            class="w-full"
            maxlength="120"
            placeholder="首页卡片展示的说明，例如：查看账单与对账进度；留空时显示域名"
            :disabled="submitting"
          />
        </label>
        <div class="gap-3 grid sm:grid-cols-2">
          <label class="flex flex-col gap-1.5">
            <span class="qs-type-form-label">排序</span>
            <FaInput v-model.number="form.sortOrder" type="number" min="0" max="100000" :disabled="submitting" />
          </label>
          <label class="pt-6 flex gap-2 items-center">
            <FaSwitch v-model="form.enabled" :disabled="submitting" />
            <span class="qs-type-form-label">启用</span>
          </label>
        </div>
        <div v-if="formError" class="text-sm text-destructive px-3 py-2 rounded-lg bg-destructive/5">
          {{ formError }}
        </div>
        <div class="flex gap-2 justify-end">
          <FaButton type="button" variant="outline" size="sm" :disabled="submitting" @click="form = null">
            取消
          </FaButton>
          <FaButton type="submit" size="sm" :loading="submitting">
            保存
          </FaButton>
        </div>
      </form>

      <div v-if="loading" class="text-sm text-muted-foreground py-10 text-center">
        加载中…
      </div>
      <div v-else-if="error" class="text-sm text-muted-foreground py-8 text-center flex flex-col gap-2 items-center">
        <p class="m-0">
          {{ error }}
        </p>
        <FaButton size="sm" variant="outline" @click="load">
          重试
        </FaButton>
      </div>
      <div v-else-if="links.length === 0" class="text-sm text-muted-foreground py-10 text-center">
        还没有配置常用外链，点击「新增外链」添加。
      </div>
      <div v-else class="pe-1 flex flex-col gap-1.5 max-h-[46vh] overflow-y-auto">
        <div
          v-for="item in links"
          :key="item.id"
          class="px-3 py-2 border border-border/70 rounded-lg flex gap-3 items-center"
        >
          <span class="text-primary rounded-lg bg-primary/10 flex-center shrink-0 size-8">
            <img
              v-if="!failedIcons[item.id] && faviconUrl(item.url)"
              :src="faviconUrl(item.url)"
              alt=""
              class="rounded-sm size-5 object-contain"
              loading="lazy"
              referrerpolicy="no-referrer"
              @error="markIconFailed(item.id)"
            >
            <span v-else class="text-sm leading-none font-semibold" aria-hidden="true">
              {{ item.name.slice(0, 1) }}
            </span>
          </span>
          <div class="flex-1 min-w-0">
            <div class="flex gap-2 items-center">
              <span class="text-sm font-semibold truncate">{{ item.name }}</span>
              <FaTag v-if="!item.enabled" variant="secondary">
                已停用
              </FaTag>
            </div>
            <p class="text-xs text-muted-foreground m-0 truncate" :title="item.url">
              {{ item.description || item.url }}
            </p>
          </div>
          <span class="text-xs text-muted-foreground shrink-0 tabular-nums">排序 {{ item.sortOrder }}</span>
          <div class="flex shrink-0 gap-1">
            <FaButton size="sm" variant="ghost" :disabled="submitting" @click="startEdit(item)">
              编辑
            </FaButton>
            <template v-if="confirmingDeleteId === item.id">
              <FaButton size="sm" variant="ghost" :disabled="deletingId !== null" @click="confirmingDeleteId = null">
                取消
              </FaButton>
              <FaButton size="sm" variant="destructive" :loading="deletingId === item.id" @click="remove(item)">
                确认删除
              </FaButton>
            </template>
            <FaButton v-else size="sm" variant="ghost" @click="confirmingDeleteId = item.id">
              删除
            </FaButton>
          </div>
        </div>
      </div>
    </div>
  </QsGenericModal>
</template>
