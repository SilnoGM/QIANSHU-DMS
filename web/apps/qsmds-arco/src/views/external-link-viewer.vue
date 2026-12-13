<script setup lang="ts">
defineOptions({ name: 'ExternalLinkViewer' })

const route = useRoute()

const targetUrl = computed(() => {
  return typeof route.query.iframe === 'string' ? route.query.iframe : ''
})

function openInNewWindow(): void {
  if (targetUrl.value !== '') {
    window.open(targetUrl.value, '_blank', 'noopener,noreferrer')
  }
}
</script>

<template>
  <FaPageMain class="flex flex-col justify-center">
    <div class="flex flex-col gap-3 items-center">
      <FaIcon name="i-lucide:external-link" class="text-primary/80 size-10" aria-hidden="true" />
      <p class="text-sm text-muted-foreground m-0">
        正在打开外部链接
      </p>
      <FaButton v-if="targetUrl" type="button" variant="outline" @click="openInNewWindow">
        在新窗口打开
      </FaButton>
    </div>
  </FaPageMain>
</template>
