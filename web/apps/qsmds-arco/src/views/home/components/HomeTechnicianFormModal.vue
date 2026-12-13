<script setup lang="ts">
import type { TechnicianDto } from '@/api/generated/types.gen'
import type {
  RegionSelectorChange,
  RegionSelectorValue,
} from '@/components/business/QsRegionSelector/types'
import { computed, inject, onBeforeUnmount, ref, watch } from 'vue'
import { getApiClientFailureMessage } from '@/api/errors'
import techniciansApi from '@/api/modules/technicians'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import QsRegionSelector from '@/components/business/QsRegionSelector/index.vue'
import { regionSelectorProviderKey } from '@/components/business/QsRegionSelector/provider'
import HomeTechnicianImageUpload from './HomeTechnicianImageUpload.vue'

defineOptions({ name: 'HomeTechnicianFormModal' })

const props = defineProps<{
  modelValue: boolean
  kind: TechnicianDto['kind']
  record: TechnicianDto | null
}>()

const emit = defineEmits<{
  'update:modelValue': [value: boolean]
  'saved': [item: TechnicianDto]
}>()

const toast = useQsToast()
const regionProvider = inject(regionSelectorProviderKey, null)

const localOpen = ref(props.modelValue)
const submitting = ref(false)
const regionLoading = ref(false)
const error = ref<string | null>(null)
const name = ref('')
const area = ref('')
const address = ref('')
const phone = ref('')
const lineId = ref('')
const specialties = ref('')
const isStarred = ref(false)
const imageFile = ref<File | null>(null)
const existingImageUrl = ref<string | null>(null)
const imageRemoved = ref(false)
const region = ref<RegionSelectorValue>({
  countryRegionId: null,
  provinceStateId: null,
  cityId: null,
})
let regionController: AbortController | null = null
let imageController: AbortController | null = null

const title = computed(() => {
  const kindLabel = props.kind === 'REPAIR' ? '维修师傅' : '堆高机师傅'
  return props.record === null ? `新增${kindLabel}` : `编辑${kindLabel}`
})

watch(() => props.modelValue, (open) => {
  localOpen.value = open
  if (!open) {
    regionController?.abort()
    imageController?.abort()
    clearExistingImage()
    return
  }
  error.value = null
  name.value = props.record?.name ?? ''
  area.value = props.record?.area ?? ''
  address.value = props.record?.address ?? ''
  phone.value = props.record?.phone ?? ''
  lineId.value = props.record?.lineId ?? ''
  specialties.value = props.record?.specialties.join(', ') ?? ''
  isStarred.value = props.record?.isStarred ?? false
  imageFile.value = null
  imageRemoved.value = false
  clearExistingImage()
  if (props.record?.profileImageMediaAssetId) {
    void loadExistingImage(props.record.id)
  }
  region.value = props.record?.areaCountryRegionId
    && props.record.areaProvinceStateId
    && props.record.areaCityId
    ? {
        countryRegionId: props.record.areaCountryRegionId,
        provinceStateId: props.record.areaProvinceStateId,
        cityId: props.record.areaCityId,
      }
    : {
        countryRegionId: null,
        provinceStateId: null,
        cityId: null,
      }
  if (region.value.countryRegionId === null) {
    void ensureTaiwanRegion()
  }
})

watch(localOpen, open => emit('update:modelValue', open))

/**
 * 师傅名录只服务台湾地区：固定国家/地区与中国台湾省，表单隐藏国家下拉，
 * 用户只需选择城市。地区数据从应用级 Provider 读取，复用其缓存与取消语义。
 */
async function ensureTaiwanRegion(): Promise<void> {
  if (regionProvider === null) {
    error.value = '地区组件未初始化，请刷新页面后重试'
    return
  }
  regionController?.abort()
  const current = new AbortController()
  regionController = current
  regionLoading.value = true
  try {
    const countries = await regionProvider.listChildren({
      parentId: null,
      signal: current.signal,
    })
    const country = countries.find(node => node.code === 'TW' || node.name === '中国台湾')
    if (!country) {
      throw new Error('TW country is unavailable')
    }
    const provinces = await regionProvider.listChildren({
      parentId: country.id,
      signal: current.signal,
    })
    const province = provinces.find(node => node.code === 'TW-TAIWAN' || node.name === '台湾')
    if (!province) {
      throw new Error('TW province is unavailable')
    }
    if (current.signal.aborted) {
      return
    }
    region.value = {
      countryRegionId: country.id,
      provinceStateId: province.id,
      cityId: null,
    }
  }
  catch {
    if (!current.signal.aborted) {
      error.value = '地区加载失败，请重试'
    }
  }
  finally {
    if (regionController === current) {
      regionController = null
      regionLoading.value = false
    }
  }
}

