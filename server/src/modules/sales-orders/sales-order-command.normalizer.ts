import type { SalesOrderLineType } from '../../generated/prisma/enums'
import {
  calculateSalesOrderLineTotal,
  normalizeSalesOrderAmount,
  normalizeSalesOrderQuantity,
  sumSalesOrderAmounts,
  validateSalesOrderAgreedAmounts,
} from './domain/sales-order-decimal'
import {
  removeSalesOrderAddressWhitespace,
} from './domain/sales-order-address'
import {
  salesOrderValidationFailure,
} from './domain/sales-order-errors'

const SALES_ORDER_CURRENCIES = new Set(['TWD', 'MYR'])
const CANONICAL_UUID_V4_PATTERN =
  /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/u
const CANONICAL_REGION_UUID_PATTERN =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/u
const ISO_DATE_PATTERN = /^(\d{4})-(\d{2})-(\d{2})$/u
const ACTUAL_UNIT_PRICE_PATTERN = /^(?:0|[1-9]\d{0,25})(?:\.\d{1,2})?$/u

export interface NormalizedSalesOrderCustomerInput {
  readonly name: string
  readonly phone: string
  readonly countryRegionId: string
  readonly provinceStateId: string
  readonly cityId: string
  readonly addressDetail: string
  /** 选填社交账号名称；空白输入统一归一为 null。 */
  readonly fbName: string | null
  readonly lineName: string | null
}

interface NormalizedSalesOrderLineBase {
  readonly lineNumber: number
  readonly lineType: SalesOrderLineType
  readonly actualUnitPriceAmount: string
  readonly quantity: number
  readonly lineTotalAmount: string
}

export interface NormalizedSalesOrderCatalogLine
  extends NormalizedSalesOrderLineBase {
  readonly lineType: 'CATALOG'
  readonly productId: string
  readonly description: string | null
}

export interface NormalizedSalesOrderCustomLine
  extends NormalizedSalesOrderLineBase {
  readonly lineType: 'CUSTOM'
  readonly name: string
  readonly description: string | null
}

export type NormalizedSalesOrderCreateLine =
  | NormalizedSalesOrderCatalogLine
  | NormalizedSalesOrderCustomLine

export interface NormalizedSalesOrderIssuanceVoucher {
  readonly mediaAssetId: string
}

export interface NormalizedSalesOrderCreateCommand {
  readonly orderDate: string
  readonly currencyCode: 'TWD' | 'MYR'
  readonly customer: NormalizedSalesOrderCustomerInput
  readonly lines: readonly NormalizedSalesOrderCreateLine[]
  readonly lineSubtotalAmount: string
  readonly agreedTotalAmount: string
  readonly depositDueAmount: string
  readonly balanceDueAmount: string
  readonly issuanceVoucher: NormalizedSalesOrderIssuanceVoucher
  readonly remark: string | null
  readonly isReplacementParts: boolean
}

function requireRecord(
  value: unknown,
  field: string,
): Readonly<Record<string, unknown>> {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) {
    return salesOrderValidationFailure(field)
  }
  return value as Readonly<Record<string, unknown>>
}

function rejectUnknownKeys(
  record: Readonly<Record<string, unknown>>,
  allowedKeys: readonly string[],
  parent = '',
): void {
  const allowed = new Set(allowedKeys)
  if (Object.keys(record).some(key => (
    !allowed.has(key) && record[key] !== undefined
  ))) {
    /*
     * ValidationPipe 的 transform 会把同一联合 DTO 另一分支的 class field
     * 实例化成 undefined own property。JSON 无法表达 undefined，因此它只代表
     * “客户端未提交”；null 或任何实际值仍按跨分支未知字段硬拦截。
     */
    // 未知字段名可能由外部输入控制，错误只暴露已知父路径。
    return salesOrderValidationFailure(parent || 'body')
  }
}

function normalizeText(
  value: unknown,
  field: string,
  maximumCodePoints: number,
): string {
  if (typeof value !== 'string') return salesOrderValidationFailure(field)
  const normalized = value.trim().normalize('NFKC')
  const length = [...normalized].length
  if (length < 1 || length > maximumCodePoints) {
    return salesOrderValidationFailure(field)
  }
  return normalized
}

function normalizeNullableText(
  value: unknown,
  field: string,
  maximumCodePoints: number,
): string | null {
  if (value === null) return null
  return normalizeText(value, field, maximumCodePoints)
}

/** 选填字段：缺省、null、纯空白都视为未填写。 */
function normalizeOptionalText(
  value: unknown,
  field: string,
  maximumCodePoints: number,
): string | null {
  if (value === undefined || value === null) return null
  if (typeof value !== 'string') return salesOrderValidationFailure(field)
  const normalized = value.trim().normalize('NFKC')
  if (normalized.length === 0) return null
  if ([...normalized].length > maximumCodePoints) {
    return salesOrderValidationFailure(field)
  }
  return normalized
}

