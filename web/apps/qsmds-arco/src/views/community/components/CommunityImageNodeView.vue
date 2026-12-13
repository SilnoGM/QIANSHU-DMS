<script setup lang="ts">
import { nodeViewProps, NodeViewWrapper } from '@tiptap/vue-3'
import { computed, ref, watch } from 'vue'
import { communityImageContentUrl } from './community-image-url'

const props = defineProps(nodeViewProps)

const assetId = computed(() => (
  typeof props.node.attrs.assetId === 'string' ? props.node.attrs.assetId : ''
))
const alt = computed(() => (
  typeof props.node.attrs.alt === 'string' ? props.node.attrs.alt : ''
))
const src = computed(() => assetId.value === '' ? '' : communityImageContentUrl(assetId.value))
const loading = ref(true)
const failed = ref(false)

watch(src, () => {
  loading.value = src.value !== ''
  failed.value = assetId.value === ''
}, { immediate: true })
</script>

<template>
  <NodeViewWrapper
    as="div"
    class="community-image-node"
    :class="{ 'is-selected': props.selected }"
    data-drag-handle
  >
    <div v-if="failed" class="community-image-fallback">
      图片无法加载
    </div>
    <img
      v-else
      :src="src"
      :alt="alt"
      draggable="false"
      @load="loading = false"
      @error="failed = true; loading = false"
    >
    <span v-if="loading && !failed" class="community-image-loading">图片加载中…</span>
  </NodeViewWrapper>
</template>

<style scoped>
.community-image-node {
  position: relative;
  display: block;
  margin: 12px 0;
  line-height: 0;
  border-radius: 12px;
}

.community-image-node.is-selected {
  box-shadow: 0 0 0 2px oklch(var(--primary) / 45%);
}

.community-image-node img {
  display: block;
  max-width: 100%;
  max-height: 520px;
  object-fit: contain;
  border-radius: 12px;
}

.community-image-loading,
.community-image-fallback {
  display: flex;
  align-items: center;
  justify-content: center;
  min-height: 120px;
  font-size: 12px;
  line-height: 1.5;
  color: oklch(var(--muted-foreground));
  background: color-mix(in oklab, oklch(var(--muted)) 40%, oklch(var(--card)));
  border: 1px dashed oklch(var(--border));
  border-radius: 12px;
}
</style>