function clearExistingImage(): void {
  if (existingImageUrl.value !== null) {
    URL.revokeObjectURL(existingImageUrl.value)
    existingImageUrl.value = null
  }
}

/** 编辑时按需读取已有图片；读取失败不阻塞其它字段保存。 */
async function loadExistingImage(technicianId: string): Promise<void> {
  imageController?.abort()
  const controller = new AbortController()
  imageController = controller
  try {
    const response = await techniciansApi.imageContentBlob(technicianId, controller.signal)
    if (controller.signal.aborted) {
      return
    }
    clearExistingImage()
    existingImageUrl.value = URL.createObjectURL(response.data)
  }
  catch {
    // 图片读取失败时保持空预览，用户仍可重新上传或保存其它修改。
  }
  finally {
    if (imageController === controller) {
      imageController = null
    }
  }
}

function handleImageRemove(kind: 'existing' | 'file'): void {
  imageFile.value = null
  if (kind === 'file') {
    return
  }
  if (props.record?.profileImageMediaAssetId) {
    imageRemoved.value = true
  }
  clearExistingImage()
}

function handleRegionChange(change: RegionSelectorChange): void {
  if (!change.complete) {
    area.value = ''
    return
  }
  // 显示从省/州开始，不拼接国家/地区「中国台湾」。
  area.value = `${change.path[1].name} ${change.path[2].name}`
}

function splitSpecialties(value: string): string[] {
  return value
    .split(/[,，]/u)
    .map(item => item.trim())
    .filter(Boolean)
    .slice(0, 6)
}

async function submit(): Promise<void> {
  if (submitting.value) {
    return
  }
  const countryRegionId = region.value.countryRegionId
  const provinceStateId = region.value.provinceStateId
  const cityId = region.value.cityId
  if (!countryRegionId || !provinceStateId || !cityId) {
    error.value = '请选择所在区域的城市'
    return
  }
  const payload = {
    name: name.value.trim(),
    area: area.value.trim(),
    areaCountryRegionId: countryRegionId,
    areaProvinceStateId: provinceStateId,
    areaCityId: cityId,
    address: address.value.trim() === '' ? null : address.value.trim(),
    phone: phone.value.trim(),
    lineId: lineId.value.trim() === '' ? null : lineId.value.trim(),
    specialties: splitSpecialties(specialties.value),
    isStarred: isStarred.value,
  }
  if (payload.name === '' || payload.area === '' || payload.phone === '') {
    error.value = '姓名、所在区域与电话为必填项'
    return
  }

  submitting.value = true
  error.value = null
  const controller = new AbortController()
  try {
    let profileImageMediaAssetId: string | null | undefined
    if (imageFile.value !== null) {
      const uploaded = await techniciansApi.uploadImage(imageFile.value, controller.signal)
      profileImageMediaAssetId = uploaded.data.mediaAssetId
    }
    else if (imageRemoved.value) {
      profileImageMediaAssetId = null
    }
    const body = profileImageMediaAssetId === undefined
      ? payload
      : { ...payload, profileImageMediaAssetId }
    const response = props.record === null
      ? await techniciansApi.create({ kind: props.kind, ...body }, controller.signal)
      : await techniciansApi.update(props.record.id, body, controller.signal)
    submitting.value = false
    localOpen.value = false
    emit('saved', response.data)
    toast.success(props.record === null ? '已新增师傅资料' : '师傅资料已更新')
  }
  catch (failure) {
    error.value = getApiClientFailureMessage(failure, '保存师傅资料失败')
  }
  finally {
    submitting.value = false
  }
}

