import { ApiProperty, ApiPropertyOptional, OmitType } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import { IsArray, IsIn, IsInt, IsOptional, IsString, IsUUID, Matches, Max, Min, ValidateNested } from 'class-validator'
import { IsUnicodeCodePointLength } from '../auth/dto/unicode-code-point-length.validator'

export enum SlhBillRateSourceDto { EMBEDDED = 'EMBEDDED', SYSTEM = 'SYSTEM', MANUAL = 'MANUAL' }
export enum SlhBillPricingBasisDto { WEIGHT = 'WEIGHT', VOLUME = 'VOLUME' }
/** 列表与计数工具栏共用的账单状态取值；`all` 表示不加状态条件。 */
export enum SlhBillListStateDto { ACTIVE = 'active', SUPERSEDED = 'superseded', ALL = 'all' }
/** 对账状态筛选取值；`all` 表示不加对账条件，其余与账单三态同名（顺序与工具栏一致，`all` 收尾）。 */
export enum SlhBillReconciliationFilterDto { PENDING = 'PENDING', PARTIAL = 'PARTIAL', COMPLETED = 'COMPLETED', ALL = 'all' }
const SLH_BILL_LIST_STATE_VALUES = [SlhBillListStateDto.ACTIVE, SlhBillListStateDto.SUPERSEDED, SlhBillListStateDto.ALL] as const
const SLH_BILL_RECONCILIATION_FILTER_VALUES = [SlhBillReconciliationFilterDto.PENDING, SlhBillReconciliationFilterDto.PARTIAL, SlhBillReconciliationFilterDto.COMPLETED, SlhBillReconciliationFilterDto.ALL] as const
/** 明细行对账状态（二态）；账单级三态见 SlhBillReconciliationStatusDto，由明细行汇总派生。 */
export enum SlhBillLineReconciliationStatusDto { PENDING = 'PENDING', RECONCILED = 'RECONCILED' }
/** 账单对账状态（三态）：未对账 / 部分对账 / 对账完成。 */
export enum SlhBillReconciliationStatusDto { PENDING = 'PENDING', PARTIAL = 'PARTIAL', COMPLETED = 'COMPLETED' }
export enum SlhBillFindingSeverityDto { DIFFERENCE = 'difference', WARNING = 'warning' }
export enum SlhBillFindingKindDto {
  FREIGHT_MISMATCH = 'FREIGHT_MISMATCH',
  PAYABLE_MISMATCH = 'PAYABLE_MISMATCH',
  VOLUME_MISMATCH = 'VOLUME_MISMATCH',
  CHARGE_MISMATCH = 'CHARGE_MISMATCH',
  SUBTOTAL_MISMATCH = 'SUBTOTAL_MISMATCH',
  NET_AMOUNT_MISMATCH = 'NET_AMOUNT_MISMATCH',
  DIMENSION_PRECISION = 'DIMENSION_PRECISION',
  WEIGHT_PRECISION = 'WEIGHT_PRECISION',
  RATE_MISSING = 'RATE_MISSING',
  REMARK_NOTE = 'REMARK_NOTE',
  CREDIT_LINE = 'CREDIT_LINE',
}

/** 复算与账单的出入项；同一份数据既用于账单级分组，也用于明细行的行内提示。 */
export class SlhBillFindingDto {
  @ApiProperty({ enum: SlhBillFindingKindDto, description: '业务类别。可选值：FREIGHT_MISMATCH=运费；PAYABLE_MISMATCH=应付；VOLUME_MISMATCH=体积；CHARGE_MISMATCH=费用；SUBTOTAL_MISMATCH=小计；NET_AMOUNT_MISMATCH=净额金额；DIMENSION_PRECISION=维度；WEIGHT_PRECISION=重量；RATE_MISSING=比例缺失；REMARK_NOTE=备注说明；CREDIT_LINE=行。', example: 'FREIGHT_MISMATCH' }) kind!: SlhBillFindingKindDto
  @ApiProperty({ enum: SlhBillFindingSeverityDto, description: '严重程度。可选值：difference=差异；warning=警告。', example: 'difference' }) severity!: SlhBillFindingSeverityDto
  @ApiPropertyOptional({ type: Number, nullable: true, description: '行在账单内的序号，用于定位明细。', example: 1 }) lineNumber!: number | null
  @ApiPropertyOptional({ type: Number, nullable: true, description: '源工作表中的行号，与明细列表一致。', example: 1 }) sourceRowNumber!: number | null
  @ApiProperty({ description: '消息内容。', example: '示例消息' }) message!: string
}
export enum SlhBillChargeTypeDto {
  FREIGHT = 'FREIGHT', COD_HANDLING = 'COD_HANDLING', HEAVY_CARGO = 'HEAVY_CARGO', DELIVERY = 'DELIVERY',
  REDELIVERY = 'REDELIVERY', TRANSFER_DELIVERY = 'TRANSFER_DELIVERY', REMOTE_AREA = 'REMOTE_AREA',
  UNLOADING = 'UNLOADING', STORAGE = 'STORAGE', WAITING = 'WAITING', OVERSIZE = 'OVERSIZE',
  INSPECTION = 'INSPECTION', FORKLIFT = 'FORKLIFT', MINIMUM_CHARGE = 'MINIMUM_CHARGE', OTHER = 'OTHER',
  PORT_FEE = 'PORT_FEE',
}

