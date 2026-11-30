<script setup lang="ts">
import { computed, ref, watch } from 'vue'

defineOptions({ name: 'HomeRankingMedal' })

const props = withDefaults(defineProps<{
  personName: string
  avatarUrl?: string | null
  rank: 1 | 2 | 3
  tone: MedalTone
  size?: 'md' | 'xl'
}>(), {
  avatarUrl: null,
  size: 'md',
})

type MedalTone = 'gold' | 'silver' | 'bronze'

const MEDAL_META = {
  gold: {
    outer: 'bg-gradient-to-br from-amber-200 via-amber-400 to-amber-600 shadow-[0_10px_20px_-12px_rgba(217,154,0,0.9)] dark:from-amber-400 dark:via-amber-500 dark:to-amber-600',
    face: 'bg-gradient-to-br from-white to-amber-100 text-amber-700 shadow-[inset_0_1px_4px_rgba(0,0,0,0.06)] dark:from-amber-900/40 dark:to-amber-800/40 dark:text-amber-300',
    tag: 'bg-gradient-to-br from-amber-300 to-amber-500',
  },
  silver: {
    outer: 'bg-gradient-to-br from-slate-200 via-slate-300 to-slate-500 shadow-[0_10px_20px_-12px_rgba(100,116,139,0.7)] dark:from-slate-400 dark:via-slate-500 dark:to-slate-600',
    face: 'bg-gradient-to-br from-white to-slate-100 text-slate-600 shadow-[inset_0_1px_4px_rgba(0,0,0,0.08)] dark:from-slate-800 dark:to-slate-700 dark:text-slate-300',
    tag: 'bg-gradient-to-br from-slate-300 to-slate-500',
  },
  bronze: {
    outer: 'bg-gradient-to-br from-orange-200 via-orange-400 to-orange-600 shadow-[0_10px_20px_-12px_rgba(184,103,47,0.8)] dark:from-orange-400 dark:via-orange-500 dark:to-orange-600',
    face: 'bg-gradient-to-br from-white to-orange-100 text-orange-700 shadow-[inset_0_1px_4px_rgba(0,0,0,0.06)] dark:from-orange-900/40 dark:to-orange-800/40 dark:text-orange-300',
    tag: 'bg-gradient-to-br from-orange-300 to-orange-500',
  },
} as const

const initial = computed(() => Array.from(props.personName.trim())[0] ?? '?')
const sizeClass = computed(() => props.size === 'xl' ? 'h-[86px] w-[86px]' : 'h-[72px] w-[72px]')
// 头像来自媒体域，加载失败时退回文字首字，避免破图 alt 文本压住奖章。
const imageFailed = ref(false)
watch(() => props.avatarUrl, () => {
  imageFailed.value = false
})
const showImage = computed(() => Boolean(props.avatarUrl) && !imageFailed.value)
</script>

<template>
  <span
    class="p-1 rounded-full inline-flex shrink-0 items-center justify-center relative"
    :class="[MEDAL_META[tone].outer, sizeClass]"
  >
    <span
      class="rounded-full flex h-full w-full items-center justify-center overflow-hidden"
      :class="MEDAL_META[tone].face"
    >
      <img
        v-if="showImage"
        :src="avatarUrl ?? ''"
        :alt="personName"
        class="rounded-full h-full w-full object-cover"
        @error="imageFailed = true"
      >
      <span v-else class="font-bold" :class="size === 'xl' ? 'text-[23px]' : 'text-[19px]'">
        {{ initial }}
      </span>
    </span>

    <span
      class="text-[10px] text-white font-extrabold border-2 border-white rounded-full flex h-[22px] w-[22px] items-center left-1/2 justify-center absolute z-10 -translate-x-1/2 -top-2"
      :class="MEDAL_META[tone].tag"
      aria-hidden="true"
    >
      {{ rank }}
    </span>
    <FaIcon
      v-if="rank === 1"
      name="i-lucide:crown"
      class="text-amber-500 size-3.5 left-1/2 absolute -translate-x-1/2 -top-6"
      aria-hidden="true"
    />
  </span>
</template>