onBeforeUnmount(() => {
  regionController?.abort()
  imageController?.abort()
  clearExistingImage()
})
</script>

<template>
  <QsGenericModal
    v-model="localOpen"
    :title="title"
    size="md"
    :submitting="submitting"
  >
    <div class="flex flex-col gap-3">
      <div v-if="error" class="text-sm text-destructive px-3 py-2 rounded-lg bg-destructive/5">
        {{ error }}
      </div>

      <div class="gap-3 grid sm:grid-cols-2">
        <label class="flex flex-col gap-1.5">
          <span class="qs-type-form-label">姓名 <span class="text-destructive">*</span></span>
          <FaInput v-model="name" class="w-full" maxlength="20" placeholder="例如：陈志明" :disabled="submitting" />
        </label>
        <label class="flex flex-col gap-1.5">
          <span class="qs-type-form-label">电话 <span class="text-destructive">*</span></span>
          <FaInput v-model="phone" class="w-full" maxlength="24" placeholder="例如：0900-000-000" :disabled="submitting" />
        </label>
      </div>

      <div class="flex flex-col gap-1.5">
        <span class="qs-type-form-label">
          所在区域 <span class="text-destructive">*</span>
        </span>
        <div class="home-region-selector">
          <QsRegionSelector
            v-model="region"
            name="technicianAreaCityId"
            required
            :clearable="false"
            :disabled="submitting || regionLoading"
            @change="handleRegionChange"
          />
        </div>
      </div>

      <label class="flex flex-col gap-1.5">
        <span class="qs-type-form-label">详细地址</span>
        <FaInput
          v-model="address"
          class="w-full"
          maxlength="200"
          placeholder="街道、门牌号等详细地址（选填）"
          :disabled="submitting"
        />
      </label>

      <div class="gap-3 grid sm:grid-cols-2">
        <label class="flex flex-col gap-1.5">
          <span class="qs-type-form-label">LINE ID</span>
          <FaInput v-model="lineId" class="w-full" maxlength="40" placeholder="选填" :disabled="submitting" />
        </label>
        <label class="flex flex-col gap-1.5">
          <span class="qs-type-form-label">擅长机型 / 专长</span>
          <FaInput
            v-model="specialties"
            class="w-full"
            maxlength="200"
            placeholder="用逗号分隔，例如：堆高机, 电动叉车"
            :disabled="submitting"
          />
        </label>
      </div>

      <div class="flex flex-col gap-1.5">
        <span class="qs-type-form-label">名片 / GoogleMap 截图</span>
        <HomeTechnicianImageUpload
          v-model="imageFile"
          :existing-url="existingImageUrl"
          :disabled="submitting"
          @remove="handleImageRemove"
        />
      </div>

      <p class="qs-type-form-help m-0">
        管理员可维护全部记录；运营仅可修改或删除本人新增的记录。
      </p>
    </div>

    <template #footer>
      <div class="flex flex-wrap gap-3 w-full items-center justify-between">
        <label class="flex gap-2 cursor-pointer items-center" title="开启后姓名前显示 🌟">
          <FaSwitch v-model="isStarred" :disabled="submitting" aria-label="星标师傅" />
          <span class="text-sm">星标师傅</span>
          <span class="text-xs text-muted-foreground">姓名前显示 🌟</span>
        </label>
        <div class="flex gap-2 items-center">
          <FaButton type="button" variant="outline" :disabled="submitting" @click="localOpen = false">
            取消
          </FaButton>
          <FaButton type="button" :loading="submitting" @click="submit">
            保存
          </FaButton>
        </div>
      </div>
    </template>
  </QsGenericModal>
</template>

<style scoped>
/* 师傅名录只服务台湾：隐藏国家/地区级，省/州固定为中国台湾下的「台湾」。 */
.home-region-selector :deep([data-region-level="COUNTRY_REGION"]) {
  display: none;
}

.home-region-selector :deep(.qs-region-selector > .grid) {
  grid-template-columns: repeat(2, minmax(0, 1fr));
}

@media (width <= 640px) {
  .home-region-selector :deep(.qs-region-selector > .grid) {
    grid-template-columns: 1fr;
  }
}
</style>
