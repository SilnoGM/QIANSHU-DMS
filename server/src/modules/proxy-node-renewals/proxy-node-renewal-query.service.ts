import { Injectable } from '@nestjs/common'

import { Prisma } from '../../generated/prisma/client'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { buildKeywordSearch, keywordContains } from '../../infrastructure/search/keyword-search'
import {
  PERSON_REFERENCE_SELECT,
  toPersonReference,
  type PersonReferenceRow,
} from '../../infrastructure/database/person-reference'
import { resolveProxyCountryLabel } from '../proxy-nodes/proxy-node.mapper'
import type { ProxyNodeRenewalMediaAsset } from './proxy-node-renewal-document.service'
import {
  PROXY_NODE_RENEWAL_ERROR_CODES,
  proxyNodeRenewalFailure,
} from './proxy-node-renewal.errors'
import type {
  EligibleProxyNodeDto,
  ProxyNodeRenewalDto,
  ProxyNodeRenewalListQueryDto,
  ProxyNodeRenewalPageDto,
} from './proxy-node-renewal.dto'

const person = { select: PERSON_REFERENCE_SELECT }
const image = { select: { id: true, originalFilename: true, createdAt: true, checksumSha256: true, mimeType: true, objectKey: true, sizeBytes: true } }

const ROW_INCLUDE = {
  applicant: person,
  reviewedBy: person,
  paidBy: person,
  voidedBy: person,
  paymentQrMediaAsset: { select: { id: true, originalFilename: true, createdAt: true } },
  paymentProofMediaAsset: { select: { id: true, originalFilename: true, createdAt: true } },
  fundPostingBatch: { select: { batchNo: true } },
  fundReversalBatch: { select: { batchNo: true } },
} satisfies Prisma.ProxyNodeRenewalRequestInclude

type Row = Prisma.ProxyNodeRenewalRequestGetPayload<{ include: typeof ROW_INCLUDE }>

function toIso(value: Date | null): string | null {
  return value === null ? null : value.toISOString()
}

function media(value: { id: string, originalFilename: string, createdAt: Date } | null) {
  return value === null
    ? null
    : { mediaAssetId: value.id, fileName: value.originalFilename, uploadedAt: value.createdAt.toISOString() }
}

function toRenewalPerson(row: PersonReferenceRow) {
  const reference = toPersonReference(row)
  return { id: reference.id, name: reference.displayName, avatarUrl: reference.avatarUrl }
}

function toDto(row: Row): ProxyNodeRenewalDto {
  const paid = row.renewalCostCny !== null
    && row.paymentProofMediaAsset !== null
    && row.paidAt !== null
    && row.paidBy !== null
  const rejected = row.status === 'REJECTED'
    && row.reviewedAt !== null
    && row.reviewedBy !== null
    && row.rejectReason !== null
  const voided = row.status === 'VOIDED'
    && row.voidedAt !== null
    && row.voidedBy !== null
    && row.voidReason !== null
  return {
    id: row.id,
    version: row.version,
    renewalNo: row.renewalNo,
    status: row.status,
    node: {
      id: row.proxyNodeId,
      source: row.nodeSource,
      providerProxyId: row.providerProxyId,
      host: row.nodeHost,
      port: row.nodePort,
      protocol: row.nodeProtocol,
      countryCode: row.nodeCountryCode,
      countryName: row.nodeCountryName,
      ipType: row.nodeIpType,
      ipVersion: row.nodeIpVersion,
      expiresAt: row.nodeExpiresAt.toISOString(),
    },
    applicant: toRenewalPerson(row.applicant),
    submittedAt: row.submittedAt.toISOString(),
    paymentQr: media(row.paymentQrMediaAsset),
    payment: paid
      ? {
          renewalCostCny: row.renewalCostCny!.toFixed(2),
          proof: media(row.paymentProofMediaAsset)!,
          paidAt: row.paidAt!.toISOString(),
          paidBy: toRenewalPerson(row.paidBy as PersonReferenceRow),
          fundPostingBatchNo: row.fundPostingBatch?.batchNo ?? null,
        }
      : null,
    reject: rejected
      ? {
          reviewedAt: row.reviewedAt!.toISOString(),
          reviewedBy: toRenewalPerson(row.reviewedBy as PersonReferenceRow),
          reason: row.rejectReason!,
        }
      : null,
    withdrawnAt: toIso(row.withdrawnAt),
    void: voided
      ? {
          voidedAt: row.voidedAt!.toISOString(),
          voidedBy: toRenewalPerson(row.voidedBy as PersonReferenceRow),
          reason: row.voidReason!,
          reversalBatchNo: row.fundReversalBatch?.batchNo ?? null,
        }
      : null,
  }
}

function statusWhere(status: ProxyNodeRenewalListQueryDto['status']): Prisma.ProxyNodeRenewalRequestWhereInput {
  return status === undefined || status === 'ALL' ? {} : { status }
}

function keywordWhere(keyword: string | undefined, includeApplicant: boolean): Prisma.ProxyNodeRenewalRequestWhereInput {
  const keywordSearch = buildKeywordSearch(keyword)
  if (keywordSearch.isEmpty) return {}
  const conditions: Prisma.ProxyNodeRenewalRequestWhereInput[] = keywordSearch.variants.flatMap(variant => [
    { renewalNo: keywordContains(variant) },
    { nodeHost: keywordContains(variant) },
    { providerProxyId: keywordContains(variant) },
    { nodeCountryName: keywordContains(variant) },
  ])
  if (includeApplicant) {
    conditions.push(...keywordSearch.variants.map(variant => ({
      applicant: { is: { displayName: keywordContains(variant) } },
    })))
  }
  return { OR: conditions }
}

