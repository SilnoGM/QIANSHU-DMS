import { ApiProperty } from '@nestjs/swagger'

import {
  DictionaryTone,
  ProductMediaKind,
  ProductStatus,
} from '../../../generated/prisma/enums'

export const ProductSupplierState = {
  EFFECTIVE: 'EFFECTIVE',
  DISABLED: 'DISABLED',
  UNKNOWN: 'UNKNOWN',
} as const

export type ProductSupplierState =
  (typeof ProductSupplierState)[keyof typeof ProductSupplierState]

export class ProductMoneyDto {
  @ApiProperty({ type: 'string', nullable: true, description: '金额。', example: '3680.00' })
  readonly amount!: string | null

  @ApiProperty({ type: 'string', minLength: 3, maxLength: 3, description: '币种编码。', example: '示例文本' })
  readonly currency!: string
}

export class ProductSupplierDto {
  @ApiProperty({ type: 'string', description: '字段值。', example: '示例文本' })
  readonly value!: string

  @ApiProperty({ type: 'string', nullable: true, description: '展示名称或标签。', example: '示例文本' })
  readonly label!: string | null

  @ApiProperty({ enum: DictionaryTone, nullable: true, description: '色调。可选值：DEFAULT=默认；PRIMARY=主要；SUCCESS=SUCCESS；WARNING=WARNING；DANGER=DANGER；INFO=信息。', example: 'DEFAULT' })
  readonly tone!: DictionaryTone | null

  @ApiProperty({ enum: ProductSupplierState, description: '州省。可选值：EFFECTIVE=生效；DISABLED=已停用；UNKNOWN=UNKNOWN。', example: 'EFFECTIVE' })
  readonly state!: ProductSupplierState
}

export class ProductAttributeDto {
  @ApiProperty({ type: 'string', description: '标题。', example: '示例标题' })
  readonly title!: string

  @ApiProperty({ type: 'string', description: '字段值。', example: '示例文本' })
  readonly value!: string
}

export class ProductActorDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly id!: string

  @ApiProperty({ type: 'string', description: '展示名称。', example: '示例名称' })
  readonly displayName!: string

  @ApiProperty({ type: 'string', nullable: true, description: '头像访问地址。', example: '/api/example/avatar' })
  readonly avatarUrl!: string | null
}

export class ProductMediaItemDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly id!: string

  @ApiProperty({ enum: ProductMediaKind, description: '业务类别。可选值：IMAGE=图片；VIDEO=视频。', example: 'IMAGE' })
  readonly kind!: ProductMediaKind

  @ApiProperty({ type: 'string', description: '上传时的原始文件名。', example: 'example.png' })
  readonly originalFilename!: string

  @ApiProperty({ type: 'string', description: 'MIME 类型。', example: '示例文本' })
  readonly mimeType!: string

  @ApiProperty({ type: 'string', pattern: '^\\d+$', description: '文件大小（字节，十进制字符串）。', example: '1024' })
  readonly sizeBytes!: string

  @ApiProperty({ type: 'integer', minimum: 1, description: '宽度。', example: 1 })
  readonly width!: number

  @ApiProperty({ type: 'integer', minimum: 1, description: '高度。', example: 1 })
  readonly height!: number

  @ApiProperty({ type: 'integer', minimum: 1, nullable: true, description: '耗时毫秒。', example: 1 })
  readonly durationMs!: number | null

  @ApiProperty({ type: 'integer', minimum: 0, description: '排序值，用于接口约定的展示顺序。', example: 1 })
  readonly sortOrder!: number

  @ApiProperty({ type: 'boolean', description: '是否主要。', example: true })
  readonly isPrimary!: boolean

  @ApiProperty({ type: 'string', example: '/api/products/{productId}/media/{productMediaId}/content', description: '内容访问地址。' })
  readonly contentUrl!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  readonly createdAt!: string
}

export class ProductMediaDto {
  @ApiProperty({ type: () => ProductMediaItemDto, nullable: true, description: '主图片。' })
  readonly mainImage!: ProductMediaItemDto | null

  @ApiProperty({ type: () => [ProductMediaItemDto], description: '图片。' })
  readonly images!: readonly ProductMediaItemDto[]

