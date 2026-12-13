<script setup lang="ts">
import type { ExternalLinkDto } from '@/api/generated/types.gen'
import { computed, ref, watch } from 'vue'
import { isEmbeddableExternalLink } from '@/utils/external-link-embed'

defineOptions({ name: 'HomeExternalLinks' })

const props = defineProps<{
  items: ExternalLinkDto[]
  loading: boolean
  error: string | null
  canManage: boolean
}>()

const emit = defineEmits<{
  manage: []
  refresh: []
}>()

const TONES = ['tone-green', 'tone-blue', 'tone-amber', 'tone-violet', 'tone-teal', 'tone-rose'] as const
const router = useRouter()
const failedIcons = ref<Record<string, boolean>>({})
watch(() => props.items, () => {
  failedIcons.value = {}
})

const skeletonItems = computed(() => Array.from(
  { length: Math.max(6, props.items.length || 6) },
  (_, index) => index + 1,
))

/** 站点图标优先取同源 /favicon.ico；取不到时由模板回退到名称首字。 */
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

function hostOf(url: string): string {
  try {
    return new URL(url).hostname.replace(/^www\./u, '')
  }
  catch {
    return url
  }
}

function openInNewWindow(url: string): void {
  window.open(url, '_blank', 'noopener,noreferrer')
}

/** 普通左键进入应用内 iframe；修饰键、非公网地址和 HTTPS 下的 HTTP 链接保留新窗口。 */
function handleExternalLinkClick(event: MouseEvent, item: ExternalLinkDto): void {
  if (
    event.button !== 0
    || event.metaKey
    || event.ctrlKey
    || event.shiftKey
    || event.altKey
  ) {
    return
  }
  event.preventDefault()
  if (!isEmbeddableExternalLink(item.url, window.location.protocol)) {
    openInNewWindow(item.url)
    return
  }
  void router.push({
    name: 'externalLinkViewer',
    query: { iframe: item.url, title: item.name },
  }).catch(() => openInNewWindow(item.url))
}
</script>

<template>
  <section class="home-card home-links" aria-label="常用外链">
    <header class="home-card-head">
      <div class="home-card-head-left">
        <h2 class="home-card-title">
          常用外链
        </h2>
        <span class="home-card-sub">管理员统一配置</span>
      </div>
      <button v-if="canManage" type="button" class="home-text-btn" @click="emit('manage')">
        管理
      </button>
    </header>

    <div v-if="loading" class="home-links-grid" aria-busy="true">
      <div v-for="index in skeletonItems" :key="index" class="home-link-tile home-link-skeleton">
        <span class="home-link-icon" />
        <span class="home-link-text">
          <span class="home-skeleton-line w-16" />
          <span class="home-skeleton-line w-12" />
        </span>
      </div>
    </div>

    <div v-else-if="error" class="home-empty">
      <FaIcon name="i-lucide:circle-alert" class="home-empty-icon size-6" aria-hidden="true" />
      <p>{{ error }}</p>
      <button type="button" class="home-text-btn" @click="emit('refresh')">
        重试
      </button>
    </div>

    <div v-else-if="items.length === 0" class="home-empty">
      <FaIcon name="i-lucide:link" class="home-empty-icon size-6" aria-hidden="true" />
      <p>还没有配置常用外链<br>管理员可在「管理」中添加</p>
    </div>

    <div v-else class="home-links-grid">
      <FaLinkPreview
        v-for="(item, index) in items"
        :key="item.id"
        :url="item.url"
        :width="280"
        :height="175"
        class="home-link-preview"
        link-class="home-link-trigger block h-full"
        @click="handleExternalLinkClick($event, item)"
      >
        <span class="home-link-tile" :class="TONES[index % TONES.length]">
          <span class="home-link-icon">
            <img
              v-if="!failedIcons[item.id]"
              :src="faviconUrl(item.url)"
              alt=""
              class="home-link-favicon"
              loading="lazy"
              referrerpolicy="no-referrer"
              @error="markIconFailed(item.id)"
            >
            <span v-else class="home-link-fallback" aria-hidden="true">{{ item.name.slice(0, 1) }}</span>
          </span>
          <span class="home-link-text">
            <span class="home-link-name">{{ item.name }}</span>
            <span class="home-link-hint">{{ item.description || hostOf(item.url) }}</span>
          </span>
        </span>
      </FaLinkPreview>
    </div>
  </section>
</template>

<style scoped>
.home-card {
  display: flex;
  flex-direction: column;
  min-height: 0;
  overflow: hidden;
  background: var(--home-card);
  border: 1px solid var(--home-border);
  border-radius: 16px;
  box-shadow: var(--home-shadow);
}

.home-card-head {
  display: flex;
  flex: 0 0 auto;
  gap: 10px;
  align-items: center;
  justify-content: space-between;
  min-height: 50px;
  padding: 0 20px;
  border-bottom: 1px solid color-mix(in oklab, var(--home-border) 78%, transparent);
}