/**
 * 开关字段：缺省视为关闭，但显式传 null 或非布尔值一律拒绝。
 * 只有真正的 true 才进入补发配件分支，避免 "false"、1 之类的写法绕过通知跳过。
 */
function normalizeOptionalBoolean(value: unknown, field: string): boolean {
  if (value === undefined) return false
  if (typeof value !== 'boolean') return salesOrderValidationFailure(field)
  return value
}

function normalizeUuid(value: unknown, field: string): string {
  if (typeof value !== 'string' || !CANONICAL_UUID_V4_PATTERN.test(value)) {
    return salesOrderValidationFailure(field, '必须是规范的小写 UUID v4')
  }
  return value
}

/** 地区域的可重现种子 ID 是 UUID v5，不得用业务聚合的 v4 约束误拦截。 */
function normalizeRegionUuid(value: unknown, field: string): string {
  if (typeof value !== 'string' || !CANONICAL_REGION_UUID_PATTERN.test(value)) {
    return salesOrderValidationFailure(field, '必须是规范的小写 UUID')
  }
  return value
}

function normalizeAmountField(value: unknown, field: string): string {
  try {
    return normalizeSalesOrderAmount(value)
  }
  catch {
    return salesOrderValidationFailure(field, '必须是规范的非负四位十进制金额')
  }
}

/**
 * 本单售价是用户录入边界，只接受最多两位小数；订单领域内部仍规范化为四位定点
 * 字符串参与乘法和持久化，避免修改既有金额计算及数据库精度。
 */
function normalizeActualUnitPriceField(value: unknown, field: string): string {
  if (typeof value !== 'string' || !ACTUAL_UNIT_PRICE_PATTERN.test(value)) {
    return salesOrderValidationFailure(field, '必须是非负且最多两位小数的金额')
  }
  return normalizeAmountField(value, field)
}

function normalizeQuantityField(value: unknown, field: string): number {
  try {
    return normalizeSalesOrderQuantity(value)
  }
  catch {
    return salesOrderValidationFailure(field, '必须是正整数')
  }
}

function normalizeOrderDate(value: unknown, businessToday: string): string {
  if (typeof value !== 'string') return salesOrderValidationFailure('orderDate')
  const match = ISO_DATE_PATTERN.exec(value)
  const todayMatch = ISO_DATE_PATTERN.exec(businessToday)
  if (match === null || todayMatch === null || value > businessToday) {
    return salesOrderValidationFailure('orderDate', '必须是今天或历史日期')
  }
  const year = Number(match[1])
  const month = Number(match[2])
  const day = Number(match[3])
  const parsed = new Date(Date.UTC(year, month - 1, day))
  if (
    parsed.getUTCFullYear() !== year
    || parsed.getUTCMonth() !== month - 1
    || parsed.getUTCDate() !== day
  ) {
    return salesOrderValidationFailure('orderDate')
  }
  return value
}

function normalizeCustomer(value: unknown): NormalizedSalesOrderCustomerInput {
  const customer = requireRecord(value, 'customer')
  rejectUnknownKeys(customer, [
    'name',
    'phone',
    'countryRegionId',
    'provinceStateId',
    'cityId',
    'addressDetail',
    'fbName',
    'lineName',
  ], 'customer')
  if (typeof customer.addressDetail !== 'string') {
    return salesOrderValidationFailure('customer.addressDetail')
  }
  const addressDetail = removeSalesOrderAddressWhitespace(
    customer.addressDetail,
  )
  if (addressDetail.length < 1 || [...addressDetail].length > 1000) {
    return salesOrderValidationFailure('customer.addressDetail')
  }
  return Object.freeze({
    name: normalizeText(customer.name, 'customer.name', 24),
    phone: normalizeText(customer.phone, 'customer.phone', 64),
    countryRegionId: normalizeRegionUuid(
      customer.countryRegionId,
      'customer.countryRegionId',
    ),
    provinceStateId: normalizeRegionUuid(
      customer.provinceStateId,
      'customer.provinceStateId',
    ),
    cityId: normalizeRegionUuid(customer.cityId, 'customer.cityId'),
    addressDetail,
    fbName: normalizeOptionalText(customer.fbName, 'customer.fbName', 128),
    lineName: normalizeOptionalText(customer.lineName, 'customer.lineName', 128),
  })
}

