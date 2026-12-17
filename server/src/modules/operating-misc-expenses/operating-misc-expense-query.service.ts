import { Injectable } from '@nestjs/common'

import { Prisma } from '../../generated/prisma/client'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import {
  PERSON_REFERENCE_SELECT,
  toPersonReference,
  type PersonReferenceRow,
} from '../../infrastructure/database/person-reference'
import { buildKeywordSearch, keywordContains } from '../../infrastructure/search/keyword-search'
import {
  OPERATING_MISC_EXPENSE_CATEGORY_LABELS,
  OPERATING_MISC_EXPENSE_CATEGORY_SETTLEMENT_MODES,
  OPERATING_MISC_EXPENSE_CATEGORY_VALUES,
  OPERATING_MISC_EXPENSE_SETTLEMENT_MODE_LABELS,
  OPERATING_MISC_EXPENSE_SETTLEMENT_MODE_VALUES,
  type OperatingMiscExpenseCategoryValue,
} from './operating-misc-expense.contract'
import type { OperatingMiscExpenseMediaAsset } from './operating-misc-expense-document.service'
import {
  OPERATING_MISC_EXPENSE_ERROR_CODES,
  operatingMiscExpenseFailure,
} from './operating-misc-expense.errors'
import type {
  OperatingMiscExpenseDto,
  OperatingMiscExpenseListQueryDto,
  OperatingMiscExpenseOptionsDto,
  OperatingMiscExpensePageDto,
} from './operating-misc-expense.dto'

const person = { select: PERSON_REFERENCE_SELECT }
const image = {
  select: {
    id: true,
    originalFilename: true,
    createdAt: true,
    checksumSha256: true,
    mimeType: true,
    objectKey: true,
    sizeBytes: true,
  },
}

const ROW_INCLUDE = {
  submittedBy: person,
  voidedBy: person,
  paymentProofMediaAsset: { select: { id: true, originalFilename: true, createdAt: true } },
  postings: {
    orderBy: [{ sortOrder: 'asc' }, { id: 'asc' }],
    include: {
      user: person,
      fundPostingBatch: { select: { batchNo: true } },
      fundReversalBatch: { select: { batchNo: true } },
    },
  },
} satisfies Prisma.OperatingMiscExpenseInclude

type Row = Prisma.OperatingMiscExpenseGetPayload<{ include: typeof ROW_INCLUDE }>
type PostingRow = Row['postings'][number]

function media(value: { id: string, originalFilename: string, createdAt: Date }) {
  return { mediaAssetId: value.id, fileName: value.originalFilename, uploadedAt: value.createdAt.toISOString() }
}

function toExpensePerson(row: PersonReferenceRow) {
  const reference = toPersonReference(row)
  return { id: reference.id, name: reference.displayName, avatarUrl: reference.avatarUrl }
}

function isUserPosting(posting: PostingRow): posting is PostingRow & { user: PersonReferenceRow } {
  return posting.user !== null
}

function toVoided(row: Row) {
  if (row.status !== 'VOIDED' || row.voidedAt === null || row.voidedBy === null || row.voidReason === null) {
    return null
  }
  return {
    voidedAt: row.voidedAt.toISOString(),
    voidedBy: toExpensePerson(row.voidedBy),
    reason: row.voidReason,
    reversalBatchNos: row.postings
      .map(posting => posting.fundReversalBatch?.batchNo ?? null)
      .filter((value): value is string => value !== null),
  }
}

function toDto(row: Row): OperatingMiscExpenseDto {
  const userPostings = row.postings.filter(isUserPosting)
  const companyPostingRow = row.postings.find(posting => posting.user === null)
  return {
    id: row.id,
    version: row.version,
    expenseNo: row.expenseNo,
    status: row.status,
    category: row.category,
    settlementMode: row.settlementMode,
    totalAmountCny: row.totalAmountCny.toFixed(2),
    remark: row.remark,
    submittedAt: row.submittedAt.toISOString(),
    submittedBy: toExpensePerson(row.submittedBy),
    paymentProof: media(row.paymentProofMediaAsset),
    allocations: userPostings.map(posting => ({
      id: posting.id,
      user: toExpensePerson(posting.user),
      amount: posting.amount.toFixed(2),
      fundPostingBatchNo: posting.fundPostingBatch.batchNo,
      fundReversalBatchNo: posting.fundReversalBatch?.batchNo ?? null,
    })),
    companyPosting: companyPostingRow === undefined
      ? null
      : {
          amount: companyPostingRow.amount.toFixed(2),
          fundPostingBatchNo: companyPostingRow.fundPostingBatch.batchNo,
          fundReversalBatchNo: companyPostingRow.fundReversalBatch?.batchNo ?? null,
        },
    void: toVoided(row),
  }
}

function statusWhere(status: OperatingMiscExpenseListQueryDto['status']): Prisma.OperatingMiscExpenseWhereInput {
  return status === undefined || status === 'ALL' ? {} : { status }
}

