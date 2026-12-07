<script setup lang="ts">
import type { ContainerReconciliationStats } from './reconciliation-stats.logic'

defineProps<{ stats: ContainerReconciliationStats }>()

const { t } = useI18n()
</script>

<template>
  <span class="inline-flex flex-col gap-1 whitespace-nowrap items-end">
    <span class="qs-type-data font-semibold" :class="stats.toneClass">{{ stats.reconciled }}/{{ stats.total }}</span>
    <!-- 与绑定统计同一结构：状态用标签承载，避免方括号文案在窄列里与数字挤在一起。 -->
    <FaTag variant="outline" class="font-sans" :class="stats.tagClass">
      {{ t(stats.labelKey) }}
    </FaTag>
  </span>
</template>