const AMOUNT_PATTERN = /^(?:0|[1-9]\d{0,27})(?:\.\d{1,2})?$/u
const RATE_PATTERN = /^(?:0|[1-9]\d{0,17})(?:\.\d{1,12})?$/u
// 账单月份只到月，不存日期，避免出现「月份里带日」的歧义。
const BILL_MONTH_PATTERN = /^\d{4}-(?:0[1-9]|1[0-2])$/u

export class SlhBillIdDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') id!: string
}

export class SlhBillListQueryDto {
  @ApiPropertyOptional({ default: 1, description: '页码，从 1 开始。', example: 1 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) page?: number
  @ApiPropertyOptional({ default: 20, maximum: 100, description: '每页返回条数。', example: 20 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) pageSize?: number
  @ApiPropertyOptional({ type: 'string', description: '周期从。', example: '示例文本' }) @IsOptional() @IsString() @Matches(/^\d{4}-\d{2}-\d{2}$/u) periodFrom?: string
  @ApiPropertyOptional({ type: 'string', description: '周期至。', example: '示例文本' }) @IsOptional() @IsString() @Matches(/^\d{4}-\d{2}-\d{2}$/u) periodTo?: string
  @ApiPropertyOptional({ maxLength: 128, description: '关键词。', example: '示例文本' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 128) keyword?: string
  @ApiPropertyOptional({ type: 'string', pattern: '^(?:0|[1-9]\\d{0,27})(?:\\.\\d{1,2})?$', description: '应付。', example: '3680.00' }) @IsOptional() @IsString() @Matches(AMOUNT_PATTERN) payableMin?: string
  @ApiPropertyOptional({ type: 'string', pattern: '^(?:0|[1-9]\\d{0,27})(?:\\.\\d{1,2})?$', description: '应付最大。', example: '3680.00' }) @IsOptional() @IsString() @Matches(AMOUNT_PATTERN) payableMax?: string
  @ApiPropertyOptional({ enum: SlhBillListStateDto, default: SlhBillListStateDto.ACTIVE, description: '州省。可选值：active=生效；superseded=已被取代；all=全部。', example: 'active' }) @IsOptional() @IsIn(SLH_BILL_LIST_STATE_VALUES) state?: SlhBillListStateDto
  @ApiPropertyOptional({ enum: SlhBillReconciliationFilterDto, default: SlhBillReconciliationFilterDto.ALL, description: '对账状态。可选值：PENDING=待处理；PARTIAL=PARTIAL；COMPLETED=已完成；all=全部。', example: 'PENDING' }) @IsOptional() @IsIn(SLH_BILL_RECONCILIATION_FILTER_VALUES) reconciliationStatus?: SlhBillReconciliationFilterDto
}

/** 计数查询与列表共用同一组筛选，只去掉分页（计数覆盖完整结果集，不是当前页）。 */
export class SlhBillStatusCountsQueryDto extends OmitType(SlhBillListQueryDto, ['page', 'pageSize'] as const) {}

export class SlhBillStateCountDto {
  @ApiProperty({ enum: SlhBillListStateDto, description: '字段值。可选值：active=生效；superseded=已被取代；all=全部。', example: 'active' }) value!: SlhBillListStateDto
  @ApiProperty({ description: '数量。', example: 1 }) count!: number
}

export class SlhBillReconciliationCountDto {
  @ApiProperty({ enum: SlhBillReconciliationFilterDto, description: '字段值。可选值：PENDING=待处理；PARTIAL=PARTIAL；COMPLETED=已完成；all=全部。', example: 'PENDING' }) value!: SlhBillReconciliationFilterDto
  @ApiProperty({ description: '数量。', example: 1 }) count!: number
}

export class SlhBillStatusCountsDto {
  @ApiProperty({ type: [SlhBillStateCountDto], description: '各账单状态数量；应用当前对账筛选但不应用状态筛选。' }) states!: SlhBillStateCountDto[]
  @ApiProperty({ type: [SlhBillReconciliationCountDto], description: '各对账状态数量；应用当前状态筛选但不应用对账筛选。' }) reconciliationStatuses!: SlhBillReconciliationCountDto[]
}

/** 明细分页查询只带分页字段；账单主键走路径参数，不能继承带必填 id 的 DTO。 */
export class SlhBillLineListQueryDto {
  @ApiPropertyOptional({ default: 1, description: '页码，从 1 开始。', example: 1 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) page?: number
  @ApiPropertyOptional({ default: 50, maximum: 200, description: '每页返回条数。', example: 20 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(200) pageSize?: number
  @ApiPropertyOptional({ maxLength: 128, description: '关键词。', example: '示例文本' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 128) keyword?: string
  @ApiPropertyOptional({ maxLength: 128, description: '柜次批次名称。', example: '示例名称' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 128) containerBatchName?: string
}

export class SlhBillStagedFileDto {
  @ApiProperty({ format: 'uuid', description: '媒体资产唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) mediaAssetId!: string
  @ApiProperty({ description: '文件名。', example: 'example.png' }) fileName!: string
  @ApiProperty({ description: '上传字节的小写十六进制 SHA-256 摘要。', example: '示例文本' }) checksumSha256!: string
  @ApiProperty({ description: '文件大小（字节，十进制字符串）。', example: 1 }) sizeBytes!: number
}

export class SlhBillMediaAssetDto {
  @ApiProperty({ format: 'uuid', description: '媒体资产唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') mediaAssetId!: string
}

/** 红字行与它的原账单行的关联关系；只出现在已入库的账单明细上。 */
export class SlhBillLineLinkDto {
  @ApiProperty({ format: 'uuid', description: '账单标识。', example: '00000000-0000-4000-8000-000000000001' }) billId!: string
  @ApiProperty({ description: '账单编号。', example: 'BILL/202612-01' }) billNo!: string
  @ApiProperty({ format: 'uuid', description: '行唯一标识。', example: '00000000-0000-4000-8000-000000000001' }) lineId!: string
  @ApiProperty({ description: '行号。', example: 1 }) lineNumber!: number
}

export type SlhBillCreditCandidateStateDto =
  | 'UNRECONCILED'
  | 'NO_BACKFILL'
  | 'BACKFILL_POSTED'
  | 'BACKFILL_UNPOSTED'
  | 'BLOCKED'

/** 红字行可关联的原账单行候选；SAME_BILL 尚未入库，EXISTING 来自数据库。 */
export class SlhBillCreditCandidateDto {
  @ApiProperty({ enum: ['SAME_BILL', 'EXISTING'], description: '数据来源。可选值：SAME_BILL=相同账单；EXISTING=现有。', example: 'SAME_BILL' }) source!: 'SAME_BILL' | 'EXISTING'
  @ApiPropertyOptional({ format: 'uuid', nullable: true, description: '账单标识。' }) billId!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '账单编号。', example: 'BILL/202612-01' }) billNo!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '账单名称。', example: '示例名称' }) billName!: string | null
  @ApiPropertyOptional({ format: 'uuid', nullable: true, description: '行唯一标识。' }) lineId!: string | null
  @ApiProperty({ description: '行号。', example: 1 }) lineNumber!: number
  @ApiPropertyOptional({ type: Number, nullable: true, description: '来源行编号。', example: 1 }) sourceRowNumber!: number | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '代收货款金额新台币。', example: '3680.00' }) codAmountTwd!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '应付金额人民币。', example: '3680.00' }) payableAmountCny!: string | null
  @ApiProperty({ description: '柜次批次名称文本。', example: '示例文本' }) containerBatchNameText!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '唛头文字。', example: 'EXAMPLE-001' }) shippingMarkText!: string | null
  @ApiProperty({ type: 'string', description: '装柜日期。', example: '2026-12-01' }) loadingDate!: string
  @ApiProperty({ enum: ['UNRECONCILED', 'NO_BACKFILL', 'BACKFILL_POSTED', 'BACKFILL_UNPOSTED', 'BLOCKED'], description: '州省。可选值：UNRECONCILED=未对账；NO_BACKFILL=编号回填；BACKFILL_POSTED=回填已入账；BACKFILL_UNPOSTED=回填；BLOCKED=阻塞。', example: 'UNRECONCILED' })
  state!: SlhBillCreditCandidateStateDto
  @ApiPropertyOptional({ format: 'uuid', nullable: true, description: '结算标识。' }) settlementId!: string | null
  @ApiProperty({ description: '原始行已通过代收回填入账；导入需要显式确认。', example: true })
  requiresPostedReversalAck!: boolean
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '候选不可关联的原因；可选时为 null。', example: '示例原因' })
  blockedReason!: string | null
}

