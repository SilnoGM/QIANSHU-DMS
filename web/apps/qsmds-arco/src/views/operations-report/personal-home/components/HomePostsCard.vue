<script setup lang="ts">
import type { CommunityCategory } from '../home.logic'
import type { CommunityPostDto } from '@/api/generated/types.gen'
import { computed } from 'vue'
import { useI18n } from 'vue-i18n'
import QsPersonDisplay from '@/components/business/QsPersonDisplay/index.vue'
import {
  communityCategoryLabel,
  relativeTime,
} from '../home.logic'

defineOptions({ name: 'HomePostsCard' })

withDefaults(defineProps<{
  posts: readonly CommunityPostDto[]
  category: CommunityCategory | 'ALL'
  loading?: boolean
  error?: string | null
}>(), {
  loading: false,
  error: null,
})

const emit = defineEmits<{
  'update:category': [category: CommunityCategory | 'ALL']
  'refresh': []
  'create': []
  'delete': [post: CommunityPostDto]
}>()

const { t } = useI18n()

const tabs = computed(() => [
  { value: 'ALL' as const, label: t('home.posts.all') },
  { value: 'INDUSTRY_NEWS' as const, label: communityCategoryLabel('INDUSTRY_NEWS') },
  { value: 'EXPERIENCE' as const, label: communityCategoryLabel('EXPERIENCE') },
  { value: 'TIPS' as const, label: communityCategoryLabel('TIPS') },
  { value: 'CHATTER' as const, label: communityCategoryLabel('CHATTER') },
])

const categoryTone: Record<CommunityCategory, string> = {
  INDUSTRY_NEWS: 'bg-violet-500/10 text-violet-700 dark:text-violet-300',
  EXPERIENCE: 'bg-primary/10 text-primary',
  TIPS: 'bg-sky-500/10 text-sky-700 dark:text-sky-300',
  CHATTER: 'bg-rose-500/10 text-rose-700 dark:text-rose-300',
}
</script>

<template>
  <FaCard class="py-0 gap-0 min-h-0" content-class="flex min-h-0 flex-1 flex-col p-0">
    <div class="px-3 pb-2 pt-3 border-b border-border/60 shrink-0">
      <div class="flex flex-wrap gap-2 items-center justify-between">
        <h2 class="qs-type-component-title">
          {{ t('home.posts.title') }}
        </h2>
        <FaButton size="sm" @click="emit('create')">
          <FaIcon name="i-lucide:plus" class="size-3.5" aria-hidden="true" />
          {{ t('home.posts.publish') }}
        </FaButton>
      </div>
      <div class="mt-2 flex flex-wrap gap-1" role="tablist" :aria-label="t('home.posts.title')">
        <button
          v-for="tab in tabs"
          :key="tab.value"
          type="button"
          role="tab"
          class="qs-type-action px-2 py-1 border-0 rounded-md bg-transparent transition-colors"
          :class="category === tab.value ? 'bg-primary/10 text-primary' : 'text-muted-foreground hover:bg-muted hover:text-foreground'"
          :aria-selected="category === tab.value"
          @click="emit('update:category', tab.value)"
        >
          {{ tab.label }}
        </button>
      </div>
    </div>

    <div class="p-2 overscroll-contain flex-1 min-h-0 overflow-y-auto" tabindex="0" :aria-label="t('home.posts.title')">
      <div v-if="loading" class="flex flex-col gap-2" aria-busy="true">
        <span class="sr-only">{{ t('home.posts.title') }}</span>
        <div v-for="index in 4" :key="index" class="p-3 border border-border/60 rounded-lg" aria-hidden="true">
          <div class="rounded bg-muted/60 h-4 w-1/3 animate-pulse motion-reduce:animate-none" />
          <div class="mt-2 rounded bg-muted/60 h-5 w-3/4 animate-pulse motion-reduce:animate-none" />
          <div class="mt-2 rounded bg-muted/60 h-4 w-full animate-pulse motion-reduce:animate-none" />
        </div>
      </div>

      <div v-else-if="error !== null" class="px-4 text-center flex flex-col gap-3 h-full items-center justify-center">
        <FaIcon name="i-lucide:circle-alert" class="text-destructive size-8" aria-hidden="true" />
        <p class="qs-type-body m-0">
          {{ error }}
        </p>
        <FaButton size="sm" variant="outline" @click="emit('refresh')">
          {{ t('home.posts.retry') }}
        </FaButton>
      </div>

      <FaEmpty
        v-else-if="posts.length === 0"
        icon="i-lucide:messages-square"
        :title="t('home.posts.emptyTitle')"
        :description="t('home.posts.emptyDescription')"
        class="min-h-64"
      />

      <div v-else class="flex flex-col gap-2">
        <article
          v-for="post in posts"
          :key="post.id"
          class="group p-3 border border-border/70 rounded-lg bg-card transition-colors hover:border-border"
        >
          <header class="flex gap-2 items-center">
            <div class="flex flex-1 gap-1.5 min-w-0 items-center">
              <QsPersonDisplay
                :display-name="post.author.displayName"
                :avatar-url="post.author.avatarUrl"
                size="sm"
              />
              <span class="qs-type-meta shrink-0">
                {{ relativeTime(post.publishedAt) }}
              </span>
            </div>
            <span
              class="qs-type-tag px-1.5 py-0.5 rounded shrink-0"
              :class="categoryTone[post.category]"
            >
              {{ communityCategoryLabel(post.category) }}
            </span>
          </header>

          <h3 class="qs-type-body-medium mb-0 mt-2 line-clamp-1">
            {{ post.title }}
          </h3>
          <p class="qs-type-description mb-0 mt-1 whitespace-pre-line line-clamp-2">
            {{ post.content }}
          </p>

          <footer v-if="post.isOwn" class="mt-2 flex justify-end">
            <button
              type="button"
              class="text-xs text-destructive font-medium p-0 border-0 bg-transparent transition-opacity hover:opacity-80"
              @click="emit('delete', post)"
            >
              {{ t('home.posts.delete') }}
            </button>
          </footer>
        </article>
      </div>
    </div>
  </FaCard>
</template>
