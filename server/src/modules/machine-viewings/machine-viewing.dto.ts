import { ApiProperty, ApiPropertyOptional, OmitType } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import { ArrayMaxSize, IsArray, IsBoolean, IsIn, IsInt, IsOptional, IsString, IsUUID, Matches, Max, Min, ValidateNested } from 'class-validator'

import { IsUnicodeCodePointLength } from '../auth/dto/unicode-code-point-length.validator'
import {
  MACHINE_VIEWING_CANCEL_REASON_MAX_LENGTH,
  MACHINE_VIEWING_CONTACT_PERSON_MAX_LENGTH,
  MACHINE_VIEWING_CUSTOMER_NAME_MAX_LENGTH,
  MACHINE_VIEWING_CUSTOMER_PHONE_MAX_LENGTH,
  MACHINE_VIEWING_FEEDBACK_MAX_LENGTH,
  MACHINE_VIEWING_HOUR_MAX,
  MACHINE_VIEWING_HOUR_MIN,
  MACHINE_VIEWING_MACHINE_TYPE_VALUES,
  MACHINE_VIEWING_PERIOD_VALUES,
  MACHINE_VIEWING_PHOTO_MAX_COUNT,
  MACHINE_VIEWING_REMARK_MAX_LENGTH,
  MACHINE_VIEWING_SITE_VALUES,
  MACHINE_VIEWING_STATUS_FILTER_VALUES,
  MACHINE_VIEWING_STATUS_VALUES,
  MACHINE_VIEWING_TRANSITION_TARGET_VALUES,
  type MachineViewingMachineTypeValue,
  type MachineViewingPeriodValue,
  type MachineViewingSiteValue,
  type MachineViewingStatusFilterValue,
  type MachineViewingStatusValue,
  type MachineViewingTransitionTargetValue,
} from './machine-viewing.contract'

const DATE_ONLY_PATTERN = /^\d{4}-\d{2}-\d{2}$/u

/** 照片输入：先通过照片上传接口取得源图资产 ID；开关缺省 false（不可试机）。 */
export class MachineViewingPhotoInputDto {
  @ApiProperty({ format: 'uuid', description: '上传接口返回的源图媒体资产 ID。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4') sourceMediaAssetId!: string

  @ApiPropertyOptional({ default: false, description: '该物料是否可试机；默认不可试机。', example: true })
  @IsOptional() @IsBoolean() canTestRun?: boolean
}

export class MachineViewingListQueryDto {
  @ApiPropertyOptional({ default: 1, description: '页码，从 1 开始。', example: 1 })
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) page?: number

  @ApiPropertyOptional({ default: 20, maximum: 100, description: '每页返回条数。', example: 20 })
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) pageSize?: number

  @ApiPropertyOptional({
    example: '示例文本',
    type: 'string',
    minLength: 1,
    maxLength: 128,
    description: '按预约编号、客户姓名、客户电话或业务对接人模糊搜索',
  })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 128) keyword?: string

  @ApiPropertyOptional({ enum: MACHINE_VIEWING_STATUS_VALUES, description: '预约状态精确匹配。', example: 'ACTIVE' })
  @IsOptional() @IsIn(MACHINE_VIEWING_STATUS_VALUES) status?: MachineViewingStatusValue

  @ApiPropertyOptional({ enum: MACHINE_VIEWING_SITE_VALUES, description: '看机地点精确匹配。', example: 'NEW_TAIPEI_LINKOU' })
  @IsOptional() @IsIn(MACHINE_VIEWING_SITE_VALUES) site?: MachineViewingSiteValue

  @ApiPropertyOptional({ enum: MACHINE_VIEWING_MACHINE_TYPE_VALUES, description: '看机机型精确匹配。', example: 'MINI_TILLER' })
  @IsOptional() @IsIn(MACHINE_VIEWING_MACHINE_TYPE_VALUES) machineType?: MachineViewingMachineTypeValue

  @ApiPropertyOptional({ type: 'string', format: 'date', description: '预约日期起（含），YYYY-MM-DD。', example: '2026-12-01' })
  @IsOptional() @Matches(DATE_ONLY_PATTERN) dateFrom?: string

  @ApiPropertyOptional({ type: 'string', format: 'date', description: '预约日期止（含），YYYY-MM-DD。', example: '2026-12-01' })
  @IsOptional() @Matches(DATE_ONLY_PATTERN) dateTo?: string
}

/** 状态计数复用列表筛选，但排除分页与状态本身，保证切换状态时数量不塌缩。 */
export class MachineViewingStatusCountsQueryDto extends OmitType(
  MachineViewingListQueryDto,
  ['page', 'pageSize', 'status'] as const,
) {}

