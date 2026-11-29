import { Injectable } from '@nestjs/common'

import { Prisma } from '../../../generated/prisma/client'
import { PrismaService } from '../../../infrastructure/database/prisma.service'
import { applyTransactionTimeouts } from '../../../infrastructure/database/transaction-timeouts'
import { buildKeywordSearch, sqlKeywordContains } from '../../../infrastructure/search/keyword-search'
import { DataScopeService, dataScopeFallback, resolveDataScopeActor } from '../../access-control/data-scope.service'
import {
  FUND_ACCOUNT_TARGETS,
  FUND_ADJUSTMENT_MODES,
  FUND_AMOUNT_STRATEGIES,
  FUND_BUSINESS_CATEGORIES,
  FUND_ENTRY_DIRECTIONS,
  formatFundMinor,
  parseFundAmountMinor,
} from '../domain'
import type {
  FundAccountSortOrder,
  FundAccountUserStatus,
} from './fund-account.contract'
import { normalizeFundMetadata } from './fund-metadata'
import {
  FUND_POSTING_ERROR_CODES,
  FundPostingError,
  type FundPostingErrorField,
} from './fund-posting.errors'
import {
  FUND_TRANSACTION_REVERSAL_STATUSES,
  FUND_TRANSACTION_SORT_FIELDS,
  type FundBatchGroupView,
  type FundPostingBatchDetailView,
  type FundSelfPostingTypeOptionList,
  type FundSelfTransactionListQuery,
  type FundSelfTransactionPage,
  type FundTransactionListQuery,
  type FundTransactionAccountView,
  type FundTransactionEntryView,
  type FundTransactionPage,
  type FundTransactionSharesView,
  type FundTransactionReversalStatus,
  type FundTransactionSortField,
  type FundTransactionView,
} from './fund-transaction.contract'
import { mapFundSelfTransactionView } from './fund-self.mapper'
import {
  FUND_SOURCE_KINDS,
  FUND_SOURCE_LINK_KINDS,
  FUND_SOURCE_CURRENT_RESOLVER_VERSION,
  type FundSourceKind,
  type FundSourceLinkKind,
} from './fund-source-snapshot'
import type { FundTransactionSourceView } from './fund-transaction.contract'
import { resolveFundTransactionSummary } from './fund-summary'

const UUID_V4_PATTERN =
  /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/u
const BATCH_KINDS = ['BUSINESS', 'MANUAL_ADJUSTMENT', 'REVERSAL'] as const
const SORT_ORDERS = ['asc', 'desc'] as const
const USER_STATUSES = ['ACTIVE', 'DISABLED'] as const

interface NormalizedFundTransactionListQuery {
  readonly page: number
  readonly pageSize: number
  readonly skip: number
  readonly accountId: string | null
  readonly userId: string | null
  readonly postingTypeId: string | null
  readonly businessCategory: (typeof FUND_BUSINESS_CATEGORIES)[number] | null
  readonly businessSourceId: string | null
  readonly direction: (typeof FUND_ENTRY_DIRECTIONS)[number] | null
  readonly businessNo: string | null
  readonly keyword: string | null
  readonly occurredFrom: Date | null
  readonly occurredTo: Date | null
  readonly reversalStatus: FundTransactionReversalStatus | null
  readonly sortBy: FundTransactionSortField
  readonly sortOrder: FundAccountSortOrder
}

interface CountDatabaseRow {
  readonly total: unknown
}

/** 逐分录分页结果：运营端本人流水仍按分录平铺，不参与财务侧分组。 */
interface FundTransactionRowPage {
  readonly items: readonly FundTransactionView[]
  readonly page: number
  readonly pageSize: number
  readonly total: number
}

/** 来源投影列：批次行与分录行共用同一套读取与校验。 */
interface SourceDatabaseColumns {
  readonly sourceKind: unknown
  readonly sourceHeadline: unknown
  readonly sourceSubjectName: unknown
  readonly sourceActionLabel: unknown
  readonly sourceCustomerName: unknown
  readonly sourceSupplierName: unknown
  readonly sourceDocumentNo: unknown
  readonly sourceLinkKind: unknown
  readonly sourceLinkId: unknown
  readonly sourceDetail: unknown
  readonly sourceResolverVersion: unknown
}

/** 账户与户主列：分组后的子行需要单独校验一次。 */
interface AccountDatabaseColumns {
  readonly accountId: unknown
  readonly ownerType: unknown
  readonly userId: unknown
  readonly username: unknown
  readonly displayName: unknown
  readonly avatarUrl: unknown
  readonly userStatus: unknown
}

interface TransactionEntryDatabaseRow extends AccountDatabaseColumns {
  readonly entryId: unknown
  readonly batchId: unknown
  readonly lineNo: unknown
  readonly accountTarget: unknown
  readonly direction: unknown
  readonly amountStrategy: unknown
  readonly amount: unknown
  readonly balanceBefore: unknown
  readonly balanceAfter: unknown
  readonly accountSequence: unknown
  readonly postedAt: unknown
}

interface TransactionGroupDatabaseRow extends SourceDatabaseColumns {
  readonly batchId: unknown
  readonly batchNo: unknown
  readonly batchKind: unknown
  readonly postingTypeId: unknown
  readonly postingTypeCode: unknown
  readonly postingTypeName: unknown
  readonly businessCategory: unknown
  readonly businessSourceId: unknown
  readonly businessSourceCode: unknown
  readonly businessSourceName: unknown
  readonly businessId: unknown
  readonly businessNo: unknown
  readonly summary: unknown
  readonly businessAmount: unknown
  readonly userShareRateSnapshot: unknown
  readonly companyShareRateSnapshot: unknown
  readonly businessOccurredAt: unknown
  readonly reversalStatus: unknown
  readonly postedAt: unknown
}

interface TransactionDatabaseRow extends SourceDatabaseColumns, AccountDatabaseColumns {
  readonly entryId: unknown
  readonly batchId: unknown
  readonly batchNo: unknown
  readonly batchKind: unknown
  readonly accountTarget: unknown
  readonly postingTypeId: unknown
  readonly postingTypeCode: unknown
  readonly postingTypeName: unknown
  readonly businessCategory: unknown
  readonly businessSourceId: unknown
  readonly businessSourceCode: unknown
  readonly businessSourceName: unknown
  readonly direction: unknown
  readonly amountStrategy: unknown
  readonly amount: unknown
  readonly balanceBefore: unknown
  readonly balanceAfter: unknown
  readonly accountSequence: unknown
  readonly businessAmount: unknown
  readonly userShareRateSnapshot: unknown
  readonly companyShareRateSnapshot: unknown
  readonly businessId: unknown
  readonly businessNo: unknown
  readonly summary: unknown
  readonly businessOccurredAt: unknown
  readonly adjustmentMode: unknown
  readonly reversalOfBatchId: unknown
  readonly reversalStatus: unknown
  readonly postedAt: unknown
}

function validationFailed(field: FundPostingErrorField): never {
  throw new FundPostingError(FUND_POSTING_ERROR_CODES.VALIDATION_FAILED, field)
}

