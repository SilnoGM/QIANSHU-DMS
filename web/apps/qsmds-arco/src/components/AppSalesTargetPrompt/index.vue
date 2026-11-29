<script setup lang="ts">
import type { SalesPerformanceCurrentTargetsDto } from '@/api/generated/types.gen'
import { computed, onBeforeUnmount, ref, watch } from 'vue'
import salesPerformanceApi from '@/api/modules/sales-performance'
import { useAppAuth } from '@/composables/app/auth'
import eventBus from '@/utils/eventBus'
import HomeTargetEditorModal from '@/views/home/components/HomeTargetEditorModal.vue'

defineOptions({ name: 'AppSalesTargetPrompt' })

const accountStore = useAppAccountStore()
const { auth } = useAppAuth()

const canRead = computed(() => auth('sales-performance:read'))
const targets = ref<SalesPerformanceCurrentTargetsDto | null>(null)
const promptOpen = ref(false)
let checkedUserId: string | null = null
let controller: AbortController | null = null

async function check(): Promise<void> {
  if (accountStore.authState !== 'authenticated' || !canRead.value) {
    promptOpen.value = false
    checkedUserId = null
    return
  }
  const userId = accountStore.userId
  if (userId === '' || userId === checkedUserId) {
    return
  }
  checkedUserId = userId
  controller?.abort()
  const next = new AbortController()
  controller = next
  try {
    const response = await salesPerformanceApi.currentTargets(next.signal)
    if (next.signal.aborted) {
      return
    }
    targets.value = response.data
    // 状态查询失败时保持 fail-open：不因接口故障把用户锁在不可关闭弹窗里。
    promptOpen.value = response.data.shouldPromptMonthly
  }
  catch {
    if (!next.signal.aborted) {
      promptOpen.value = false
    }
  }
  finally {
    if (controller === next) {
      controller = null
    }
  }
}

function onSaved(next: SalesPerformanceCurrentTargetsDto): void {
  targets.value = next
  promptOpen.value = false
  eventBus.emit('sales-performance-target-updated')
}

watch(
  [
    () => accountStore.authState,
    () => accountStore.userId,
    canRead,
  ],
  () => {
    checkedUserId = null
    void check()
  },
  { immediate: true },
)

onBeforeUnmount(() => {
  controller?.abort()
  controller = null
})
</script>

<template>
  <HomeTargetEditorModal
    v-if="accountStore.authState === 'authenticated' && canRead"
    v-model="promptOpen"
    :targets="targets"
    mandatory
    @saved="onSaved"
  />
</template>