export class MachineViewingStatusCountDto {
  @ApiProperty({ enum: MACHINE_VIEWING_STATUS_FILTER_VALUES, description: '字段值。可选值：ALL=全部；PENDING_APPOINTMENT=待处理预约；APPOINTED=APPOINTED；FEEDBACK_GIVEN=反馈；CANCELLED=已取消。', example: 'ALL' }) value!: MachineViewingStatusFilterValue
  @ApiProperty({ description: '数量。', example: 1 }) count!: number
}

export class MachineViewingStatusCountsDto {
  @ApiProperty({
    type: [MachineViewingStatusCountDto],
    description: '每个状态的数量，外加 ALL 的合计；关键词、地点、机型与日期筛选生效，状态筛选不生效。',
  })
  statuses!: MachineViewingStatusCountDto[]
}

export class MachineViewingIdParamsDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4') id!: string
}

/**
 * 创建请求传「月 + 日」而不是完整日期：年份口径只由服务端按上海自然日推断，
 * 客户端时钟或时区不参与，避免同一份输入在不同机器上落到不同年份。
 */
export class CreateMachineViewingDto {
  @ApiProperty({ enum: MACHINE_VIEWING_SITE_VALUES, description: '看机地点。', example: 'NEW_TAIPEI_LINKOU' })
  @IsIn(MACHINE_VIEWING_SITE_VALUES) site!: MachineViewingSiteValue

  @ApiProperty({ enum: MACHINE_VIEWING_MACHINE_TYPE_VALUES, description: '看机机型。', example: 'MINI_TILLER' })
  @IsIn(MACHINE_VIEWING_MACHINE_TYPE_VALUES) machineType!: MachineViewingMachineTypeValue

  @ApiProperty({ type: 'integer', minimum: 1, maximum: 12, description: '预约月份，不选择年份。', example: 1 })
  @IsInt() @Min(1) @Max(12) appointmentMonth!: number

  @ApiProperty({ type: 'integer', minimum: 1, maximum: 31, description: '预约日；服务端按推断年份校验当月天数。', example: 1 })
  @IsInt() @Min(1) @Max(31) appointmentDay!: number

  @ApiProperty({ enum: MACHINE_VIEWING_PERIOD_VALUES, description: '上午或下午。', example: 'AM' })
  @IsIn(MACHINE_VIEWING_PERIOD_VALUES) period!: MachineViewingPeriodValue

  @ApiPropertyOptional({
    example: 1,
    type: 'integer',
    minimum: MACHINE_VIEWING_HOUR_MIN,
    maximum: MACHINE_VIEWING_HOUR_MAX,
    description: '选填；只表示所选时段内第几点。不传表示只约定上午/下午。',
  })
  @IsOptional() @Type(() => Number) @IsInt() @Min(MACHINE_VIEWING_HOUR_MIN) @Max(MACHINE_VIEWING_HOUR_MAX) hour?: number

  @ApiProperty({ maxLength: MACHINE_VIEWING_CUSTOMER_NAME_MAX_LENGTH, example: '陈先生', description: '客户名称。' })
  @IsString() @IsUnicodeCodePointLength(1, MACHINE_VIEWING_CUSTOMER_NAME_MAX_LENGTH) customerName!: string

