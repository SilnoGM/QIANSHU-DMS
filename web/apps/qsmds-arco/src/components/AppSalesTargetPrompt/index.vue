<script setup lang="ts">
import type { SalesPerformanceCurrentTargetsDto, SalesPerformanceTargetNoticeDto } from '@/api/generated/types.gen'
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import salesPerformanceApi from '@/api/modules/sales-performance'
import { useAppAuth } from '@/composables/app/auth'
import eventBus from '@/utils/eventBus'
import HomeTargetEditorModal from '@/views/operations-report/personal-home/components/HomeTargetEditorModal.vue'
import HomeTargetUpdateNoticeModal from '@/views/operations-report/personal-home/components/HomeTargetUpdateNoticeModal.vue'

defineOptions({ name: 'AppSalesTargetPrompt' })

const accountStore = useAppAccountStore()
const { auth } = useAppAuth()

const canRead = computed(() => auth('sales-performance:read'))
const targets = ref<SalesPerformanceCurrentTargetsDto | null>(null)
const promptOpen = ref(false)
const notice = ref<SalesPerformanceTargetNoticeDto | null>(null)
const noticeOpen = ref(false)
let checkedUserId: string | null = null
let controller: AbortController | null = null
let noticeController: AbortController | null = null
let noticePollTimer: number | undefined

async function check(): Promise<void> {
  if (accountStore.authState !== 'authenticated' || !canRead.value) {
    promptOpen.value = false
    noticeOpen.value = false
    notice.value = null
    checkedUserId = null
    return
  }
  const userId = accountStore.userId
  if (userId === '' || userId === checkedUserId) {
    return
  }
  checkedUserId = userId
  notice.value = null
  noticeOpen.value = false
  noticeController?.abort()
  noticeController = null
  controller?.abort()
  const next = new AbortController()
  controller = next
  try {
    const response = await salesPerformanceApi.currentTargets(next.signal)
    if (next.signal.aborted) {
      return
    }
    applyTargets(response.data)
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

function applyTargets(next: SalesPerformanceCurrentTargetsDto): void {
  targets.value = next
  if (next.pendingTargetUpdate !== null) {
    notice.value = next.pendingTargetUpdate
    noticeOpen.value = true
    promptOpen.value = false
    return
  }
  notice.value = null
  noticeOpen.value = false
  promptOpen.value = next.shouldPromptMonthly
}

async function refreshTargets(): Promise<void> {
  if (accountStore.authState !== 'authenticated' || !canRead.value) {
    return
  }
  controller?.abort()
  const next = new AbortController()
  controller = next
  try {
    const response = await salesPerformanceApi.currentTargets(next.signal)
    if (!next.signal.aborted) {
      applyTargets(response.data)
      eventBus.emit('sales-performance-target-updated')
    }
  }
  catch {
    // 保留当前界面状态，等待下一次轮询或用户刷新。
  }
  finally {
    if (controller === next) {
      controller = null
    }
  }
}

async function pollNotice(): Promise<void> {
  if (
    accountStore.authState !== 'authenticated'
    || !canRead.value
    || targets.value?.isParticipant !== true
    || document.visibilityState !== 'visible'
  ) {
    return
  }
  noticeController?.abort()
  const next = new AbortController()
  noticeController = next
  try {
    const response = await salesPerformanceApi.targetNotice(next.signal)
    if (next.signal.aborted) {
      return
    }
    const incoming = response.data.notice
    if (incoming === null) {
      if (noticeOpen.value) {
        noticeOpen.value = false
        notice.value = null
        await refreshTargets()
      }
      return
    }
    if (incoming.version === notice.value?.version) {
      return
    }
    notice.value = incoming
    promptOpen.value = false
    noticeOpen.value = true
  }
  catch {
    // 轮询失败不打断现有弹窗；下一轮继续。
  }
  finally {
    if (noticeController === next) {
      noticeController = null
    }
  }
}

function onSaved(next: SalesPerformanceCurrentTargetsDto): void {
  targets.value = next
  promptOpen.value = false
  eventBus.emit('sales-performance-target-updated')
}

async function onNoticeAcknowledged(): Promise<void> {
  noticeController?.abort()
  noticeController = null
  noticeOpen.value = false
  notice.value = null
  await refreshTargets()
}

function onNoticeStale(): void {
  void refreshTargets()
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

onMounted(() => {
  // 管理员修改目标后最长 60 秒内进入待确认弹窗；隐藏标签页不轮询。
  noticePollTimer = window.setInterval(() => {
    void pollNotice()
  }, 60_000)
})

onBeforeUnmount(() => {
  controller?.abort()
  controller = null
  noticeController?.abort()
  noticeController = null
  if (noticePollTimer !== undefined) {
    window.clearInterval(noticePollTimer)
    noticePollTimer = undefined
  }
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

  <HomeTargetUpdateNoticeModal
    v-if="accountStore.authState === 'authenticated' && canRead"
    v-model="noticeOpen"
    :notice="notice"
    @acknowledged="onNoticeAcknowledged"
    @stale="onNoticeStale"
  />
</template>
