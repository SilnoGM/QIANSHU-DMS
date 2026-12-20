<script setup lang="ts">
import type { ExpenseImageUploadFile } from './use-operating-misc-image-upload'
import { useFileDrop } from '@fantastic-admin/components'
import ImageGroup from '@/components/base/ImageGroup/index.vue'
import { IMAGE_ONLY_ACCEPT } from '@/utils/upload-policy'
import { useOperatingMiscImageUpload } from './use-operating-misc-image-upload'

const props = withDefaults(defineProps<{
  disabled?: boolean
  enabled: boolean
  hint?: string
  label: string
  modelValue: string | null
  resetKey?: string
  upload: ExpenseImageUploadFile
}>(), {
  disabled: false,
  hint: undefined,
  resetKey: undefined,
})

const emit = defineEmits<{
  'busyChange': [busy: boolean]
  'update:modelValue': [id: string | null]
}>()

const { t } = useI18n()
const fileInput = ref<HTMLInputElement | null>(null)
const locked = computed(() => props.disabled)
const enabled = computed(() => props.enabled)
const resetKey = computed(() => props.resetKey ?? '')
const { uploading, previewUrl, filename, error, upload, remove } = useOperatingMiscImageUpload({
  enabled,
  locked,
  resetKey,
  update: id => emit('update:modelValue', id),
  upload: (file, signal) => props.upload(file, signal),
  invalidTypeMessage: t('operatingMisc.upload.invalidType'),
})

const canChooseFile = computed(() => enabled.value && !props.disabled && !uploading.value)
const canDrop = computed(() => canChooseFile.value && previewUrl.value === null)
const hintText = computed(() => props.hint ?? t('operatingMisc.upload.hint'))

const { handlers: dropHandlers, isDragging } = useFileDrop({
  accept: IMAGE_ONLY_ACCEPT,
  disabled: computed(() => !canDrop.value),
  multiple: false,
  onFiles: (files) => {
    const file = files[0]
    if (file !== undefined) {
      void upload(file)
    }
  },
  onInvalid: () => {
    error.value = t('operatingMisc.upload.invalidType')
  },
})

function chooseFile(): void {
  if (!canChooseFile.value) {
    return
  }
  fileInput.value?.click()
}

function onFileChange(event: Event): void {
  const input = event.target as HTMLInputElement | null
  const file = input?.files?.[0]
  if (input !== null) {
    input.value = ''
  }
  if (file !== undefined) {
    void upload(file)
  }
}

function handleClipboardPaste(event: ClipboardEvent): void {
  if (!canDrop.value) {
    return
  }
  const items = [...(event.clipboardData?.items ?? [])]
  const imageItem = items.find(item => item.kind === 'file' && item.type.startsWith('image/'))
  const file = imageItem?.getAsFile() ?? null
  if (file === null) {
    return
  }
  event.preventDefault()
  void upload(file)
}

watch(uploading, value => emit('busyChange', value), { immediate: true })
onMounted(() => {
  document.addEventListener('paste', handleClipboardPaste)
})
onBeforeUnmount(() => {
  document.removeEventListener('paste', handleClipboardPaste)
  emit('busyChange', false)
})
</script>

<template>
  <div class="gap-2 grid min-w-0">
    <input
      ref="fileInput"
      type="file"
      class="hidden"
      :accept="IMAGE_ONLY_ACCEPT"
      :disabled="!canChooseFile"
      @change="onFileChange"
    >

    <div v-if="previewUrl" class="p-4 border border-border rounded-lg bg-muted/20 flex flex-wrap gap-4 items-center">
      <ImageGroup
        :items="[{ src: previewUrl, alt: filename, previewSrc: previewUrl }]"
        :size="96"
        :max-count="1"
        fit="cover"
        class="shrink-0"
      />
      <div class="min-w-0 flex-1 flex flex-col gap-1">
        <p class="qs-type-body-medium m-0 truncate" :title="filename">
          {{ filename }}
        </p>
        <p class="qs-type-meta text-primary m-0 flex gap-1.5 items-center dark:text-emerald-300">
          <FaIcon name="i-lucide:circle-check" class="shrink-0 size-4" aria-hidden="true" />
          {{ t('operatingMisc.upload.uploaded') }}
        </p>
      </div>
      <div class="flex flex-wrap gap-2 items-center">
        <FaButton
          type="button"
          variant="outline"
          size="sm"
          class="min-h-11 sm:min-h-8"
          :disabled="!canChooseFile"
          @click="chooseFile"
        >
          <FaIcon name="i-lucide:replace" class="size-4" aria-hidden="true" />
          {{ t('operatingMisc.upload.replace') }}
        </FaButton>
        <FaButton
          type="button"
          variant="ghost"
          size="sm"
          class="text-muted-foreground min-h-11 hover:text-destructive sm:min-h-8"
          :disabled="disabled || uploading || !enabled"
          @click="remove"
        >
          {{ t('operatingMisc.upload.remove') }}
        </FaButton>
      </div>
    </div>

    <div v-else v-bind="dropHandlers" class="rounded-lg transition-colors duration-150">
      <button
        type="button"
        class="p-5 text-center border rounded-lg border-dashed bg-muted/20 flex flex-col gap-2 w-full cursor-pointer transition-colors items-center justify-center focus-visible:outline-none hover:border-primary/50 hover:bg-muted/40 disabled:opacity-60 disabled:cursor-not-allowed focus-visible:ring-2 focus-visible:ring-primary/40"
        :class="isDragging ? 'border-primary bg-primary/5' : 'border-border'"
        :disabled="!enabled || disabled || uploading"
        :aria-label="`${uploading ? t('operatingMisc.upload.uploading') : t('operatingMisc.upload.action')}：${t('operatingMisc.upload.dropHint')}`"
        @click="chooseFile"
      >
        <FaIcon
          :name="uploading ? 'i-lucide:loader-circle' : 'i-lucide:image-plus'"
          :class="uploading ? 'animate-spin motion-reduce:animate-none' : undefined"
          class="text-muted-foreground size-6"
          aria-hidden="true"
        />
        <span class="text-sm font-medium">
          {{ uploading ? t('operatingMisc.upload.uploading') : t('operatingMisc.upload.action') }}
        </span>
        <span class="qs-type-meta text-muted-foreground">
          {{ t('operatingMisc.upload.dropHint') }}
        </span>
      </button>
    </div>

    <p v-if="error" role="alert" class="qs-type-meta text-destructive m-0">
      {{ error }}
    </p>

    <div class="flex gap-2 items-center justify-between">
      <p class="qs-type-meta text-muted-foreground m-0">
        {{ hintText }}
      </p>
      <span class="qs-type-meta text-muted-foreground shrink-0 tabular-nums">
        {{ previewUrl ? 1 : 0 }} / 1
      </span>
    </div>
  </div>
</template>
