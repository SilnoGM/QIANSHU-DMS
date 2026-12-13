<script setup lang="ts">
import type { TechnicianDto } from '@/api/generated/types.gen'
import { computed, inject, onBeforeUnmount, ref, watch } from 'vue'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import { regionSelectorProviderKey } from '@/components/business/QsRegionSelector/provider'

defineOptions({ name: 'HomeTechnicianListModal' })

const props = defineProps<{
  modelValue: boolean
  title: string
  items: TechnicianDto[]
}>()

const emit = defineEmits<{
  'update:modelValue': [value: boolean]
  'detail': [item: TechnicianDto]
}>()

const regionProvider = inject(regionSelectorProviderKey, null)

// Reka Select 不允许空字符串作为选项值，用哨兵值表示「全部」。
const FILTER_ALL = '__ALL__'
const keyword = ref('')
const areaFilter = ref(FILTER_ALL)
const cityOptions = ref<{ label: string, value: string }[]>([
  { label: '全部地区', value: FILTER_ALL },
])
const regionLoading = ref(false)
const regionError = ref<string | null>(null)
let regionController: AbortController | null = null

const selectedCityName = computed(() =>
  cityOptions.value.find(option => option.value === areaFilter.value)?.label ?? '',
)

const filteredItems = computed(() => {
  const query = keyword.value.trim().toLowerCase()
  return props.items.filter((item) => {
    if (areaFilter.value !== FILTER_ALL) {
      const matchesCityId = item.areaCityId === areaFilter.value
      // 历史记录可能没有结构化地区 ID，用城市名兜底匹配。
      const matchesLegacyName = item.areaCityId === null
        && selectedCityName.value !== ''
        && cityLabel(item) === selectedCityName.value
      if (!matchesCityId && !matchesLegacyName) {
        return false
      }
    }
    if (query === '') {
      return true
    }
    return [
      item.name,
      item.area,
      item.address ?? '',
      item.phone,
      item.lineId ?? '',
      ...item.specialties,
    ].some(value => value.toLowerCase().includes(query))
  })
})

// 标签只显示三级地区中的城市，避免与分区标题重复。
function cityLabel(item: TechnicianDto): string {
  const parts = item.area.trim().split(/\s+/)
  return parts.at(-1) ?? item.area
}

function addressText(item: TechnicianDto): string {
  return [item.area, item.address].filter(Boolean).join(' ')
}

/**
 * 筛选选项取地区主数据中台湾的第三级城市，而不是当前名录里出现过的 area 文本。
 * 这样某个城市暂时没有师傅时仍可被筛选，且与地区管理页保持同一数据源。
 */
async function loadTaiwanCities(): Promise<void> {
  regionController?.abort()
  if (regionProvider === null) {
    regionError.value = '地区数据不可用'
    return
  }
  const controller = new AbortController()
  regionController = controller
  regionLoading.value = true
  regionError.value = null
  try {
    const countries = await regionProvider.listChildren({
      parentId: null,
      signal: controller.signal,
    })
    const country = countries.find(node => node.code === 'TW' || node.name === '中国台湾')
    if (!country) {
      throw new Error('TW country is unavailable')
    }
    const provinces = await regionProvider.listChildren({
      parentId: country.id,
      signal: controller.signal,
    })
    const province = provinces.find(node => node.code === 'TW-TAIWAN' || node.name === '台湾')
    if (!province) {
      throw new Error('TW province is unavailable')
    }
    const cities = await regionProvider.listChildren({
      parentId: province.id,
      signal: controller.signal,
    })
    if (controller.signal.aborted) {
      return
    }
    cityOptions.value = [
      { label: '全部地区', value: FILTER_ALL },
      ...cities
        .filter(city => city.level === 'CITY')
        .map(city => ({ label: city.name, value: city.id }))
        .sort((left, right) => left.label.localeCompare(right.label, 'zh-Hans-CN')),
    ]
  }
  catch {
    if (!controller.signal.aborted) {
      regionError.value = '地区加载失败，请重试'
    }
  }
  finally {
    if (regionController === controller) {
      regionController = null
      regionLoading.value = false
    }
  }
}

