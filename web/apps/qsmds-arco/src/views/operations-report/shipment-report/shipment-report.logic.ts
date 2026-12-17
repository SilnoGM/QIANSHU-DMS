import type { QsChartOption } from '../../../components/business/QsChart/echarts'
import type { ReportGranularity, ReportPresetKey } from '../shared/report-range'
import {
  addDateDays,
  defaultGranularityForPreset,
  formatBucketAxisLabel,
  formatBucketRangeLabel,
  REPORT_AXIS_GRID,
  resolvePresetRange,
  resolveShanghaiTodayKey,
} from '../shared/report-range'

export type ShipmentReportGranularity = ReportGranularity
export type ShipmentReportPresetKey = ReportPresetKey
export type ShipmentReportPurchaseType = 'SALES_LINKED' | 'STOCK'
export type ShipmentReportCountMetric = 'shipmentCount' | 'quantity'
export type ShipmentReportContainerMetric
  = | 'containerBatchCount'
    | 'packageCount'
    | 'grossWeightKg'
    | 'volumeCai'
    | 'chargeableVolumeCai'
export type ShipmentReportTimelinessMetric = 'avg' | 'p50' | 'p90'
export type ShipmentReportStage
  = | 'SHIPPED'
    | 'WAREHOUSE_RECEIVED'
    | 'CONTAINER_LOADED'
    | 'SEA_EXPRESS_DISPATCHED'
    | 'DELIVERED'
    | 'STORED'
export type ShipmentReportChannel = 'CONTAINER' | 'SEA_EXPRESS_SLH' | 'SEA_EXPRESS_YOUJI'

export const SHIPMENT_REPORT_COUNT_METRICS = [
  'shipmentCount',
  'quantity',
] as const satisfies readonly ShipmentReportCountMetric[]
export const SHIPMENT_REPORT_CONTAINER_METRICS = [
  'containerBatchCount',
  'packageCount',
  'grossWeightKg',
  'volumeCai',
  'chargeableVolumeCai',
] as const satisfies readonly ShipmentReportContainerMetric[]
export const SHIPMENT_REPORT_TIMELINESS_METRICS = [
  'avg',
  'p50',
  'p90',
] as const satisfies readonly ShipmentReportTimelinessMetric[]
export const SHIPMENT_REPORT_PURCHASE_TYPES = [
  'SALES_LINKED',
  'STOCK',
] as const satisfies readonly ShipmentReportPurchaseType[]
export const SHIPMENT_REPORT_DEFAULT_METRICS = {
  trend: 'shipmentCount',
  stage: 'shipmentCount',
  warehouse: 'shipmentCount',
  channel: 'shipmentCount',
  issuer: 'shipmentCount',
  containerVolume: 'chargeableVolumeCai',
  storage: 'shipmentCount',
  storageTrend: 'shipmentCount',
  timeliness: 'avg',
} as const satisfies Record<string, string>
export const ALL_ISSUERS = '__ALL__'
export const ALL_PURCHASE_TYPES = '__ALL__'

export {
  addDateDays,
  defaultGranularityForPreset,
  formatBucketAxisLabel,
  formatBucketRangeLabel,
  resolvePresetRange,
  resolveShanghaiTodayKey,
}

export interface ShipmentReportTrendPoint {
  readonly bucketStart: string
  readonly bucketEnd: string
  readonly shippedCount: number
  readonly shippedQuantity: number
  readonly receivedCount: number
  readonly receivedQuantity: number
  readonly containerLoadedCount: number
  readonly containerLoadedQuantity: number
  readonly seaExpressCount: number
  readonly seaExpressQuantity: number
  readonly deliveredCount: number
  readonly deliveredQuantity: number
}

export interface ShipmentReportContainerVolumePoint {
  readonly bucketStart: string
  readonly bucketEnd: string
  readonly containerBatchCount: number
  readonly packageCount: number
  readonly grossWeightKg: string | null
  readonly volumeCai: string | null
  readonly chargeableVolumeCai: string | null
}

