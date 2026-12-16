<script setup lang="ts">
import type { MachineViewingPhotoDraft } from '@/utils/machine-viewing-schedule'
import { useFaImagePreview } from '@fantastic-admin/components'
import { getApiClientFailureMessage } from '@/api/errors'
import machineViewingsApi from '@/api/modules/machine-viewings'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import { validateUploadImage } from '@/utils/image-upload-rules'
import { machineViewingPhotoContentUrl } from '@/utils/machine-viewing-photo'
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

onBeforeUnmount(() => {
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
  const file = input.files?.[0]
  input.value = ''
  if (file === undefined || props.disabled || uploading.value) {
    return
  }
  const failure = validateUploadImage(file)
  if (failure !== null) {
    toast.error(failure === 'too-large'
      ? t('machineViewing.photo.tooLarge')
      : failure === 'empty'
        ? t('machineViewing.photo.empty')
        : t('machineViewing.photo.invalid'))
    return
  }
  uploading.value = true
  activeController = new AbortController()
  try {
    const response = await machineViewingsApi.uploadPhoto(file, activeController.signal)
    const sourceMediaAssetId = response.data.sourceMediaAssetId
    const previewUrl = URL.createObjectURL(file)
    previews.value = { ...previews.value, [sourceMediaAssetId]: previewUrl }
    emit('update:modelValue', [
      ...props.modelValue,
      { sourceMediaAssetId, canTestRun: false },
    ])
  }
  catch (failure) {
    toast.error(getApiClientFailureMessage(failure, t('machineViewing.photo.uploadFailed')))
  }
  finally {
    uploading.value = false
    activeController = null
  }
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

    <div v-if="entries.length < MACHINE_VIEWING_PHOTO_MAX_COUNT" class="flex flex-wrap gap-2 items-center">
      <FaButton
        type="button"
        variant="outline"
        :disabled="!canAdd"
        @click="chooseFile"
      >
        <FaIcon
          :name="uploading ? 'i-lucide:loader-circle' : 'i-lucide:image-plus'"
          :class="uploading ? 'animate-spin motion-reduce:animate-none' : undefined"
          class="size-4"
          aria-hidden="true"
        />
        {{ uploading ? t('machineViewing.photo.uploading') : t('machineViewing.form.addPhoto') }}
      </FaButton>
      <span class="qs-type-meta text-muted-foreground">
        {{ entries.length }} / {{ MACHINE_VIEWING_PHOTO_MAX_COUNT }}
      </span>
    </div>

    <input
      ref="fileInput"
      type="file"
      class="hidden"
      :accept="IMAGE_ONLY_ACCEPT"
      :disabled="disabled || uploading"
      @change="onFileChange"
    >
    <p class="qs-type-meta text-muted-foreground m-0">
      {{ t('machineViewing.form.photosHint') }}
    </p>
  </div>
</template>