export class SlhBillCreditCorrectionInputDto {
  @ApiProperty({ description: '红字行在导入账单内的行序号。', example: 1 }) @IsInt() @Min(1) lineNumber!: number
  @ApiPropertyOptional({ format: 'uuid', nullable: true, description: '已有账单中的原始行；与 originalLineNumber 互斥。' })
  @IsOptional() @IsUUID('4') originalLineId?: string | null
  @ApiPropertyOptional({ type: Number, nullable: true, description: '同一导入账单内的原始行；与 originalLineId 互斥。', example: 1 })
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) originalLineNumber?: number | null
  @ApiProperty({ maxLength: 500, description: '红字行产生原因；保存在账单行并复制到结算记录。', example: '示例原因' })
  @IsString() @IsUnicodeCodePointLength(1, 500) reason!: string
}

export class SlhBillImportCreateDto extends SlhBillMediaAssetDto {
  @ApiProperty({ maxLength: 200, description: '列表展示的账单名称；在未被取代的账单中唯一。', example: '示例名称' })
  @IsString() @IsUnicodeCodePointLength(1, 200) billName!: string
  @ApiProperty({ type: 'string', pattern: '^\\d{4}-(?:0[1-9]|1[0-2])$', description: '账单月份，格式 YYYY-MM。', example: '2026-12' })
  @IsString() @Matches(BILL_MONTH_PATTERN) billMonth!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, maxLength: 500, description: '业务备注。', example: '示例备注' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 500) remark?: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, pattern: '^(?:0|[1-9]\\d{0,17})(?:\\.\\d{1,12})?$', description: '手动每人民币新台币汇率；仅当账单公式没有除数时允许填写。', example: '5.2000' })
  @IsOptional() @IsString() @Matches(RATE_PATTERN) manualForeignUnitsPerCny?: string | null
  @ApiPropertyOptional({ type: 'string', format: 'uuid', nullable: true, description: '本次导入要取代的已有账单。', example: '00000000-0000-4000-8000-000000000001' })
  @IsOptional() @IsUUID('4') supersedesBillId?: string | null
  @ApiPropertyOptional({ default: false, description: '确认存在重复账期与柜次组合。', example: true })
  @IsOptional() @Type(() => Boolean) @IsIn([true, false]) duplicateAcknowledged?: boolean
  @ApiPropertyOptional({ default: false, description: '确认备注费用与附加费/台币列不一致。', example: true })
  @IsOptional() @Type(() => Boolean) @IsIn([true, false]) chargeDifferencesAcknowledged?: boolean
  @ApiPropertyOptional({ type: [SlhBillCreditCorrectionInputDto], description: '每个负数（红字）行必须有且仅有一个纠正项。' })
  @IsOptional() @IsArray() @ValidateNested({ each: true }) @Type(() => SlhBillCreditCorrectionInputDto) corrections?: SlhBillCreditCorrectionInputDto[]
  @ApiPropertyOptional({ default: false, description: '确认关联原始行已通过代收回填入账，其收款将被作废。', example: true })
  @IsOptional() @Type(() => Boolean) @IsIn([true, false]) postedCorrectionAcknowledged?: boolean
}