watch(() => props.modelValue, (open) => {
  if (open) {
    keyword.value = ''
    areaFilter.value = FILTER_ALL
    void loadTaiwanCities()
  }
  else {
    regionController?.abort()
  }
}, { immediate: true })

onBeforeUnmount(() => {
  regionController?.abort()
})
</script>

<template>
  <QsGenericModal
    :model-value="props.modelValue"
    :title="`${props.title} · 查看全部`"
    :description="`共 ${props.items.length} 位，可按关键字或地区筛选。`"
    size="lg"
    @update:model-value="emit('update:modelValue', $event)"
  >
    <div class="flex flex-col gap-3">
      <div class="flex flex-col gap-2 sm:flex-row">
        <FaInput
          v-model="keyword"
          maxlength="80"
          class="flex-1"
          placeholder="搜索姓名、地区、地址、电话或专长"
          aria-label="搜索师傅"
        />
        <FaSelect
          v-model="areaFilter"
          :options="cityOptions"
          :disabled="regionLoading"
          class="w-full sm:shrink-0 sm:w-44"
          aria-label="按地区筛选"
        />
      </div>

      <p v-if="regionError" class="text-xs text-destructive m-0">
        {{ regionError }}
        <button type="button" class="text-primary underline" @click="loadTaiwanCities">
          重试
        </button>
      </p>

      <p class="text-xs text-muted-foreground m-0">
        筛选结果 {{ filteredItems.length }} 位
      </p>

      <div v-if="filteredItems.length === 0" class="text-sm text-muted-foreground py-10 text-center">
        {{ props.items.length === 0 ? '还没有登记师傅' : '没有符合筛选条件的师傅' }}
      </div>

      <div
        v-else
        class="pe-1 gap-2 grid max-h-[54vh] overflow-y-auto"
        :class="filteredItems.length === 1 ? 'grid-cols-1' : 'grid-cols-1 sm:grid-cols-2'"
      >
        <article
          v-for="item in filteredItems"
          :key="item.id"
          class="group px-3 py-2.5 pe-8 border border-border/70 rounded-lg cursor-pointer transition-colors relative focus-visible:outline-2 focus-visible:outline-ring focus-visible:outline-offset-1 hover:border-primary/35 hover:bg-muted/20"
          role="button"
          tabindex="0"
          :aria-label="`查看 ${item.name} 的详情`"
          @click="emit('detail', item)"
          @keydown.enter="emit('detail', item)"
          @keydown.space.prevent="emit('detail', item)"
        >
          <div class="min-w-0">
            <div class="flex flex-wrap gap-2 items-center">
              <span v-if="item.isStarred" class="text-sm leading-none" title="星标师傅">🌟</span>
              <span class="text-sm font-semibold">{{ item.name }}</span>
              <span class="text-xs text-primary font-medium px-2 py-0.5 rounded-md bg-primary/10 inline-flex gap-1 items-center">
                <FaIcon name="i-lucide:map-pin" class="size-3" aria-hidden="true" />
                {{ cityLabel(item) }}
              </span>
            </div>
            <p class="text-xs text-muted-foreground mb-0 mt-1.5 flex gap-1.5 items-start">
              <FaIcon name="i-lucide:map-pin" class="mt-0.5 shrink-0 size-3" aria-hidden="true" />
              <span class="break-words">{{ addressText(item) }}</span>
            </p>
            <div v-if="item.specialties.length > 0" class="mt-2 flex flex-wrap gap-1">
              <span
                v-for="specialty in item.specialties"
                :key="specialty"
                class="text-xs text-primary px-2 py-0.5 rounded-full bg-primary/10"
              >
                {{ specialty }}
              </span>
            </div>
          </div>
          <FaIcon
            name="i-lucide:chevron-right"
            class="text-muted-foreground/50 size-4 transition-colors inset-e-2 top-1/2 absolute group-hover:text-primary -translate-y-1/2"
            aria-hidden="true"
          />
        </article>
      </div>
    </div>
  </QsGenericModal>
</template>
