<script setup lang="ts">
import { computed, ref } from 'vue'
import VariableTextInput from './VariableTextInput.vue'

type ItemField = 'key' | 'value'
type VariableField = 'page' | 'title' | 'description' | `contentItems.${number}.${ItemField}`

interface VariableInputRef {
  insertVariable?: (name: string) => void
}

interface ContentItemDraft {
  key: string
  value: string
}

const props = defineProps<{
  modelValue: Record<string, unknown>
  disabled?: boolean
  errors: Record<string, string>
}>()

const emit = defineEmits<{
  'update:modelValue': [value: Record<string, unknown>]
}>()

const MAX_CONTENT_ITEMS = 10

const pageRef = ref<VariableInputRef | null>(null)
const titleRef = ref<VariableInputRef | null>(null)
const descriptionRef = ref<VariableInputRef | null>(null)
const itemFieldRefs = ref<Record<string, VariableInputRef | null>>({})
const lastFocusedField = ref<VariableField>('title')

const page = computed(() => typeof props.modelValue.page === 'string' ? props.modelValue.page : '')
const title = computed(() => typeof props.modelValue.title === 'string' ? props.modelValue.title : '')
const description = computed(() => typeof props.modelValue.description === 'string' ? props.modelValue.description : '')
const emphasisFirstItem = computed(() => props.modelValue.emphasisFirstItem === true)
const contentItems = computed<ContentItemDraft[]>(() => {
  const raw = props.modelValue.contentItems
  if (!Array.isArray(raw)) {
    return []
  }
  return raw.map((rawItem) => {
    const item = typeof rawItem === 'object' && rawItem !== null && !Array.isArray(rawItem)
      ? rawItem as Record<string, unknown>
      : {}
    return {
      key: typeof item.key === 'string' ? item.key : '',
      value: typeof item.value === 'string' ? item.value : '',
    }
  })
})

function update(next: Record<string, unknown>): void {
  emit('update:modelValue', next)
}

function setString(field: 'page' | 'title' | 'description', value: string, nullable = false): void {
  const normalized = value.trim().length === 0 && nullable ? null : value
  update({ ...props.modelValue, [field]: normalized })
}

function setEmphasis(value: boolean | undefined): void {
  update({ ...props.modelValue, emphasisFirstItem: value === true })
}

function updateItem(index: number, field: ItemField, value: string): void {
  const next = contentItems.value.map((item, current) => current === index ? { ...item, [field]: value } : item)
  update({ ...props.modelValue, contentItems: next })
}

function addItem(): void {
  if (contentItems.value.length >= MAX_CONTENT_ITEMS) {
    return
  }
  update({ ...props.modelValue, contentItems: [...contentItems.value, { key: '', value: '' }] })
}

function removeItem(index: number): void {
  // 行删除后索引会整体前移，清空动态 ref 让重渲染重新登记，避免变量插入落到旧行。
  itemFieldRefs.value = {}
  update({ ...props.modelValue, contentItems: contentItems.value.filter((_, current) => current !== index) })
}

function setItemFieldRef(index: number, field: ItemField, instance: unknown): void {
  itemFieldRefs.value[`contentItems.${index}.${field}`] = (instance as VariableInputRef | null) ?? null
}

function focusItemField(index: number, field: ItemField): void {
  lastFocusedField.value = `contentItems.${index}.${field}`
}

function insertVariable(name: string): void {
  if (lastFocusedField.value === 'page') {
    pageRef.value?.insertVariable?.(name)
    return
  }
  if (lastFocusedField.value === 'title') {
    titleRef.value?.insertVariable?.(name)
    return
  }
  if (lastFocusedField.value === 'description') {
    descriptionRef.value?.insertVariable?.(name)
    return
  }
  itemFieldRefs.value[lastFocusedField.value]?.insertVariable?.(name)
}

defineExpose({ insertVariable })
</script>

