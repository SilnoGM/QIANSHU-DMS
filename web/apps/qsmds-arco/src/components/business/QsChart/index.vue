<script setup lang="ts">
import type { EChartsType } from './echarts'
import type { QsChartProps } from './types'
import { buildChartTheme, resolveChartTheme } from './chart-theme'
import { init } from './echarts'
import { withChartOptionDefaults } from './option'

defineOptions({ name: 'QsChart' })

const props = withDefaults(defineProps<QsChartProps>(), {
  height: '320px',
  loading: false,
  empty: false,
  emptyText: '暂无数据',
  updateMode: 'merge',
  ariaLabel: '数据图表',
})

const emit = defineEmits<{ ready: [chart: EChartsType] }>()

const appSettingsStore = useAppSettingsStore()
const rootRef = useTemplateRef<HTMLDivElement>('rootRef')
const chartRef = useTemplateRef<HTMLDivElement>('chartRef')
const chart = shallowRef<EChartsType>()

let observer: ResizeObserver | undefined
let frame = 0

const rootStyle = computed(() => ({
  height: typeof props.height === 'number' ? `${props.height}px` : props.height,
}))

function currentScheme() {
  return appSettingsStore.currentColorScheme ?? 'light'
}

function createChart() {
  const element = chartRef.value
  if (!element || chart.value || element.clientWidth === 0 || element.clientHeight === 0) {
    return
  }

  chart.value = init(element, buildChartTheme(resolveChartTheme(currentScheme())), {
    renderer: 'canvas',
  })
  syncOption()
  syncStates()
  emit('ready', chart.value)
}

function syncOption() {
  chart.value?.setOption(withChartOptionDefaults(props.option), {
    notMerge: props.updateMode === 'replace',
  })
}

function syncStates() {
  const instance = chart.value
  if (!instance) {
    return
  }

  if (props.loading) {
    const theme = resolveChartTheme(currentScheme())
    instance.showLoading('default', {
      text: '',
      color: theme.primary,
      textColor: theme.mutedForeground,
      maskColor: 'transparent',
    })
    return
  }

  instance.hideLoading()
  if (props.empty) {
    instance.clear()
  }
}

function resize() {
  cancelAnimationFrame(frame)
  frame = requestAnimationFrame(() => chart.value?.resize())
}

onMounted(() => {
  createChart()

  if (!rootRef.value) {
    return
  }

  observer = new ResizeObserver((entries) => {
    const rect = entries[0]?.contentRect
    if (!rect || rect.width === 0 || rect.height === 0) {
      return
    }

    if (chart.value) {
      resize()
      return
    }
    createChart()
  })
  observer.observe(rootRef.value)
})

watch(() => props.option, syncOption, { deep: true })
watch(() => [props.loading, props.empty], () => {
  syncStates()
  if (!props.loading && !props.empty) {
    syncOption()
  }
})

/**
 * ECharts 主题只能在 init 时绑定，明暗切换必须销毁重建；
 * 重建后重新触发 ready，业务侧需在该事件里重新绑定实例事件。
 */
watch(() => appSettingsStore.currentColorScheme, () => {
  chart.value?.dispose()
  chart.value = undefined
  createChart()
})

// 当前布局未启用 KeepAlive；保留激活时重算尺寸的成本极低，防止后续开启缓存后图表尺寸失真。
onActivated(() => resize())

onBeforeUnmount(() => {
  cancelAnimationFrame(frame)
  observer?.disconnect()
  chart.value?.dispose()
})

defineExpose({
  getInstance: () => chart.value,
  resize,
})
</script>

<template>
  <div
    ref="rootRef"
    class="min-w-0 w-full relative"
    :style="rootStyle"
    role="img"
    :aria-label="ariaLabel"
  >
    <div ref="chartRef" class="h-full w-full" />
    <div
      v-if="empty && !loading"
      class="text-sm text-muted-foreground flex items-center inset-0 justify-center absolute"
    >
      {{ emptyText }}
    </div>
  </div>
</template>