function readPlainValues(input: unknown): Readonly<Record<string, unknown>> {
  if (typeof input !== 'object' || input === null || Array.isArray(input)) {
    return validationFailed('body')
  }
  const allowed = new Set([
    'page', 'pageSize', 'accountId', 'userId', 'postingTypeId',
    'businessCategory', 'businessSourceId', 'direction', 'businessNo', 'keyword',
    'occurredFrom', 'occurredTo', 'reversalStatus', 'sortBy', 'sortOrder',
  ])
  try {
    const prototype = Reflect.getPrototypeOf(input)
    if (prototype !== Object.prototype && prototype !== null) {
      return validationFailed('body')
    }
    const keys = Reflect.ownKeys(input)
    if (keys.some(key => typeof key !== 'string' || !allowed.has(key))) {
      return validationFailed('body')
    }
    return input as Readonly<Record<string, unknown>>
  }
  catch {
    return validationFailed('body')
  }
}

function normalizePositiveInteger(
  value: unknown,
  field: 'page' | 'pageSize',
  maximum: number,
): number {
  if (!Number.isSafeInteger(value) || Number(value) < 1 || Number(value) > maximum) {
    return validationFailed(field)
  }
  return Number(value)
}

function normalizeOptionalUuid(
  value: unknown,
  field: FundPostingErrorField,
): string | null {
  if (value === undefined) return null
  if (typeof value !== 'string' || !UUID_V4_PATTERN.test(value)) {
    return validationFailed(field)
  }
  return value
}

function normalizeOptionalText(value: unknown): string | null {
  if (value === undefined) return null
  if (typeof value !== 'string') return validationFailed('businessNo')
  const normalized = value.normalize('NFC').trim().replace(/\s+/gu, ' ')
  if (normalized.length === 0 || [...normalized].length > 128) {
    return validationFailed('businessNo')
  }
  return normalized
}

function normalizeOptionalKeyword(value: unknown): string | null {
  if (value === undefined) return null
  if (typeof value !== 'string') return validationFailed('keyword')
  const normalized = value.normalize('NFC').trim().replace(/\s+/gu, ' ')
  if (normalized.length === 0 || [...normalized].length > 128) {
    return validationFailed('keyword')
  }
  return normalized
}

function normalizeOptionalDate(
  value: unknown,
  field: 'occurredFrom' | 'occurredTo',
): Date | null {
  if (value === undefined) return null
  if (typeof value !== 'string') return validationFailed(field)
  const timestamp = Date.parse(value)
  if (!Number.isFinite(timestamp) || !/(?:Z|[+-]\d{2}:\d{2})$/u.test(value)) {
    return validationFailed(field)
  }
  return new Date(timestamp)
}

function optionalEnum<T extends string>(
  value: unknown,
  allowed: readonly T[],
  field: FundPostingErrorField,
): T | null {
  if (value === undefined) return null
  if (typeof value !== 'string' || !allowed.includes(value as T)) {
    return validationFailed(field)
  }
  return value as T
}

export function normalizeFundTransactionListQuery(
  input: FundTransactionListQuery,
): NormalizedFundTransactionListQuery {
  const values = readPlainValues(input)
  const page = normalizePositiveInteger(values.page ?? 1, 'page', 1_000_000)
  const pageSize = normalizePositiveInteger(values.pageSize ?? 20, 'pageSize', 100)
  const occurredFrom = normalizeOptionalDate(values.occurredFrom, 'occurredFrom')
  const occurredTo = normalizeOptionalDate(values.occurredTo, 'occurredTo')
  if (
    occurredFrom !== null
    && occurredTo !== null
    && occurredFrom.getTime() > occurredTo.getTime()
  ) {
    return validationFailed('businessOccurredAt')
  }

  return Object.freeze({
    page,
    pageSize,
    skip: (page - 1) * pageSize,
    accountId: normalizeOptionalUuid(values.accountId, 'accountId'),
    userId: normalizeOptionalUuid(values.userId, 'userId'),
    postingTypeId: normalizeOptionalUuid(values.postingTypeId, 'postingTypeId'),
    businessCategory: optionalEnum(
      values.businessCategory,
      FUND_BUSINESS_CATEGORIES,
      'businessCategory',
    ),
    businessSourceId: normalizeOptionalUuid(
      values.businessSourceId,
      'businessSourceId',
    ),
    direction: optionalEnum(values.direction, FUND_ENTRY_DIRECTIONS, 'direction'),
    businessNo: normalizeOptionalText(values.businessNo),
    keyword: normalizeOptionalKeyword(values.keyword),
    occurredFrom,
    occurredTo,
    reversalStatus: optionalEnum(
      values.reversalStatus,
      FUND_TRANSACTION_REVERSAL_STATUSES,
      'reversalStatus',
    ),
    sortBy: optionalEnum(
      values.sortBy ?? 'postedAt',
      FUND_TRANSACTION_SORT_FIELDS,
      'sortBy',
    ) ?? 'postedAt',
    sortOrder: optionalEnum(
      values.sortOrder ?? 'desc',
      SORT_ORDERS,
      'sortOrder',
    ) ?? 'desc',
  })
}

function reversalStatusSql(): Prisma.Sql {
  return Prisma.sql`
    CASE
      WHEN batch."kind" = 'REVERSAL'::"fund_posting_batch_kind"
        THEN 'NOT_APPLICABLE'
      WHEN COALESCE(reversal_total."amount", 0) = 0 THEN 'NONE'
      WHEN COALESCE(reversal_total."amount", 0) < ABS(batch."business_amount")
        THEN 'PARTIAL'
      ELSE 'FULL'
    END
  `
}

/**
 * 分录级条件：只和 `fund_ledger_entries` 有关。
 * 分组列表用它决定“这个批次是否命中”，同时也会作用到子行，
 * 保证 SELF 数据范围不会因为分组把公司腿一并展示出来。
 */
function transactionEntryConditions(
  query: NormalizedFundTransactionListQuery,
): Prisma.Sql[] {
  const conditions: Prisma.Sql[] = [Prisma.sql`TRUE`]
  if (query.accountId !== null) {
    conditions.push(Prisma.sql`entry."account_id" = CAST(${query.accountId} AS uuid)`)
  }
  if (query.direction !== null) {
    conditions.push(Prisma.sql`entry."direction" = CAST(${query.direction} AS "fund_entry_direction")`)
  }
  return conditions
}

