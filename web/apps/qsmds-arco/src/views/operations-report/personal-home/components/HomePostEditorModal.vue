<script setup lang="ts">
import type { CommunityCategory } from '../home.logic'
import type { CommunityPostDto } from '@/api/generated/types.gen'
import { computed, ref, watch } from 'vue'
import { useI18n } from 'vue-i18n'
import { getApiClientFailureMessage } from '@/api/errors'
import communityApi from '@/api/modules/community'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import { communityCategoryLabel } from '../home.logic'

defineOptions({ name: 'HomePostEditorModal' })

const props = defineProps<{
  modelValue: boolean
  post?: CommunityPostDto | null
}>()

const emit = defineEmits<{
  'update:modelValue': [value: boolean]
  'saved': [post: CommunityPostDto]
}>()

const { t } = useI18n()

const localOpen = ref(props.modelValue)
const submitting = ref(false)
const error = ref<string | null>(null)
const category = ref<CommunityCategory>('EXPERIENCE')
const title = ref('')
const content = ref('')

const editing = computed(() => props.post != null)
const modalTitle = computed(() => editing.value ? '编辑贴文' : t('home.posts.createTitle'))

const categoryOptions = computed(() => [
  { label: communityCategoryLabel('INDUSTRY_NEWS'), value: 'INDUSTRY_NEWS' },
  { label: communityCategoryLabel('EXPERIENCE'), value: 'EXPERIENCE' },
  { label: communityCategoryLabel('TIPS'), value: 'TIPS' },
  { label: communityCategoryLabel('CHATTER'), value: 'CHATTER' },
])

watch(() => props.modelValue, (open) => {
  localOpen.value = open
  if (open) {
    error.value = null
    category.value = props.post?.category ?? 'EXPERIENCE'
    title.value = props.post?.title ?? ''
    content.value = props.post?.content ?? ''
  }
})

watch(localOpen, (open) => {
  emit('update:modelValue', open)
})

async function submit(): Promise<void> {
  if (submitting.value) {
    return
  }
  const normalizedTitle = title.value.trim()
  const normalizedContent = content.value.trim()
  if (normalizedTitle === '') {
    error.value = t('home.posts.validationTitle')
    return
  }
  if (normalizedContent === '') {
    error.value = t('home.posts.validationContent')
    return
  }

  submitting.value = true
  error.value = null
  const controller = new AbortController()
  try {
    const body = {
      category: category.value,
      title: normalizedTitle,
      content: normalizedContent,
    }
    const response = props.post == null
      ? await communityApi.create(body, controller.signal)
      : await communityApi.update(props.post.id, body, controller.signal)
    emit('saved', response.data)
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
    :title="modalTitle"
    size="md"
    :submitting="submitting"
  >
    <div class="flex flex-col gap-4">
      <div v-if="error" class="text-sm text-destructive px-3 py-2 border border-destructive/30 rounded-lg bg-destructive/5">
        {{ error }}
      </div>

      <div class="flex flex-col gap-1.5">
        <label class="qs-type-form-label">{{ t('home.posts.category') }}</label>
        <FaSelect v-model="category" :options="categoryOptions" :disabled="submitting" />
      </div>

      <div class="flex flex-col gap-1.5">
        <label for="home-post-title" class="qs-type-form-label">
          {{ t('home.posts.postTitle') }}
        </label>
        <FaInput
          id="home-post-title"
          v-model="title"
          maxlength="120"
          :placeholder="t('home.posts.postTitlePlaceholder')"
          :disabled="submitting"
        />
      </div>

      <div class="flex flex-col gap-1.5">
        <label for="home-post-content" class="qs-type-form-label">
          {{ t('home.posts.content') }}
        </label>
        <FaTextarea
          id="home-post-content"
          v-model="content"
          :rows="6"
          maxlength="5000"
          :placeholder="t('home.posts.contentPlaceholder')"
          :disabled="submitting"
        />
        <p class="qs-type-form-help m-0 text-end tabular-nums">
          {{ [...content].length }} / 5000
        </p>
      </div>
    </div>

    <template #footer>
      <div class="flex gap-2 w-full items-center justify-end">
        <FaButton variant="outline" :disabled="submitting" @click="localOpen = false">
          {{ t('home.posts.cancel') }}
        </FaButton>
        <FaButton :loading="submitting" @click="submit">
          {{ submitting ? t('home.posts.submitting') : t('home.posts.submit') }}
        </FaButton>
      </div>
    </template>
  </QsGenericModal>
</template>
