<script setup lang="ts">
import type { SlhReconciliationIssueListItemDto } from '@/api/generated/types.gen'
import type { QsStatusTagTone } from '@/utils/status-tag-tone'
import DateTimeDisplay from '@/components/base/DateTimeDisplay/index.vue'
import QsGenericDrawer from '@/components/business/QsGenericDrawer/index.vue'
import QsPersonDisplay from '@/components/business/QsPersonDisplay/index.vue'
import { resolveStatusTagToneClass } from '@/utils/status-tag-tone'

/**
 * 挂起单详情抽屉：只读展示一条问题单的完整上下文。
 * 数据直接来自列表行，不额外请求详情接口；解决说明只在已处理时出现。
 */
defineOptions({ name: 'SlhReconciliationIssueDetailDrawer' })

defineProps<{
  readonly modelValue: boolean
  readonly issue: SlhReconciliationIssueListItemDto | null
}>()
const emit = defineEmits<{
  'update:modelValue': [value: boolean]
}>()

const { t } = useI18n()

function close(value = false): void {
  emit('update:modelValue', value)
}

function statusTone(status: SlhReconciliationIssueListItemDto['status']): QsStatusTagTone {
  if (status === 'OPEN') {
    return 'warning'
  }
  return status === 'RESOLVED' ? 'success' : 'neutral'
}
</script>

<template>
  <QsGenericDrawer
    :model-value="modelValue"
    :title="t('slhReconciliation.issues.detailTitle')"
    :description="issue ? `${issue.batchNo} · ${t('slhBill.line.lineNumberValue', { line: issue.lineNumber })}` : undefined"
    size="lg"
    @update:model-value="close"
  >
    <template #header-leading>
      <FaIcon name="i-lucide:triangle-alert" class="size-5" aria-hidden="true" />
    </template>

    <div v-if="issue" class="min-w-0 space-y-6">
      <section>
        <h3 class="qs-type-body-medium text-foreground m-0">
          {{ t('slhReconciliation.issues.detail.problem') }}
        </h3>
        <dl class="m-0 mt-3 gap-3 grid grid-cols-1 sm:grid-cols-2">
          <div>
            <dt class="qs-type-meta text-muted-foreground">
              {{ t('slhReconciliation.issues.column.status') }}
            </dt>
            <dd class="mt-1">
              <FaTag variant="outline" class="qs-type-status-tag" :class="resolveStatusTagToneClass(statusTone(issue.status))">
                {{ t(`slhReconciliation.issues.status.${issue.status}`) }}
              </FaTag>
            </dd>
          </div>
          <div>
            <dt class="qs-type-meta text-muted-foreground">
              {{ t('slhReconciliation.issues.column.kind') }}
            </dt>
            <dd class="mt-1">
              <FaTag variant="outline" class="qs-type-status-tag" :class="resolveStatusTagToneClass('info')">
                {{ t(`slhReconciliation.issues.kind.${issue.kind}`) }}
              </FaTag>
            </dd>
          </div>
          <div>
            <dt class="qs-type-meta text-muted-foreground">
              {{ t('slhReconciliation.issues.column.createdBy') }}
            </dt>
            <dd class="mt-1">
              <QsPersonDisplay
                :display-name="issue.createdByDisplayName"
                :avatar-url="issue.createdByAvatarUrl"
                size="sm"
              />
            </dd>
          </div>
          <div>
            <dt class="qs-type-meta text-muted-foreground">
              {{ t('slhReconciliation.issues.column.createdAt') }}
            </dt>
            <dd class="qs-type-data mt-1">
              <DateTimeDisplay :value="issue.createdAt" />
            </dd>
          </div>
          <div class="sm:col-span-2">
            <dt class="qs-type-meta text-muted-foreground">
              {{ t('slhReconciliation.issues.column.description') }}
            </dt>
            <dd class="qs-type-data mt-1 whitespace-pre-wrap break-words">
              {{ issue.description }}
            </dd>
          </div>
        </dl>
      </section>

      <section>
        <h3 class="qs-type-body-medium text-foreground m-0">
          {{ t('slhReconciliation.issues.detail.source') }}
        </h3>
        <dl class="m-0 mt-3 gap-3 grid grid-cols-1 sm:grid-cols-2">
          <div>
            <dt class="qs-type-meta text-muted-foreground">
              {{ t('slhReconciliation.column.batchNo') }}
            </dt>
            <dd class="qs-type-data font-mono mt-1">
              {{ issue.batchNo }}
            </dd>
          </div>
          <div>
            <dt class="qs-type-meta text-muted-foreground">
              {{ t('slhReconciliation.issues.column.salesOrderNo') }}
            </dt>
            <dd class="qs-type-data font-mono mt-1">
              {{ issue.salesOrderNo ?? t('slhBill.valueMissing') }}
            </dd>
          </div>
          <div>
            <dt class="qs-type-meta text-muted-foreground">
              {{ t('slhReconciliation.issues.column.containerBatch') }}
            </dt>
            <dd class="mt-1">
              <span class="qs-type-data block">{{ issue.containerBatchName ?? t('slhBill.valueMissing') }}</span>
              <span class="qs-type-meta text-muted-foreground mt-0.5 block">{{ issue.shippingMarkText ?? t('slhBill.valueMissing') }}</span>
            </dd>
          </div>
          <div>
            <dt class="qs-type-meta text-muted-foreground">
              {{ t('slhReconciliation.issues.column.bill') }}
            </dt>
            <dd class="mt-1">
              <span class="qs-type-data font-mono block">{{ issue.slhBillNo }}</span>
              <span class="qs-type-meta text-muted-foreground mt-0.5 block">
                {{ issue.billName }} · {{ t('slhBill.line.lineNumberValue', { line: issue.lineNumber }) }}
              </span>
            </dd>
          </div>
        </dl>
      </section>

      <section v-if="issue.status !== 'OPEN'">
        <h3 class="qs-type-body-medium text-foreground m-0">
          {{ t('slhReconciliation.issues.detail.resolutionInfo') }}
        </h3>
        <dl class="m-0 mt-3 gap-3 grid grid-cols-1 sm:grid-cols-2">
          <div>
            <dt class="qs-type-meta text-muted-foreground">
              {{ t('slhReconciliation.issues.column.resolvedBy') }}
            </dt>
            <dd class="mt-1">
              <QsPersonDisplay
                v-if="issue.resolvedByDisplayName"
                :display-name="issue.resolvedByDisplayName"
                :avatar-url="issue.resolvedByAvatarUrl"
                size="sm"
              />
              <span v-else class="text-muted-foreground">{{ t('slhBill.valueMissing') }}</span>
            </dd>
          </div>
          <div>
            <dt class="qs-type-meta text-muted-foreground">
              {{ t('slhReconciliation.issues.column.resolvedAt') }}
            </dt>
            <dd class="qs-type-data mt-1">
              <DateTimeDisplay v-if="issue.resolvedAt" :value="issue.resolvedAt" />
              <span v-else class="text-muted-foreground">{{ t('slhBill.valueMissing') }}</span>
            </dd>
          </div>
          <div v-if="issue.resolution" class="sm:col-span-2">
            <dt class="qs-type-meta text-muted-foreground">
              {{ t('slhReconciliation.issues.detail.resolution') }}
            </dt>
            <dd class="qs-type-data mt-1 whitespace-pre-wrap break-words">
              {{ issue.resolution }}
            </dd>
          </div>
        </dl>
      </section>
    </div>
  </QsGenericDrawer>
</template>