/** 批次级条件：命中批次快照、来源投影与冲账状态。 */
function transactionBatchConditions(
  query: NormalizedFundTransactionListQuery,
): Prisma.Sql[] {
  const conditions: Prisma.Sql[] = [Prisma.sql`TRUE`]
  if (query.userId !== null) {
    conditions.push(Prisma.sql`batch."user_id" = CAST(${query.userId} AS uuid)`)
  }
  if (query.postingTypeId !== null) {
    conditions.push(Prisma.sql`batch."posting_type_id" = CAST(${query.postingTypeId} AS uuid)`)
  }
  if (query.businessCategory !== null) {
    conditions.push(Prisma.sql`batch."business_category_snapshot" = CAST(${query.businessCategory} AS "fund_business_category")`)
  }
  if (query.businessSourceId !== null) {
    conditions.push(Prisma.sql`batch."business_source_id" = CAST(${query.businessSourceId} AS uuid)`)
  }
  if (query.businessNo !== null) {
    conditions.push(Prisma.sql`POSITION(LOWER(${query.businessNo}) IN LOWER(COALESCE(batch."business_no", ''))) > 0`)
  }
  // 关键词跨摘要与来源快照：投影缺失时靠 COALESCE 回落到批次摘要，不会漏掉历史行。
  if (query.keyword !== null) {
    const variants = buildKeywordSearch(query.keyword).variants
    conditions.push(Prisma.sql`(
      ${sqlKeywordContains(Prisma.sql`batch."summary"`, variants)}
      OR ${sqlKeywordContains(Prisma.sql`batch."business_no"`, variants)}
      OR ${sqlKeywordContains(Prisma.sql`source."headline"`, variants)}
      OR ${sqlKeywordContains(Prisma.sql`source."customer_name"`, variants)}
      OR ${sqlKeywordContains(Prisma.sql`source."supplier_name"`, variants)}
      OR ${sqlKeywordContains(Prisma.sql`source."document_no"`, variants)}
    )`)
  }
  if (query.occurredFrom !== null) {
    conditions.push(Prisma.sql`batch."business_occurred_at" >= ${query.occurredFrom}`)
  }
  if (query.occurredTo !== null) {
    conditions.push(Prisma.sql`batch."business_occurred_at" <= ${query.occurredTo}`)
  }
  if (query.reversalStatus !== null) {
    conditions.push(Prisma.sql`${reversalStatusSql()} = ${query.reversalStatus}`)
  }

  return conditions
}

const REVERSAL_TOTAL_JOIN = Prisma.sql`
  LEFT JOIN (
    SELECT
      reversal."reversal_of_batch_id" AS "originalBatchId",
      SUM(ABS(reversal."business_amount")) AS "amount"
    FROM "fund_posting_batches" AS reversal
    WHERE reversal."kind" = 'REVERSAL'::"fund_posting_batch_kind"
    GROUP BY reversal."reversal_of_batch_id"
  ) AS reversal_total ON reversal_total."originalBatchId" = batch."id"
`

/** 分录行的完整来源：批次 + 账户 + 户主 + 来源投影。 */
function transactionFromWhereSql(
  query: NormalizedFundTransactionListQuery,
): Prisma.Sql {
  const conditions = [
    ...transactionBatchConditions(query),
    ...transactionEntryConditions(query),
  ]
  return Prisma.sql`
    FROM "fund_ledger_entries" AS entry
    INNER JOIN "fund_posting_batches" AS batch ON batch."id" = entry."batch_id"
    INNER JOIN "fund_accounts" AS account ON account."id" = entry."account_id"
    LEFT JOIN "users" AS owner_user ON owner_user."id" = account."user_id"
    LEFT JOIN "user_profiles" AS owner_profile ON owner_profile."user_id" = owner_user."id"
    LEFT JOIN "fund_posting_batch_sources" AS source ON source."batch_id" = batch."id"
    ${REVERSAL_TOTAL_JOIN}
    WHERE ${Prisma.join(conditions, ' AND ')}
  `
}

/**
 * 按批次分页时只取命中批次的 id。
 *
 * 分录级条件放进 EXISTS：这样「筛选公司账户」不会把用户腿的分录一起带出来，
 * 也不会因为 JOIN 分录产生重复批次。
 */
function transactionBatchFromWhereSql(
  query: NormalizedFundTransactionListQuery,
): Prisma.Sql {
  const batchConditions = transactionBatchConditions(query)
  const entryConditions = transactionEntryConditions(query)
  return Prisma.sql`
    FROM "fund_posting_batches" AS batch
    LEFT JOIN "fund_posting_batch_sources" AS source ON source."batch_id" = batch."id"
    ${REVERSAL_TOTAL_JOIN}
    WHERE ${Prisma.join(batchConditions, ' AND ')}
      AND EXISTS (
        SELECT 1 FROM "fund_ledger_entries" AS entry
        WHERE entry."batch_id" = batch."id"
          AND ${Prisma.join(entryConditions, ' AND ')}
      )
  `
}

/**
 * 排序使用固定 SQL 片段而不是拼接列名：字段来自白名单，SQL 文本里不出现动态标识符。
 */
const TRANSACTION_ORDER_SQL: Readonly<Record<
  FundTransactionSortField,
  { readonly asc: Prisma.Sql, readonly desc: Prisma.Sql }
>> = {
  // 兜底键用批次号 + 行号：同一事务写入的批次共享 posted_at，
  // 用随机 uuid 兜底会让账户流水序号看起来乱序。
  postedAt: {
    asc: Prisma.sql`entry."posted_at" ASC, batch."batch_no" ASC, entry."line_no" ASC`,
    desc: Prisma.sql`entry."posted_at" DESC, batch."batch_no" DESC, entry."line_no" DESC`,
  },
  businessOccurredAt: {
    asc: Prisma.sql`batch."business_occurred_at" ASC, batch."batch_no" ASC, entry."line_no" ASC`,
    desc: Prisma.sql`batch."business_occurred_at" DESC, batch."batch_no" DESC, entry."line_no" DESC`,
  },
  amount: {
    asc: Prisma.sql`entry."amount" ASC, batch."batch_no" ASC, entry."line_no" ASC`,
    desc: Prisma.sql`entry."amount" DESC, batch."batch_no" DESC, entry."line_no" DESC`,
  },
}

/**
 * 批次排序：金额维度只能按业务总额比较——一条流水分组后没有“那一条分录金额”。
 */
const TRANSACTION_BATCH_ORDER_SQL: Readonly<Record<
  FundTransactionSortField,
  { readonly asc: Prisma.Sql, readonly desc: Prisma.Sql }
>> = {
  postedAt: {
    asc: Prisma.sql`batch."posted_at" ASC, batch."batch_no" ASC`,
    desc: Prisma.sql`batch."posted_at" DESC, batch."batch_no" DESC`,
  },
  businessOccurredAt: {
    asc: Prisma.sql`batch."business_occurred_at" ASC, batch."batch_no" ASC`,
    desc: Prisma.sql`batch."business_occurred_at" DESC, batch."batch_no" DESC`,
  },
  amount: {
    asc: Prisma.sql`ABS(batch."business_amount") ASC, batch."batch_no" ASC`,
    desc: Prisma.sql`ABS(batch."business_amount") DESC, batch."batch_no" DESC`,
  },
}

function transactionOrderSql(
  query: NormalizedFundTransactionListQuery,
): Prisma.Sql {
  return TRANSACTION_ORDER_SQL[query.sortBy][query.sortOrder]
}

function transactionBatchOrderSql(
  query: NormalizedFundTransactionListQuery,
): Prisma.Sql {
  return TRANSACTION_BATCH_ORDER_SQL[query.sortBy][query.sortOrder]
}

function decimalString(value: unknown): string {
  if (!Prisma.Decimal.isDecimal(value)) {
    throw new FundPostingError(FUND_POSTING_ERROR_CODES.INTERNAL_ERROR)
  }
  return value.toFixed(2)
}

function nullableDecimalString(value: unknown): string | null {
  return value === null ? null : decimalString(value)
}

function requiredString(value: unknown): string {
  if (typeof value !== 'string' || value.length === 0) {
    throw new FundPostingError(FUND_POSTING_ERROR_CODES.INTERNAL_ERROR)
  }
  return value
}

