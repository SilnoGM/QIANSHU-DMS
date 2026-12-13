<script setup lang="ts">
import type { TechnicianDto } from '@/api/generated/types.gen'
import { ref, watch } from 'vue'
import { getApiClientFailureMessage } from '@/api/errors'
import techniciansApi from '@/api/modules/technicians'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'

defineOptions({ name: 'HomeTechnicianDeleteModal' })

const props = defineProps<{
  modelValue: boolean
  item: TechnicianDto | null
}>()

const emit = defineEmits<{
  'update:modelValue': [value: boolean]
  'deleted': [kind: TechnicianDto['kind']]
}>()

const toast = useQsToast()
const localOpen = ref(props.modelValue)
const submitting = ref(false)
const error = ref<string | null>(null)

watch(() => props.modelValue, (open) => {
  localOpen.value = open
  if (open) {
    error.value = null
  }
})
watch(localOpen, open => emit('update:modelValue', open))

async function confirm(): Promise<void> {
  if (submitting.value || props.item === null) {
    return
  }
  submitting.value = true
  error.value = null
  const controller = new AbortController()
  try {
    await techniciansApi.remove(props.item.id, controller.signal)
    const kind = props.item.kind
    submitting.value = false
    localOpen.value = false
    emit('deleted', kind)
    toast.success('师傅资料已删除')
  }
  catch (failure) {
    error.value = getApiClientFailureMessage(failure, '删除师傅资料失败')
  }
  finally {
    submitting.value = false
  }
}
</script>

<template>
  <QsGenericModal
    v-model="localOpen"
    title="删除师傅资料"
    description="删除后不可恢复，请确认是否继续。"
    size="sm"
    :submitting="submitting"
  >
    <div v-if="error" class="text-sm text-destructive px-3 py-2 rounded-lg bg-destructive/5">
      {{ error }}
    </div>
    <p v-else class="qs-type-body m-0">
      {{ item?.name }} · {{ item?.area }}
    </p>

    <template #footer>
      <div class="flex gap-2 w-full items-center justify-end">
        <FaButton variant="outline" :disabled="submitting" @click="localOpen = false">
          取消
        </FaButton>
        <FaButton variant="destructive" :loading="submitting" @click="confirm">
          删除
        </FaButton>
      </div>
    </template>
  </QsGenericModal>
</template>
