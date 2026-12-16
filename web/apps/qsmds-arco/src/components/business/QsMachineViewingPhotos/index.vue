<script setup lang="ts">
import type { MachineViewingPhotoUploadError } from '@/utils/machine-viewing-photo-upload'
import type { MachineViewingPhotoDraft } from '@/utils/machine-viewing-schedule'
import { useFaImagePreview, useFileDrop } from '@fantastic-admin/components'
import { getApiClientFailureMessage } from '@/api/errors'
import machineViewingsApi from '@/api/modules/machine-viewings'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import { machineViewingPhotoContentUrl } from '@/utils/machine-viewing-photo'
import {
  extractMachineViewingClipboardFiles,
  validateMachineViewingPhotoUploadBatch,
} from '@/utils/machine-viewing-photo-upload'
import { MACHINE_VIEWING_PHOTO_MAX_COUNT } from '@/utils/machine-viewing-schedule'
import { IMAGE_ONLY_ACCEPT } from '@/utils/upload-policy'

defineOptions({ name: 'QsMachineViewingPhotos' })

const props = withDefaults(defineProps<{
  modelValue: MachineViewingPhotoDraft[]
  disabled?: boolean
}>(), { disabled: false })

const emit = defineEmits<{
  'update:modelValue': [value: MachineViewingPhotoDraft[]]
}>()

const { t } = useI18n()
const toast = useQsToast()
const imagePreview = useFaImagePreview()
const fileInput = useTemplateRef<HTMLInputElement>('fileInput')
const uploading = ref(false)
const previews = ref<Record<string, string>>({})
let activeController: AbortController | null = null

const entries = computed(() => props.modelValue.map(photo => ({
  ...photo,
  isLocalPreview: photo.mediaAssetId === undefined,
  displayUrl: photo.mediaAssetId === undefined
    ? previews.value[photo.sourceMediaAssetId] ?? ''
    : machineViewingPhotoContentUrl(photo.mediaAssetId),
})))

const canAdd = computed(() => (
  !props.disabled
  && !uploading.value
  && props.modelValue.length < MACHINE_VIEWING_PHOTO_MAX_COUNT
))

const { handlers: dropHandlers, isDragging } = useFileDrop({
  disabled: computed(() => !canAdd.value),
  multiple: true,
  onFiles: (files) => {
    void uploadFiles(files)
  },
})

function releasePreview(sourceMediaAssetId: string): void {
  const url = previews.value[sourceMediaAssetId]
  if (url === undefined) {
    return
  }
  URL.revokeObjectURL(url)
  const next = { ...previews.value }
  delete next[sourceMediaAssetId]
  previews.value = next
}

watch(
  () => props.modelValue.map(photo => photo.sourceMediaAssetId),
  (ids) => {
    for (const sourceMediaAssetId of Object.keys(previews.value)) {
      if (!ids.includes(sourceMediaAssetId)) {
        releasePreview(sourceMediaAssetId)
      }
    }
  },
)

onMounted(() => {
  document.addEventListener('paste', handleClipboardPaste)
})

onBeforeUnmount(() => {
  document.removeEventListener('paste', handleClipboardPaste)
  activeController?.abort()
  for (const url of Object.values(previews.value)) {
    URL.revokeObjectURL(url)
  }
  previews.value = {}
})

function openPreview(index: number): void {
  const urls = entries.value.map(entry => entry.displayUrl)
  const target = urls[index]
  if (target === undefined || target === '') {
    return
  }
  imagePreview.open(urls, index)
}

function uploadFailureMessage(failure: MachineViewingPhotoUploadError): string {
  if (failure === 'too-many') {
    return t('machineViewing.validation.photosTooMany')
  }
  if (failure === 'too-large') {
    return t('machineViewing.photo.tooLarge')
  }
  if (failure === 'empty') {
    return t('machineViewing.photo.empty')
  }
  return t('machineViewing.photo.invalid')
}