function nullableString(value: unknown): string | null {
  return value === null ? null : requiredString(value)
}

function requiredDate(value: unknown): Date {
  if (!(value instanceof Date) || !Number.isFinite(value.getTime())) {
    throw new FundPostingError(FUND_POSTING_ERROR_CODES.INTERNAL_ERROR)
  }
  return value
}

function requiredEnum<T extends string>(value: unknown, allowed: readonly T[]): T {
  if (typeof value !== 'string' || !allowed.includes(value as T)) {
    throw new FundPostingError(FUND_POSTING_ERROR_CODES.INTERNAL_ERROR)
  }
  return value as T
}

/**
 * 投影 detail 是标的数组；损坏的 JSON 直接失败关闭，
 * 不把任意结构透给前端渲染。
 */
function mapSourceDetails(
  value: unknown,
): readonly { readonly label: string, readonly value: string }[] {
  if (!Array.isArray(value)) {
    throw new FundPostingError(FUND_POSTING_ERROR_CODES.INTERNAL_ERROR)
  }
  return Object.freeze(value.map((item: unknown) => {
    if (typeof item !== 'object' || item === null || Array.isArray(item)) {
      throw new FundPostingError(FUND_POSTING_ERROR_CODES.INTERNAL_ERROR)
    }
    const record = item as Record<string, unknown>
    return Object.freeze({
      label: requiredString(record.label),
      value: requiredString(record.value),
    })
  }))
}

/**
 * 投影缺失（历史批次未回填）时返回 null，由前端回退到批次摘要；
 * 不用空对象表示，避免“有来源但全空”与“没有来源”混为一谈。
 */
function mapTransactionSource(
  row: SourceDatabaseColumns,
): FundTransactionSourceView | null {
  // LEFT JOIN 未命中时列值为 null；历史批次回填前都走这条分支。
  if (row.sourceKind === null || row.sourceKind === undefined) return null

  const linkKind = row.sourceLinkKind === null
    ? null
    : requiredEnum<FundSourceLinkKind>(row.sourceLinkKind, FUND_SOURCE_LINK_KINDS)
  const linkId = nullableString(row.sourceLinkId)
  if ((linkKind === null) !== (linkId === null)) {
    throw new FundPostingError(FUND_POSTING_ERROR_CODES.INTERNAL_ERROR)
  }
  if (typeof row.sourceResolverVersion !== 'number') {
    throw new FundPostingError(FUND_POSTING_ERROR_CODES.INTERNAL_ERROR)
  }

  return Object.freeze({
    kind: requiredEnum<FundSourceKind>(row.sourceKind, FUND_SOURCE_KINDS),
    headline: requiredString(row.sourceHeadline),
    subjectName: nullableString(row.sourceSubjectName),
    actionLabel: nullableString(row.sourceActionLabel),
    customerName: nullableString(row.sourceCustomerName),
    supplierName: nullableString(row.sourceSupplierName),
    documentNo: nullableString(row.sourceDocumentNo),
    link: linkKind === null || linkId === null
      ? null
      : Object.freeze({ kind: linkKind, id: linkId }),
    details: mapSourceDetails(row.sourceDetail),
    resolved: row.sourceResolverVersion >= FUND_SOURCE_CURRENT_RESOLVER_VERSION,
  })
}

/** 账户与户主的形状校验：USER 账户必须有户主，COMPANY 账户必须没有。 */
function mapAccountView(
  row: AccountDatabaseColumns,
): FundTransactionAccountView {
  const ownerType = requiredEnum(row.ownerType, ['USER', 'COMPANY'] as const)
  const userId = nullableString(row.userId)
  const username = nullableString(row.username)
  const displayName = nullableString(row.displayName)
  const avatarUrl = nullableString(row.avatarUrl)
  const userStatus = row.userStatus === null
    ? null
    : requiredEnum(row.userStatus, USER_STATUSES)
  if (
    (ownerType === 'USER' && (
      userId === null || username === null || displayName === null || userStatus === null
    ))
    || (ownerType === 'COMPANY' && (
      userId !== null || username !== null || displayName !== null || userStatus !== null
    ))
  ) {
    throw new FundPostingError(FUND_POSTING_ERROR_CODES.INTERNAL_ERROR)
  }

  return Object.freeze({
    id: requiredString(row.accountId),
    ownerType,
    user: userId === null ? null : Object.freeze({
      id: userId,
      username: username as string,
      displayName: displayName as string,
      avatarUrl,
      status: userStatus as FundAccountUserStatus,
    }),
  })
}

function mapTransactionEntryRow(
  row: TransactionEntryDatabaseRow,
): FundTransactionEntryView {
  if (typeof row.lineNo !== 'number' || !Number.isInteger(row.lineNo) || row.lineNo < 1) {
    throw new FundPostingError(FUND_POSTING_ERROR_CODES.INTERNAL_ERROR)
  }
  if (typeof row.accountSequence !== 'bigint' || row.accountSequence < 1n) {
    throw new FundPostingError(FUND_POSTING_ERROR_CODES.INTERNAL_ERROR)
  }

  return Object.freeze({
    // 分组行与分录行共用 row-key，父行用 batchId、子行用 entryId。
    id: requiredString(row.entryId),
    entryId: requiredString(row.entryId),
    lineNo: row.lineNo,
    account: mapAccountView(row),
    accountTarget: requiredEnum(row.accountTarget, FUND_ACCOUNT_TARGETS),
    direction: requiredEnum(row.direction, FUND_ENTRY_DIRECTIONS),
    amountStrategy: requiredEnum(row.amountStrategy, FUND_AMOUNT_STRATEGIES),
    amount: decimalString(row.amount),
    balanceBefore: decimalString(row.balanceBefore),
    balanceAfter: decimalString(row.balanceAfter),
    accountSequence: row.accountSequence.toString(),
    postedAt: requiredDate(row.postedAt).toISOString(),
  })
}

function mapBatchGroupRow(
  row: TransactionGroupDatabaseRow,
  entries: readonly FundTransactionEntryView[],
  shares: FundTransactionSharesView,
): FundBatchGroupView {
  const postingTypeCode = requiredString(row.postingTypeCode)
  const businessNo = nullableString(row.businessNo)

  return Object.freeze({
    id: requiredString(row.batchId),
    batchId: requiredString(row.batchId),
    batchNo: requiredString(row.batchNo),
    batchKind: requiredEnum(row.batchKind, BATCH_KINDS),
    postingTypeId: requiredString(row.postingTypeId),
    postingTypeCode,
    postingTypeName: requiredString(row.postingTypeName),
    businessCategory: requiredEnum(row.businessCategory, FUND_BUSINESS_CATEGORIES),
    businessSourceId: requiredString(row.businessSourceId),
    businessSourceCode: requiredString(row.businessSourceCode),
    businessSourceName: requiredString(row.businessSourceName),
    businessId: requiredString(row.businessId),
    businessNo,
    summary: resolveFundTransactionSummary({
      postingTypeCode,
      businessNo,
      summary: requiredString(row.summary),
    }),
    businessAmount: decimalString(row.businessAmount),
    userShareRateSnapshot: nullableDecimalString(row.userShareRateSnapshot),
    companyShareRateSnapshot: nullableDecimalString(row.companyShareRateSnapshot),
    businessOccurredAt: requiredDate(row.businessOccurredAt).toISOString(),
    reversalStatus: requiredEnum(
      row.reversalStatus,
      FUND_TRANSACTION_REVERSAL_STATUSES,
    ),
    postedAt: requiredDate(row.postedAt).toISOString(),
    source: mapTransactionSource(row),
    entries: Object.freeze(entries),
    shares,
  })
}

