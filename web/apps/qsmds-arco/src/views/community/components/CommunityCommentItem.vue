<script setup lang="ts">
import type { CommunityCommentDto } from '@/api/generated/types.gen'
import QsPersonDisplay from '@/components/business/QsPersonDisplay/index.vue'
import { relativeTime } from '@/views/operations-report/personal-home/home.logic'

defineOptions({ name: 'CommunityCommentItem' })

const props = defineProps<{
  comment: CommunityCommentDto
  canManage: boolean
}>()

const emit = defineEmits<{
  reply: [comment: CommunityCommentDto]
  delete: [comment: CommunityCommentDto]
}>()
</script>

<template>
  <div class="min-w-0">
    <div class="flex gap-2 items-start">
      <QsPersonDisplay
        :display-name="props.comment.author.displayName"
        :avatar-url="props.comment.author.avatarUrl"
        size="sm"
      />
      <div class="flex-1 min-w-0">
        <div class="flex flex-wrap gap-x-2 gap-y-1 items-center">
          <span class="text-xs font-semibold">{{ props.comment.author.displayName }}</span>
          <span class="text-xs text-muted-foreground">{{ relativeTime(props.comment.createdAt) }}</span>
          <span v-if="props.comment.isOwn" class="text-xs text-primary px-1.5 py-0.5 rounded bg-primary/10">
            我的
          </span>
        </div>
        <p class="text-sm text-foreground leading-6 mb-0 mt-1 whitespace-pre-wrap break-words">
          <span v-if="props.comment.replyTo" class="text-primary">
            回复 @{{ props.comment.replyTo.displayName }}：
          </span>
          {{ props.comment.content }}
        </p>
        <div class="mt-1 flex gap-3 items-center">
          <button
            v-if="props.comment.depth < 5"
            type="button"
            class="text-xs text-muted-foreground p-0 border-0 bg-transparent hover:text-primary"
            @click="emit('reply', props.comment)"
          >
            回复
          </button>
          <button
            v-if="props.comment.isOwn || props.canManage"
            type="button"
            class="text-xs text-muted-foreground p-0 border-0 bg-transparent hover:text-destructive"
            @click="emit('delete', props.comment)"
          >
            删除
          </button>
        </div>
      </div>
    </div>

    <div
      v-if="props.comment.replies.length > 0"
      class="mt-2 flex flex-col gap-2"
      :class="props.comment.depth < 3 ? 'ms-4 border-s border-border/70 ps-3' : ''"
    >
      <CommunityCommentItem
        v-for="reply in props.comment.replies"
        :key="reply.id"
        :comment="reply"
        :can-manage="props.canManage"
        @reply="emit('reply', $event)"
        @delete="emit('delete', $event)"
      />
    </div>
  </div>
</template>