export interface ShipmentReportTimelinessPoint {
  readonly bucketStart: string
  readonly bucketEnd: string
  readonly shipToReceiveAvgDays: string | null
  readonly shipToReceiveP50Days: string | null
  readonly shipToReceiveP90Days: string | null
  readonly shipToReceiveSampleCount: number
  readonly receiveToDepartAvgDays: string | null
  readonly receiveToDepartP50Days: string | null
  readonly receiveToDepartP90Days: string | null
  readonly receiveToDepartSampleCount: number
  readonly departToDeliverAvgDays: string | null
  readonly departToDeliverP50Days: string | null
  readonly departToDeliverP90Days: string | null
  readonly departToDeliverSampleCount: number
}

export interface ShipmentReportStorageTrendPoint {
  readonly bucketStart: string
  readonly bucketEnd: string
  readonly releasedShipmentCount: number
  readonly releasedQuantity: number
  readonly claimedShipmentCount: number
  readonly claimedQuantity: number
}

export interface ShipmentReportQueryState {
  readonly dateFrom: string
  readonly dateTo: string
  readonly granularity: ShipmentReportGranularity
  readonly purchaseType?: string | null
  readonly issuerUserId?: string | null
}

export interface ShipmentReportQuery {
  readonly dateFrom: string
  readonly dateTo: string
  readonly granularity: ShipmentReportGranularity
  readonly purchaseType?: ShipmentReportPurchaseType
  readonly issuerUserId?: string
}

export interface ShipmentReportSelectOption {
  readonly label: string
  readonly value: string
}

export interface RankingOptionItem {
  readonly label: string
  readonly value: number
  readonly tooltip: string
}

export interface HorizontalRankingOptionInput {
  readonly items: readonly RankingOptionItem[]
  readonly seriesName: string
}

export function buildShipmentReportQuery(state: ShipmentReportQueryState): ShipmentReportQuery {
  const issuerUserId = state.issuerUserId?.trim()
  const purchaseType = state.purchaseType?.trim()
  return {
    dateFrom: state.dateFrom,
    dateTo: state.dateTo,
    granularity: state.granularity,
    ...(issuerUserId === undefined || issuerUserId === '' || issuerUserId === ALL_ISSUERS
      ? {}
      : { issuerUserId }),
    ...(purchaseType === undefined || purchaseType === '' || purchaseType === ALL_PURCHASE_TYPES
      ? {}
      : { purchaseType: purchaseType as ShipmentReportPurchaseType }),
  }
}

export function resolveIssuerFilterValue(
  selectedValue: string,
  canSelectIssuer: boolean,
): string | undefined {
  if (!canSelectIssuer || selectedValue === '' || selectedValue === ALL_ISSUERS) {
    return undefined
  }
  return selectedValue
}

export function resolvePurchaseTypeFilterValue(
  selectedValue: string,
): ShipmentReportPurchaseType | undefined {
  if (selectedValue === '' || selectedValue === ALL_PURCHASE_TYPES) {
    return undefined
  }
  return SHIPMENT_REPORT_PURCHASE_TYPES.includes(selectedValue as ShipmentReportPurchaseType)
    ? selectedValue as ShipmentReportPurchaseType
    : undefined
}

export function buildIssuerSelectOptions(
  items: readonly { userId: string, displayName: string, status: 'ACTIVE' | 'DISABLED' }[],
): ShipmentReportSelectOption[] {
  return [
    { label: '全部运营', value: ALL_ISSUERS },
    ...items.map(item => ({
      label: item.status === 'DISABLED' ? `${item.displayName}（已禁用）` : item.displayName,
      value: item.userId,
    })),
  ]
}

export function buildPurchaseTypeSelectOptions(
  includeStock: boolean,
): ShipmentReportSelectOption[] {
  return [
    { label: '全部采购类型', value: ALL_PURCHASE_TYPES },
    { label: '销售关联采购', value: 'SALES_LINKED' },
    ...(includeStock ? [{ label: '备货采购', value: 'STOCK' }] : []),
  ]
}

export function sortShipmentRankingByMetric<
  T extends { shipmentCount: number, quantity: number },
