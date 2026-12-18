import { ApiProperty } from '@nestjs/swagger'

export const SYSTEM_STATUS_LEVELS = [
  'ok',
  'warning',
  'critical',
  'unknown',
] as const

export type SystemStatusLevel = (typeof SYSTEM_STATUS_LEVELS)[number]

export class SystemBackendServiceDto {
  @ApiProperty({ enum: SYSTEM_STATUS_LEVELS, description: '当前状态。可选值：ok=正常；warning=警告；critical=严重；unknown=未知。', example: 'ok' })
  status!: SystemStatusLevel

  @ApiProperty({ type: 'number', nullable: true, description: '延迟毫秒。', example: 1 })
  latencyMs!: number | null

  @ApiProperty({ type: 'string', format: 'date-time', description: '已核对时间。', example: '2026-12-01T08:00:00.000Z' })
  checkedAt!: string
}

export class SystemDatabaseServiceDto {
  @ApiProperty({ enum: SYSTEM_STATUS_LEVELS, description: '当前状态。可选值：ok=正常；warning=警告；critical=严重；unknown=未知。', example: 'ok' })
  status!: SystemStatusLevel

  @ApiProperty({ type: 'number', nullable: true, description: '延迟毫秒。', example: 1 })
  latencyMs!: number | null

  @ApiProperty({ type: 'string', format: 'date-time', description: '已核对时间。', example: '2026-12-01T08:00:00.000Z' })
  checkedAt!: string

  @ApiProperty({ type: 'string', nullable: true, description: '乐观锁版本号；写操作按接口要求回传。', example: '1.0.0' })
  version!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '时间时区。', example: '示例文本' })
  timeZone!: string | null

  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '已开始时间。', example: '2026-12-01T08:00:00.000Z' })
  startedAt!: string | null

  @ApiProperty({ type: 'number', nullable: true, description: '文件大小（字节，十进制字符串）。', example: 1 })
  sizeBytes!: number | null

  @ApiProperty({ type: 'integer', nullable: true, description: '连接数。', example: 1 })
  connections!: number | null

  @ApiProperty({ type: 'integer', nullable: true, description: '生效连接数。', example: 1 })
  activeConnections!: number | null
}

export class SystemMediaServiceDto {
  @ApiProperty({ enum: SYSTEM_STATUS_LEVELS, description: '当前状态。可选值：ok=正常；warning=警告；critical=严重；unknown=未知。', example: 'ok' })
  status!: SystemStatusLevel

  @ApiProperty({ type: 'string', description: '驱动。', example: '示例文本' })
  driver!: string

  @ApiProperty({ type: 'string', description: '寄仓环境。', example: '示例文本' })
  storageEnvironment!: string

  @ApiProperty({ type: 'string', enum: ['up', 'down', 'unknown'], description: '读取状态。可选值：up=up；down=down；unknown=未知。', example: 'up' })
  readStatus!: 'up' | 'down' | 'unknown'

  @ApiProperty({ type: 'string', enum: ['up', 'down', 'unknown'], description: '写入状态。可选值：up=up；down=down；unknown=未知。', example: 'up' })
  writeStatus!: 'up' | 'down' | 'unknown'

  @ApiProperty({ type: 'string', enum: ['up', 'down', 'unknown'], description: '视频校验器状态。可选值：up=up；down=down；unknown=未知。', example: 'up' })
  videoValidatorStatus!: 'up' | 'down' | 'unknown'

  @ApiProperty({ type: 'number', nullable: true, description: '容量空闲百分比。', example: 1 })
  capacityFreePercent!: number | null

  @ApiProperty({
    description: '容量层级。可选值：ok=正常；warning=警告；critical=严重；unknown=未知。',
    example: 'ok',
    type: 'string',
    enum: ['ok', 'warning', 'critical', 'unknown'],
    nullable: true,
  })
  capacityLevel!: 'ok' | 'warning' | 'critical' | 'unknown' | null

  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '已探测时间。', example: '2026-12-01T08:00:00.000Z' })
  probedAt!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '消息内容。', example: '示例消息' })
  message!: string | null
}

