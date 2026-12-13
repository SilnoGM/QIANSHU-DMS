<script setup lang="ts">
import { EditorContent, useEditor } from '@tiptap/vue-3'
import { onBeforeUnmount, watch } from 'vue'
import { createCommunityEditorExtensions } from './community-editor-extensions'

const props = defineProps<{
  html: string
}>()

const editor = useEditor({
  content: props.html,
  editable: false,
  extensions: createCommunityEditorExtensions(),
})

watch(() => props.html, (html) => {
  const current = editor.value
  if (current === undefined) {
    return
  }
  if (current.getHTML() !== html) {
    current.commands.setContent(html, { emitUpdate: false })
  }
})

onBeforeUnmount(() => {
  editor.value?.destroy()
})
</script>

<template>
  <EditorContent :editor="editor" class="community-rich-content" />
</template>

<style scoped>
.community-rich-content :deep(.ProseMirror) {
  font-size: 15px;
  line-height: 1.9;
  color: color-mix(in oklab, oklch(var(--foreground)) 92%, transparent);
  overflow-wrap: anywhere;
}

.community-rich-content :deep(.ProseMirror:focus) {
  outline: none;
}

.community-rich-content :deep(.ProseMirror p) {
  margin: 0 0 12px;
}

.community-rich-content :deep(.ProseMirror p:last-child) {
  margin-bottom: 0;
}

.community-rich-content :deep(.ProseMirror h2) {
  margin: 24px 0 12px;
  font-size: 20px;
  font-weight: 700;
  line-height: 1.4;
}

.community-rich-content :deep(.ProseMirror h3) {
  margin: 20px 0 10px;
  font-size: 17px;
  font-weight: 650;
  line-height: 1.45;
}

.community-rich-content :deep(.ProseMirror ul),
.community-rich-content :deep(.ProseMirror ol) {
  padding-left: 22px;
  margin: 0 0 12px;
}

.community-rich-content :deep(.ProseMirror li) {
  margin: 4px 0;
}

.community-rich-content :deep(.ProseMirror blockquote) {
  padding: 8px 14px;
  margin: 14px 0;
  color: oklch(var(--muted-foreground));
  background: color-mix(in oklab, oklch(var(--muted)) 30%, oklch(var(--card)));
  border-left: 3px solid color-mix(in oklab, oklch(var(--primary)) 45%, oklch(var(--border)));
  border-radius: 0 8px 8px 0;
}

.community-rich-content :deep(.ProseMirror a) {
  color: oklch(var(--primary));
  text-decoration: underline;
  text-underline-offset: 3px;
}

.community-rich-content :deep(.ProseMirror img) {
  display: block;
  max-width: 100%;
  max-height: 520px;
  margin: 12px 0;
  object-fit: contain;
  border-radius: 12px;
}

.community-rich-content :deep(.ProseMirror strong) {
  font-weight: 650;
}
</style>