export class SlhBillLineChargeDto {
  @ApiPropertyOptional({ type: 'string', format: 'uuid', nullable: true, description: '稳定的费用行 ID，结算分摊键由它派生；仅不落库的导入预览为 null。', example: '00000000-0000-4000-8000-000000000001' }) id!: string | null
  @ApiProperty({ enum: SlhBillChargeTypeDto, description: '费用类型。可选值：FREIGHT=运费；COD_HANDLING=代收货款处理；HEAVY_CARGO=HEAVY_CARGO；DELIVERY=交付；REDELIVERY=REDELIVERY；TRANSFER_DELIVERY=调拨交付；REMOTE_AREA=区域；UNLOADING=UNLOADING；STORAGE=寄仓；WAITING=等待；OVERSIZE=超尺寸；INSPECTION=INSPECTION；FORKLIFT=FORKLIFT；MINIMUM_CHARGE=费用；OTHER=其他；PORT_FEE=端口费用。', example: 'FREIGHT' }) chargeType!: SlhBillChargeTypeDto
  @ApiProperty({ enum: ['CNY', 'TWD'], description: '币种编码。可选值：CNY=人民币；TWD=新台币。', example: 'CNY' }) currencyCode!: string
  @ApiProperty({ type: 'string', description: '费用币种对应的金额。', example: '3680.00' }) amount!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '来源备注文本。', example: '示例备注' }) sourceRemarkText!: string | null
}