function keywordWhere(keyword: string | undefined): Prisma.OperatingMiscExpenseWhereInput {
  const keywordSearch = buildKeywordSearch(keyword)
  if (keywordSearch.isEmpty) return {}
  const conditions: Prisma.OperatingMiscExpenseWhereInput[] = keywordSearch.variants.flatMap(variant => [
    { expenseNo: keywordContains(variant) },
    { remark: keywordContains(variant) },
    { submittedBy: { is: { displayName: keywordContains(variant) } } },
    { postings: { some: { user: { is: { displayName: keywordContains(variant) } } } } },
  ])
  return { OR: conditions }
}

function categoryWhere(category: OperatingMiscExpenseListQueryDto['category']): Prisma.OperatingMiscExpenseWhereInput {
  return category === undefined ? {} : { category }
}

@Injectable()
export class OperatingMiscExpenseQueryService {
  constructor(private readonly prisma: PrismaService) {}

  async list(query: OperatingMiscExpenseListQueryDto): Promise<OperatingMiscExpensePageDto> {
    const page = query.page ?? 1
    const pageSize = query.pageSize ?? 20
    const filterWhere: Prisma.OperatingMiscExpenseWhereInput = {
      AND: [categoryWhere(query.category), keywordWhere(query.keyword)],
    }
    const pageWhere: Prisma.OperatingMiscExpenseWhereInput = {
      AND: [filterWhere, statusWhere(query.status)],
    }
    const [rows, total, statusRows] = await this.prisma.$transaction([
      this.prisma.operatingMiscExpense.findMany({
        where: pageWhere,
        include: ROW_INCLUDE,
        orderBy: [{ submittedAt: 'desc' }, { id: 'desc' }],
        skip: (page - 1) * pageSize,
        take: pageSize,
      }),
      this.prisma.operatingMiscExpense.count({ where: pageWhere }),
      this.prisma.operatingMiscExpense.groupBy({
        by: ['status'],
        where: filterWhere,
        orderBy: { status: 'asc' },
        _count: { _all: true },
      }),
    ])
    return {
      items: rows.map(toDto),
      total,
      page,
      pageSize,
      statusCounts: statusRows.map(row => ({
        status: row.status,
        count: typeof row._count === 'object' && row._count !== null ? row._count._all ?? 0 : 0,
      })),
    }
  }

  async get(id: string): Promise<OperatingMiscExpenseDto> {
    const row = await this.prisma.operatingMiscExpense.findUnique({ where: { id }, include: ROW_INCLUDE })
    if (row === null) {
      operatingMiscExpenseFailure(OPERATING_MISC_EXPENSE_ERROR_CODES.NOT_FOUND, '运营杂费记录不存在', 404)
    }
    return toDto(row)
  }

  async options(): Promise<OperatingMiscExpenseOptionsDto> {
    const users = await this.prisma.user.findMany({
      where: { status: 'ACTIVE' },
      select: {
        id: true,
        username: true,
        displayName: true,
        profile: { select: { avatarUrl: true } },
        fundAccount: { select: { userShareRate: true } },
      },
      orderBy: [{ displayName: 'asc' }, { id: 'asc' }],
    })
    return {
      categories: OPERATING_MISC_EXPENSE_CATEGORY_VALUES.map((value: OperatingMiscExpenseCategoryValue) => ({
        value,
        settlementMode: OPERATING_MISC_EXPENSE_CATEGORY_SETTLEMENT_MODES[value],
      })),
      otherSettlementModes: [...OPERATING_MISC_EXPENSE_SETTLEMENT_MODE_VALUES],
      userCandidates: users.map((user) => {
        const rate = user.fundAccount?.userShareRate ?? null
        const unavailableReason = user.fundAccount === null
          ? 'FUND_ACCOUNT_MISSING' as const
          : rate === null ? 'SHARE_RATE_MISSING' as const : null
        return {
          id: user.id,
          username: user.username,
          displayName: user.displayName,
          avatarUrl: user.profile?.avatarUrl ?? null,
          userShareRate: rate === null ? null : rate.toFixed(2),
          selectable: unavailableReason === null,
          unavailableReason,
        }
      }),
    }
  }

  async proofAsset(id: string): Promise<OperatingMiscExpenseMediaAsset> {
    const row = await this.prisma.operatingMiscExpense.findUnique({
      where: { id },
      select: { paymentProofMediaAsset: image },
    })
    if (row === null) {
      operatingMiscExpenseFailure(OPERATING_MISC_EXPENSE_ERROR_CODES.NOT_FOUND, '运营杂费记录不存在', 404)
    }
    if (row.paymentProofMediaAsset === null) {
      operatingMiscExpenseFailure(OPERATING_MISC_EXPENSE_ERROR_CODES.PROOF_UNAVAILABLE, '这条运营杂费没有付款截图', 404)
    }
    return row.paymentProofMediaAsset
  }

  /** 供服务层在创建/作废后读取类别与结算方式显示名，集中维护同一份文案。 */
  categoryLabel(category: OperatingMiscExpenseCategoryValue): string {
    return OPERATING_MISC_EXPENSE_CATEGORY_LABELS[category]
  }

  settlementModeLabel(mode: keyof typeof OPERATING_MISC_EXPENSE_SETTLEMENT_MODE_LABELS): string {
    return OPERATING_MISC_EXPENSE_SETTLEMENT_MODE_LABELS[mode]
  }
}
