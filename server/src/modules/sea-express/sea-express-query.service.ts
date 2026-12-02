import { HttpStatus, Injectable } from '@nestjs/common'

import { Prisma } from '../../generated/prisma/client'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import type { SeaExpressRowDto, SeaExpressRowListQueryDto, SeaExpressRowPageDto } from './sea-express.dto'
import { seaExpressFailure, SEA_EXPRESS_ERROR_CODES } from './sea-express.errors'
import {
  SEA_EXPRESS_ROW_STATUS_VALUES,
  type SeaExpressRowStatusValue,
  type SeaExpressVendorValue,
} from './sea-express.contract'

/** 两张行表结构相同；DTO 映射接受这个结构，避免为同构字段写两套映射。 */
export interface SeaExpressRowRecord {
  id: string
  status: string
  shipmentNo: string | null
  warehouseValue: string | null
  warehouseLabelSnapshot: string | null
  customerName: string | null
  recipientName: string | null
  recipientPhone: string | null
  salesOrderNo: string | null
  issuerDisplayName: string | null
  dispatchedAt: Date | null
  transportMode: string
  loadingDate: Date | null
  warehouseReceiptReference: string | null
  carrierMarkText: string | null
  goodsName: string | null
  packageCount: number | null
  grossWeightKg: Prisma.Decimal | null
  dimensionsRaw: string | null
  unitPriceAmount: Prisma.Decimal | null
  volumeCai: Prisma.Decimal | null
  freightAmountCny: Prisma.Decimal | null
  taxAmountTwd: Prisma.Decimal | null
  oversizeAmountTwd: Prisma.Decimal | null
  codAmountTwd: Prisma.Decimal | null
  codHandlingAmountTwd: Prisma.Decimal | null
  deliveryFeeCny: Prisma.Decimal | null
  payableNetAmountCny: Prisma.Decimal | null
  recipientInfoRaw: string | null
  billEmbeddedRate: Prisma.Decimal | null
  billImportedAt: Date | null
  settledAt: Date | null
  voidedAt: Date | null
  voidReason: string | null
  version: number
  createdAt: Date
  updatedAt: Date
}

function money(value: Prisma.Decimal | null): string | null {
  return value === null ? null : value.toFixed(2)
}

function rate(value: Prisma.Decimal | null): string | null {
  return value === null ? null : value.toFixed(4)
}

function iso(value: Date | null): string | null {
  return value === null ? null : value.toISOString()
}

export function toSeaExpressRowDto(row: SeaExpressRowRecord, vendor: SeaExpressVendorValue, warehouseLabel: string | null): SeaExpressRowDto {
  return {
    id: row.id,
    vendor,
    status: row.status as SeaExpressRowStatusValue,
    shipmentNo: row.shipmentNo,
    warehouseValue: row.warehouseValue,
    warehouseLabel: warehouseLabel ?? row.warehouseLabelSnapshot,
    customerName: row.customerName,
    recipientName: row.recipientName,
    recipientPhone: row.recipientPhone,
    salesOrderNo: row.salesOrderNo,
    issuerDisplayName: row.issuerDisplayName,
    dispatchedAt: iso(row.dispatchedAt),
    transportMode: row.transportMode,
    loadingDate: row.loadingDate === null ? null : row.loadingDate.toISOString().slice(0, 10),
    warehouseReceiptReference: row.warehouseReceiptReference,
    carrierMarkText: row.carrierMarkText,
    goodsName: row.goodsName,
    packageCount: row.packageCount,
    grossWeightKg: money(row.grossWeightKg),
    dimensionsRaw: row.dimensionsRaw,
    unitPriceAmount: money(row.unitPriceAmount),
    volumeCai: money(row.volumeCai),
    freightAmountCny: money(row.freightAmountCny),
    taxAmountTwd: money(row.taxAmountTwd),
    oversizeAmountTwd: money(row.oversizeAmountTwd),
    codAmountTwd: money(row.codAmountTwd),
    codHandlingAmountTwd: money(row.codHandlingAmountTwd),
    deliveryFeeCny: money(row.deliveryFeeCny),
    payableNetAmountCny: money(row.payableNetAmountCny),
    recipientInfoRaw: row.recipientInfoRaw,
    billEmbeddedRate: rate(row.billEmbeddedRate),
    billImportedAt: iso(row.billImportedAt),
    settledAt: iso(row.settledAt),
    voidedAt: iso(row.voidedAt),
    voidReason: row.voidReason,
    version: row.version,
    createdAt: row.createdAt.toISOString(),
    updatedAt: row.updatedAt.toISOString(),
  }
}