async function uploadFiles(files: readonly File[]): Promise<void> {
  if (props.disabled || uploading.value) {
    return
  }
  const validation = validateMachineViewingPhotoUploadBatch(
    files,
    props.modelValue.length,
    MACHINE_VIEWING_PHOTO_MAX_COUNT,
  )
  if ('error' in validation) {
    toast.error(uploadFailureMessage(validation.error))
    return
  }
  if (validation.files.length === 0) {
    return
  }
  uploading.value = true
  const controller = new AbortController()
  activeController = controller
  const uploadedDrafts: MachineViewingPhotoDraft[] = []
  try {
    for (const file of validation.files) {
      try {
        const response = await machineViewingsApi.uploadPhoto(file, controller.signal)
        if (controller.signal.aborted) {
          return
        }
        const sourceMediaAssetId = response.data.sourceMediaAssetId
        const previewUrl = URL.createObjectURL(file)
        previews.value = { ...previews.value, [sourceMediaAssetId]: previewUrl }
        uploadedDrafts.push({ sourceMediaAssetId, canTestRun: false })
        const uploadingIds = new Set(uploadedDrafts.map(draft => draft.sourceMediaAssetId))
        emit('update:modelValue', [
          ...props.modelValue.filter(photo => !uploadingIds.has(photo.sourceMediaAssetId)),
          ...uploadedDrafts,
        ])
      }
      catch (failure) {
        if (!controller.signal.aborted) {
          toast.error(getApiClientFailureMessage(failure, t('machineViewing.photo.uploadFailed')))
        }
        return
      }
    }
  }
  finally {
    if (activeController === controller) {
      uploading.value = false
      activeController = null
    }
  }
}

function handleClipboardPaste(event: ClipboardEvent): void {
  if (props.disabled || uploading.value) {
    return
  }
  const files = extractMachineViewingClipboardFiles(event.clipboardData)
  if (files.length === 0) {
    return
  }
  event.preventDefault()
  void uploadFiles(files)
}

function chooseFile(): void {
  if (!canAdd.value) {
    if (!props.disabled && !uploading.value && props.modelValue.length >= MACHINE_VIEWING_PHOTO_MAX_COUNT) {
      toast.error(t('machineViewing.validation.photosTooMany'))
    }
    return
  }
  fileInput.value?.click()
}

async function onFileChange(event: Event): Promise<void> {
  const input = event.target as HTMLInputElement
  const files = [...(input.files ?? [])]
  input.value = ''
  if (files.length === 0 || props.disabled || uploading.value) {
    return
  }
  await uploadFiles(files)
}

function updatePhoto(sourceMediaAssetId: string, patch: Partial<MachineViewingPhotoDraft>): void {
  emit('update:modelValue', props.modelValue.map(photo =>
    photo.sourceMediaAssetId === sourceMediaAssetId ? { ...photo, ...patch } : photo))
}

function setTestRun(sourceMediaAssetId: string, value: boolean): void {
  if (props.disabled) {
    return
  }
  updatePhoto(sourceMediaAssetId, { canTestRun: value })
}

function removePhoto(sourceMediaAssetId: string): void {
  if (props.disabled) {
    return
  }
  releasePreview(sourceMediaAssetId)
  emit('update:modelValue', props.modelValue.filter(photo => photo.sourceMediaAssetId !== sourceMediaAssetId))
}

function movePhoto(index: number, delta: -1 | 1): void {
  if (props.disabled) {
    return
  }
  const target = index + delta
  if (target < 0 || target >= props.modelValue.length) {
    return
  }
  const next = [...props.modelValue]
  const current = next[index]
  const swap = next[target]
  if (current === undefined || swap === undefined) {
    return
  }
  next[index] = swap
  next[target] = current
  emit('update:modelValue', next)
}
</script>

