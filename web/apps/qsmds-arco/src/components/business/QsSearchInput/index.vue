<script setup lang="ts">
import { useDebounceFn } from '@vueuse/core'
import { normalizeSearchKeyword } from '@/utils/search-keyword'

defineOptions({ name: 'QsSearchInput' })

const props = withDefaults(defineProps<{
  ariaLabel?: string
  buttonLabel?: string
  /** 输入后自动提交的防抖毫秒数；0 表示只在 Enter/按钮/清空时提交。 */
  debounce?: number
  disabled?: boolean
  /** 输入框自身宽度类；默认吃满父容器，列表工具栏可传 sm-max-w-80。 */
  inputClass?: string
  loading?: boolean
  maxlength?: number
  placeholder?: string
  showButton?: boolean
  /** 逐键过滤型页面使用：每次输入都发出 search，可再配合 debounce。 */
  submitOnInput?: boolean
}>(), {
  ariaLabel: undefined,
  buttonLabel: '查询',
  debounce: 0,
  disabled: false,
  inputClass: undefined,
  loading: false,
  maxlength: 128,
  placeholder: '搜索',
  showButton: true,
  submitOnInput: false,
})

const emit = defineEmits<{
  clear: []
  search: [keyword: string]
}>()

const modelValue = defineModel<string>('modelValue', { default: '' })
const draft = ref(modelValue.value)
// 受控值回写 draft 时不能再触发一次 search，否则页面会收到重复请求。
let syncingDraft = false

watch(modelValue, (value) => {
  if (normalizeSearchKeyword(draft.value) === value) {
    return
  }
  syncingDraft = true
  draft.value = value
  syncingDraft = false
}, { flush: 'sync' })

const debouncedEmit = useDebounceFn(() => {
  emitSearch()
}, Math.max(props.debounce, 0))

watch(draft, () => {
  if (syncingDraft) {
    return
  }
  // debounce > 0 本身即表示“输入后自动提交”，无需再额外声明 submitOnInput。
  if (props.submitOnInput || props.debounce > 0) {
    if (props.debounce > 0) {
      debouncedEmit()
    }
    else {
      emitSearch()
    }
  }
}, { flush: 'sync' })

function handleInput(value: string | number | undefined): void {
  draft.value = value === undefined || value === null ? '' : String(value)
}

function emitSearch(): void {
  const next = normalizeSearchKeyword(draft.value)
  if (modelValue.value !== next) {
    modelValue.value = next
  }
  emit('search', next)
}

function submit(): void {
  const next = normalizeSearchKeyword(draft.value)
  if (!props.submitOnInput && draft.value !== next) {
    // 提交式输入框在提交时才收敛首尾/全角空白，避免用户输入过程中光标跳动。
    syncingDraft = true
    draft.value = next
    syncingDraft = false
  }
  emitSearch()
}

function handleClear(): void {
  syncingDraft = true
  draft.value = ''
  syncingDraft = false
  emitSearch()
  emit('clear')
}

const inputRef = useTemplateRef<{
  ref?: { blur?: () => void, focus?: () => void } | HTMLInputElement | null
}>('inputRef')

function focus(): void {
  inputRef.value?.ref?.focus?.()
}

function blur(): void {
  inputRef.value?.ref?.blur?.()
}

defineExpose({ blur, focus })
</script>

<template>
  <div data-slot="qs-search-input" class="flex flex-1 gap-2 min-w-0 items-center">
    <FaInput
      ref="inputRef"
      :model-value="draft"
      type="text"
      clearable
      class="w-full"
      :class="props.inputClass"
      enterkeyhint="search"
      inputmode="search"
      :aria-label="props.ariaLabel ?? props.placeholder"
      :disabled="props.disabled"
      :maxlength="props.maxlength"
      :placeholder="props.placeholder"
      @clear="handleClear"
      @keyup.enter="submit"
      @update:model-value="handleInput"
    >
      <template #start>
        <FaIcon name="i-lucide:search" />
      </template>
      <template v-if="props.loading" #end>
        <FaIcon name="i-lucide:loader-circle" class="animate-spin" />
      </template>
    </FaInput>
    <FaButton v-if="props.showButton" type="button" variant="outline" class="shrink-0 min-h-11 md:min-h-9" :disabled="props.disabled" @click="submit">
      {{ props.buttonLabel }}
    </FaButton>
  </div>
</template>