  @ApiPropertyOptional({ maxLength: MACHINE_VIEWING_CUSTOMER_PHONE_MAX_LENGTH, example: '0912-345-678', description: '客户电话。' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, MACHINE_VIEWING_CUSTOMER_PHONE_MAX_LENGTH) customerPhone?: string

  @ApiProperty({ maxLength: MACHINE_VIEWING_CONTACT_PERSON_MAX_LENGTH, description: '默认为当前用户的出单人前缀，可修改。', example: '示例文本' })
  @IsString() @IsUnicodeCodePointLength(1, MACHINE_VIEWING_CONTACT_PERSON_MAX_LENGTH) contactPerson!: string

  @ApiPropertyOptional({ type: 'string', maxLength: MACHINE_VIEWING_REMARK_MAX_LENGTH, description: '选填备注，最多 100 个字符。', example: '示例备注' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, MACHINE_VIEWING_REMARK_MAX_LENGTH) remark?: string

  @ApiPropertyOptional({
    type: [MachineViewingPhotoInputDto],
    maxItems: MACHINE_VIEWING_PHOTO_MAX_COUNT,
    description: '选填照片，最多 3 张，按数组顺序展示。',
  })
  @IsOptional() @IsArray() @ArrayMaxSize(MACHINE_VIEWING_PHOTO_MAX_COUNT) @ValidateNested({ each: true }) @Type(() => MachineViewingPhotoInputDto) photos?: MachineViewingPhotoInputDto[]
}

/**
 * 编辑使用完整日期而不是「月 + 日」：原预约可能跨年，重新按今天推断年份会把
 * 未改动的日期悄悄推到下一年。前端只在用户改过月/日时才重算年份。
 */
export class UpdateMachineViewingDto {
  @ApiProperty({ enum: MACHINE_VIEWING_SITE_VALUES, description: '看机地点。', example: 'NEW_TAIPEI_LINKOU' })
  @IsIn(MACHINE_VIEWING_SITE_VALUES) site!: MachineViewingSiteValue

  @ApiProperty({ enum: MACHINE_VIEWING_MACHINE_TYPE_VALUES, description: '看机机型。', example: 'MINI_TILLER' })
  @IsIn(MACHINE_VIEWING_MACHINE_TYPE_VALUES) machineType!: MachineViewingMachineTypeValue

  @ApiProperty({ type: 'string', format: 'date', description: '预约日期 YYYY-MM-DD，只能为今年或明年且不能早于今天。', example: '2026-12-01' })
  @Matches(DATE_ONLY_PATTERN) appointmentDate!: string

  @ApiProperty({ enum: MACHINE_VIEWING_PERIOD_VALUES, description: '上午或下午。', example: 'AM' })
  @IsIn(MACHINE_VIEWING_PERIOD_VALUES) period!: MachineViewingPeriodValue

  @ApiPropertyOptional({
    example: 1,
    type: 'integer',
    minimum: MACHINE_VIEWING_HOUR_MIN,
    maximum: MACHINE_VIEWING_HOUR_MAX,
    description: '选填；只表示所选时段内第几点。不传表示只保留上午/下午。',
  })
  @IsOptional() @Type(() => Number) @IsInt() @Min(MACHINE_VIEWING_HOUR_MIN) @Max(MACHINE_VIEWING_HOUR_MAX) hour?: number

  @ApiProperty({ maxLength: MACHINE_VIEWING_CUSTOMER_NAME_MAX_LENGTH, example: '陈先生', description: '客户名称。' })
  @IsString() @IsUnicodeCodePointLength(1, MACHINE_VIEWING_CUSTOMER_NAME_MAX_LENGTH) customerName!: string

  @ApiPropertyOptional({ maxLength: MACHINE_VIEWING_CUSTOMER_PHONE_MAX_LENGTH, example: '0912-345-678', description: '客户电话。' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, MACHINE_VIEWING_CUSTOMER_PHONE_MAX_LENGTH) customerPhone?: string

  @ApiProperty({ maxLength: MACHINE_VIEWING_CONTACT_PERSON_MAX_LENGTH, description: '联系方式人员。', example: '示例文本' })
  @IsString() @IsUnicodeCodePointLength(1, MACHINE_VIEWING_CONTACT_PERSON_MAX_LENGTH) contactPerson!: string

  @ApiPropertyOptional({ type: 'string', maxLength: MACHINE_VIEWING_REMARK_MAX_LENGTH, description: '选填备注，最多 100 个字符；不传表示清空。', example: '示例备注' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, MACHINE_VIEWING_REMARK_MAX_LENGTH) remark?: string

  @ApiPropertyOptional({
    type: [MachineViewingPhotoInputDto],
    maxItems: MACHINE_VIEWING_PHOTO_MAX_COUNT,
    description: '照片全量替换；最多 3 张，按数组顺序展示，不传或空数组表示清空。',
  })
  @IsOptional() @IsArray() @ArrayMaxSize(MACHINE_VIEWING_PHOTO_MAX_COUNT) @ValidateNested({ each: true }) @Type(() => MachineViewingPhotoInputDto) photos?: MachineViewingPhotoInputDto[]
}

export class MachineViewingStatusTransitionDto {
  @ApiProperty({
    example: 'APPOINTED',
    enum: MACHINE_VIEWING_TRANSITION_TARGET_VALUES,
    description: '目标状态：已预约、已反馈或已取消。',
  })
  @IsIn(MACHINE_VIEWING_TRANSITION_TARGET_VALUES) status!: MachineViewingTransitionTargetValue

  @ApiPropertyOptional({
    example: '3680.00',
    type: 'string',
    maxLength: MACHINE_VIEWING_FEEDBACK_MAX_LENGTH,
    description: '目标状态为已反馈时必填；已反馈状态下再次提交表示修改反馈。',
  })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, MACHINE_VIEWING_FEEDBACK_MAX_LENGTH) feedback?: string

  @ApiPropertyOptional({
    example: '示例原因',
    type: 'string',
    maxLength: MACHINE_VIEWING_CANCEL_REASON_MAX_LENGTH,
    description: '取消预约时选填；只写入审计，不落库到反馈字段。',
  })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, MACHINE_VIEWING_CANCEL_REASON_MAX_LENGTH) cancelReason?: string
}

export class MachineViewingPersonDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ description: '名称。', example: '示例名称' }) name!: string
  @ApiProperty({ type: 'string', nullable: true, description: '头像访问地址。', example: '/api/example/avatar' }) avatarUrl!: string | null
}