>(
  items: readonly T[],
  metric: ShipmentReportCountMetric,
  limit: number = 10,
): T[] {
  const byCount = (left: T, right: T): number =>
    right.shipmentCount - left.shipmentCount
    || right.quantity - left.quantity
  const byQuantity = (left: T, right: T): number =>
    right.quantity - left.quantity
    || right.shipmentCount - left.shipmentCount
  return [...items].sort(metric === 'quantity' ? byQuantity : byCount).slice(0, limit)
}

export function formatShipmentCount(value: number): string {
  return value.toLocaleString('zh-CN')
}

export function formatShipmentDays(value: string | null | undefined): string {
  if (value === null || value === undefined || value.trim() === '') {
    return '—'
  }
  return `${value} 天`
}

export function formatShipmentRate(numerator: number, denominator: number): string {
  if (denominator <= 0) {
    return '—'
  }
  return `${((numerator / denominator) * 100).toFixed(1)}%`
}

export function formatContainerMetricValue(
  metric: ShipmentReportContainerMetric,
  raw: number | string | null | undefined,
): string {
  if (raw === null || raw === undefined || raw === '') {
    return '—'
  }
  const value = Number(raw)
  if (!Number.isFinite(value)) {
    return '—'
  }
  if (metric === 'containerBatchCount') {
    return `${value.toLocaleString('zh-CN')} 柜`
  }
  if (metric === 'packageCount') {
    return `${value.toLocaleString('zh-CN')} 件`
  }
  // 毛重接口保持 kg 原始合计，页面统一按吨展示并保留两位小数。
  const displayValue = metric === 'grossWeightKg' ? value / 1000 : value
  const formatted = displayValue.toLocaleString('zh-CN', {
    minimumFractionDigits: 2,
    maximumFractionDigits: 2,
  })
  return metric === 'grossWeightKg' ? `${formatted} 吨` : `${formatted} 材`
}

function formatAxisCompact(value: number): string {
  if (!Number.isFinite(value)) {
    return ''
  }
  if (Math.abs(value) >= 10_000) {
    return `${(value / 10_000).toLocaleString('zh-CN', { maximumFractionDigits: 1 })}万`
  }
  return value.toLocaleString('zh-CN', { maximumFractionDigits: 0 })
}

function readTooltipDataIndex(params: unknown): number {
  const first = Array.isArray(params) ? params[0] : params
  if (typeof first !== 'object' || first === null || !('dataIndex' in first)) {
    return -1
  }
  const dataIndex = (first as { dataIndex?: unknown }).dataIndex
  return typeof dataIndex === 'number' ? dataIndex : -1
}

const FLOW_SERIES_DEFINITIONS = [
  { key: 'shipped', label: '发货' },
  { key: 'received', label: '到仓' },
  { key: 'containerLoaded', label: '装柜' },
  { key: 'seaExpress', label: '海快' },
  { key: 'delivered', label: '签收' },
] as const

type FlowSeriesKey = (typeof FLOW_SERIES_DEFINITIONS)[number]['key']

function flowCountField(key: FlowSeriesKey): keyof ShipmentReportTrendPoint {
  const mapping = {
    shipped: 'shippedCount',
    received: 'receivedCount',
    containerLoaded: 'containerLoadedCount',
    seaExpress: 'seaExpressCount',
    delivered: 'deliveredCount',
  } as const satisfies Record<FlowSeriesKey, keyof ShipmentReportTrendPoint>
  return mapping[key]
}

function flowQuantityField(key: FlowSeriesKey): keyof ShipmentReportTrendPoint {
  const mapping = {
    shipped: 'shippedQuantity',
    received: 'receivedQuantity',
    containerLoaded: 'containerLoadedQuantity',
    seaExpress: 'seaExpressQuantity',
    delivered: 'deliveredQuantity',
  } as const satisfies Record<FlowSeriesKey, keyof ShipmentReportTrendPoint>
  return mapping[key]
}