export class SlhBillLineDto {
  @ApiProperty({ description: '行号。', example: 1 }) lineNumber!: number
  @ApiProperty({ type: Number, description: '源工作表中的行号；首条明细行位于表头之后。', example: 1 }) sourceRowNumber!: number
  @ApiProperty({ type: 'string', description: '日期格式为 YYYY-MM-DD。', example: '2026-12-01' }) loadingDate!: string
  @ApiProperty({ description: '柜次批次名称文本。', example: '示例文本' }) containerBatchNameText!: string
  @ApiPropertyOptional({ format: 'uuid', nullable: true, description: '柜次批次唯一标识（UUID）。' }) containerBatchId!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '仓库收款参考。', example: '示例文本' }) warehouseReceiptReference!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '唛头文字。', example: 'EXAMPLE-001' }) shippingMarkText!: string | null
  @ApiProperty({ description: '商品名称。', example: '示例名称' }) goodsName!: string
  @ApiProperty({ description: '包装数量。', example: 1 }) packageCount!: number
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '包装单位。', example: '示例文本' }) packageUnit!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '毛重量千克。', example: '示例文本' }) grossWeightKg!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '重量单位。', example: '示例文本' }) weightUnit!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '长度厘米。', example: '示例文本' }) lengthCm!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '宽度厘米。', example: '示例文本' }) widthCm!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '高度厘米。', example: '示例文本' }) heightCm!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '体积材积。', example: '示例文本' }) volumeCai!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '报关体积材积。', example: '示例文本' }) reportedVolumeCai!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '体积差异材积。', example: '示例文本' }) volumeDifferenceCai!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '分类编码。', example: 'EXAMPLE' }) categoryCode!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '单位价格金额。', example: '3680.00' }) unitPriceAmount!: string | null
  @ApiPropertyOptional({ enum: SlhBillPricingBasisDto, nullable: true, description: '计价依据。可选值：WEIGHT=重量；VOLUME=体积。', example: 'WEIGHT' }) pricingBasis!: SlhBillPricingBasisDto | null
  @ApiProperty({ type: 'string', nullable: true, description: 'null 表示本行不涉及该项目，与装柜明细契约一致。', example: '3680.00' }) freightAmountCny!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: 'null 表示本行不涉及该项目。', example: '3680.00' }) codHandlingAmountCny!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: 'null 表示本行不涉及该项目。', example: '3680.00' }) surchargeAmountCny!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: 'null 表示本行不涉及该项目。', example: '3680.00' }) payableAmountCny!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: 'null 表示本行不涉及该项目。', example: '3680.00' }) codAmountTwd!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: 'null 表示本行不涉及该项目。', example: '3680.00' }) ntdSurchargeAmountTwd!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '收款人信息原始。', example: '示例文本' }) recipientInfoRaw!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '解析得到的收件人姓名；无法确定时为 null。', example: '示例收件人' }) recipientName!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '解析得到的电话号码，保留原始写法，多个号码合并于一个字段。', example: '13800000000' }) recipientPhones!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '解析得到的收货地址。', example: '示例收件地址' }) recipientAddress!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '业务备注。', example: '示例备注' }) remark!: string | null
  @ApiProperty({ enum: SlhBillLineReconciliationStatusDto, description: '本行对账状态；完成对账后为 RECONCILED。可选值：PENDING=待处理；RECONCILED=已对账。', example: 'PENDING' }) reconciliationStatus!: SlhBillLineReconciliationStatusDto
  @ApiProperty({ description: '本行款项是否已入账：可通过“入账已核对项”提前入账，或完成对账批次时入账；与对账状态相互独立。', example: true }) posted!: boolean
  @ApiProperty({ enum: ['NORMAL', 'CREDIT'], description: '四个金额列任一为负时为 CREDIT；红字行必须关联原始账单行。可选值：NORMAL=NORMAL；CREDIT=CREDIT。', example: 'NORMAL' }) kind!: 'NORMAL' | 'CREDIT'
  @ApiPropertyOptional({ type: () => SlhBillLineLinkDto, nullable: true, description: '红字行对应的被冲减原始账单行。' }) correctionOf!: SlhBillLineLinkDto | null
  @ApiPropertyOptional({ type: () => SlhBillLineLinkDto, nullable: true, description: '原始行对应的红字冲减行。' }) correctedBy!: SlhBillLineLinkDto | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '纠正原因。', example: '示例原因' }) correctionReason!: string | null
  @ApiProperty({ type: [SlhBillLineChargeDto], description: '费用。' }) charges!: SlhBillLineChargeDto[]
}