function normalizeLine(
  value: unknown,
  index: number,
  startingLineNumber: number,
): NormalizedSalesOrderCreateLine {
  const field = `lines.${index}`
  const line = requireRecord(value, field)
  const lineType = line.lineType
  if (lineType === 'CATALOG') {
    rejectUnknownKeys(line, [
      'lineType',
      'productId',
      'description',
      'actualUnitPriceAmount',
      'quantity',
    ], field)
    const actualUnitPriceAmount = normalizeActualUnitPriceField(
      line.actualUnitPriceAmount,
      `${field}.actualUnitPriceAmount`,
    )
    const quantity = normalizeQuantityField(line.quantity, `${field}.quantity`)
    return Object.freeze({
      lineNumber: startingLineNumber + index,
      lineType,
      productId: normalizeUuid(line.productId, `${field}.productId`),
      // 数据库产品行备注属于本单录入值，选填；空白输入统一归一为 null。
      description: normalizeOptionalText(
        line.description,
        `${field}.description`,
        1000,
      ),
      actualUnitPriceAmount,
      quantity,
      lineTotalAmount: calculateSalesOrderLineTotal(
        actualUnitPriceAmount,
        quantity,
      ),
    })
  }
  if (lineType === 'CUSTOM') {
    rejectUnknownKeys(line, [
      'lineType',
      'name',
      'description',
      'actualUnitPriceAmount',
      'quantity',
    ], field)
    const actualUnitPriceAmount = normalizeActualUnitPriceField(
      line.actualUnitPriceAmount,
      `${field}.actualUnitPriceAmount`,
    )
    const quantity = normalizeQuantityField(line.quantity, `${field}.quantity`)
    return Object.freeze({
      lineNumber: startingLineNumber + index,
      lineType,
      name: normalizeText(line.name, `${field}.name`, 128),
      description: normalizeNullableText(
        line.description,
        `${field}.description`,
        1000,
      ),
      actualUnitPriceAmount,
      quantity,
      lineTotalAmount: calculateSalesOrderLineTotal(
        actualUnitPriceAmount,
        quantity,
      ),
    })
  }
  return salesOrderValidationFailure(`${field}.lineType`)
}

/**
 * 创建订单与海运前加购共用同一销售明细规范化入口，确保价格精度、数量和行小计
 * 不会因为两个写接口而出现不同口径。数据库锁内只负责补充真实起始行号。
 */
export function normalizeSalesOrderLines(
  value: unknown,
  startingLineNumber = 1,
): readonly NormalizedSalesOrderCreateLine[] {
  if (!Array.isArray(value) || value.length < 1 || value.length > 100) {
    return salesOrderValidationFailure('lines')
  }
  if (!Number.isInteger(startingLineNumber) || startingLineNumber < 1) {
    return salesOrderValidationFailure('lines')
  }
  return Object.freeze(value.map((line, index) => (
    normalizeLine(line, index, startingLineNumber)
  )))
}

function normalizeIssuanceVoucher(
  value: unknown,
): NormalizedSalesOrderIssuanceVoucher {
  const voucher = requireRecord(value, 'issuanceVoucher')
  rejectUnknownKeys(voucher, ['mediaAssetId'], 'issuanceVoucher')
  return Object.freeze({
    mediaAssetId: normalizeUuid(
      voucher.mediaAssetId,
      'issuanceVoucher.mediaAssetId',
    ),
  })
}

/** 创建订单 Body 的唯一纯规范化入口，不读取数据库、不发号。 */
export function normalizeSalesOrderCreateCommand(
  input: unknown,
  businessToday: string,
): NormalizedSalesOrderCreateCommand {
  const body = requireRecord(input, 'body')
  rejectUnknownKeys(body, [
    'orderDate',
    'currencyCode',
    'customer',
    'lines',
    'agreedTotalAmount',
    'depositDueAmount',
    'balanceDueAmount',
    'issuanceVoucher',
    'remark',
    'isReplacementParts',
  ])
  if (
    typeof body.currencyCode !== 'string'
    || !SALES_ORDER_CURRENCIES.has(body.currencyCode)
  ) {
    return salesOrderValidationFailure('currencyCode', '首版仅支持 TWD 或 MYR')
  }
  const lines = normalizeSalesOrderLines(body.lines)
  const lineSubtotalAmount = sumSalesOrderAmounts(
    lines.map(line => line.lineTotalAmount),
  )
  const amounts = validateSalesOrderAgreedAmounts({
    lineSubtotalAmount,
    agreedTotalAmount: normalizeAmountField(
      body.agreedTotalAmount,
      'agreedTotalAmount',
    ),
    depositDueAmount: normalizeAmountField(
      body.depositDueAmount,
      'depositDueAmount',
    ),
    balanceDueAmount: normalizeAmountField(
      body.balanceDueAmount,
      'balanceDueAmount',
    ),
  })
  return Object.freeze({
    orderDate: normalizeOrderDate(body.orderDate, businessToday),
    currencyCode: body.currencyCode as 'TWD' | 'MYR',
    customer: normalizeCustomer(body.customer),
    lines,
    ...amounts,
    issuanceVoucher: normalizeIssuanceVoucher(body.issuanceVoucher),
    remark: normalizeNullableText(body.remark, 'remark', 1000),
    isReplacementParts: normalizeOptionalBoolean(
      body.isReplacementParts,
      'isReplacementParts',
    ),
  })
}

/** Express 可能合并重复 Header；精确 UUID 正则会一并拒绝。 */
export function parseSalesOrderIdempotencyKey(value: unknown): string {
  return normalizeUuid(value, 'idempotencyKey')
}

export function isCanonicalSalesOrderActorId(value: unknown): value is string {
  return typeof value === 'string' && CANONICAL_UUID_V4_PATTERN.test(value)
}