export function buildShipmentFlowTrendOption(
  points: readonly ShipmentReportTrendPoint[],
  granularity: ShipmentReportGranularity,
  metric: ShipmentReportCountMetric,
): QsChartOption {
  const unit = metric === 'quantity' ? '件' : '票'
  return {
    tooltip: {
      trigger: 'axis',
      formatter: (params: unknown) => {
        const point = points[readTooltipDataIndex(params)]
        if (point === undefined) {
          return ''
        }
        return [
          formatBucketRangeLabel(point, granularity),
          ...FLOW_SERIES_DEFINITIONS.map((definition) => {
            const field = metric === 'quantity'
              ? flowQuantityField(definition.key)
              : flowCountField(definition.key)
            const value = point[field]
            return `${definition.label}：${typeof value === 'number' ? value.toLocaleString('zh-CN') : value} ${unit}`
          }),
        ].join('<br/>')
      },
    },
    legend: {
      show: true,
      top: 0,
      icon: 'roundRect',
      itemWidth: 10,
      itemHeight: 10,
      itemGap: 18,
      data: FLOW_SERIES_DEFINITIONS.map(definition => definition.label),
    },
    grid: {
      ...REPORT_AXIS_GRID,
      top: 32,
    },
    xAxis: {
      type: 'category',
      data: points.map(point => formatBucketAxisLabel(point.bucketStart, granularity)),
      axisLabel: { hideOverlap: true },
    },
    yAxis: {
      type: 'value',
      min: 0,
      minInterval: 1,
      splitNumber: 3,
      axisLabel: {
        formatter: (value: number) => formatAxisCompact(value),
      },
    },
    series: FLOW_SERIES_DEFINITIONS.map((definition) => {
      const field = metric === 'quantity'
        ? flowQuantityField(definition.key)
        : flowCountField(definition.key)
      return {
        name: definition.label,
        type: 'line' as const,
        data: points.map(point => point[field]),
        symbol: 'circle',
        symbolSize: 5,
        showSymbol: points.length <= 31,
        lineStyle: { width: 2 },
        emphasis: { focus: 'series' as const },
      }
    }),
  }
}

export function buildHorizontalRankingOption(
  input: HorizontalRankingOptionInput,
): QsChartOption {
  return {
    tooltip: {
      trigger: 'axis',
      formatter: (params: unknown) => {
        const item = input.items[readTooltipDataIndex(params)]
        if (item === undefined) {
          return ''
        }
        return `${item.label}<br/>${item.tooltip}`
      },
    },
    grid: {
      left: 8,
      right: 24,
      top: 12,
      bottom: 8,
      outerBoundsMode: 'same',
      outerBoundsContain: 'axisLabel',
    },
    xAxis: {
      type: 'value',
      min: 0,
      splitNumber: 3,
      axisLabel: {
        hideOverlap: true,
        formatter: (value: number) => String(value),
      },
    },
    yAxis: {
      type: 'category',
      inverse: true,
      data: input.items.map(item => item.label),
      axisLabel: {
        width: 140,
        overflow: 'truncate',
      },
    },
    series: [{
      name: input.seriesName,
      type: 'bar',
      data: input.items.map(item => item.value),
      barMaxWidth: 16,
      itemStyle: { borderRadius: [0, 5, 5, 0] },
    }],
  }
}

const CONTAINER_METRIC_DEFINITIONS = [
  { key: 'containerBatchCount', label: '货柜数量', metric: 'containerBatchCount' },
  { key: 'packageCount', label: '包装件数', metric: 'packageCount' },
  { key: 'grossWeightKg', label: '毛重', metric: 'grossWeightKg' },
  { key: 'volumeCai', label: '装柜材积', metric: 'volumeCai' },
  { key: 'chargeableVolumeCai', label: '计费材积', metric: 'chargeableVolumeCai' },
] as const satisfies readonly {
  key: keyof ShipmentReportContainerVolumePoint
  label: string
  metric: ShipmentReportContainerMetric
}[]

function containerMetricField(metric: ShipmentReportContainerMetric): keyof ShipmentReportContainerVolumePoint {
  const definition = CONTAINER_METRIC_DEFINITIONS.find(item => item.metric === metric)
  return definition === undefined ? 'chargeableVolumeCai' : definition.key
}

