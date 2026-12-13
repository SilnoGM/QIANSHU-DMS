<script setup lang="ts">
import type { TechnicianDto } from '@/api/generated/types.gen'
import { useFaImagePreview } from '@fantastic-admin/components'
import { computed, onBeforeUnmount, ref, watch } from 'vue'
import techniciansApi from '@/api/modules/technicians'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'

defineOptions({ name: 'HomeTechnicianDetailModal' })

const props = defineProps<{
  modelValue: boolean
  record: TechnicianDto | null
  zIndex?: number
}>()

const emit = defineEmits<{
  'update:modelValue': [value: boolean]
}>()

const toast = useQsToast()
const imagePreview = useFaImagePreview()
const localOpen = ref(props.modelValue)
const imageUrl = ref('')
const imageLoading = ref(false)
const imageError = ref(false)
const imageBroken = ref(false)
let imageController: AbortController | null = null

const kindLabel = computed(() => props.record?.kind === 'FORKLIFT' ? '堆高机师傅' : '维修师傅')
const updatedAtText = computed(() => {
  if (props.record === null) {
    return ''
  }
  return new Date(props.record.updatedAt).toLocaleString('zh-CN', { hour12: false })
})

watch(() => props.modelValue, open => localOpen.value = open)
watch(localOpen, open => emit('update:modelValue', open))

function clearImage(): void {
  if (imageUrl.value !== '') {
    URL.revokeObjectURL(imageUrl.value)
    imageUrl.value = ''
  }
  imageError.value = false
  imageBroken.value = false
}

function openImage(): void {
  if (imageUrl.value !== '') {
    imagePreview.open([imageUrl.value], 0)
  }
}

/** 图片走认证 Blob 读取，关闭弹窗或切换记录时立即释放 object URL。 */
async function loadImage(technicianId: string): Promise<void> {
  imageController?.abort()
  const controller = new AbortController()
  imageController = controller
  imageLoading.value = true
  imageError.value = false
  clearImage()
  try {
    const response = await techniciansApi.imageContentBlob(technicianId, controller.signal)
    if (controller.signal.aborted) {
      return
    }
    imageUrl.value = URL.createObjectURL(response.data)
  }
  catch {
    if (!controller.signal.aborted) {
      imageError.value = true
    }
  }
  finally {
    if (imageController === controller) {
      imageController = null
      imageLoading.value = false
    }
  }
}

watch(
  [
    () => props.modelValue,
    () => props.record?.id,
    () => props.record?.profileImageMediaAssetId,
  ],
  ([open, technicianId, mediaAssetId]) => {
    if (!open || technicianId === undefined || mediaAssetId == null) {
      imageController?.abort()
      imageLoading.value = false
      clearImage()
      return
    }
    void loadImage(technicianId)
  },
  { immediate: true },
)

async function copy(value: string | null, label: string): Promise<void> {
  if (!value) {
    return
  }
  try {
    await navigator.clipboard.writeText(value)
    toast.success(`已复制${label}`)
  }
  catch {
    toast.error('复制失败，请手动选择文本')
  }
}

onBeforeUnmount(() => {
  imageController?.abort()
  clearImage()
})
</script>