export class SlhBillLinePageDto {
  @ApiProperty({ type: [SlhBillLineDto], description: '当前页数据列表。' }) items!: SlhBillLineDto[]
  @ApiProperty({ description: '符合条件的总记录数。', example: 1 }) total!: number
  @ApiProperty({ description: '页码，从 1 开始。', example: 1 }) page!: number
  @ApiProperty({ description: '每页返回条数。', example: 1 }) pageSize!: number
}

export class SlhBillListItemDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ description: '顺联航账单编号。', example: 'CBILL/202612-01' }) slhBillNo!: string
  @ApiProperty({ description: '账单名称。', example: '示例名称' }) billName!: string
  @ApiProperty({ type: 'string', description: '账单月份。', example: '示例文本' }) billMonth!: string
  @ApiProperty({ type: 'string', description: '周期开始。', example: '示例文本' }) periodStart!: string
  @ApiProperty({ type: 'string', description: '周期结束。', example: '示例文本' }) periodEnd!: string
  @ApiProperty({ description: '行数量。', example: 1 }) lineCount!: number
  @ApiProperty({ description: '柜次批次数量。', example: 1 }) containerBatchCount!: number
  @ApiProperty({ type: [String], description: '本账单涉及的柜次批次名称；列表在数量旁以悬浮提示展示。', example: ["示例文本"] }) containerBatchNames!: string[]
  @ApiProperty({ type: 'string', description: '应付合计金额人民币。', example: '3680.00' }) payableTotalAmountCny!: string
  @ApiProperty({ type: 'string', description: '代收货款合计金额新台币。', example: '3680.00' }) codTotalAmountTwd!: string
  @ApiProperty({ type: 'string', description: '台币附加费合计金额新台币。', example: '3680.00' }) ntdSurchargeTotalAmountTwd!: string
  @ApiProperty({ type: 'string', description: '报关净额金额新台币。', example: '3680.00' }) reportedNetAmountTwd!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '账单公式内嵌的汇率；列表会按该汇率折算净额。', example: '示例文本' }) embeddedForeignUnitsPerCny!: string | null
  @ApiPropertyOptional({ enum: SlhBillRateSourceDto, nullable: true, description: '比例来源。可选值：EMBEDDED=内嵌；SYSTEM=系统；MANUAL=手动。', example: 'EMBEDDED' }) rateSource!: SlhBillRateSourceDto | null
  @ApiProperty({ enum: SlhBillReconciliationStatusDto, description: '由账单明细派生：无已对账明细为 PENDING，全部对账为 COMPLETED，其余为 PARTIAL。可选值：PENDING=待处理；PARTIAL=PARTIAL；COMPLETED=已完成。', example: 'PENDING' }) reconciliationStatus!: SlhBillReconciliationStatusDto
  @ApiPropertyOptional({ format: 'uuid', nullable: true, description: '已被取代人标识。' }) supersededById!: string | null
  @ApiProperty({ description: '来源文件名称。', example: '示例名称' }) sourceFileName!: string
  @ApiProperty({ type: 'string', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) createdAt!: string
  @ApiProperty({ type: 'string', description: '创建人显示名称。', example: '示例名称' }) createdByDisplayName!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '创建人头像地址。', example: '/api/example/content' }) createdByAvatarUrl!: string | null
}

export class SlhBillPageDto {
  @ApiProperty({ type: [SlhBillListItemDto], description: '当前页数据列表。' }) items!: SlhBillListItemDto[]
  @ApiProperty({ description: '符合条件的总记录数。', example: 1 }) total!: number
  @ApiProperty({ description: '页码，从 1 开始。', example: 1 }) page!: number
  @ApiProperty({ description: '每页返回条数。', example: 1 }) pageSize!: number
}