<template>
  <div class="flex flex-col gap-3">
    <div v-if="entries.length > 0" class="gap-3 grid grid-cols-1 sm:grid-cols-3">
      <div
        v-for="(photo, index) in entries"
        :key="photo.sourceMediaAssetId"
        class="p-2 border border-border rounded-lg flex flex-col gap-2"
      >
        <button
          type="button"
          class="border border-border rounded-md bg-muted/30 w-full aspect-[4/3] cursor-zoom-in relative overflow-hidden"
          :aria-label="t('machineViewing.photo.preview')"
          @click="openPreview(index)"
        >
          <img
            :src="photo.displayUrl"
            :alt="t('machineViewing.form.photos')"
            class="h-full w-full block object-cover"
          >
          <span
            v-if="photo.isLocalPreview"
            class="text-[11px] text-white font-medium px-1.5 py-0.5 rounded right-1.5 top-1.5 absolute"
            :class="photo.canTestRun ? 'bg-primary' : 'bg-destructive'"
          >
            {{ photo.canTestRun ? t('machineViewing.photo.tagCanTestRun') : t('machineViewing.photo.tagCannotTestRun') }}
          </span>
        </button>
        <div class="flex gap-2 items-center justify-between">
          <span class="qs-type-meta text-muted-foreground">{{ t('machineViewing.photo.testRunSwitch') }}</span>
          <FaSwitch
            :model-value="photo.canTestRun"
            :disabled="disabled"
            :aria-label="`${t('machineViewing.photo.testRunSwitch')}：${photo.canTestRun ? t('machineViewing.photo.tagCanTestRun') : t('machineViewing.photo.tagCannotTestRun')}`"
            @update:model-value="value => setTestRun(photo.sourceMediaAssetId, Boolean(value))"
          />
        </div>
        <div class="flex gap-1 justify-end">
          <FaButton
            type="button"
            variant="ghost"
            size="icon-sm"
            :disabled="disabled || index === 0"
            :aria-label="t('machineViewing.photo.moveLeft')"
            :title="t('machineViewing.photo.moveLeft')"
            @click="movePhoto(index, -1)"
          >
            <FaIcon name="i-lucide:chevron-left" class="size-4" aria-hidden="true" />
          </FaButton>
          <FaButton
            type="button"
            variant="ghost"
            size="icon-sm"
            :disabled="disabled || index === entries.length - 1"
            :aria-label="t('machineViewing.photo.moveRight')"
            :title="t('machineViewing.photo.moveRight')"
            @click="movePhoto(index, 1)"
          >
            <FaIcon name="i-lucide:chevron-right" class="size-4" aria-hidden="true" />
          </FaButton>
          <FaButton
            type="button"
            variant="ghost"
            size="icon-sm"
            class="text-muted-foreground hover:text-destructive"
            :disabled="disabled"
            :aria-label="t('machineViewing.photo.remove')"
            :title="t('machineViewing.photo.remove')"
            @click="removePhoto(photo.sourceMediaAssetId)"
          >
            <FaIcon name="i-lucide:trash-2" class="size-4" aria-hidden="true" />
          </FaButton>
        </div>
      </div>
    </div>

    <div
      v-if="entries.length < MACHINE_VIEWING_PHOTO_MAX_COUNT"
      v-bind="dropHandlers"
      class="rounded-lg transition-colors duration-150"
    >
      <button
        type="button"
        class="p-4 text-center border rounded-lg border-dashed bg-muted/20 flex flex-col gap-1.5 w-full cursor-pointer transition-colors items-center justify-center focus-visible:outline-none hover:border-primary/50 hover:bg-muted/40 disabled:opacity-60 disabled:cursor-not-allowed focus-visible:ring-2 focus-visible:ring-primary/40"
        :class="isDragging ? 'border-primary bg-primary/5' : 'border-border'"
        :disabled="!canAdd"
        :aria-label="`${uploading ? t('machineViewing.photo.uploading') : t('machineViewing.form.addPhoto')}：${t('machineViewing.form.photosDropHint')}`"
        @click="chooseFile"
      >
        <FaIcon
          :name="uploading ? 'i-lucide:loader-circle' : 'i-lucide:image-plus'"
          :class="uploading ? 'animate-spin motion-reduce:animate-none' : undefined"
          class="text-muted-foreground size-5"
          aria-hidden="true"
        />
        <span class="text-sm font-medium">
          {{ uploading ? t('machineViewing.photo.uploading') : t('machineViewing.form.addPhoto') }}
        </span>
        <span class="qs-type-meta text-muted-foreground">
          {{ t('machineViewing.form.photosDropHint') }}
        </span>
      </button>
    </div>

    <input
      ref="fileInput"
      type="file"
      class="hidden"
      multiple
      :accept="IMAGE_ONLY_ACCEPT"
      :disabled="disabled || uploading"
      @change="onFileChange"
    >
    <div class="flex gap-2 items-center justify-between">
      <p class="qs-type-meta text-muted-foreground m-0">
        {{ t('machineViewing.form.photosHint') }}
      </p>
      <span class="qs-type-meta text-muted-foreground shrink-0">
        {{ entries.length }} / {{ MACHINE_VIEWING_PHOTO_MAX_COUNT }}
      </span>
    </div>
  </div>
</template>
