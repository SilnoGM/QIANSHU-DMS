<script setup lang="ts">
import { EditorContent, useEditor } from '@tiptap/vue-3'
import { computed, onBeforeUnmount, ref, watch } from 'vue'
import { getApiClientFailureMessage } from '@/api/errors'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import { IMAGE_ONLY_ACCEPT } from '@/utils/upload-policy'
import {
  COMMUNITY_IMAGE_NODE_NAME,
  createCommunityEditorExtensions,
} from './community-editor-extensions'

const props = defineProps<{
  modelValue: string
  disabled?: boolean
}>()

const emit = defineEmits<{
  'update:modelValue': [value: string]
  'focus': []
}>()

const toast = useQsToast()
const linkHref = ref('')
const fileInput = ref<HTMLInputElement | null>(null)
const uploading = ref(false)
const MAX_IMAGES = 10
const MAX_IMAGE_BYTES = 5 * 1024 * 1024
const ALLOWED_IMAGE_TYPES = ['image/jpeg', 'image/png', 'image/webp']

const editor = useEditor({
  content: props.modelValue,
  editable: props.disabled !== true,
  extensions: createCommunityEditorExtensions(),
  onUpdate: ({ editor: current }) => {
    emit('update:modelValue', current.getHTML())
  },
  onFocus: () => {
    emit('focus')
  },
})

const imageCount = computed(() => (
  [...props.modelValue.matchAll(/\bdata-community-asset-id\s*=/gu)].length
))

watch(() => props.modelValue, (value) => {
  const current = editor.value
  if (current === undefined) {
    return
  }
  if (current.getHTML() !== value) {
    current.commands.setContent(value, { emitUpdate: false })
  }
})

watch(() => props.disabled, (disabled) => {
  editor.value?.setEditable(disabled !== true)
})

function toggleBold(): void {
  editor.value?.chain().focus().toggleBold().run()
}

function toggleItalic(): void {
  editor.value?.chain().focus().toggleItalic().run()
}

function toggleStrike(): void {
  editor.value?.chain().focus().toggleStrike().run()
}

function toggleHeading(level: 2 | 3): void {
  editor.value?.chain().focus().toggleHeading({ level }).run()
}

function toggleBulletList(): void {
  editor.value?.chain().focus().toggleBulletList().run()
}

function toggleOrderedList(): void {
  editor.value?.chain().focus().toggleOrderedList().run()
}

function toggleBlockquote(): void {
  editor.value?.chain().focus().toggleBlockquote().run()
}

function applyLink(): void {
  const current = editor.value
  if (current === undefined) {
    return
  }
  const href = linkHref.value.trim()
  if (href === '') {
    current.chain().focus().extendMarkRange('link').unsetLink().run()
    return
  }
  try {
    const parsed = new URL(href)
    if (!['http:', 'https:'].includes(parsed.protocol)) {
      throw new Error('invalid protocol')
    }
  }
  catch {
    toast.error('链接必须使用 http 或 https')
    return
  }
  current.chain().focus().extendMarkRange('link').setLink({ href }).run()
  linkHref.value = ''
}

function undo(): void {
  editor.value?.chain().focus().undo().run()
}

function redo(): void {
  editor.value?.chain().focus().redo().run()
}

function chooseImage(): void {
  if (props.disabled || uploading.value) {
    return
  }
  if (imageCount.value >= MAX_IMAGES) {
    toast.error(`正文最多包含 ${MAX_IMAGES} 张图片`)
    return
  }
  fileInput.value?.click()
}

async function onImageSelected(event: Event): Promise<void> {
  const input = event.target as HTMLInputElement
  const file = input.files?.[0]
  input.value = ''
  if (file === undefined || uploading.value || props.disabled) {
    return
  }
  if (!ALLOWED_IMAGE_TYPES.includes(file.type)) {
    toast.error('仅支持 JPEG、PNG、WebP 图片')
    return
  }
  if (file.size > MAX_IMAGE_BYTES) {
    toast.error('正文图片不得超过 5 MiB')
    return
  }
  uploading.value = true
  try {
    const { default: communityApi } = await import('@/api/modules/community')
    const response = await communityApi.uploadImage(file, new AbortController().signal)
    editor.value?.chain().focus().insertContent({
      type: COMMUNITY_IMAGE_NODE_NAME,
      attrs: {
        assetId: response.data.mediaAssetId,
        alt: file.name,
      },
    }).run()
  }
  catch (failure) {
    toast.error(getApiClientFailureMessage(failure, '图片上传失败'))
  }
  finally {
    uploading.value = false
  }
}

onBeforeUnmount(() => {
  editor.value?.destroy()
})
</script>