export class MachineViewingPhotoDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ format: 'uuid', description: '上传源图媒体资产 ID。', example: '00000000-0000-4000-8000-000000000001' })
  sourceMediaAssetId!: string
  @ApiProperty({ format: 'uuid', description: '已合成可试机标签的展示图媒体资产 ID，用于读取图片内容。', example: '00000000-0000-4000-8000-000000000001' })
  mediaAssetId!: string
  @ApiProperty({ description: '该物料是否可试机。', example: true }) canTestRun!: boolean
  @ApiProperty({ description: '排序值，用于接口约定的展示顺序。', example: 1 }) sortOrder!: number
}

export class MachineViewingDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ maxLength: 64, example: 'MV/20261106-0001', description: '看机预约编号，由规则 MACHINE_VIEWING_NO 在提交时派发。' })
  appointmentNo!: string
  @ApiProperty({ enum: MACHINE_VIEWING_SITE_VALUES, description: '站点。可选值：NEW_TAIPEI_LINKOU=新建；TAICHUNG_LONGJING=TAICHUNG_LONGJING。', example: 'NEW_TAIPEI_LINKOU' }) site!: MachineViewingSiteValue
  @ApiProperty({ enum: MACHINE_VIEWING_MACHINE_TYPE_VALUES, description: '看机类型。可选值：MINI_TILLER=MINI_TILLER；SHREDDER=SHREDDER；INCINERATOR=INCINERATOR。', example: 'MINI_TILLER' }) machineType!: MachineViewingMachineTypeValue
  @ApiProperty({ type: 'string', format: 'date', example: '2026-11-05', description: '已按创建时刻推断年份的实际日期。' })
  appointmentDate!: string
  @ApiProperty({ enum: MACHINE_VIEWING_PERIOD_VALUES, description: '周期。可选值：AM=AM；PM=PM。', example: 'AM' }) period!: MachineViewingPeriodValue
  @ApiProperty({ type: 'integer', nullable: true, minimum: MACHINE_VIEWING_HOUR_MIN, maximum: MACHINE_VIEWING_HOUR_MAX, description: '小时。', example: 1 })
  hour!: number | null
  @ApiProperty({ description: '客户名称。', example: '示例客户' }) customerName!: string
  @ApiProperty({ type: 'string', nullable: true, description: '客户电话。', example: '13800000000' }) customerPhone!: string | null
  @ApiProperty({ description: '联系方式人员。', example: '示例文本' }) contactPerson!: string
  @ApiProperty({ type: 'string', nullable: true, maxLength: MACHINE_VIEWING_REMARK_MAX_LENGTH, description: '业务备注。', example: '示例备注' })
  remark!: string | null
  @ApiProperty({ type: [MachineViewingPhotoDto], description: '照片。' }) photos!: MachineViewingPhotoDto[]
  @ApiProperty({
    example: 'PENDING_APPOINTMENT',
    enum: MACHINE_VIEWING_STATUS_VALUES,
    description: '预约状态；提交后默认为 PENDING_APPOINTMENT，之后按 已预约 → 已反馈 顺序流转，或从待预约/已预约取消。',
  })
  status!: MachineViewingStatusValue
  @ApiProperty({ type: 'string', nullable: true, maxLength: MACHINE_VIEWING_FEEDBACK_MAX_LENGTH, description: '反馈。', example: '3680.00' })
  feedback!: string | null
  @ApiProperty({ type: MachineViewingPersonDto }) createdBy!: MachineViewingPersonDto
  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) createdAt!: string
}

export class MachineViewingPageDto {
  @ApiProperty({ type: [MachineViewingDto], description: '当前页数据列表。' }) items!: MachineViewingDto[]
  @ApiProperty({ description: '页码，从 1 开始。', example: 1 }) page!: number
  @ApiProperty({ description: '每页返回条数。', example: 1 }) pageSize!: number
  @ApiProperty({ description: '符合条件的总记录数。', example: 1 }) total!: number
}

export class MachineViewingPhotoUploadDto {
  @ApiProperty({ format: 'uuid', description: '源图媒体资产 ID；提交预约时作为 photos[].sourceMediaAssetId。', example: '00000000-0000-4000-8000-000000000001' })
  sourceMediaAssetId!: string
  @ApiProperty({ description: '文件名。', example: 'example.png' }) fileName!: string
}

export class MachineViewingPhotoParamsDto {
  @ApiProperty({ format: 'uuid', description: '资产标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4') assetId!: string
}

export class MachineViewingManualNotificationTextDto {
  @ApiProperty({ type: 'string', nullable: true , description: '标题。', example: '示例标题' }) title!: string | null
  @ApiProperty({ description: '正文。', example: '示例文本' }) body!: string
}
