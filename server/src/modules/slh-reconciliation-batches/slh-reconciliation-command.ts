import { createHash } from 'node:crypto'
import { Prisma } from '../../generated/prisma/client'
import { AccessControlService } from '../access-control/access-control.service'
import {
  slhReconciliationBatchFailure,
} from './slh-reconciliation-batch.errors'
import { slhReconciliationBatchUuid } from './slh-reconciliation-batch.normalizer'

/** 三个写服务共用的命令上下文：与批次服务同形。 */
export interface SlhReconciliationCommandContext {
  readonly actorUserId: string
  readonly requestId: string
}

export const slhReconciliationHash = (input: unknown): string =>
  createHash('sha256').update(JSON.stringify(input)).digest('hex')

/** 幂等键与指纹都以 SHA-256 落库，两者都必须是 32 字节；Prisma Bytes 要求 ArrayBuffer 底层的 Uint8Array。 */
export function slhReconciliationDigest(value: string): Uint8Array<ArrayBuffer> {
  const bytes = new Uint8Array(32)
  bytes.set(createHash('sha256').update(value).digest())
  return bytes
}

/** 事务内复核用户状态与权限：前端条件不可信，所有写入口共用这一处。 */
export async function authorizeSlhReconciliation(
  tx: Prisma.TransactionClient,
  access: AccessControlService,
  actorUserId: string,
  permissions: readonly string[],
): Promise<void> {
  slhReconciliationBatchUuid(actorUserId)
  const user = await tx.user.findUnique({ where: { id: actorUserId }, select: { status: true } })
  const codes = await access.getPermissionCodesInTransaction(tx, actorUserId)
  if (user?.status !== 'ACTIVE' || !access.hasAll(codes, permissions)) {
    return slhReconciliationBatchFailure('FORBIDDEN', '权限不足', 403)
  }
}

export interface SlhReconciliationLockedBatch {
  readonly id: string
  readonly batchNo: string
  readonly completedAt: Date | null
  readonly bill: { readonly slhBillNo: string }
}

/** 批次行锁：撤销、修正、挂起、结算与完成全部串行化在这一行上。 */
export async function lockSlhReconciliationBatch(
  tx: Prisma.TransactionClient,
  access: AccessControlService,
  actorUserId: string,
  batchId: string,
): Promise<SlhReconciliationLockedBatch> {
  await authorizeSlhReconciliation(tx, access, actorUserId, ['slh-bills:reconcile'])
  await tx.$queryRaw(Prisma.sql`SELECT "id", "completed_at" FROM "slh_reconciliation_batches" WHERE "id" = ${batchId}::uuid FOR UPDATE`)
  const batch = await tx.slhReconciliationBatch.findUnique({
    where: { id: batchId },
    select: { id: true, batchNo: true, completedAt: true, bill: { select: { slhBillNo: true } } },
  })
  if (batch === null) {
    return slhReconciliationBatchFailure('SLH_RECON_BATCH_NOT_FOUND', '对账批次不存在', 404)
  }
  if (batch.completedAt !== null) {
    return slhReconciliationBatchFailure('SLH_RECON_BATCH_NOT_IN_PROGRESS', '该批次已经结束，不能再处理差异', 409)
  }
  return batch
}

export interface SlhReconciliationCommandMember {
  readonly id: string
  readonly lineId: string
  readonly matchedLoadingItemId: string
  readonly reconciledAt: Date | null
  /** 已通过「入账已核对项」提前入账；非空时禁止撤销/修正/重新结算。 */
  readonly fundPostedAt: Date | null
  readonly line: { readonly lineNumber: number }
  readonly matchedLoadingItem: {
    readonly version: number
    readonly shipment: {
      readonly ownershipCurrent: {
        readonly ownerType: string
        readonly ownerSalesOrderId: string | null
        readonly ownerSalesOrder: {
          readonly id: string
          readonly orderNo: string
          readonly issuerUserId: string
        } | null
      } | null
    } | null
  }
}

/** 成员行连同来源链路：修正装柜/金额与挂起都要判断当前销售归属。 */
export async function loadSlhReconciliationMember(
  tx: Prisma.TransactionClient,
  batchId: string,
  batchLineId: string,
): Promise<SlhReconciliationCommandMember> {
  const member = await tx.slhReconciliationBatchLine.findFirst({
    where: { id: batchLineId, batchId },
    select: {
      id: true, lineId: true, matchedLoadingItemId: true, reconciledAt: true, fundPostedAt: true,
      line: { select: { lineNumber: true } },
      matchedLoadingItem: {
        select: {
          version: true,
          shipment: {
            select: {
              ownershipCurrent: {
                select: {
                  ownerType: true,
                  ownerSalesOrderId: true,
                  ownerSalesOrder: { select: { id: true, orderNo: true, issuerUserId: true } },
                },
              },
            },
          },
        },
      },
    },
  })
  if (member === null) {
    return slhReconciliationBatchFailure('SLH_RECON_BATCH_LINE_NOT_FOUND', '批次成员行不存在', 404)
  }
  return member
}

/**
 * 已入账行不可再撤销核对、修正装柜/销售金额、挂起或重新结算：
 * 资金与 COD 已落账，任何作废结算的动作都会制造不可逆的账实不一致。
 */
export function assertSlhReconciliationMemberNotFundPosted(
  member: Pick<SlhReconciliationCommandMember, 'fundPostedAt'>,
): void {
  if (member.fundPostedAt !== null) {
    return slhReconciliationBatchFailure('SLH_RECON_BATCH_ALREADY_POSTED', '该行已入账，不能再撤销核对或修正', 409)
  }
}

/**
 * 作废本行结算并清两处核对留痕：撤销核对、挂起、修正前的共同前置。
 * 只动本行；修改销售金额导致同订单多行失效由金额修正自己按订单处理。
 */
export async function revertSlhReconciliationMember(
  tx: Prisma.TransactionClient,
  member: { readonly id: string, readonly lineId: string, readonly reconciledAt: Date | null },
): Promise<boolean> {
  if (member.reconciledAt === null) {
    return false
  }
  await tx.slhReconciliationSettlement.updateMany({
    where: { batchLineId: member.id, status: 'ACTIVE' },
    data: { status: 'SUPERSEDED' },
  })
  await tx.slhReconciliationBatchLine.update({
    where: { id: member.id },
    data: { reconciledAt: null, reconciledById: null },
  })
  await tx.slhBillLine.update({
    where: { id: member.lineId },
    data: { reconciledAt: null },
  })
  return true
}