.home-card-head-left {
  display: flex;
  gap: 8px;
  align-items: center;
  min-width: 0;
}

.home-card-title {
  margin: 0;
  font-size: 15px;
  font-weight: 650;
  letter-spacing: 0.1px;
  white-space: nowrap;
}

.home-card-sub {
  overflow: hidden;
  text-overflow: ellipsis;
  font-size: 12px;
  color: var(--home-muted);
  white-space: nowrap;
}

.home-text-btn {
  display: inline-flex;
  align-items: center;
  min-height: 24px;
  padding: 0 2px;
  font-size: 12.5px;
  font-weight: 600;
  color: var(--home-primary);
  background: transparent;
  border: 0;
}
.home-text-btn:hover { text-decoration: underline; }

.home-links-grid {
  display: grid;
  flex: 1 1 auto;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  grid-auto-rows: 48px;
  gap: 9px;
  align-content: start;
  min-height: 0;
  padding: 10px 12px 12px;
  overflow: auto;
}

.home-link-preview {
  display: block;
  min-width: 0;
  height: 100%;
}

.home-link-tile {
  display: flex;
  gap: 9px;
  align-items: center;
  width: 100%;
  min-width: 0;
  height: 100%;
  padding: 8px 9px;
  color: var(--home-text);
  text-align: left;
  text-decoration: none;
  background: color-mix(in oklab, var(--home-card) 92%, var(--home-bg));
  border: 1px solid var(--home-border);
  border-radius: 10px;
  transition: border-color 0.15s, background-color 0.15s, transform 0.15s, box-shadow 0.15s;
}

.home-link-tile:hover {
  background: var(--home-card);
  border-color: color-mix(in oklab, var(--home-primary) 32%, var(--home-border));
  box-shadow: 0 6px 16px rgb(22 38 28 / 7%);
  transform: translateY(-1px);
}

.home-link-icon {
  display: grid;
  flex: 0 0 auto;
  place-items: center;
  width: 32px;
  height: 32px;
  color: var(--tone-fg, var(--home-primary));
  background: var(--tone-bg, var(--home-primary-soft));
  border-radius: 9px;
}

.home-link-favicon {
  width: 20px;
  height: 20px;
  object-fit: contain;
  border-radius: 4px;
}

.home-link-fallback {
  font-size: 13px;
  font-weight: 700;
  line-height: 1;
}

.home-link-text {
  display: flex;
  flex-direction: column;
  gap: 1px;
  min-width: 0;
}

.home-link-name {
  overflow: hidden;
  text-overflow: ellipsis;
  font-size: 13px;
  font-weight: 650;
  white-space: nowrap;
}

.home-link-hint {
  overflow: hidden;
  text-overflow: ellipsis;
  font-size: 12px;
  color: var(--home-muted);
  white-space: nowrap;
}

.tone-green {
  --tone-bg: var(--home-primary-soft);
  --tone-fg: var(--home-primary);
}

.tone-blue {
  --tone-bg: var(--home-blue-soft);
  --tone-fg: var(--home-blue);
}

.tone-amber {
  --tone-bg: var(--home-amber-soft);
  --tone-fg: var(--home-amber);
}

.tone-violet {
  --tone-bg: var(--home-violet-soft);
  --tone-fg: var(--home-violet);
}

.tone-teal {
  --tone-bg: var(--home-teal-soft);
  --tone-fg: var(--home-teal);
}

.tone-rose {
  --tone-bg: var(--home-rose-soft);
  --tone-fg: var(--home-rose);
}

.home-link-skeleton { pointer-events: none; }
.home-link-skeleton .home-link-icon { background: var(--home-primary-soft); }

.home-skeleton-line {
  display: block;
  height: 8px;
  background: color-mix(in oklab, var(--home-muted) 16%, transparent);
  border-radius: 4px;
}
.home-skeleton-line.w-16 { width: 64px; }
.home-skeleton-line.w-12 { width: 48px; }

.home-empty {
  display: flex;
  flex: 1 1 auto;
  flex-direction: column;
  gap: 7px;
  align-items: center;
  justify-content: center;
  min-height: 120px;
  padding: 18px;
  color: var(--home-muted);
  text-align: center;
}

.home-empty-icon {
  width: 24px;
  height: 24px;
  opacity: 0.7;
}

.home-empty p {
  margin: 0;
  font-size: 12.5px;
  line-height: 1.6;
}

@media (width >= 1600px) {
  .home-links-grid {
    grid-template-columns: repeat(5, minmax(0, 1fr));
    grid-auto-rows: 56px;
  }
}

@media (width <= 640px) {
  .home-links-grid { grid-template-columns: repeat(2, minmax(0, 1fr)); }
}
</style>