function containerMetricLabel(metric: ShipmentReportContainerMetric): string {
  return CONTAINER_METRIC_DEFINITIONS.find(item => item.metric === metric)?.label ?? '计费材积'
}

function containerMetricNumber(value: number | string | null): number | null {
  if (value === null) {
    return null
  }
  const numeric = Number(value)
  return Number.isFinite(numeric) ? numeric : null
}

export function buildContainerVolumeTrendOption(
  points: readonly ShipmentReportContainerVolumePoint[],
  granularity: ShipmentReportGranularity,
  metric: ShipmentReportContainerMetric,
): QsChartOption {
  const field = containerMetricField(metric)
  const isCount = metric === 'containerBatchCount' || metric === 'packageCount'
  const data = points.map((point) => {
    const value = containerMetricNumber(point[field])
    if (value === null) {
      return null
    }
    return metric === 'grossWeightKg' ? value / 1000 : value
  })
  const series = isCount
    ? {
        name: containerMetricLabel(metric),
        type: 'bar' as const,
        data,
        barMaxWidth: 22,
        itemStyle: { borderRadius: [4, 4, 0, 0] },
      }
    : {
        name: containerMetricLabel(metric),
        type: 'line' as const,
        data,
        symbol: 'circle',
        symbolSize: 6,
        showSymbol: points.length <= 31,
        connectNulls: false,
        lineStyle: { width: 2.5 },
        areaStyle: { opacity: 0.1 },
        emphasis: { focus: 'series' as const },
      }
  return {
    tooltip: {
      trigger: 'axis',
      formatter: (params: unknown) => {
        const point = points[readTooltipDataIndex(params)]
        if (point === undefined) {
          return ''
        }
        return [
          formatBucketRangeLabel(point, granularity),
          ...CONTAINER_METRIC_DEFINITIONS.map(definition =>
            `${definition.label}：${formatContainerMetricValue(definition.metric, point[definition.key])}`),
        ].join('<br/>')
      },
    },
    grid: REPORT_AXIS_GRID,
    xAxis: {
      type: 'category',
      boundaryGap: isCount,
      data: points.map(point => formatBucketAxisLabel(point.bucketStart, granularity)),
      axisLabel: { hideOverlap: true },
    },
    yAxis: {
      type: 'value',
      min: 0,
      splitNumber: 3,
      axisLabel: {
        formatter: (value: number) => formatAxisCompact(value),
      },
    },
    series: [series],
  }
}

const TIMELINESS_STAGE_DEFINITIONS = [
  { key: 'shipToReceive', label: '发货→到仓' },
  { key: 'receiveToDepart', label: '到仓→装柜/海快' },
  { key: 'departToDeliver', label: '装柜/海快→签收' },
] as const

type TimelinessStageKey = (typeof TIMELINESS_STAGE_DEFINITIONS)[number]['key']

function timelinessField(
  key: TimelinessStageKey,
  suffix: 'AvgDays' | 'P50Days' | 'P90Days' | 'SampleCount',
): keyof ShipmentReportTimelinessPoint {
  return `${key}${suffix}` as keyof ShipmentReportTimelinessPoint
}

function timelinessMetricSuffix(metric: ShipmentReportTimelinessMetric): 'AvgDays' | 'P50Days' | 'P90Days' {
  if (metric === 'p50') {
    return 'P50Days'
  }
  return metric === 'p90' ? 'P90Days' : 'AvgDays'
}