export class SystemServicesDto {
  @ApiProperty({ type: () => SystemBackendServiceDto })
  backend!: SystemBackendServiceDto

  @ApiProperty({ type: () => SystemDatabaseServiceDto })
  database!: SystemDatabaseServiceDto

  @ApiProperty({ type: () => SystemMediaServiceDto })
  media!: SystemMediaServiceDto
}

export class SystemHostResourceDto {
  @ApiProperty({ type: 'integer', description: 'CPU数量。', example: 1 })
  cpuCount!: number

  @ApiProperty({ type: 'number', nullable: true, description: 'CPU使用率百分比。', example: 1 })
  cpuUsagePercent!: number | null

  @ApiProperty({
    description: '装载平均。',
    example: [1],
    type: 'array',
    items: { type: 'number' },
    nullable: true,
  })
  loadAverage!: number[] | null

  @ApiProperty({ type: 'number', description: '内存合计字节数。', example: 1 })
  memoryTotalBytes!: number

  @ApiProperty({ type: 'number', description: '内存可用字节数。', example: 1 })
  memoryAvailableBytes!: number
}

export class SystemContainerResourceDto {
  @ApiProperty({ type: 'number', nullable: true, description: 'CPU使用率核心数。', example: 1 })
  cpuUsageCores!: number | null

  @ApiProperty({ type: 'number', nullable: true, description: 'CPU使用率百分比的主机。', example: 1 })
  cpuUsagePercentOfHost!: number | null

  @ApiProperty({ type: 'number', nullable: true, description: 'CPU配额核心数。', example: 1 })
  cpuQuotaCores!: number | null

  @ApiProperty({ type: 'integer', nullable: true, description: 'CPU已限流周期。', example: 1 })
  cpuThrottledPeriods!: number | null

  @ApiProperty({ type: 'number', nullable: true, description: '内存当前字节数。', example: 1 })
  memoryCurrentBytes!: number | null

  @ApiProperty({ type: 'number', nullable: true, description: '内存上限字节数。', example: 1 })
  memoryLimitBytes!: number | null

  @ApiProperty({ type: 'number', nullable: true, description: '内存峰值字节数。', example: 1 })
  memoryPeakBytes!: number | null

  @ApiProperty({ type: 'number', nullable: true, description: '内存匿名字节数。', example: 1 })
  memoryAnonBytes!: number | null

  @ApiProperty({ type: 'integer', nullable: true, description: '内存OOM终止数量。', example: 1 })
  memoryOomKillCount!: number | null

  @ApiProperty({ type: 'integer', nullable: true, description: '进程 ID数量。', example: 1 })
  pidCount!: number | null

  @ApiProperty({ type: 'integer', nullable: true, description: '进程 ID上限。', example: 1 })
  pidLimit!: number | null
}

export class SystemProcessResourceDto {
  @ApiProperty({ type: 'number', description: 'RSS字节数。', example: 1 })
  rssBytes!: number

  @ApiProperty({ type: 'number', description: '堆已使用字节数。', example: 1 })
  heapUsedBytes!: number

  @ApiProperty({ type: 'number', description: '运行时长秒。', example: 1 })
  uptimeSeconds!: number
}

export class SystemDiskResourceDto {
  @ApiProperty({ type: 'number', nullable: true, description: '合计字节数。', example: 1 })
  totalBytes!: number | null

  @ApiProperty({ type: 'number', nullable: true, description: '空闲字节数。', example: 1 })
  freeBytes!: number | null

  @ApiProperty({ type: 'number', nullable: true, description: '可用字节数。', example: 1 })
  availableBytes!: number | null

  @ApiProperty({ type: 'number', nullable: true, description: '空闲百分比。', example: 1 })
  freePercent!: number | null