<template>
  <QsGenericModal
    v-model="localOpen"
    title="师傅详情"
    size="md"
    :z-index="props.zIndex"
  >
    <div v-if="props.record" class="flex flex-col gap-4">
      <div class="flex flex-wrap gap-2 items-center">
        <span v-if="props.record.isStarred" class="text-lg leading-none" title="星标师傅">🌟</span>
        <span class="text-lg font-bold">{{ props.record.name }}</span>
        <span class="text-xs text-primary font-medium px-2.5 py-1 rounded-full bg-primary/10">
          {{ kindLabel }}
        </span>
      </div>

      <dl class="m-0 gap-x-6 gap-y-3.5 grid sm:grid-cols-2">
        <div class="sm:col-span-2">
          <dt class="text-xs text-muted-foreground m-0">
            所在区域
          </dt>
          <dd class="text-sm mb-0 mt-1">
            {{ props.record.area }}
          </dd>
        </div>

        <div v-if="props.record.address" class="sm:col-span-2">
          <dt class="text-xs text-muted-foreground m-0">
            详细地址
          </dt>
          <dd class="text-sm mb-0 mt-1 break-words">
            {{ props.record.address }}
          </dd>
        </div>

        <div>
          <dt class="text-xs text-muted-foreground m-0">
            电话
          </dt>
          <dd class="text-sm mb-0 mt-1 inline-flex gap-1.5 items-center">
            <span>{{ props.record.phone }}</span>
            <button
              type="button"
              class="text-muted-foreground p-0.5 rounded hover:text-foreground hover:bg-muted"
              :aria-label="`复制 ${props.record.name} 的电话`"
              @click="copy(props.record.phone, '电话')"
            >
              <FaIcon name="i-lucide:copy" class="size-3.5" aria-hidden="true" />
            </button>
          </dd>
        </div>

        <div>
          <dt class="text-xs text-muted-foreground m-0">
            LINE ID
          </dt>
          <dd class="text-sm mb-0 mt-1 inline-flex gap-1.5 items-center">
            <span>{{ props.record.lineId || '未填写' }}</span>
            <button
              v-if="props.record.lineId"
              type="button"
              class="text-muted-foreground p-0.5 rounded hover:text-foreground hover:bg-muted"
              :aria-label="`复制 ${props.record.name} 的 LINE ID`"
              @click="copy(props.record.lineId, 'LINE ID')"
            >
              <FaIcon name="i-lucide:copy" class="size-3.5" aria-hidden="true" />
            </button>
          </dd>
        </div>

        <div class="sm:col-span-2">
          <dt class="text-xs text-muted-foreground m-0">
            擅长机型 / 专长
          </dt>
          <dd class="mb-0 mt-1.5">
            <div v-if="props.record.specialties.length > 0" class="flex flex-wrap gap-1.5">
              <span
                v-for="specialty in props.record.specialties"
                :key="specialty"
                class="text-xs text-primary px-2 py-0.5 rounded-full bg-primary/10"
              >
                {{ specialty }}
              </span>
            </div>
            <span v-else class="text-sm text-muted-foreground">未填写</span>
          </dd>
        </div>
      </dl>

      <div v-if="props.record.profileImageMediaAssetId" class="pt-3 border-t border-border">
        <p class="text-xs text-muted-foreground m-0">
          名片 / GoogleMap 截图
        </p>
        <div v-if="imageLoading" class="text-sm text-muted-foreground mt-2">
          图片加载中…
        </div>
        <div v-else-if="imageUrl && !imageBroken" class="mt-2">
          <button
            type="button"
            class="p-0 border border-border rounded-lg bg-background max-w-full cursor-zoom-in overflow-hidden"
            aria-label="查看名片或GoogleMap截图大图"
            @click="openImage"
          >
            <img
              :src="imageUrl"
              :alt="`${props.record.name} 的名片或 GoogleMap 截图`"
              class="max-h-60 max-w-full block object-contain"
              @error="imageBroken = true"
            >
          </button>
          <p class="text-xs text-muted-foreground mb-0 mt-1">
            点击图片查看大图
          </p>
        </div>
        <p v-else class="text-sm text-destructive mb-0 mt-2">
          图片加载失败，请稍后重试
        </p>
      </div>

      <p class="text-xs text-muted-foreground m-0">
        更新于 {{ updatedAtText }}
      </p>
    </div>

    <template #footer>
      <div class="flex w-full items-center justify-end">
        <FaButton variant="outline" @click="localOpen = false">
          关闭
        </FaButton>
      </div>
    </template>
  </QsGenericModal>
</template>
