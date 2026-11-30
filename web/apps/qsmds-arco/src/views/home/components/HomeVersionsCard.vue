<script setup lang="ts">
import type { ReleaseNotesVersion } from '@/views/release-notes/logic'
import { computed, onBeforeUnmount, onMounted, ref } from 'vue'
import { useI18n } from 'vue-i18n'
import { useRouter } from 'vue-router'
import {
  fetchReleaseNotesHistory,
  formatReleaseVersion,
  RELEASE_NOTES_REQUEST_TIMEOUT_MS,

} from '@/views/release-notes/logic'
import {
  isMajorVersion,
  versionPrimaryCategory,
  versionSummary,
} from '../home.logic'

defineOptions({ name: 'HomeVersionsCard' })

const { t } = useI18n()
const router = useRouter()

const versions = ref<ReleaseNotesVersion[]>([])
const loading = ref(true)
const error = ref<string | null>(null)
let controller: AbortController | null = null

const currentVersion = __SYSTEM_INFO__.pkg.version
const visibleVersions = computed(() => versions.value.slice(0, 10))

async function load(): Promise<void> {
  controller?.abort()
  const next = new AbortController()
  controller = next
  const timeout = window.setTimeout(() => next.abort(), RELEASE_NOTES_REQUEST_TIMEOUT_MS)
  loading.value = true
  error.value = null
  try {
    const history = await fetchReleaseNotesHistory(next.signal)
    if (next.signal.aborted) {
      return
    }
    versions.value = history
    if (history.length === 0) {
      error.value = t('home.versions.loadFailed')
    }
  }
  catch {
    if (!next.signal.aborted) {
      error.value = t('home.versions.loadFailed')
    }
  }
  finally {
    window.clearTimeout(timeout)
    if (controller === next) {
      loading.value = false
      controller = null
    }
  }
}

function openVersion(version: string): void {
  void router.push({ name: 'releaseNotes', query: { version } })
}

onMounted(load)
onBeforeUnmount(() => {
  controller?.abort()
  controller = null
})
</script>

<template>
  <FaCard class="py-0 gap-0 min-h-0" content-class="flex min-h-0 flex-1 flex-col p-0">
    <div class="px-3 py-3 border-b border-border/60 flex shrink-0 gap-2 items-center justify-between">
      <h2 class="qs-type-component-title">
        {{ t('home.versions.title') }}
      </h2>
      <button
        type="button"
        class="text-xs text-primary font-medium p-0 border-0 bg-transparent hover:opacity-80"
        @click="router.push({ name: 'releaseNotes' })"
      >
        {{ t('home.versions.allLogs') }}
      </button>
    </div>

    <div class="p-2 overscroll-contain flex-1 min-h-0 overflow-y-auto" tabindex="0" :aria-label="t('home.versions.title')">
      <div v-if="loading" class="flex flex-col gap-2" aria-busy="true">
        <span class="sr-only">{{ t('home.versions.title') }}</span>
        <div v-for="index in 4" :key="index" class="rounded-lg bg-muted/40 h-24 animate-pulse motion-reduce:animate-none" aria-hidden="true" />
      </div>

      <div v-else-if="error !== null" class="px-3 text-center flex flex-col gap-3 h-full items-center justify-center">
        <FaIcon name="i-lucide:circle-alert" class="text-destructive size-8" aria-hidden="true" />
        <p class="qs-type-body m-0">
          {{ error }}
        </p>
        <FaButton size="sm" variant="outline" @click="load">
          {{ t('home.versions.retry') }}
        </FaButton>
      </div>

      <FaEmpty
        v-else-if="visibleVersions.length === 0"
        icon="i-lucide:history"
        :title="t('home.versions.empty')"
        class="min-h-64"
      />

      <div v-else class="flex flex-col gap-2">
        <button
          v-for="(entry, index) in visibleVersions"
          :key="entry.version"
          type="button"
          class="p-2.5 text-start border border-border/70 rounded-lg bg-card w-full transition-colors hover:border-primary/40 hover:bg-primary/5"
          @click="openVersion(entry.version)"
        >
          <div class="flex flex-wrap gap-1.5 items-center">
            <span class="font-qs-data-mono text-sm font-semibold">
              {{ formatReleaseVersion(entry.version) }}
            </span>
            <span
              v-if="index === 0"
              class="text-[10px] text-primary-foreground leading-4 font-semibold px-1 rounded bg-primary"
            >
              {{ t('home.versions.latest') }}
            </span>
            <span
              v-if="entry.version === currentVersion"
              class="text-[10px] text-primary leading-4 font-medium px-1 border border-primary/30 rounded"
            >
              {{ t('home.versions.current') }}
            </span>
            <span class="text-[10px] text-muted-foreground leading-4 font-medium px-1 rounded bg-muted">
              {{ versionPrimaryCategory(entry) }}
            </span>
            <span v-if="isMajorVersion(entry.version)" class="text-[10px] text-amber-700 leading-4 font-medium px-1 rounded bg-amber-500/10 dark:text-amber-300">
              大版本
            </span>
            <span v-if="entry.releasedAt" class="qs-type-meta ms-auto tabular-nums">
              {{ entry.releasedAt }}
            </span>
          </div>
          <ul class="mb-0 mt-1.5 p-0 list-none flex flex-col gap-1">
            <li
              v-for="(text, itemIndex) in versionSummary(entry)"
              :key="itemIndex"
              class="qs-type-meta leading-5 flex gap-1.5"
            >
              <span class="mt-[7px] rounded-full bg-muted-foreground/60 shrink-0 size-1" aria-hidden="true" />
              <span class="line-clamp-1">{{ text }}</span>
            </li>
          </ul>
        </button>
      </div>
    </div>
  </FaCard>
</template>