/**
 * 运营与财务共用同一张表的读模型：本人列表固定按申请人过滤，财务列表不加归属条件。
 * 归属条件由服务端从 session 生成，客户端不能通过查询参数扩大可见范围。
 */
@Injectable()
export class ProxyNodeRenewalQueryService {
  constructor(private readonly prisma: PrismaService) {}

  async eligibleNodes(userId: string): Promise<EligibleProxyNodeDto[]> {
    const now = new Date()
    const rows = await this.prisma.proxyNode.findMany({
      where: {
        assignedUserId: userId,
        vendorMissing: false,
        expiresAt: { gt: now },
      },
      orderBy: [{ expiresAt: 'asc' }, { providerProxyId: 'asc' }],
      select: {
        id: true,
        source: true,
        providerProxyId: true,
        host: true,
        port: true,
        protocol: true,
        countryCode: true,
        vendorCountry: true,
        ipType: true,
        ipVersion: true,
        expiresAt: true,
      },
    })
    return rows.map(row => ({
      id: row.id,
      source: row.source,
      providerProxyId: row.providerProxyId,
      host: row.host,
      port: row.port,
      protocol: row.protocol,
      countryCode: row.countryCode,
      countryName: resolveProxyCountryLabel(row.countryCode, row.vendorCountry, row.source),
      ipType: row.ipType,
      ipVersion: row.ipVersion,
      expiresAt: row.expiresAt.toISOString(),
    }))
  }

  async listOwn(userId: string, query: ProxyNodeRenewalListQueryDto): Promise<ProxyNodeRenewalPageDto> {
    return this.queryPage({ applicantUserId: userId }, query, false)
  }

  async getOwn(userId: string, id: string): Promise<ProxyNodeRenewalDto> {
    return this.get({ id, applicantUserId: userId })
  }

  async list(query: ProxyNodeRenewalListQueryDto): Promise<ProxyNodeRenewalPageDto> {
    return this.queryPage({}, query, true)
  }

  async getAll(id: string): Promise<ProxyNodeRenewalDto> {
    return this.get({ id })
  }

  async qrAssetOwn(userId: string, id: string): Promise<ProxyNodeRenewalMediaAsset> {
    return this.readQrAsset({ id, applicantUserId: userId })
  }

  async qrAsset(id: string): Promise<ProxyNodeRenewalMediaAsset> {
    return this.readQrAsset({ id })
  }

  async proofAssetOwn(userId: string, id: string): Promise<ProxyNodeRenewalMediaAsset> {
    return this.readProofAsset({ id, applicantUserId: userId })
  }

  async proofAsset(id: string): Promise<ProxyNodeRenewalMediaAsset> {
    return this.readProofAsset({ id })
  }

  private async queryPage(
    baseWhere: Prisma.ProxyNodeRenewalRequestWhereInput,
    query: ProxyNodeRenewalListQueryDto,
    includeApplicantKeyword: boolean,
  ): Promise<ProxyNodeRenewalPageDto> {
    const page = query.page ?? 1
    const pageSize = query.pageSize ?? 20
    const keyword = keywordWhere(query.keyword, includeApplicantKeyword)
    const pageWhere: Prisma.ProxyNodeRenewalRequestWhereInput = {
      AND: [baseWhere, statusWhere(query.status), keyword],
    }
    const [rows, total, statusRows] = await this.prisma.$transaction([
      this.prisma.proxyNodeRenewalRequest.findMany({
        where: pageWhere,
        include: ROW_INCLUDE,
        orderBy: [{ submittedAt: 'desc' }, { id: 'desc' }],
        skip: (page - 1) * pageSize,
        take: pageSize,
      }),
      this.prisma.proxyNodeRenewalRequest.count({ where: pageWhere }),
      this.prisma.proxyNodeRenewalRequest.groupBy({
        by: ['status'],
        where: { AND: [baseWhere, keyword] },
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

  private async get(where: Prisma.ProxyNodeRenewalRequestWhereInput): Promise<ProxyNodeRenewalDto> {
    const row = await this.prisma.proxyNodeRenewalRequest.findFirst({ where, include: ROW_INCLUDE })
    if (row === null) {
      proxyNodeRenewalFailure(PROXY_NODE_RENEWAL_ERROR_CODES.NOT_FOUND, '静态续费申请不存在', 404)
    }
    return toDto(row)
  }

  private async readQrAsset(where: { readonly id: string, readonly applicantUserId?: string }): Promise<ProxyNodeRenewalMediaAsset> {
    const row = await this.prisma.proxyNodeRenewalRequest.findFirst({
      where,
      select: { paymentQrMediaAsset: image },
    })
    if (row === null || row.paymentQrMediaAsset === null) {
      proxyNodeRenewalFailure(PROXY_NODE_RENEWAL_ERROR_CODES.QR_UNAVAILABLE, '这条申请没有收款码', 404)
    }
    return row.paymentQrMediaAsset
  }

  private async readProofAsset(where: { readonly id: string, readonly applicantUserId?: string }): Promise<ProxyNodeRenewalMediaAsset> {
    const row = await this.prisma.proxyNodeRenewalRequest.findFirst({
      where,
      select: { paymentProofMediaAsset: image },
    })
    if (row === null || row.paymentProofMediaAsset === null) {
      proxyNodeRenewalFailure(PROXY_NODE_RENEWAL_ERROR_CODES.PROOF_UNAVAILABLE, '这条申请还没有付款截图', 404)
    }
    return row.paymentProofMediaAsset
  }
}