<template>
  <div class="flex flex-col gap-4">
    <div class="flex flex-wrap gap-2 items-baseline">
      <div class="text-xs text-muted-foreground font-medium">
        小程序通知
      </div>
      <span class="text-[11px] text-muted-foreground">
        AppID 使用系统配置，无需填写；标题、描述、页面路径和内容项支持变量
      </span>
    </div>

    <div class="gap-3 grid md:grid-cols-2">
      <label class="text-sm flex flex-col gap-1">
        <span class="font-medium">标题</span>
        <VariableTextInput
          ref="titleRef"
          :model-value="title"
          :disabled="disabled"
          maxlength="12"
          placeholder="4-12 个字符，支持 {{变量}}"
          @focus="lastFocusedField = 'title'"
          @update:model-value="value => setString('title', value)"
        />
        <span class="text-[11px] text-muted-foreground">企业微信要求 4-12 个字符</span>
        <span v-if="errors.title !== undefined" class="text-xs text-destructive">{{ errors.title }}</span>
      </label>
      <label class="text-sm flex flex-col gap-1">
        <span class="font-medium">描述（可选）</span>
        <VariableTextInput
          ref="descriptionRef"
          :model-value="description"
          :disabled="disabled"
          maxlength="12"
          placeholder="4-12 个字符，支持 {{变量}}"
          @focus="lastFocusedField = 'description'"
          @update:model-value="value => setString('description', value, true)"
        />
        <span class="text-[11px] text-muted-foreground">填写时同样要求 4-12 个字符</span>
        <span v-if="errors.description !== undefined" class="text-xs text-destructive">{{ errors.description }}</span>
      </label>
      <label class="text-sm flex flex-col gap-1 md:col-span-2">
        <span class="font-medium">页面路径（可选）</span>
        <VariableTextInput
          ref="pageRef"
          :model-value="page"
          :disabled="disabled"
          placeholder="pages/todos/index"
          @focus="lastFocusedField = 'page'"
          @update:model-value="value => setString('page', value, true)"
        />
        <span class="text-[11px] text-muted-foreground">
          必须以 pages/ 开头，可带查询串；不填则点击消息后不跳转
        </span>
        <span v-if="errors.page !== undefined" class="text-xs text-destructive">{{ errors.page }}</span>
      </label>
      <label class="text-sm flex gap-2 items-center md:col-span-2">
        <FaSwitch
          :model-value="emphasisFirstItem"
          :disabled="disabled"
          @update:model-value="setEmphasis"
        />
        <span class="font-medium">放大第一个内容项</span>
      </label>
    </div>

    <div class="flex flex-col gap-2">
      <div class="flex flex-wrap gap-2 items-center justify-between">
        <div>
          <div class="text-sm font-medium">
            内容项
          </div>
          <p class="text-xs text-muted-foreground mt-0.5">
            最多 10 组；名称不超过 10 个字符，取值不超过 30 个字符；名称和取值同时为空的组不会发送。
          </p>
        </div>
        <span class="text-xs text-muted-foreground tabular-nums">{{ contentItems.length }} / {{ MAX_CONTENT_ITEMS }}</span>
      </div>
      <p v-if="errors.contentItems !== undefined" class="text-xs text-destructive m-0">
        {{ errors.contentItems }}
      </p>

      <div
        v-for="(item, index) in contentItems"
        :key="index"
        class="p-3 border border-border rounded-lg bg-muted/20 flex flex-col gap-2"
      >
        <div class="flex flex-wrap gap-2 items-center justify-between">
          <span class="text-sm font-medium">内容项 {{ index + 1 }}</span>
          <FaButton
            v-if="!disabled"
            variant="ghost"
            size="icon-sm"
            title="删除内容项"
            @click="removeItem(index)"
          >
            <FaIcon name="i-lucide:trash-2" />
          </FaButton>
        </div>
        <div class="gap-3 grid md:grid-cols-2">
          <label class="text-sm flex flex-col gap-1">
            <span class="font-medium">名称</span>
            <VariableTextInput
              :ref="instance => setItemFieldRef(index, 'key', instance)"
              :model-value="item.key"
              :disabled="disabled"
              maxlength="10"
              placeholder="如 采购单号"
              @focus="focusItemField(index, 'key')"
              @update:model-value="value => updateItem(index, 'key', value)"
            />
            <span v-if="errors[`contentItems.${index}.key`] !== undefined" class="text-xs text-destructive">
              {{ errors[`contentItems.${index}.key`] }}
            </span>
          </label>
          <label class="text-sm flex flex-col gap-1">
            <span class="font-medium">取值</span>
            <VariableTextInput
              :ref="instance => setItemFieldRef(index, 'value', instance)"
              :model-value="item.value"
              :disabled="disabled"
              maxlength="30"
              placeholder="支持 {{变量}}"
              @focus="focusItemField(index, 'value')"
              @update:model-value="value => updateItem(index, 'value', value)"
            />
            <span v-if="errors[`contentItems.${index}.value`] !== undefined" class="text-xs text-destructive">
              {{ errors[`contentItems.${index}.value`] }}
            </span>
          </label>
        </div>
      </div>

      <FaButton
        v-if="!disabled"
        variant="outline"
        size="sm"
        :disabled="contentItems.length >= MAX_CONTENT_ITEMS"
        @click="addItem"
      >
        <FaIcon name="i-lucide:plus" />
        添加内容项
      </FaButton>
    </div>
  </div>
</template>