function mapTransactionRow(row: TransactionDatabaseRow): FundTransactionView {
  const account = mapAccountView(row)
  if (typeof row.accountSequence !== 'bigint' || row.accountSequence < 1n) {
    throw new FundPostingError(FUND_POSTING_ERROR_CODES.INTERNAL_ERROR)
  }

  return Object.freeze({
    entryId: requiredString(row.entryId),
    batchId: requiredString(row.batchId),
    batchNo: requiredString(row.batchNo),
    batchKind: requiredEnum(row.batchKind, BATCH_KINDS),
    account,
    accountTarget: requiredEnum(row.accountTarget, FUND_ACCOUNT_TARGETS),
    postingTypeId: requiredString(row.postingTypeId),
    postingTypeCode: requiredString(row.postingTypeCode),
    postingTypeName: requiredString(row.postingTypeName),
    businessCategory: requiredEnum(row.businessCategory, FUND_BUSINESS_CATEGORIES),
    businessSourceId: requiredString(row.businessSourceId),
    businessSourceCode: requiredString(row.businessSourceCode),
    businessSourceName: requiredString(row.businessSourceName),
    direction: requiredEnum(row.direction, FUND_ENTRY_DIRECTIONS),
    amountStrategy: requiredEnum(row.amountStrategy, FUND_AMOUNT_STRATEGIES),
    amount: decimalString(row.amount),
    balanceBefore: decimalString(row.balanceBefore),
    balanceAfter: decimalString(row.balanceAfter),
    accountSequence: row.accountSequence.toString(),
    businessAmount: decimalString(row.businessAmount),
    userShareRateSnapshot: nullableDecimalString(row.userShareRateSnapshot),
    companyShareRateSnapshot: nullableDecimalString(row.companyShareRateSnapshot),
    businessId: requiredString(row.businessId),
    businessNo: nullableString(row.businessNo),
    summary: resolveFundTransactionSummary({
      postingTypeCode: requiredString(row.postingTypeCode),
      businessNo: nullableString(row.businessNo),
      summary: requiredString(row.summary),
    }),
    businessOccurredAt: requiredDate(row.businessOccurredAt).toISOString(),
    adjustmentMode: row.adjustmentMode === null
      ? null
      : requiredEnum(row.adjustmentMode, FUND_ADJUSTMENT_MODES),
    reversalOfBatchId: nullableString(row.reversalOfBatchId),
    reversalStatus: requiredEnum(
      row.reversalStatus,
      FUND_TRANSACTION_REVERSAL_STATUSES,
    ),
    postedAt: requiredDate(row.postedAt).toISOString(),
    source: mapTransactionSource(row),
  })
}

function safeTotal(value: unknown): number {
  if (typeof value !== 'bigint' || value < 0n || value > BigInt(Number.MAX_SAFE_INTEGER)) {
    throw new FundPostingError(FUND_POSTING_ERROR_CODES.INTERNAL_ERROR)
  }
  return Number(value)
}

function absoluteAmount(value: string): string {
  const minor = parseFundAmountMinor(value)
  return formatFundMinor(minor < 0n ? -minor : minor)
}