export function buildTimelinessTrendOption(
  points: readonly ShipmentReportTimelinessPoint[],
  granularity: ShipmentReportGranularity,
  metric: ShipmentReportTimelinessMetric,
): QsChartOption {
  const suffix = timelinessMetricSuffix(metric)
  return {
    tooltip: {
      trigger: 'axis',
      formatter: (params: unknown) => {
        const point = points[readTooltipDataIndex(params)]
        if (point === undefined) {
          return ''
        }
        return [
          formatBucketRangeLabel(point, granularity),
          ...TIMELINESS_STAGE_DEFINITIONS.map((definition) => {
            const sampleCount = point[timelinessField(definition.key, 'SampleCount')] as number
            if (sampleCount <= 0) {
              return `${definition.label}：无样本`
            }
            const avgDays = point[timelinessField(definition.key, 'AvgDays')] as string | null
            const p50Days = point[timelinessField(definition.key, 'P50Days')] as string | null
            const p90Days = point[timelinessField(definition.key, 'P90Days')] as string | null
            return `${definition.label}：平均 ${formatShipmentDays(avgDays)} · P50 ${formatShipmentDays(p50Days)} · P90 ${formatShipmentDays(p90Days)} · 样本 ${sampleCount} 票`
          }),
        ].join('<br/>')
      },
    },
    legend: {
      show: true,
      top: 0,
      icon: 'roundRect',
      itemWidth: 10,
      itemHeight: 10,
      itemGap: 18,
      data: TIMELINESS_STAGE_DEFINITIONS.map(definition => definition.label),
    },
    grid: {
      ...REPORT_AXIS_GRID,
      top: 32,
    },
    xAxis: {
      type: 'category',
      data: points.map(point => formatBucketAxisLabel(point.bucketStart, granularity)),
      axisLabel: { hideOverlap: true },
    },
    yAxis: {
      type: 'value',
      min: 0,
      splitNumber: 3,
      axisLabel: {
        formatter: (value: number) => `${value} 天`,
      },
    },
    series: TIMELINESS_STAGE_DEFINITIONS.map(definition => ({
      name: definition.label,
      type: 'line' as const,
      data: points.map((point) => {
        const raw = point[timelinessField(definition.key, suffix)] as string | null
        return raw === null ? null : Number(raw)
      }),
      symbol: 'circle',
      symbolSize: 6,
      showSymbol: points.length <= 31,
      connectNulls: false,
      lineStyle: { width: 2.5 },
      emphasis: { focus: 'series' as const },
    })),
  }
}

export function buildStorageTrendOption(
  points: readonly ShipmentReportStorageTrendPoint[],
  granularity: ShipmentReportGranularity,
  metric: ShipmentReportCountMetric,
): QsChartOption {
  const unit = metric === 'quantity' ? '件' : '票'
  const series = [
    {
      name: '新增寄仓',
      type: 'bar' as const,
      data: points.map(point => metric === 'quantity' ? point.releasedQuantity : point.releasedShipmentCount),
      barMaxWidth: 18,
      itemStyle: { borderRadius: [4, 4, 0, 0] },
    },
    {
      name: '已认领出仓',
      type: 'bar' as const,
      data: points.map(point => metric === 'quantity' ? point.claimedQuantity : point.claimedShipmentCount),
      barMaxWidth: 18,
      itemStyle: { borderRadius: [4, 4, 0, 0] },
    },
  ]
  return {
    tooltip: {
      trigger: 'axis',
      formatter: (params: unknown) => {
        const point = points[readTooltipDataIndex(params)]
        if (point === undefined) {
          return ''
        }
        const released = metric === 'quantity' ? point.releasedQuantity : point.releasedShipmentCount
        const claimed = metric === 'quantity' ? point.claimedQuantity : point.claimedShipmentCount
        return [
          formatBucketRangeLabel(point, granularity),
          `新增寄仓：${released.toLocaleString('zh-CN')} ${unit}`,
          `已认领出仓：${claimed.toLocaleString('zh-CN')} ${unit}`,
        ].join('<br/>')
      },
    },
    legend: {
      show: true,
      top: 0,
      icon: 'roundRect',
      itemWidth: 10,
      itemHeight: 10,
      itemGap: 18,
      data: series.map(item => item.name),
    },
    grid: {
      ...REPORT_AXIS_GRID,
      top: 32,
    },
    xAxis: {
      type: 'category',
      boundaryGap: true,
      data: points.map(point => formatBucketAxisLabel(point.bucketStart, granularity)),
      axisLabel: { hideOverlap: true },
    },
    yAxis: {
      type: 'value',
      min: 0,
      minInterval: 1,
      splitNumber: 3,
      axisLabel: {
        formatter: (value: number) => formatAxisCompact(value),
      },
    },
    series,
  }
}