<template>
  <div class="community-editor">
    <div class="community-editor-toolbar">
      <FaButton type="button" variant="ghost" size="icon-sm" title="加粗" :disabled="disabled" @click="toggleBold">
        <FaIcon name="i-lucide:bold" />
      </FaButton>
      <FaButton type="button" variant="ghost" size="icon-sm" title="斜体" :disabled="disabled" @click="toggleItalic">
        <FaIcon name="i-lucide:italic" />
      </FaButton>
      <FaButton type="button" variant="ghost" size="icon-sm" title="删除线" :disabled="disabled" @click="toggleStrike">
        <FaIcon name="i-lucide:strikethrough" />
      </FaButton>
      <FaButton type="button" variant="ghost" size="icon-sm" title="二级标题" :disabled="disabled" @click="toggleHeading(2)">
        H2
      </FaButton>
      <FaButton type="button" variant="ghost" size="icon-sm" title="三级标题" :disabled="disabled" @click="toggleHeading(3)">
        H3
      </FaButton>
      <FaButton type="button" variant="ghost" size="icon-sm" title="无序列表" :disabled="disabled" @click="toggleBulletList">
        <FaIcon name="i-lucide:list" />
      </FaButton>
      <FaButton type="button" variant="ghost" size="icon-sm" title="有序列表" :disabled="disabled" @click="toggleOrderedList">
        <FaIcon name="i-lucide:list-ordered" />
      </FaButton>
      <FaButton type="button" variant="ghost" size="icon-sm" title="引用" :disabled="disabled" @click="toggleBlockquote">
        <FaIcon name="i-lucide:quote" />
      </FaButton>
      <FaButton
        type="button"
        variant="ghost"
        size="icon-sm"
        :title="uploading ? '图片上传中' : '插入图片'"
        :disabled="disabled || uploading"
        @click="chooseImage"
      >
        <FaIcon :name="uploading ? 'i-lucide:loader-circle' : 'i-lucide:image-plus'" :class="uploading ? 'animate-spin' : undefined" />
      </FaButton>
      <FaButton type="button" variant="ghost" size="icon-sm" title="撤销" :disabled="disabled" @click="undo">
        <FaIcon name="i-lucide:undo-2" />
      </FaButton>
      <FaButton type="button" variant="ghost" size="icon-sm" title="重做" :disabled="disabled" @click="redo">
        <FaIcon name="i-lucide:redo-2" />
      </FaButton>
      <span class="community-editor-image-count">{{ imageCount }} / {{ MAX_IMAGES }} 图</span>
    </div>
    <div class="community-editor-link">
      <FaInput v-model="linkHref" class="flex-1 min-w-0" placeholder="链接 https://" :disabled="disabled" />
      <FaButton type="button" variant="outline" size="sm" class="shrink-0" :disabled="disabled" @click="applyLink">
        设置链接
      </FaButton>
    </div>
    <EditorContent :editor="editor" class="community-editor-content" />
    <input
      ref="fileInput"
      class="hidden"
      type="file"
      :accept="IMAGE_ONLY_ACCEPT"
      @change="onImageSelected"
    >
  </div>
</template>

<style scoped>
.community-editor {
  overflow: hidden;
  background: oklch(var(--card));
  border: 1px solid oklch(var(--border));
  border-radius: 14px;
}

.community-editor-toolbar {
  display: flex;
  flex-wrap: wrap;
  gap: 2px;
  align-items: center;
  padding: 8px 10px;
  background: color-mix(in oklab, oklch(var(--muted)) 32%, oklch(var(--card)));
  border-bottom: 1px solid oklch(var(--border));
}

.community-editor-image-count {
  margin-left: auto;
  font-size: 11px;
  font-variant-numeric: tabular-nums;
  color: oklch(var(--muted-foreground));
}

.community-editor-link {
  display: flex;
  gap: 8px;
  align-items: center;
  padding: 8px 10px;
  border-bottom: 1px solid oklch(var(--border));
}

.community-editor-content :deep(.ProseMirror) {
  min-height: 420px;
  padding: 16px;
  font-size: 14px;
  line-height: 1.8;
  overflow-wrap: anywhere;
}

.community-editor-content :deep(.ProseMirror:focus) {
  outline: none;
}

.community-editor-content :deep(.ProseMirror p) {
  margin: 0 0 10px;
}

.community-editor-content :deep(.ProseMirror h2) {
  margin: 20px 0 10px;
  font-size: 20px;
  line-height: 1.4;
}

.community-editor-content :deep(.ProseMirror h3) {
  margin: 16px 0 8px;
  font-size: 17px;
  line-height: 1.45;
}

.community-editor-content :deep(.ProseMirror ul),
.community-editor-content :deep(.ProseMirror ol) {
  padding-left: 22px;
  margin: 0 0 10px;
}

.community-editor-content :deep(.ProseMirror blockquote) {
  padding-left: 12px;
  margin: 12px 0;
  color: oklch(var(--muted-foreground));
  border-left: 3px solid color-mix(in oklab, oklch(var(--primary)) 45%, oklch(var(--border)));
}

.community-editor-content :deep(.ProseMirror a) {
  color: oklch(var(--primary));
  text-decoration: underline;
  text-underline-offset: 3px;
}
</style>