export class SlhBillRateDto {
  @ApiProperty({ enum: SlhBillRateSourceDto, description: '数据来源。可选值：EMBEDDED=内嵌；SYSTEM=系统；MANUAL=手动。', example: 'EMBEDDED' }) source!: SlhBillRateSourceDto
  @ApiProperty({ type: 'string', description: '每人民币对应新台币汇率，保留四位小数。', example: '示例文本' }) foreignUnitsPerCny!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '账单公式内嵌的汇率（存在时返回）。', example: '示例文本' }) embeddedForeignUnitsPerCny!: string | null
  @ApiPropertyOptional({ format: 'uuid', nullable: true, description: '汇率比例标识。' }) exchangeRateId!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '已拍摄时间。', example: '2026-12-01T08:00:00.000Z' }) capturedAt!: string | null
}

export class SlhBillReportedDto {
  @ApiPropertyOptional({ type: 'string', nullable: true, description: 'The 小计 row payable amount as written by the carrier.', example: '3680.00' }) subtotalPayableAmountCny!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: 'The 小计 row COD total.', example: '3680.00' }) subtotalCodAmountTwd!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: 'The 小计 row NTD surcharge total.', example: '3680.00' }) subtotalNtdSurchargeAmountTwd!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: 'The 合计应付人民币 row amount, negative by the carrier convention.', example: '3680.00' }) payableAmountCny!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: 'The 合计应付台币NTD cell value as written by the carrier.', example: '3680.00' }) netAmountTwd!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '净额金额公式。', example: '3680.00' }) netAmountFormula!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '账单公式内嵌的每人民币新台币汇率；存在表示净额单元格已换算。', example: '示例文本' }) embeddedForeignUnitsPerCny!: string | null
  @ApiProperty({ type: 'string', description: '未换算净额：代收货款合计减台币附加费合计。', example: '3680.00' }) reportedNetAmountTwd!: string
}

export class SlhBillDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ description: '顺联航账单编号。', example: 'CBILL/202612-01' }) slhBillNo!: string
  @ApiProperty({ description: '账单名称。', example: '示例名称' }) billName!: string
  @ApiProperty({ type: 'string', description: '账单月份。', example: '示例文本' }) billMonth!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '业务备注。', example: '示例备注' }) remark!: string | null
  @ApiProperty({ type: 'string', description: '周期开始。', example: '示例文本' }) periodStart!: string
  @ApiProperty({ type: 'string', description: '周期结束。', example: '示例文本' }) periodEnd!: string
  @ApiProperty({ description: '行数量。', example: 1 }) lineCount!: number
  @ApiProperty({ description: '柜次批次数量。', example: 1 }) containerBatchCount!: number
  @ApiProperty({ type: [String], description: '柜次批次名称。', example: ["示例文本"] }) containerBatchNames!: string[]
  @ApiProperty({ type: 'string', description: '运费合计金额人民币。', example: '3680.00' }) freightTotalAmountCny!: string
  @ApiProperty({ type: 'string', description: '代收货款处理合计金额人民币。', example: '3680.00' }) codHandlingTotalAmountCny!: string
  @ApiProperty({ type: 'string', description: '附加费合计金额人民币。', example: '3680.00' }) surchargeTotalAmountCny!: string
  @ApiProperty({ type: 'string', description: '应付合计金额人民币。', example: '3680.00' }) payableTotalAmountCny!: string
  @ApiProperty({ type: 'string', description: '代收货款合计金额新台币。', example: '3680.00' }) codTotalAmountTwd!: string
  @ApiProperty({ type: 'string', description: '台币附加费合计金额新台币。', example: '3680.00' }) ntdSurchargeTotalAmountTwd!: string
  @ApiProperty({ type: 'string', description: '报关净额金额新台币。', example: '3680.00' }) reportedNetAmountTwd!: string
  @ApiPropertyOptional({ type: () => SlhBillRateDto, nullable: true, description: '比例。' }) rate!: SlhBillRateDto | null
  @ApiProperty({ type: () => SlhBillReportedDto }) reported!: SlhBillReportedDto
  @ApiProperty({ type: [SlhBillFindingDto], description: '确认时的差异与警告快照。' }) findings!: SlhBillFindingDto[]
  @ApiProperty({ description: '来源文件名称。', example: '示例名称' }) sourceFileName!: string
  @ApiProperty({ description: '来源文件SHA-256。', example: '示例文本' }) sourceFileSha256!: string
  @ApiPropertyOptional({ format: 'uuid', nullable: true, description: '已被取代人标识。' }) supersededById!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '已被取代时间。', example: '2026-12-01T08:00:00.000Z' }) supersededAt!: string | null
  @ApiProperty({ description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) version!: number
  @ApiProperty({ type: 'string', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) createdAt!: string
  @ApiProperty({ type: 'string', description: '创建人显示名称。', example: '示例名称' }) createdByDisplayName!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '创建人头像地址。', example: '/api/example/content' }) createdByAvatarUrl!: string | null
}

