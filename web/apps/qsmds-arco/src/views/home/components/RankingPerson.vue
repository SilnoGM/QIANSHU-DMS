<script setup lang="ts">
import { computed } from 'vue'

defineOptions({ name: 'HomeRankingPerson' })

const props = withDefaults(defineProps<{
  personName: string
  avatarUrl?: string | null
  layout?: 'horizontal' | 'vertical'
  size?: 'sm' | 'md' | 'lg' | 'xl'
  rank?: number | null
  personTone?: string
  isCurrentUser?: boolean
}>(), {
  avatarUrl: null,
  layout: 'horizontal',
  size: 'md',
  rank: null,
  personTone: undefined,
  isCurrentUser: false,
})

const TONES = [
  'bg-sky-500/10 text-sky-700 dark:text-sky-300',
  'bg-emerald-500/10 text-emerald-700 dark:text-emerald-300',
  'bg-violet-500/10 text-violet-700 dark:text-violet-300',
  'bg-rose-500/10 text-rose-700 dark:text-rose-300',
  'bg-cyan-500/10 text-cyan-700 dark:text-cyan-300',
  'bg-amber-500/10 text-amber-700 dark:text-amber-300',
  'bg-indigo-500/10 text-indigo-700 dark:text-indigo-300',
] as const

const SIZE_CLASSES = {
  sm: { avatar: 'size-8 text-xs', name: 'text-xs' },
  md: { avatar: 'size-10 text-sm', name: 'text-[13px]' },
  lg: { avatar: 'size-12 text-base', name: 'text-sm' },
  xl: { avatar: 'size-14 text-lg', name: 'text-sm' },
} as const

const initial = computed(() => Array.from(props.personName.trim())[0] ?? '?')
const tone = computed(() => {
  if (props.personTone) {
    return props.personTone
  }
  const hash = Array.from(props.personName).reduce((total, char) => total + (char.codePointAt(0) ?? 0), 0)
  return TONES[hash % TONES.length]
})
const sizeClass = computed(() => SIZE_CLASSES[props.size])
const rankTone = computed(() => {
  if (props.rank === 1) {
    return 'bg-amber-500 text-white ring-2 ring-amber-200 dark:ring-amber-900'
  }
  if (props.rank === 2) {
    return 'bg-slate-400 text-white ring-2 ring-slate-200 dark:ring-slate-700'
  }
  if (props.rank === 3) {
    return 'bg-orange-500 text-white ring-2 ring-orange-200 dark:ring-orange-900'
  }
  return ''
})
</script>

<template>
  <span
    class="min-w-0"
    :class="layout === 'vertical' ? 'flex flex-col items-center' : 'flex items-center gap-2'"
  >
    <span class="inline-flex shrink-0 relative">
      <FaAvatar
        :src="avatarUrl ?? ''"
        :fallback="initial"
        class="font-semibold rounded-full"
        :class="[sizeClass.avatar, tone]"
      />
      <span
        v-if="rank !== null"
        class="text-[10px] font-bold rounded-full flex size-5 shadow-sm items-center justify-center absolute z-10 tabular-nums -end-1.5 -bottom-1.5"
        :class="rankTone"
        role="img"
        :aria-label="`第 ${rank} 名`"
      >
        {{ rank }}
      </span>
    </span>
    <span
      class="flex gap-1 min-w-0 items-center"
      :class="layout === 'vertical' ? 'mt-2 max-w-full justify-center' : 'flex-1'"
    >
      <span class="font-medium min-w-0 truncate" :class="sizeClass.name">
        {{ personName }}
      </span>
      <span
        v-if="isCurrentUser"
        class="text-[10px] text-primary leading-4 font-semibold px-1 rounded bg-primary/10 shrink-0"
      >
        我
      </span>
    </span>
  </span>
</template>
