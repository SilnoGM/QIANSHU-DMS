<script setup lang="ts">
import type { CommunityCommentDto } from '@/api/generated/types.gen'
import { computed } from 'vue'
import QsPersonDisplay from '@/components/business/QsPersonDisplay/index.vue'
import { canPinCommunityComment } from '@/views/community/post-detail.logic'
import { relativeTime } from '@/views/operations-report/personal-home/home.logic'

defineOptions({ name: 'CommunityCommentItem' })

const props = defineProps<{
  comment: CommunityCommentDto
  canManage: boolean
  isPostOwn: boolean
  pinPending?: boolean
}>()

const emit = defineEmits<{
  reply: [comment: CommunityCommentDto]
  delete: [comment: CommunityCommentDto]
  pin: [comment: CommunityCommentDto]
}>()

const canPin = computed(() => canPinCommunityComment({
  depth: props.comment.depth,
  isPostOwn: props.isPostOwn,
  canManage: props.canManage,
}))
</script>

<template>
  <div class="comment-node" :class="{ 'is-root': props.comment.depth === 0 }">
    <div class="comment-head">
      <QsPersonDisplay
        :display-name="props.comment.author.displayName"
        :avatar-url="props.comment.author.avatarUrl"
        :size="props.comment.depth === 0 ? 'md' : 'sm'"
      />
      <span v-if="props.comment.isPinned" class="pin-badge">
        <FaIcon name="i-lucide:pin" class="size-3" aria-hidden="true" />
        置顶
      </span>
      <span v-if="props.comment.isOwn" class="mine-badge">我的</span>
      <span class="comment-time">{{ relativeTime(props.comment.createdAt) }}</span>
    </div>
    <p class="comment-content">
      <span v-if="props.comment.replyTo" class="reply-prefix">
        回复
        <QsPersonDisplay
          :display-name="props.comment.replyTo.displayName"
          :avatar-url="props.comment.replyTo.avatarUrl"
          size="sm"
        />
      </span>
      {{ props.comment.content }}
    </p>
    <div class="comment-actions">
      <button
        v-if="props.comment.depth < 5"
        type="button"
        class="comment-action"
        @click="emit('reply', props.comment)"
      >
        回复
      </button>
      <button
        v-if="canPin"
        type="button"
        class="comment-action"
        :disabled="props.pinPending === true"
        @click="emit('pin', props.comment)"
      >
        {{ props.comment.isPinned ? '取消置顶' : '置顶' }}
      </button>
      <button
        v-if="props.comment.isOwn || props.canManage"
        type="button"
        class="comment-action is-danger"
        @click="emit('delete', props.comment)"
      >
        删除
      </button>
    </div>

    <div
      v-if="props.comment.replies.length > 0"
      class="comment-children"
      :class="{ 'is-flat': props.comment.depth >= 3 }"
    >
      <CommunityCommentItem
        v-for="reply in props.comment.replies"
        :key="reply.id"
        :comment="reply"
        :can-manage="props.canManage"
        :is-post-own="props.isPostOwn"
        @reply="emit('reply', $event)"
        @delete="emit('delete', $event)"
        @pin="emit('pin', $event)"
      />
    </div>
  </div>
</template>

<style scoped>
.comment-node {
  --comment-avatar-offset: 34px;

  min-width: 0;
}

.comment-node.is-root {
  --comment-avatar-offset: 42px;
}

.comment-head {
  display: flex;
  flex-wrap: wrap;
  gap: 4px 8px;
  align-items: center;
}

.mine-badge {
  padding: 1px 6px;
  font-size: 10px;
  font-weight: 600;
  color: oklch(var(--primary));
  background: color-mix(in oklab, oklch(var(--primary)) 10%, oklch(var(--card)));
  border-radius: 999px;
}

.pin-badge {
  display: inline-flex;
  gap: 3px;
  align-items: center;
  padding: 1px 6px;
  font-size: 10px;
  font-weight: 600;
  color: oklch(var(--primary));
  background: color-mix(in oklab, oklch(var(--primary)) 10%, oklch(var(--card)));
  border: 1px solid color-mix(in oklab, oklch(var(--primary)) 24%, oklch(var(--card)));
  border-radius: 999px;
}

.comment-time {
  font-size: 11px;
  color: oklch(var(--muted-foreground));
}

.comment-content {
  margin: 6px 0 0 var(--comment-avatar-offset);
  font-size: 14px;
  line-height: 1.75;
  overflow-wrap: anywhere;
  white-space: pre-wrap;
}

.reply-prefix {
  margin-right: 2px;
  font-size: 12px;
  font-weight: 500;
  color: oklch(var(--primary));
}

.comment-actions {
  display: flex;
  gap: 12px;
  align-items: center;
  margin: 7px 0 0 var(--comment-avatar-offset);
}

.comment-action {
  padding: 0;
  font-size: 12px;
  color: oklch(var(--muted-foreground));
  cursor: pointer;
  background: transparent;
  border: 0;
  transition: color 160ms ease;
}

.comment-action:hover {
  color: oklch(var(--primary));
}

.comment-action:disabled {
  cursor: default;
  opacity: 0.5;
}

.comment-action.is-danger:hover {
  color: oklch(var(--destructive));
}

.comment-children {
  display: flex;
  flex-direction: column;
  gap: 14px;
  padding-left: 14px;
  margin: 12px 0 0 20px;
  border-left: 2px solid color-mix(in oklab, oklch(var(--border)) 72%, transparent);
}

.comment-children.is-flat {
  padding-left: 0;
  margin-left: 0;
  border-left: 0;
}

@media (width <= 639px) {
  .comment-node.is-root {
    --comment-avatar-offset: 38px;
  }

  .comment-children {
    padding-left: 10px;
    margin-left: 8px;
  }
}

@media (prefers-reduced-motion: reduce) {
  .comment-action {
    transition: none;
  }
}
</style>