export class SlhBillPreviewLineDto extends SlhBillLineDto {
  /** 本行的差异与告警；账单级视图用的是同一份数据，只是不做行过滤。 */
  @ApiProperty({ type: [SlhBillFindingDto], description: '发现项。' }) findings!: SlhBillFindingDto[]
  @ApiProperty({ type: [String], description: '错误。', example: ["示例文本"] }) errors!: string[]
  @ApiPropertyOptional({ type: [SlhBillCreditCandidateDto], description: '该红字行可冲减的原始行列表。' }) correctionCandidates!: SlhBillCreditCandidateDto[]
  @ApiPropertyOptional({ type: () => SlhBillCreditCandidateDto, nullable: true, description: '候选唯一明确时建议关联的原始行。' }) correction!: SlhBillCreditCandidateDto | null
}

export class SlhBillTotalsDto {
  @ApiProperty({ type: 'string', description: '运费合计金额人民币。', example: '3680.00' }) freightTotalAmountCny!: string
  @ApiProperty({ type: 'string', description: '代收货款处理合计金额人民币。', example: '3680.00' }) codHandlingTotalAmountCny!: string
  @ApiProperty({ type: 'string', description: '附加费合计金额人民币。', example: '3680.00' }) surchargeTotalAmountCny!: string
  @ApiProperty({ type: 'string', description: '应付合计金额人民币。', example: '3680.00' }) payableTotalAmountCny!: string
  @ApiProperty({ type: 'string', description: '代收货款合计金额新台币。', example: '3680.00' }) codTotalAmountTwd!: string
  @ApiProperty({ type: 'string', description: '台币附加费合计金额新台币。', example: '3680.00' }) ntdSurchargeTotalAmountTwd!: string
  @ApiProperty({ type: 'string', description: '报关净额金额新台币。', example: '3680.00' }) reportedNetAmountTwd!: string
}

export class SlhBillDuplicateDto {
  @ApiProperty({ format: 'uuid', description: '账单标识。', example: '00000000-0000-4000-8000-000000000001' }) billId!: string
  @ApiProperty({ description: '顺联航账单编号。', example: 'CBILL/202612-01' }) slhBillNo!: string
  @ApiProperty({ type: 'string', description: '周期开始。', example: '示例文本' }) periodStart!: string
  @ApiProperty({ type: 'string', description: '周期结束。', example: '示例文本' }) periodEnd!: string
}

export class SlhBillImportPreviewDto {
  @ApiProperty({ description: '根据源文件名推导的默认名称。', example: '示例名称' }) suggestedBillName!: string
  @ApiProperty({ description: '根据账期推导的默认账单月份，推导失败时回退到文件名。', example: '示例文本' }) suggestedBillMonth!: string
  @ApiProperty({ type: 'string', description: '周期开始。', example: '示例文本' }) periodStart!: string
  @ApiProperty({ type: 'string', description: '周期结束。', example: '示例文本' }) periodEnd!: string
  @ApiProperty({ type: [String], description: '柜次批次名称。', example: ["示例文本"] }) containerBatchNames!: string[]
  @ApiProperty({ description: '行数量。', example: 1 }) lineCount!: number
  @ApiProperty({ description: '柜次批次数量。', example: 1 }) containerBatchCount!: number
  @ApiProperty({ type: () => SlhBillTotalsDto }) totals!: SlhBillTotalsDto
  @ApiProperty({ type: () => SlhBillReportedDto }) reported!: SlhBillReportedDto
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '预览时读取的系统每人民币新台币汇率；账单自带汇率时为 null。', example: '示例文本' })
  systemForeignUnitsPerCny!: string | null
  @ApiPropertyOptional({ type: () => SlhBillDuplicateDto, nullable: true , description: '重复。' }) duplicate!: SlhBillDuplicateDto | null
  @ApiProperty({ type: [SlhBillFindingDto], description: '差异与警告信息；账单落库后保持不变。' }) findings!: SlhBillFindingDto[]
  @ApiProperty({ type: [SlhBillPreviewLineDto], description: '明细行。' }) lines!: SlhBillPreviewLineDto[]
}