  @ApiProperty({ type: 'number', nullable: true, description: 'inode合计。', example: 1 })
  inodeTotal!: number | null

  @ApiProperty({ type: 'number', nullable: true, description: 'inode空闲。', example: 1 })
  inodeFree!: number | null

  @ApiProperty({ type: 'number', nullable: true, description: 'inode已使用百分比。', example: 1 })
  inodeUsedPercent!: number | null
}

export class SystemNetworkResourceDto {
  @ApiProperty({ type: 'number', nullable: true, description: '接收字节数每秒。', example: 1 })
  rxBytesPerSecond!: number | null

  @ApiProperty({ type: 'number', nullable: true, description: '发送字节数每秒。', example: 1 })
  txBytesPerSecond!: number | null
}

export class SystemResourceDto {
  @ApiProperty({ type: () => SystemHostResourceDto })
  host!: SystemHostResourceDto

  @ApiProperty({ type: () => SystemContainerResourceDto })
  container!: SystemContainerResourceDto

  @ApiProperty({ type: () => SystemProcessResourceDto })
  process!: SystemProcessResourceDto

  @ApiProperty({ type: () => SystemDiskResourceDto })
  disk!: SystemDiskResourceDto

  @ApiProperty({ type: () => SystemNetworkResourceDto })
  network!: SystemNetworkResourceDto

  @ApiProperty({ type: 'string', format: 'date-time', description: '采样时间时间。', example: '2026-12-01T08:00:00.000Z' })
  sampledAt!: string
}

export class SystemPerformanceSlowRequestDto {
  @ApiProperty({ type: 'string', format: 'date-time', description: '发生时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  occurredAt!: string

  @ApiProperty({ type: 'number', description: '耗时毫秒。', example: 1 })
  durationMs!: number

  @ApiProperty({ type: 'string', description: '操作。', example: '示例文本' })
  operation!: string

  @ApiProperty({ type: 'integer', description: '状态编码。', example: 1 })
  statusCode!: number
}

export class SystemPerformanceDto {
  @ApiProperty({ type: 'integer', description: '窗口秒。', example: 1 })
  windowSeconds!: number

  @ApiProperty({ type: 'integer', description: '合计申请。', example: 1 })
  totalRequests!: number

  @ApiProperty({ type: 'integer', description: '窗口申请。', example: 1 })
  windowRequests!: number

  @ApiProperty({ type: 'integer', description: '服务端错误。', example: 1 })
  serverErrors!: number

  @ApiProperty({ type: 'integer', description: '客户端错误。', example: 1 })
  clientErrors!: number

  @ApiProperty({ type: 'number', nullable: true, description: '错误比例百分比。', example: 1 })
  errorRatePercent!: number | null

  @ApiProperty({ type: 'number', nullable: true, description: '平均毫秒。', example: 1 })
  averageMs!: number | null

  @ApiProperty({ type: 'number', nullable: true, description: 'P95毫秒。', example: 1 })
  p95Ms!: number | null

  @ApiProperty({ type: 'boolean', description: '不足数据。', example: true })
  insufficientData!: boolean

  @ApiProperty({ type: () => [SystemPerformanceSlowRequestDto], description: '最慢。' })
  slowest!: SystemPerformanceSlowRequestDto[]
}

export class SystemRuntimeDto {
  @ApiProperty({ type: 'string', description: '乐观锁版本号；写操作按接口要求回传。', example: '1.0.0' })
  version!: string

  @ApiProperty({ type: 'string', description: '节点版本。', example: '示例文本' })
  nodeVersion!: string

  @ApiProperty({ type: 'string', description: '平台。', example: '示例文本' })
  platform!: string

  @ApiProperty({ type: 'string', description: '架构。', example: '示例文本' })
  arch!: string

  @ApiProperty({ type: 'string', enum: ['dev', 'test', 'prod', 'unknown'], description: '环境。可选值：dev=dev；test=测试；prod=prod；unknown=未知。', example: 'dev' })
  environment!: 'dev' | 'test' | 'prod' | 'unknown'

  @ApiProperty({ type: 'string', enum: ['APP_ENV', 'MEDIA_STORAGE_ENV', 'none'], description: '环境来源。可选值：APP_ENV=应用环境；MEDIA_STORAGE_ENV=媒体寄仓环境；none=none。', example: 'APP_ENV' })
  environmentSource!: 'APP_ENV' | 'MEDIA_STORAGE_ENV' | 'none'

  @ApiProperty({ type: 'string', description: '节点环境。', example: '示例文本' })
  nodeEnv!: string

  @ApiProperty({ type: 'integer', description: '端口。', example: 1 })
  port!: number

  @ApiProperty({ type: 'string', description: '时间时区。', example: '示例文本' })
  timeZone!: string

  @ApiProperty({ type: 'string', description: '媒体驱动。', example: '示例文本' })
  mediaDriver!: string

  @ApiProperty({ type: 'string', description: '媒体寄仓环境。', example: '示例文本' })
  mediaStorageEnvironment!: string

  @ApiProperty({ type: 'string', description: '媒体交付模式。', example: '示例文本' })
  mediaDeliveryMode!: string

  @ApiProperty({ type: 'boolean', description: '企业微信派发 worker 是否显式启用（WECOM_WORKER_ENABLED=true）', example: true })
  wecomWorkerEnabled!: boolean

  @ApiProperty({ type: 'string', format: 'date-time', description: '已开始时间。', example: '2026-12-01T08:00:00.000Z' })
  startedAt!: string

  @ApiProperty({ type: 'number', description: '运行时长秒。', example: 1 })
  uptimeSeconds!: number

  @ApiProperty({ type: 'string', nullable: true, description: '迁移。', example: '示例文本' })
  migration!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '数据库版本。', example: '示例文本' })
  databaseVersion!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '数据库时间时区。', example: '示例文本' })
  databaseTimeZone!: string | null
}