/** 资金流水读取使用历史快照，不回查当前类型、来源名称或当前分成比例。 */
@Injectable()
export class FundTransactionQueryService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly dataScope: DataScopeService = dataScopeFallback(),
  ) {}

  /**
   * 财务列表按数据范围收窄；SELF 下客户端传入的 accountId/userId 一律忽略，
   * 先按会话解析本人账户再强制按 account_id 过滤，未开户返回空页。
   */
  async listTransactions(
    input: FundTransactionListQuery,
    actorUserId: string = resolveDataScopeActor(),
  ): Promise<FundTransactionPage> {
    const scope = await this.dataScope.resolve(actorUserId)
    if (scope === 'ALL') {
      return this.queryTransactionGroups(input)
    }

    const account = await this.prisma.fundAccount.findUnique({
      where: { userId: actorUserId },
      select: { id: true },
    })
    if (account === null) {
      const query = normalizeFundTransactionListQuery({
        ...input,
        accountId: undefined,
        userId: undefined,
      })
      return Object.freeze({
        items: Object.freeze([]),
        page: query.page,
        pageSize: query.pageSize,
        total: 0,
      })
    }
    return this.queryTransactionGroups({
      ...input,
      accountId: account.id,
    })
  }

  /**
   * 财务列表按批次分页：一个批次一行，展开看该批次的全部分录。
   *
   * 分录级筛选（账户、方向）同时作用于“批次是否命中”和“返回哪些分录”，
   * 因此 SELF 数据范围不会因为分组把公司腿一并暴露。
   */
  private async queryTransactionGroups(
    input: FundTransactionListQuery,
  ): Promise<FundTransactionPage> {
    const query = normalizeFundTransactionListQuery(input)
    try {
      return await this.prisma.$transaction(async (transaction) => {
        await applyTransactionTimeouts(transaction)
        const batchFromWhere = transactionBatchFromWhereSql(query)
        const countRows = await transaction.$queryRaw<CountDatabaseRow[]>(
          Prisma.sql`SELECT COUNT(*)::bigint AS "total" ${batchFromWhere}`,
        )
        if (countRows.length !== 1) {
          throw new FundPostingError(FUND_POSTING_ERROR_CODES.INTERNAL_ERROR)
        }
        const total = safeTotal(countRows[0]?.total)
        if (total === 0) {
          return Object.freeze({
            items: Object.freeze([]),
            page: query.page,
            pageSize: query.pageSize,
            total: 0,
          })
        }

        const batchRows = await transaction.$queryRaw<Array<{ readonly batchId: unknown }>>(
          Prisma.sql`
            SELECT batch."id" AS "batchId"
            ${batchFromWhere}
            ORDER BY ${transactionBatchOrderSql(query)}
            OFFSET ${query.skip}
            LIMIT ${query.pageSize}
          `,
        )
        const batchIds = batchRows.map(row => requiredString(row.batchId))
        if (batchIds.length === 0) {
          return Object.freeze({
            items: Object.freeze([]),
            page: query.page,
            pageSize: query.pageSize,
            total,
          })
        }

        const matchedIds = Prisma.join(
          batchIds.map(id => Prisma.sql`CAST(${id} AS uuid)`),
          ', ',
        )
        const rows = await transaction.$queryRaw<TransactionEntryDatabaseRow[]>(
          Prisma.sql`
            SELECT
              entry."id" AS "entryId",
              batch."id" AS "batchId",
              entry."line_no" AS "lineNo",
              account."id" AS "accountId",
              account."owner_type"::text AS "ownerType",
              owner_user."id" AS "userId",
              owner_user."username",
              owner_user."display_name" AS "displayName",
              owner_profile."avatar_url" AS "avatarUrl",
              owner_user."status"::text AS "userStatus",
              entry."account_target"::text AS "accountTarget",
              entry."direction"::text AS "direction",
              entry."amount_strategy"::text AS "amountStrategy",
              entry."amount",
              entry."balance_before" AS "balanceBefore",
              entry."balance_after" AS "balanceAfter",
              entry."account_sequence" AS "accountSequence",
              entry."posted_at" AS "postedAt"
            FROM "fund_ledger_entries" AS entry
            INNER JOIN "fund_posting_batches" AS batch ON batch."id" = entry."batch_id"
            INNER JOIN "fund_accounts" AS account ON account."id" = entry."account_id"
            LEFT JOIN "users" AS owner_user ON owner_user."id" = account."user_id"
            LEFT JOIN "user_profiles" AS owner_profile ON owner_profile."user_id" = owner_user."id"
            WHERE batch."id" IN (${matchedIds})
              AND ${Prisma.join(transactionEntryConditions(query), ' AND ')}
            ORDER BY entry."batch_id", entry."line_no", entry."id"
          `,
        )
        const entriesByBatch = new Map<string, FundTransactionEntryView[]>()
        for (const row of rows) {
          const entry = mapTransactionEntryRow(row)
          const bucket = entriesByBatch.get(requiredString(row.batchId))
          if (bucket === undefined) entriesByBatch.set(requiredString(row.batchId), [entry])
          else bucket.push(entry)
        }

        // 父行的批次级字段单独查一次，保证页内批次即使没有分录也能失败关闭。
        const groupRows = await transaction.$queryRaw<TransactionGroupDatabaseRow[]>(
          Prisma.sql`
            SELECT
              batch."id" AS "batchId",
              batch."batch_no" AS "batchNo",
              batch."kind"::text AS "batchKind",
              batch."posting_type_id" AS "postingTypeId",
              batch."posting_type_code_snapshot" AS "postingTypeCode",
              batch."posting_type_name_snapshot" AS "postingTypeName",
              batch."business_category_snapshot"::text AS "businessCategory",
              batch."business_source_id" AS "businessSourceId",
              batch."business_source_code_snapshot" AS "businessSourceCode",
              batch."business_source_name_snapshot" AS "businessSourceName",
              batch."business_id" AS "businessId",
              batch."business_no" AS "businessNo",
              batch."summary",
              batch."business_amount" AS "businessAmount",
              batch."user_share_rate_snapshot" AS "userShareRateSnapshot",
              batch."company_share_rate_snapshot" AS "companyShareRateSnapshot",
              batch."business_occurred_at" AS "businessOccurredAt",
              ${reversalStatusSql()} AS "reversalStatus",
              batch."posted_at" AS "postedAt",
              source."source_kind"::text AS "sourceKind",
              source."headline" AS "sourceHeadline",
              source."subject_name" AS "sourceSubjectName",
              source."action_label" AS "sourceActionLabel",
              source."customer_name" AS "sourceCustomerName",
              source."supplier_name" AS "sourceSupplierName",
              source."document_no" AS "sourceDocumentNo",
              source."link_kind" AS "sourceLinkKind",
              source."link_id" AS "sourceLinkId",
              source."detail" AS "sourceDetail",
              source."resolver_version" AS "sourceResolverVersion"
            ${transactionBatchFromWhereSql(query)}
              AND batch."id" IN (${matchedIds})
          `,
        )
        // 分摊归属必须按批次的全部分录判断：分录级筛选（账户/方向）会裁掉另一条腿，
        // 用裁剪后的 entries 推断会把分账批次误报成「公司独担」。
        const shareRows = await transaction.$queryRaw<Array<{
          readonly batchId: unknown
          readonly accountTarget: unknown
          readonly displayName: unknown
          readonly avatarUrl: unknown
        }>>(Prisma.sql`
          SELECT
            entry."batch_id" AS "batchId",
            entry."account_target"::text AS "accountTarget",
            owner_user."display_name" AS "displayName",
            owner_profile."avatar_url" AS "avatarUrl"
          FROM "fund_ledger_entries" AS entry
          INNER JOIN "fund_accounts" AS account ON account."id" = entry."account_id"
          LEFT JOIN "users" AS owner_user ON owner_user."id" = account."user_id"
          LEFT JOIN "user_profiles" AS owner_profile ON owner_profile."user_id" = owner_user."id"
          WHERE entry."batch_id" IN (${matchedIds})
          ORDER BY entry."batch_id", entry."line_no"
        `)
        const sharesByBatch = new Map<string, FundTransactionSharesView>()
        for (const row of shareRows) {
          const batchId = requiredString(row.batchId)
          const target = requiredEnum(row.accountTarget, FUND_ACCOUNT_TARGETS)
          const current = sharesByBatch.get(batchId) ?? {
            hasUser: false,
            hasCompany: false,
            user: null,
          }
          const displayName = row.displayName === null ? null : requiredString(row.displayName)
          sharesByBatch.set(batchId, Object.freeze({
            hasUser: current.hasUser || target === 'USER',
            hasCompany: current.hasCompany || target === 'COMPANY',
            user: current.user ?? (target === 'USER' && displayName !== null
              ? Object.freeze({
                  displayName,
                  avatarUrl: row.avatarUrl === null ? null : requiredString(row.avatarUrl),
                })
              : null),
          }))
        }

        const groupByBatch = new Map(
          groupRows.map(row => [requiredString(row.batchId), row] as const),
        )
        const items = batchIds.map((batchId) => {
          const group = groupByBatch.get(batchId)
          const entries = entriesByBatch.get(batchId)
          const shares = sharesByBatch.get(batchId)
          if (group === undefined || entries === undefined || shares === undefined) {
            throw new FundPostingError(FUND_POSTING_ERROR_CODES.INTERNAL_ERROR)
          }
          return mapBatchGroupRow(group, entries, shares)
        })

        return Object.freeze({
          items: Object.freeze(items),
          page: query.page,
          pageSize: query.pageSize,
          total,
        })
      })
    }
    catch (error) {
      if (error instanceof FundPostingError) throw error
      throw new FundPostingError(FUND_POSTING_ERROR_CODES.INTERNAL_ERROR)
    }
  }

  private async queryTransactions(
    input: FundTransactionListQuery,
  ): Promise<FundTransactionRowPage> {
    const query = normalizeFundTransactionListQuery(input)
    try {
      return await this.prisma.$transaction(async (transaction) => {
        await applyTransactionTimeouts(transaction)
        const fromWhere = transactionFromWhereSql(query)
        const countRows = await transaction.$queryRaw<CountDatabaseRow[]>(
          Prisma.sql`SELECT COUNT(*)::bigint AS "total" ${fromWhere}`,
        )
        if (countRows.length !== 1) {
          throw new FundPostingError(FUND_POSTING_ERROR_CODES.INTERNAL_ERROR)
        }
        const rows = await transaction.$queryRaw<TransactionDatabaseRow[]>(
          Prisma.sql`
            SELECT
              entry."id" AS "entryId",
              batch."id" AS "batchId",
              batch."batch_no" AS "batchNo",
              batch."kind"::text AS "batchKind",
              account."id" AS "accountId",
              account."owner_type"::text AS "ownerType",
              owner_user."id" AS "userId",
              owner_user."username",
              owner_user."display_name" AS "displayName",
              owner_profile."avatar_url" AS "avatarUrl",
              owner_user."status"::text AS "userStatus",
              entry."account_target"::text AS "accountTarget",
              batch."posting_type_id" AS "postingTypeId",
              batch."posting_type_code_snapshot" AS "postingTypeCode",
              batch."posting_type_name_snapshot" AS "postingTypeName",
              batch."business_category_snapshot"::text AS "businessCategory",
              batch."business_source_id" AS "businessSourceId",
              batch."business_source_code_snapshot" AS "businessSourceCode",
              batch."business_source_name_snapshot" AS "businessSourceName",
              entry."direction"::text AS "direction",
              entry."amount_strategy"::text AS "amountStrategy",
              entry."amount",
              entry."balance_before" AS "balanceBefore",
              entry."balance_after" AS "balanceAfter",
              entry."account_sequence" AS "accountSequence",
              batch."business_amount" AS "businessAmount",
              batch."user_share_rate_snapshot" AS "userShareRateSnapshot",
              batch."company_share_rate_snapshot" AS "companyShareRateSnapshot",
              batch."business_id" AS "businessId",
              batch."business_no" AS "businessNo",
              batch."summary",
              batch."business_occurred_at" AS "businessOccurredAt",
              batch."adjustment_mode"::text AS "adjustmentMode",
              batch."reversal_of_batch_id" AS "reversalOfBatchId",
              ${reversalStatusSql()} AS "reversalStatus",
              entry."posted_at" AS "postedAt",
              source."source_kind"::text AS "sourceKind",
              source."headline" AS "sourceHeadline",
              source."subject_name" AS "sourceSubjectName",
              source."action_label" AS "sourceActionLabel",
              source."customer_name" AS "sourceCustomerName",
              source."supplier_name" AS "sourceSupplierName",
              source."document_no" AS "sourceDocumentNo",
              source."link_kind" AS "sourceLinkKind",
              source."link_id" AS "sourceLinkId",
              source."detail" AS "sourceDetail",
              source."resolver_version" AS "sourceResolverVersion"
            ${fromWhere}
            ORDER BY ${transactionOrderSql(query)}
            OFFSET ${query.skip}
            LIMIT ${query.pageSize}
          `,
        )
        return Object.freeze({
          items: Object.freeze(rows.map(mapTransactionRow)),
          page: query.page,
          pageSize: query.pageSize,
          total: safeTotal(countRows[0]?.total),
        })
      })
    }
    catch (error) {
      if (error instanceof FundPostingError) throw error
      throw new FundPostingError(FUND_POSTING_ERROR_CODES.INTERNAL_ERROR)
    }
  }

  async getBatchDetail(
    batchId: string,
    actorUserId: string = resolveDataScopeActor(),
  ): Promise<FundPostingBatchDetailView> {
    if (!UUID_V4_PATTERN.test(batchId)) return validationFailed('originalBatchId')
    const scope = await this.dataScope.resolve(actorUserId)
    try {
      return await this.prisma.$transaction(async (transaction) => {
        await applyTransactionTimeouts(transaction)
        const batch = await transaction.fundPostingBatch.findUnique({
          where: { id: batchId },
          include: {
            user: {
              select: {
                id: true,
                username: true,
                displayName: true,
                profile: { select: { avatarUrl: true } },
                status: true,
              },
            },
            entries: {
              orderBy: [{ lineNo: 'asc' }, { id: 'asc' }],
              include: {
                account: {
                  include: {
                    user: {
                      select: {
                        id: true,
                        username: true,
                        displayName: true,
                        profile: { select: { avatarUrl: true } },
                        status: true,
                      },
                    },
                  },
                },
              },
            },
            sourceSnapshot: true,
          },
        })
        if (batch === null) {
          throw new FundPostingError(
            FUND_POSTING_ERROR_CODES.POSTING_BATCH_NOT_FOUND,
          )
        }
        // SELF 只能看到归属本人的批次，且只返回本人账户分录（不透出同批次公司分录）。
        const entries = scope === 'SELF'
          ? batch.entries.filter(entry => entry.account.userId === actorUserId)
          : batch.entries
        if (scope === 'SELF' && (batch.userId !== actorUserId || entries.length === 0)) {
          throw new FundPostingError(
            FUND_POSTING_ERROR_CODES.POSTING_BATCH_NOT_FOUND,
          )
        }
        const originalBatchId = batch.reversalOfBatchId ?? batch.id
        const original = await transaction.fundPostingBatch.findUnique({
          where: { id: originalBatchId },
          select: {
            id: true,
            batchNo: true,
            businessAmount: true,
            reversalBatches: {
              orderBy: [{ postedAt: 'asc' }, { id: 'asc' }],
              select: {
                id: true,
                batchNo: true,
                businessAmount: true,
                reversalReason: true,
                actorUserId: true,
                actor: { select: { displayName: true, profile: { select: { avatarUrl: true } } } },
                postedAt: true,
              },
            },
          },
        })
        if (original === null) {
          throw new FundPostingError(FUND_POSTING_ERROR_CODES.INTERNAL_ERROR)
        }

        const originalAmount = absoluteAmount(original.businessAmount.toFixed(2))
        const originalMinor = parseFundAmountMinor(originalAmount)
        const reversedMinor = original.reversalBatches.reduce(
          (total, reversal) => total + parseFundAmountMinor(
            absoluteAmount(reversal.businessAmount.toFixed(2)),
          ),
          0n,
        )
        if (reversedMinor < 0n || reversedMinor > originalMinor) {
          throw new FundPostingError(
            FUND_POSTING_ERROR_CODES.REVERSAL_SNAPSHOT_INVALID,
          )
        }
        const reversalStatus = reversedMinor === 0n
          ? 'NONE'
          : reversedMinor === originalMinor ? 'FULL' : 'PARTIAL'

        return Object.freeze({
          id: batch.id,
          batchNo: batch.batchNo,
          kind: batch.kind,
          postingTypeId: batch.postingTypeId,
          postingTypeCode: batch.postingTypeCodeSnapshot,
          postingTypeName: batch.postingTypeNameSnapshot,
          businessCategory: batch.businessCategorySnapshot,
          businessSourceId: batch.businessSourceId,
          businessSourceCode: batch.businessSourceCodeSnapshot,
          businessSourceName: batch.businessSourceNameSnapshot,
          ruleVersionId: batch.ruleVersionId,
          ruleRevision: batch.ruleRevisionSnapshot,
          user: batch.user === null ? null : Object.freeze({
            id: batch.user.id,
            username: batch.user.username,
            displayName: batch.user.displayName,
            avatarUrl: batch.user.profile?.avatarUrl ?? null,
            status: batch.user.status,
          }),
          businessAmount: batch.businessAmount.toFixed(2),
          currency: 'CNY',
          userShareRateSnapshot: batch.userShareRateSnapshot?.toFixed(2) ?? null,
          companyShareRateSnapshot:
            batch.companyShareRateSnapshot?.toFixed(2) ?? null,
          businessId: batch.businessId,
          businessNo: batch.businessNo,
          summary: resolveFundTransactionSummary({
            postingTypeCode: batch.postingTypeCodeSnapshot,
            businessNo: batch.businessNo,
            summary: batch.summary,
          }),
          metadata: normalizeFundMetadata(batch.metadata),
          businessOccurredAt: batch.businessOccurredAt.toISOString(),
          adjustmentMode: batch.adjustmentMode,
          reversalOfBatchId: batch.reversalOfBatchId,
          reversalReason: batch.reversalReason,
          actorUserId: batch.actorUserId,
          requestId: batch.requestId,
          correlationId: batch.correlationId,
          postedAt: batch.postedAt.toISOString(),
          source: batch.sourceSnapshot === null || batch.sourceSnapshot === undefined
            ? null
            : Object.freeze({
                kind: requiredEnum<FundSourceKind>(
                  batch.sourceSnapshot.sourceKind,
                  FUND_SOURCE_KINDS,
                ),
                headline: batch.sourceSnapshot.headline,
                subjectName: batch.sourceSnapshot.subjectName,
                actionLabel: batch.sourceSnapshot.actionLabel,
                customerName: batch.sourceSnapshot.customerName,
                supplierName: batch.sourceSnapshot.supplierName,
                documentNo: batch.sourceSnapshot.documentNo,
                link: batch.sourceSnapshot.linkKind === null
                  || batch.sourceSnapshot.linkId === null
                  ? null
                  : Object.freeze({
                      kind: requiredEnum<FundSourceLinkKind>(
                        batch.sourceSnapshot.linkKind,
                        FUND_SOURCE_LINK_KINDS,
                      ),
                      id: batch.sourceSnapshot.linkId,
                    }),
                details: mapSourceDetails(batch.sourceSnapshot.detail),
                resolved: batch.sourceSnapshot.resolverVersion
                  >= FUND_SOURCE_CURRENT_RESOLVER_VERSION,
              }),
          entries: Object.freeze(entries.map(entry => Object.freeze({
            entryId: entry.id,
            lineNo: entry.lineNo,
            account: Object.freeze({
              id: entry.account.id,
              ownerType: entry.account.ownerType,
              user: entry.account.user === null ? null : Object.freeze({
                id: entry.account.user.id,
                username: entry.account.user.username,
                displayName: entry.account.user.displayName,
                avatarUrl: entry.account.user.profile?.avatarUrl ?? null,
                status: entry.account.user.status,
              }),
            }),
            accountTarget: entry.accountTarget,
            direction: entry.direction,
            amountStrategy: entry.amountStrategy,
            amount: entry.amount.toFixed(2),
            balanceBefore: entry.balanceBefore.toFixed(2),
            balanceAfter: entry.balanceAfter.toFixed(2),
            accountSequence: entry.accountSequence.toString(),
            postedAt: entry.postedAt.toISOString(),
          }))),
          reversalChain: Object.freeze({
            originalBatchId: original.id,
            originalBatchNo: original.batchNo,
            status: reversalStatus,
            originalAmount,
            reversedAmount: formatFundMinor(reversedMinor),
            remainingAmount: formatFundMinor(originalMinor - reversedMinor),
            reversals: Object.freeze(original.reversalBatches.map((reversal) => {
              if (
                reversal.reversalReason === null
                || reversal.actorUserId === null
                || reversal.actor === null
              ) {
                throw new FundPostingError(
                  FUND_POSTING_ERROR_CODES.REVERSAL_SNAPSHOT_INVALID,
                )
              }
              return Object.freeze({
                batchId: reversal.id,
                batchNo: reversal.batchNo,
                amount: absoluteAmount(reversal.businessAmount.toFixed(2)),
                reason: reversal.reversalReason,
                actorUserId: reversal.actorUserId,
                actorDisplayName: reversal.actor.displayName,
                actorAvatarUrl: reversal.actor.profile?.avatarUrl ?? null,
                postedAt: reversal.postedAt.toISOString(),
              })
            })),
          }),
        })
      })
    }
    catch (error) {
      if (error instanceof FundPostingError) throw error
      throw new FundPostingError(FUND_POSTING_ERROR_CODES.INTERNAL_ERROR)
    }
  }

  /**
   * 运营本人流水。
   *
   * userId 来自会话，服务端按唯一 user_id 解析本人账户后强制按 account_id
   * 过滤；不能只按 batch.user_id 过滤，否则同一批次的 COMPANY 账户分录
   * 会连同公司余额一起暴露给运营。未开户返回空页而不是错误。
   */
  async listOwnTransactions(
    userId: string,
    input: FundSelfTransactionListQuery,
  ): Promise<FundSelfTransactionPage> {
    try {
      const account = await this.prisma.fundAccount.findUnique({
        where: { userId },
        select: { id: true },
      })
      if (account === null) {
        const query = normalizeFundTransactionListQuery({ ...input })
        return Object.freeze({
          items: Object.freeze([]),
          page: query.page,
          pageSize: query.pageSize,
          total: 0,
        })
      }

      const page = await this.queryTransactions({
        ...input,
        accountId: account.id,
      })
      return Object.freeze({
        items: Object.freeze(page.items.map(mapFundSelfTransactionView)),
        page: page.page,
        pageSize: page.pageSize,
        total: page.total,
      })
    }
    catch (error) {
      if (error instanceof FundPostingError) throw error
      throw new FundPostingError(FUND_POSTING_ERROR_CODES.INTERNAL_ERROR)
    }
  }

  /**
   * 本人流水中实际出现过的业务类型。
   *
   * 只取本人账户的分录，避免把同批次公司分录或他人流水的类型带进筛选下拉；
   * 名称取当前类型名，历史流水行仍展示各自的名称快照。
   */
  async listOwnPostingTypes(
    userId: string,
  ): Promise<FundSelfPostingTypeOptionList> {
    try {
      const account = await this.prisma.fundAccount.findUnique({
        where: { userId },
        select: { id: true },
      })
      if (account === null) {
        return Object.freeze({ items: Object.freeze([]) })
      }

      const rows = await this.prisma.$queryRaw<
        Array<{ readonly id: unknown, readonly name: unknown }>
      >(Prisma.sql`
        SELECT DISTINCT
          batch."posting_type_id" AS "id",
          posting_type."name" AS "name"
        FROM "fund_ledger_entries" AS entry
        INNER JOIN "fund_posting_batches" AS batch
          ON batch."id" = entry."batch_id"
        INNER JOIN "fund_posting_types" AS posting_type
          ON posting_type."id" = batch."posting_type_id"
        WHERE entry."account_id" = CAST(${account.id} AS uuid)
        ORDER BY "name" ASC, "id" ASC
      `)

      const items = rows.map((row) => {
        if (
          typeof row.id !== 'string'
          || row.id.length === 0
          || typeof row.name !== 'string'
          || row.name.length === 0
        ) {
          throw new FundPostingError(FUND_POSTING_ERROR_CODES.INTERNAL_ERROR)
        }
        return Object.freeze({ id: row.id, name: row.name })
      })

      return Object.freeze({ items: Object.freeze(items) })
    }
    catch (error) {
      if (error instanceof FundPostingError) throw error
      throw new FundPostingError(FUND_POSTING_ERROR_CODES.INTERNAL_ERROR)
    }
  }
}