@Injectable()
export class SeaExpressQueryService {
  constructor(private readonly prisma: PrismaService) {}

  async list(vendor: SeaExpressVendorValue, query: SeaExpressRowListQueryDto): Promise<SeaExpressRowPageDto> {
    const page = query.page ?? 1
    const pageSize = query.pageSize ?? 20
    const statusFilter = query.status
    const keyword = query.keyword?.trim()
    const whereWithoutStatus = {
      ...(query.warehouseValue === undefined ? {} : { warehouseValue: query.warehouseValue }),
      ...(keyword === undefined || keyword === ''
        ? {}
        : {
            OR: [
              { shipmentNo: { contains: keyword, mode: 'insensitive' as const } },
              { warehouseReceiptReference: { contains: keyword, mode: 'insensitive' as const } },
              { carrierMarkText: { contains: keyword, mode: 'insensitive' as const } },
              { customerName: { contains: keyword, mode: 'insensitive' as const } },
              { recipientName: { contains: keyword, mode: 'insensitive' as const } },
              { recipientPhone: { contains: keyword } },
              { goodsName: { contains: keyword, mode: 'insensitive' as const } },
            ],
          }),
    } satisfies Prisma.SlhSeaExpressRowWhereInput
    const where = {
      ...whereWithoutStatus,
      ...(statusFilter === undefined ? {} : { status: statusFilter }),
    } satisfies Prisma.SlhSeaExpressRowWhereInput
    const orderBy: Prisma.SlhSeaExpressRowOrderByWithRelationInput[] = [
      { dispatchedAt: { sort: 'desc', nulls: 'last' } },
      { createdAt: 'desc' },
      { id: 'desc' },
    ]

    if (vendor === 'SLH') {
      const [rows, total, groups] = await Promise.all([
        this.prisma.slhSeaExpressRow.findMany({ where, orderBy, skip: (page - 1) * pageSize, take: pageSize }),
        this.prisma.slhSeaExpressRow.count({ where }),
        this.prisma.slhSeaExpressRow.groupBy({ by: ['status'], where: whereWithoutStatus, _count: { _all: true } }),
      ])
      return this.page(rows, total, page, pageSize, groups, vendor)
    }

    const youjiWhere = where as unknown as Prisma.YoujiSeaExpressRowWhereInput
    const youjiWhereWithoutStatus = whereWithoutStatus as unknown as Prisma.YoujiSeaExpressRowWhereInput
    const youjiOrderBy = orderBy as unknown as Prisma.YoujiSeaExpressRowOrderByWithRelationInput[]
    const [rows, total, groups] = await Promise.all([
      this.prisma.youjiSeaExpressRow.findMany({ where: youjiWhere, orderBy: youjiOrderBy, skip: (page - 1) * pageSize, take: pageSize }),
      this.prisma.youjiSeaExpressRow.count({ where: youjiWhere }),
      this.prisma.youjiSeaExpressRow.groupBy({ by: ['status'], where: youjiWhereWithoutStatus, _count: { _all: true } }),
    ])
    return this.page(rows, total, page, pageSize, groups, vendor)
  }

  async detail(vendor: SeaExpressVendorValue, id: string): Promise<SeaExpressRowDto> {
    const row = vendor === 'SLH'
      ? await this.prisma.slhSeaExpressRow.findUnique({ where: { id } })
      : await this.prisma.youjiSeaExpressRow.findUnique({ where: { id } })
    if (row === null) {
      return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.NOT_FOUND, '海快记录不存在', HttpStatus.NOT_FOUND)
    }
    return toSeaExpressRowDto(row, vendor, row.warehouseLabelSnapshot)
  }

  private page(
    rows: readonly SeaExpressRowRecord[],
    total: number,
    page: number,
    pageSize: number,
    groups: readonly { status: string, _count?: { _all?: number } }[],
    vendor: SeaExpressVendorValue,
  ): SeaExpressRowPageDto {
    const countByStatus = new Map(groups.map(group => [group.status, group._count?._all ?? 0]))
    return {
      items: rows.map(row => toSeaExpressRowDto(row, vendor, row.warehouseLabelSnapshot)),
      total,
      page,
      pageSize,
      statusCounts: SEA_EXPRESS_ROW_STATUS_VALUES.map(value => ({ value, count: countByStatus.get(value) ?? 0 })),
    }
  }
}
