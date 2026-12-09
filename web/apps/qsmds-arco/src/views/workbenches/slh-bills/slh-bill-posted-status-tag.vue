<script setup lang="ts">
import { resolveSlhBillLinePostedLabelKey, resolveSlhBillLinePostedTone } from './reconciliation-status.logic'

defineOptions({ name: 'SlhBillPostedStatusTag' })
/**
 * 账单明细行的入账状态标签：与「对账状态」并列展示，互相独立。
 * 取值与颜色映射复用 reconciliation-status.logic，避免两页各写一份。
 */
const props = defineProps<{ posted: boolean }>()

const { t } = useI18n()
const tone = computed(() => resolveSlhBillLinePostedTone(props.posted))
const label = computed(() => t(resolveSlhBillLinePostedLabelKey(props.posted)))
</script>

<template>
  <FaTag variant="outline" class="qs-type-status-tag" :class="tone">
    {{ label }}
  </FaTag>
</template>
