<script setup lang="ts">
import type { AnnouncementBannerDto } from '@/api/generated/types.gen'
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import { useI18n } from 'vue-i18n'
import { useRouter } from 'vue-router'

defineOptions({ name: 'HomeBannerCarousel' })

const props = withDefaults(defineProps<{
  items: readonly AnnouncementBannerDto[]
  loading?: boolean
  error?: string | null
}>(), {
  loading: false,
  error: null,
})

const emit = defineEmits<{
  refresh: []
}>()

const { t } = useI18n()
const router = useRouter()

const THEME_CLASSES: Record<AnnouncementBannerDto['theme'], string> = {
  GREEN: 'from-primary via-emerald-600 to-teal-700',
  BLUE: 'from-sky-600 via-blue-600 to-indigo-700',
  PURPLE: 'from-violet-600 via-purple-600 to-fuchsia-700',
  AMBER: 'from-amber-500 via-orange-500 to-rose-600',
}

const activeIndex = ref(0)
const paused = ref(false)
let timer: number | undefined

const active = computed(() => props.items[activeIndex.value] ?? null)
const hasMultiple = computed(() => props.items.length > 1)
const themeClass = computed(() => active.value === null ? 'from-muted via-muted to-muted' : THEME_CLASSES[active.value.theme])

function stopTimer(): void {
  if (timer !== undefined) {
    window.clearInterval(timer)
    timer = undefined
  }
}

function startTimer(): void {
  stopTimer()
  if (!hasMultiple.value || paused.value) {
    return
  }
  timer = window.setInterval(() => {
    activeIndex.value = (activeIndex.value + 1) % props.items.length
  }, 6_000)
}

function select(index: number): void {
  activeIndex.value = index
  startTimer()
}

function openLink(item: AnnouncementBannerDto): void {
  if (item.linkUrl === null || item.linkUrl.trim() === '') {
    return
  }
  if (item.linkUrl.startsWith('/') && !item.linkUrl.startsWith('//')) {
    void router.push(item.linkUrl)
    return
  }
  window.open(item.linkUrl, '_blank', 'noopener,noreferrer')
}

watch(() => props.items, () => {
  activeIndex.value = 0
  startTimer()
}, { deep: true })

onMounted(startTimer)
onBeforeUnmount(stopTimer)
</script>

<template>
  <div
    class="border border-border/70 rounded-xl h-full shadow-sm relative overflow-hidden"
    :class="active === null
      ? 'bg-muted/30 text-muted-foreground'
      : ['bg-gradient-to-br', themeClass, 'text-primary-foreground']"
    tabindex="0"
    :aria-label="t('home.banner.title')"
    @mouseenter="paused = true; stopTimer()"
    @mouseleave="paused = false; startTimer()"
    @focusin="paused = true; stopTimer()"
    @focusout="paused = false; startTimer()"
  >
    <div class="rounded-full bg-white/10 size-48 pointer-events-none absolute -end-10 -top-16" aria-hidden="true" />
    <div class="rounded-full bg-white/10 size-40 pointer-events-none end-24 absolute -bottom-20" aria-hidden="true" />

    <div v-if="loading" class="p-6 flex flex-col gap-3 h-full justify-center" aria-busy="true">
      <div class="rounded bg-muted-foreground/10 h-5 w-24 animate-pulse motion-reduce:animate-none" aria-hidden="true" />
      <div class="rounded bg-muted-foreground/10 h-8 w-2/3 animate-pulse motion-reduce:animate-none" aria-hidden="true" />
      <div class="rounded bg-muted-foreground/10 h-4 w-1/2 animate-pulse motion-reduce:animate-none" aria-hidden="true" />
    </div>

    <div v-else-if="error !== null" class="p-6 text-center flex flex-col gap-3 h-full items-center justify-center">
      <FaIcon name="i-lucide:circle-alert" class="size-8" aria-hidden="true" />
      <p class="qs-type-body m-0">
        {{ error }}
      </p>
      <FaButton size="sm" variant="outline" @click="emit('refresh')">
        重试
      </FaButton>
    </div>

    <div v-else-if="active === null" class="p-6 text-center flex flex-col gap-2 h-full items-center justify-center">
      <FaIcon name="i-lucide:megaphone" class="opacity-70 size-8" aria-hidden="true" />
      <p class="qs-type-body m-0 opacity-80">
        {{ t('home.banner.empty') }}
      </p>
    </div>

    <div v-else class="p-5 flex flex-col h-full justify-center sm:p-6">
      <div class="flex flex-wrap gap-2 items-center">
        <span v-if="active.badgeText" class="qs-type-tag px-2 py-0.5 rounded-full bg-white/15">
          {{ active.badgeText }}
        </span>
        <span class="text-primary-foreground/90 qs-type-tag px-2 py-0.5 border border-white/25 rounded-full">
          {{ t('home.banner.badge') }}
        </span>
      </div>
      <h2 class="text-xl leading-tight font-semibold mt-2 line-clamp-2 sm:text-2xl">
        {{ active.title }}
      </h2>
      <p v-if="active.subtitle" class="text-sm text-primary-foreground/85 leading-6 mt-1 max-w-3xl line-clamp-2">
        {{ active.subtitle }}
      </p>
      <div class="mt-3 flex gap-3 items-center">
        <FaButton
          v-if="active.linkUrl"
          size="sm"
          class="text-foreground border-0 bg-white hover:bg-white/90"
          @click="openLink(active)"
        >
          {{ active.ctaLabel || t('home.banner.defaultCta') }}
          <FaIcon name="i-lucide:arrow-right" class="size-3.5" aria-hidden="true" />
        </FaButton>
        <div v-if="hasMultiple" class="flex gap-1.5 items-center" role="tablist" :aria-label="t('home.banner.empty')">
          <button
            v-for="(item, index) in items"
            :key="item.id"
            type="button"
            role="tab"
            class="p-0 border-0 rounded-full bg-white/40 h-1.5 transition-all"
            :class="index === activeIndex ? 'w-5 bg-white' : 'w-1.5 hover:bg-white/70'"
            :aria-selected="index === activeIndex"
            :aria-label="item.title"
            @click="select(index)"
          />
        </div>
      </div>
    </div>
  </div>
</template>
