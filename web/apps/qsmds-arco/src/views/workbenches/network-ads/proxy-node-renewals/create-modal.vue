<script setup lang="ts">
import type { EligibleProxyNodeDto } from '@/api/generated/types.gen'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import {
  eligibleNodeOptionLabel,
  formatProxyNodeRenewalExpiry,
  proxyNodeRenewalNodeAddress,
  resolveProxyNodeRenewalCountryLabel,
  resolveProxyNodeRenewalTypeLabel,
} from './logic'

const props = withDefaults(defineProps<{
  enabled: boolean
  error?: null | string
  initialNodeId?: string
  modelValue: boolean
  nodes: readonly EligibleProxyNodeDto[]
  nodesError?: null | string
  nodesLoading?: boolean
  submitting?: boolean
}>(), {
  error: null,
  initialNodeId: '',
  nodesError: null,
  nodesLoading: false,
  submitting: false,
})

const emit = defineEmits<{
  'submit': [payload: { proxyNodeId: string }]
  'update:modelValue': [value: boolean]
}>()

const { t } = useI18n()
const nodeId = ref('')
const attempted = ref(false)
const selectWrap = ref<HTMLElement | null>(null)

const options = computed(() => props.nodes.map(node => ({
  value: node.id,
  label: eligibleNodeOptionLabel(node),
})))
const selectedNode = computed(() => props.nodes.find(node => node.id === nodeId.value) ?? null)
const busy = computed(() => props.submitting)
const missingNode = computed(() => nodeId.value.trim().length === 0 || selectedNode.value === null)
const nodeError = computed(() => attempted.value && missingNode.value)
const footerMessage = computed(() => {
  if (props.error) {
    return props.error
  }
  if (nodeError.value) {
    return t('proxyNodeRenewal.create.missing', { fields: t('proxyNodeRenewal.field.selectNode') })
  }
  return ''
})

function reset(initialNodeId: string): void {
  nodeId.value = props.nodes.some(node => node.id === initialNodeId) ? initialNodeId : ''
  attempted.value = false
}

watch(() => props.modelValue, (visible) => {
  if (!visible) {
    return
  }
  reset(props.initialNodeId)
})

watch(() => props.nodes, () => {
  if (!props.modelValue) {
    return
  }
  if (nodeId.value !== '' && !props.nodes.some(node => node.id === nodeId.value)) {
    nodeId.value = ''
  }
  if (nodeId.value === '' && props.initialNodeId !== '' && props.nodes.some(node => node.id === props.initialNodeId)) {
    nodeId.value = props.initialNodeId
  }
})

function close(): void {
  if (busy.value) {
    return
  }
  emit('update:modelValue', false)
}

function updateVisible(value: boolean): void {
  if (value) {
    emit('update:modelValue', true)
    return
  }
  close()
}

async function submit(): Promise<void> {
  if (busy.value) {
    return
  }
  attempted.value = true
  if (missingNode.value) {
    await nextTick()
    selectWrap.value?.querySelector<HTMLElement>('button, input, select')?.focus()
    return
  }
  emit('submit', { proxyNodeId: nodeId.value })
}

defineExpose({ reset })
</script>

<template>
  <QsGenericModal
    :model-value="modelValue"
    :title="t('proxyNodeRenewal.create.title')"
    :description="t('proxyNodeRenewal.create.description')"
    size="lg"
    :submitting="busy"
    :dismiss-on-escape="!busy"
    :dismiss-on-overlay="!busy"
    @update:model-value="updateVisible"
  >
    <FaAlert v-if="!enabled" :description="t('proxyNodeRenewal.error.noPermission')" class="mb-4" />
    <p v-if="nodesError" role="alert" class="qs-type-meta text-destructive mb-3">
      {{ nodesError }}
    </p>

    <div class="gap-4 grid min-w-0">
      <div ref="selectWrap" class="flex flex-col gap-1.5">
        <span class="text-sm font-medium">
          <span aria-hidden="true" class="text-destructive">*</span>
          {{ t('proxyNodeRenewal.field.selectNode') }}
        </span>
        <FaSelect
          v-model="nodeId"
          :options="options"
          :disabled="busy || nodesLoading || !enabled"
          :placeholder="t('proxyNodeRenewal.field.selectNodePlaceholder')"
          class="w-full"
          :aria-invalid="nodeError"
          :aria-label="t('proxyNodeRenewal.field.selectNode')"
        />
        <p v-if="nodeError" role="alert" class="text-xs text-destructive m-0">
          {{ t('proxyNodeRenewal.field.required') }}
        </p>
        <p v-if="props.nodesError" class="qs-type-meta text-destructive m-0">
          {{ props.nodesError }}
        </p>
        <p v-else-if="!nodesLoading && nodes.length === 0" class="qs-type-meta text-muted-foreground m-0">
          {{ t('proxyNodeRenewal.create.noEligibleNodes') }}，{{ t('proxyNodeRenewal.create.noEligibleNodesHint') }}
        </p>
        <p v-else class="qs-type-meta text-muted-foreground m-0">
          {{ t('proxyNodeRenewal.create.nodeHint') }}
        </p>
      </div>

      <div v-if="selectedNode" class="p-4 border border-border rounded-xl bg-muted/25 gap-3 grid grid-cols-2 max-sm:grid-cols-1">
        <div>
          <div class="qs-type-compact-label">
            {{ t('proxyNodeRenewal.field.nodeHost') }}
          </div>
          <div class="qs-type-data break-all">
            {{ proxyNodeRenewalNodeAddress(selectedNode) }}
          </div>
        </div>
        <div>
          <div class="qs-type-compact-label">
            {{ t('proxyNodeRenewal.field.nodeSource') }}
          </div>
          <div class="qs-type-body-medium">
            {{ selectedNode.source === 'IPFOXY' ? 'IPFoxy' : '手动维护' }}
          </div>
        </div>
        <div>
          <div class="qs-type-compact-label">
            {{ t('proxyNodeRenewal.field.countryName') }}
          </div>
          <div class="qs-type-body-medium">
            {{ resolveProxyNodeRenewalCountryLabel(selectedNode) }}
          </div>
        </div>
        <div>
          <div class="qs-type-compact-label">
            {{ t('proxyNodeRenewal.field.nodeType') }}
          </div>
          <div class="qs-type-body-medium">
            {{ resolveProxyNodeRenewalTypeLabel(selectedNode.ipType) }} · {{ selectedNode.ipVersion }}
          </div>
        </div>
        <div>
          <div class="qs-type-compact-label">
            {{ t('proxyNodeRenewal.field.nodeExpiresAt') }}
          </div>
          <div class="qs-type-body-medium tabular-nums">
            {{ formatProxyNodeRenewalExpiry(selectedNode.expiresAt) }}
          </div>
        </div>
      </div>
    </div>

    <template #footer>
      <p v-if="footerMessage" role="alert" class="qs-type-meta text-destructive m-0 sm:mr-auto sm:max-w-[60%]">
        {{ footerMessage }}
      </p>
      <FaButton type="button" variant="outline" class="min-h-11 w-full sm:min-h-9 sm:w-auto" :disabled="busy" @click="close">
        {{ t('proxyNodeRenewal.action.cancel') }}
      </FaButton>
      <FaButton
        type="button"
        class="min-h-11 w-full sm:min-h-9 sm:w-auto"
        :loading="submitting"
        :disabled="busy || nodesLoading || nodes.length === 0 || !enabled"
        @click="submit"
      >
        {{ t('proxyNodeRenewal.create.submit') }}
      </FaButton>
    </template>
  </QsGenericModal>
</template>
