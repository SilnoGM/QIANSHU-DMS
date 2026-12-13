<script setup lang="ts">
import type { CommunityPostDto } from '@/api/generated/types.gen'
import { ref, watch } from 'vue'
import { useI18n } from 'vue-i18n'
import { getApiClientFailureMessage } from '@/api/errors'
import communityApi from '@/api/modules/community'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'

defineOptions({ name: 'HomeDeletePostModal' })

const props = defineProps<{
  modelValue: boolean
  post: CommunityPostDto | null
}>()

const emit = defineEmits<{
  'update:modelValue': [value: boolean]
  'deleted': [postId: string]
}>()

const { t } = useI18n()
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
  if (submitting.value || props.post === null) {
    return
  }
  submitting.value = true
  error.value = null
  const controller = new AbortController()
  try {
    await communityApi.deleteOwn(props.post.id, controller.signal)
    emit('deleted', props.post.id)
    submitting.value = false
    localOpen.value = false
  }
  catch (failure) {
    error.value = getApiClientFailureMessage(failure, t('home.posts.loadFailed'))
  }
  finally {
    submitting.value = false
  }
}
</script>

<template>
  <QsGenericModal
    v-model="localOpen"
    :title="t('home.posts.deleteTitle')"
    :description="t('home.posts.deleteDescription')"
    size="sm"
    :submitting="submitting"
  >
    <div v-if="error" class="text-sm text-destructive px-3 py-2 border border-destructive/30 rounded-lg bg-destructive/5">
      {{ error }}
    </div>
    <p v-else class="qs-type-body m-0">
      {{ post?.title }}
    </p>

    <template #footer>
      <div class="flex gap-2 w-full items-center justify-end">
        <FaButton variant="outline" :disabled="submitting" @click="localOpen = false">
          {{ t('home.posts.cancel') }}
        </FaButton>
        <FaButton variant="destructive" :loading="submitting" @click="confirm">
          {{ submitting ? t('home.posts.deleting') : t('home.posts.confirmDelete') }}
        </FaButton>
      </div>
    </template>
  </QsGenericModal>
</template>
