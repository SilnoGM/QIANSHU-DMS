<script setup lang="ts">
import { useFaImagePreview } from '@fantastic-admin/components'
import { IMAGE_ONLY_ACCEPT, UPLOAD_POLICIES, validateUploadFile } from '@/utils/upload-policy'

defineOptions({ name: 'HomeTechnicianImageUpload' })

const props = defineProps<{
  modelValue: File | null
  existingUrl: string | null
  disabled: boolean
}>()

const emit = defineEmits<{
  'update:modelValue': [file: File | null]
  'remove': [kind: 'existing' | 'file']
}>()

const fileInput = useTemplateRef<HTMLInputElement>('fileInput')
const previewUrl = ref('')
const error = ref('')
const imagePreview = useFaImagePreview()

const displayUrl = computed(() => previewUrl.value || props.existingUrl || '')

function clearPreview(): void {
  if (previewUrl.value !== '') {
    URL.revokeObjectURL(previewUrl.value)
    previewUrl.value = ''
  }
}

watch(() => props.modelValue, (file) => {
  clearPreview()
  error.value = ''
  if (file !== null) {
    previewUrl.value = URL.createObjectURL(file)
  }
}, { immediate: true })

function pickFile(): void {
  if (!props.disabled) {
    fileInput.value?.click()
  }
}

function openPreview(): void {
  if (displayUrl.value !== '') {
    imagePreview.open([displayUrl.value], 0)
  }
}

function handleFileChange(event: Event): void {
  const input = event.target as HTMLInputElement
  const file = input.files?.[0] ?? null
  input.value = ''
  if (file === null || props.disabled) {
    return
  }
  error.value = ''
  const failure = validateUploadFile(file, UPLOAD_POLICIES.IMAGE_ONLY)
  if (failure !== null) {
    error.value = failure === 'too-large'
      ? '图片不能超过 10 MiB'
      : failure === 'empty'
        ? '图片文件为空，请重新选择'
        : '仅支持 jpg、png、webp 格式的图片'
    return
  }
  emit('update:modelValue', file)
}

function remove(): void {
  if (props.disabled) {
    return
  }
  const kind = props.modelValue === null ? 'existing' : 'file'
  emit('update:modelValue', null)
  emit('remove', kind)
}

onBeforeUnmount(clearPreview)
</script>

<template>
  <div class="flex flex-col gap-2">
    <div v-if="displayUrl" class="p-2.5 border border-border rounded-lg flex gap-3 items-center">
      <button
        type="button"
        class="p-0 border border-border rounded-md bg-background shrink-0 cursor-zoom-in overflow-hidden"
        aria-label="查看名片或GoogleMap截图大图"
        @click="openPreview"
      >
        <img
          :src="displayUrl"
          alt="名片或 GoogleMap 截图"
          class="h-18 w-28 block object-contain"
        >
      </button>
      <div class="flex-1 min-w-0">
        <p class="text-sm m-0 break-all">
          {{ props.modelValue?.name ?? '已上传名片 / GoogleMap 截图' }}
        </p>
        <p class="text-xs text-muted-foreground m-0 mt-0.5">
          点击图片查看大图
        </p>
        <div class="mt-2 flex flex-wrap gap-2">
          <FaButton type="button" variant="outline" size="sm" :disabled="props.disabled" @click="pickFile">
            更换图片
          </FaButton>
          <FaButton
            type="button"
            variant="ghost"
            size="sm"
            :disabled="props.disabled"
            class="text-muted-foreground hover:text-destructive"
            @click="remove"
          >
            移除
          </FaButton>
        </div>
      </div>
    </div>

    <button
      v-else
      type="button"
      class="text-sm text-muted-foreground px-3 border border-border rounded-lg border-dashed flex gap-2 min-h-20 w-full transition-colors items-center justify-center hover:text-primary hover:border-primary/50 disabled:opacity-60 disabled:cursor-not-allowed"
      :disabled="props.disabled"
      @click="pickFile"
    >
      <FaIcon name="i-lucide:image-plus" class="size-5" aria-hidden="true" />
      上传名片 / GoogleMap 截图
    </button>

    <input
      ref="fileInput"
      type="file"
      class="hidden"
      :accept="IMAGE_ONLY_ACCEPT"
      :disabled="props.disabled"
      @change="handleFileChange"
    >

    <p v-if="error" role="alert" class="text-xs text-destructive m-0">
      {{ error }}
    </p>
    <p class="text-xs text-muted-foreground m-0">
      选填，支持 jpg、png、webp，单张不超过 10 MiB。
    </p>
  </div>
</template>