export class SystemStatusCheckDto {
  @ApiProperty({ type: 'string', description: '键。', example: '示例文本' })
  key!: string

  @ApiProperty({ type: 'string', description: '展示名称或标签。', example: '示例文本' })
  label!: string

  @ApiProperty({
    description: '分类。可选值：service=service；resource=resource；performance=性能。',
    example: 'service',
    type: 'string',
    enum: ['service', 'resource', 'performance'],
  })
  category!: 'service' | 'resource' | 'performance'

  @ApiProperty({ enum: SYSTEM_STATUS_LEVELS, description: '当前状态。可选值：ok=正常；warning=警告；critical=严重；unknown=未知。', example: 'ok' })
  status!: SystemStatusLevel

  @ApiProperty({ type: 'string', nullable: true, description: '消息内容。', example: '示例消息' })
  message!: string | null
}

export class SystemStatusResponseDto {
  @ApiProperty({ enum: SYSTEM_STATUS_LEVELS , description: '整体状态。可选值：ok=正常；warning=警告；critical=严重；unknown=未知。', example: 'ok' })
  overallStatus!: SystemStatusLevel

  @ApiProperty({ type: 'string', format: 'date-time', description: '已生成时间。', example: '2026-12-01T08:00:00.000Z' })
  generatedAt!: string

  @ApiProperty({ type: () => [SystemStatusCheckDto], description: '检查项。' })
  checks!: SystemStatusCheckDto[]

  @ApiProperty({ type: () => SystemServicesDto })
  services!: SystemServicesDto

  @ApiProperty({ type: () => SystemResourceDto })
  resources!: SystemResourceDto

  @ApiProperty({ type: () => SystemPerformanceDto })
  performance!: SystemPerformanceDto

  @ApiProperty({ type: () => SystemRuntimeDto })
  runtime!: SystemRuntimeDto
}