  @ApiProperty({ type: () => [ProductMediaItemDto], description: '视频。' })
  readonly videos!: readonly ProductMediaItemDto[]
}

export class ProductListItemDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly id!: string

  @ApiProperty({ type: 'string', description: '名称。', example: '示例名称' })
  readonly name!: string

  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '分类标识。', example: '00000000-0000-4000-8000-000000000001' })
  readonly categoryId!: string | null

  @ApiProperty({ type: 'string', nullable: true, maxLength: 64, description: '分类名称。', example: '示例名称' })
  readonly categoryName!: string | null

  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '产品头部标识。', example: '00000000-0000-4000-8000-000000000001' })
  readonly productHeadId!: string | null

  @ApiProperty({ type: 'string', nullable: true, maxLength: 64, description: '产品头部名称。', example: '示例名称' })
  readonly productHeadName!: string | null

  @ApiProperty({ type: 'string', description: '产品编号。', example: 'P0001' })
  readonly productNo!: string

  @ApiProperty({ type: 'string', nullable: true, maxLength: 36, description: '默认别名。', example: '示例文本' })
  readonly defaultAlias!: string | null

  @ApiProperty({ type: 'boolean', description: '为 true 时该产品不进入货件唛头后缀', example: true })
  readonly excludeFromShippingMark!: boolean

  @ApiProperty({ type: 'boolean', description: '为 true 时该产品不参与报表统计（不进入销售报表、采购报表等产品排行）', example: true })
  readonly excludeFromSalesReport!: boolean

  @ApiProperty({ enum: ProductStatus, description: '当前状态。可选值：ACTIVE=生效；INACTIVE=INACTIVE。', example: 'ACTIVE' })
  readonly status!: ProductStatus

  @ApiProperty({ type: 'integer', minimum: 0, description: '排序值，用于接口约定的展示顺序。', example: 1 })
  readonly sortOrder!: number

  @ApiProperty({ type: () => ProductSupplierDto, nullable: true, description: '供应商。' })
  readonly supplier!: ProductSupplierDto | null

  @ApiProperty({ type: () => ProductMediaDto })
  readonly media!: ProductMediaDto

  @ApiProperty({ type: () => ProductMoneyDto })
  readonly twdSalePrice!: ProductMoneyDto

  @ApiProperty({ type: () => ProductMoneyDto })
  readonly myrSalePrice!: ProductMoneyDto

  @ApiProperty({ type: () => ProductMoneyDto })
  readonly purchaseCost!: ProductMoneyDto

  @ApiProperty({ type: () => [ProductAttributeDto], description: '属性。' })
  readonly attributes!: readonly ProductAttributeDto[]

  @ApiProperty({ type: 'string', nullable: true, maxLength: 512, description: '业务备注。', example: '示例备注' })
  readonly remark!: string | null

  @ApiProperty({ type: () => ProductActorDto, nullable: true, description: '创建人。' })
  readonly createdBy!: ProductActorDto | null

  @ApiProperty({ type: () => ProductActorDto, nullable: true, description: '更新人。' })
  readonly updatedBy!: ProductActorDto | null

  @ApiProperty({ type: 'integer', minimum: 1, description: '乐观锁版本号；写操作按接口要求回传。', example: 1 })
  readonly version!: number

  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  readonly createdAt!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  readonly updatedAt!: string
}

export class ProductPageDto {
  @ApiProperty({ type: () => [ProductListItemDto], description: '当前页数据列表。' })
  readonly items!: readonly ProductListItemDto[]

  @ApiProperty({ type: 'integer', minimum: 1, description: '页码，从 1 开始。', example: 1 })
  readonly page!: number

  @ApiProperty({ type: 'integer', minimum: 1, maximum: 100, description: '每页返回条数。', example: 1 })
  readonly pageSize!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '符合条件的总记录数。', example: 1 })
  readonly total!: number
}

export class ProductBatchReportStatisticsResultDto {
  @ApiProperty({ type: 'integer', minimum: 0, description: '实际更新的产品数量', example: 1 })
  readonly updatedCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '已处于目标状态而跳过的产品数量', example: 1 })
  readonly unchangedCount!: number
}

