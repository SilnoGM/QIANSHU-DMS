import { createHash } from 'node:crypto'
import { Injectable } from '@nestjs/common'
import { Prisma } from '../../generated/prisma/client'
import { hasPersistenceCode, hasPersistenceConstraint, readPersistenceErrorFacts } from '../../infrastructure/database/persistence-error-facts'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { applyTransactionTimeouts } from '../../infrastructure/database/transaction-timeouts'
import { ApiException } from '../../infrastructure/http/api.exception'
import { AccessControlService } from '../access-control/access-control.service'
import { DataScopeService, dataScopeFallback } from '../access-control/data-scope.service'
import { AuditService, AuditWriteFailedError } from '../audit/audit.service'
import { DictionaryLookupService, DictionaryValueUnavailableError } from '../dictionaries/dictionary-lookup.service'
import { FundPostingService } from '../fund-accounts/application/fund-posting.contract'
import { truncateFundSourceText } from '../fund-accounts/application/fund-source-snapshot'
import { FundPostingError } from '../fund-accounts/application/fund-posting.errors'
import { FundCalculationError } from '../fund-accounts/domain/fund-calculation.errors'
import { MediaAssetService, MediaAssetLifecycleError } from '../media/media-asset.service'
import { MediaContentDeliveryService } from '../media/media-content-delivery.service'
import { requireMediaObjectKeyNamespace } from '../media/media-storage'
import { noopSystemNotifications } from '../notifications/noop-system-notification'
import { SystemNotificationService } from '../notifications/system-notification.service'
import { PackagingPaymentProfileService } from '../payment-recipients/packaging-payment-profile.service'
import { purchaseOrderPartScopeWhere } from '../purchase-orders/purchase-order-access'
import { packagingCostScopeWhere } from './packaging-cost-access'
import { PackagingCostQueryService } from './packaging-cost-query.service'
import { normalizePackagingCostCreate, normalizePackagingCostAmountUpdate, normalizePackagingPayment, packagingCostFailure, packagingCostIdempotencyKey, packagingCostUuid, type PackagingCostContext } from './packaging-cost.normalizer'
import type { PackagingCostRequestCreateDto, PackagingCostRequestPayDto, PackagingCostRequestUpdateAmountDto } from './packaging-cost.dto'

const hash = (value: string) => createHash('sha256').update(value).digest()
const imageFailure = () => packagingCostFailure('PACKAGING_COST_IMAGE_UNAVAILABLE', '所选截图凭证当前不可用，请重新上传')
function stateChanged(): never { return packagingCostFailure('PACKAGING_COST_STATE_CHANGED', '提报状态已变化，请刷新后重新核对', 409) }
export function mapError(error: unknown): never {
  if (error instanceof ApiException) throw error
  if (error instanceof DictionaryValueUnavailableError) return packagingCostFailure('PACKAGING_COST_TYPE_UNAVAILABLE', '包装类型当前不可用')
  if (error instanceof MediaAssetLifecycleError) return imageFailure()
  if (error instanceof FundPostingError) {
    if (error.code === 'FUND_CONCURRENT_STATE_CHANGED') return stateChanged()
    if (error.code === 'FUND_INTERNAL_ERROR') return packagingCostFailure('INTERNAL_ERROR', '资金服务内部错误', 500)
    return packagingCostFailure('PACKAGING_COST_POSTING_UNAVAILABLE', '归属人资金账户或 WOODEN_PACKING_COST 规则当前不可用，付款未完成')
  }
  if (error instanceof FundCalculationError) return packagingCostFailure('PACKAGING_COST_POSTING_UNAVAILABLE', '当前金额无法按包装费用规则记账，付款未完成')
  const facts = readPersistenceErrorFacts(error)
  // 归属口径切换后，旧触发器仍可能以 23514 拒绝；这是可刷新的业务冲突，不能暴露成 500。
  if (hasPersistenceCode(facts, '23514') && hasPersistenceConstraint(facts, 'packaging_cost_requests_source_check')) {
    return packagingCostFailure('PACKAGING_COST_OWNERSHIP_CHANGED', '货件归属已变化，请刷新后重新提报', 409)
  }
  if ((error instanceof AuditWriteFailedError && error.transactionConflict) || ['P2034', '40001', '40P01', '55P03', '57014'].some(code => hasPersistenceCode(facts, code))) return stateChanged()
  throw error
}
@Injectable()
export class PackagingCostService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly queries: PackagingCostQueryService,
    private readonly dictionary: DictionaryLookupService,
    private readonly media: MediaAssetService,
    private readonly delivery: MediaContentDeliveryService,
    private readonly access: AccessControlService,
    private readonly audit: AuditService,
    private readonly funds: FundPostingService,
    private readonly recipients: PackagingPaymentProfileService,
    private readonly dataScope: DataScopeService = dataScopeFallback(),
    private readonly notifications: SystemNotificationService = noopSystemNotifications,
  ) {}
  private async authorize(tx: Prisma.TransactionClient, context: PackagingCostContext, permissions: string[]) {
    const user = await tx.user.findUnique({ where: { id: context.actorUserId }, select: { status: true } })
    const granted = await this.access.getPermissionCodesInTransaction(tx, context.actorUserId)
    if (user?.status !== 'ACTIVE' || !this.access.hasAll(granted, permissions)) return packagingCostFailure('FORBIDDEN', '权限不足', 403)
  }
  async submit(context: PackagingCostContext, input: PackagingCostRequestCreateDto, key: unknown) {
    const normalized = normalizePackagingCostCreate(input)
    const idempotencyKeyHash = hash(packagingCostIdempotencyKey(key))
    const requestFingerprintHash = hash(JSON.stringify({ format: 'packaging-cost.create.v1', ...normalized }))
    const replay = async (tx: Pick<Prisma.TransactionClient, 'packagingCostRequest'>) => {
      const row = await tx.packagingCostRequest.findFirst({ where: { submittedByUserId: context.actorUserId, idempotencyKeyHash } })
      if (row && !Buffer.from(row.requestFingerprintHash).equals(requestFingerprintHash)) return packagingCostFailure('PACKAGING_COST_IDEMPOTENCY_CONFLICT', '该提交标识已用于不同的提报内容', 409)
      return row
    }
    let id: string
    try {
      id = await this.prisma.$transaction(async tx => {
        await applyTransactionTimeouts(tx)
        await this.authorize(tx, context, ['packaging-costs:create'])
        const previous = await replay(tx)
        if (previous) return previous.id
        const scope = await this.dataScope.resolveInTransaction(tx, context.actorUserId)
        const locator = await tx.purchaseOrderPart.findFirst({ where: { id: normalized.shipmentId, ...purchaseOrderPartScopeWhere(scope, context.actorUserId) }, select: { purchaseOrderId: true } })
        // SELF 下不可见的货件与不存在的货件返回同一 404，避免探测他人销售归属。
        if (!locator) return scope === 'SELF'
          ? packagingCostFailure('PURCHASE_ORDER_PART_NOT_FOUND', '货件不存在', 404)
          : packagingCostFailure('PACKAGING_COST_NOT_ALLOWED', '货件不存在或当前不能提报')
        // 与入仓/采购变更保持父单到货件的锁序；只读取销售身份，不倒序申请销售行写锁。
        await tx.$queryRaw(Prisma.sql`SELECT id FROM purchase_orders WHERE id = ${locator.purchaseOrderId}::uuid FOR UPDATE`)
        await tx.$queryRaw(Prisma.sql`SELECT id FROM purchase_order_parts WHERE id = ${normalized.shipmentId}::uuid FOR UPDATE`)
        const raced = await replay(tx)
        if (raced) return raced.id
        const shipment = await tx.purchaseOrderPart.findUnique({ where: { id: normalized.shipmentId }, include: { purchaseOrder: true, ownershipCurrent: { include: { ownerSalesOrder: true } } } })
        const ownership = shipment?.ownershipCurrent
        const order = shipment?.purchaseOrder
        // 归属投影被作废时不能继续使用旧销售身份，否则付款会落到错误的资金账户。
        const source = ownership?.state === 'ACTIVE' ? ownership.ownerSalesOrder : null
        if (!shipment || shipment.status !== 'ACTIVE' || !shipment.warehouseReceivedAt || !shipment.shippedAt || !shipment.shipmentNo || !shipment.shippingMarkText
          || !order || !['CONFIRMED', 'COMPLETED'].includes(order.orderStatus) || !source) return packagingCostFailure('PACKAGING_COST_NOT_ALLOWED', '仅已到仓且有销售来源的有效货件可以提报')
        if (normalized.packagingVendor === 'CHENGXIN') await this.recipients.requireConfigured(tx)
        const packagingType = await this.dictionary.requireEffectiveValue(tx, { dictionaryCode: 'warehouse.packaging_type', value: normalized.packagingType })
        const assetIds = [normalized.packagingImageMediaAssetId, normalized.quotationImageMediaAssetId].sort()
        await tx.$queryRaw(Prisma.sql`SELECT id FROM media_assets WHERE id IN (${Prisma.join(assetIds.map(value => Prisma.sql`${value}::uuid`))}) ORDER BY id FOR UPDATE`)
        const assets = await tx.mediaAsset.findMany({ where: {
          id: { in: assetIds }, createdByUserId: context.actorUserId, status: 'UPLOADING', uploadExpiresAt: { gt: new Date() },
          mediaType: 'IMAGE', mimeType: { in: ['image/jpeg', 'image/png', 'image/webp'] }, sizeBytes: { gt: 0n, lte: 10n * 1024n * 1024n },
          objectKey: { not: null }, checksumSha256: { not: null }, deletedAt: null, uploadPurpose: null,
        } })
        if (assets.length !== 2) return imageFailure()
        for (const asset of assets) {
          try {
            const stored = await this.delivery.stat(requireMediaObjectKeyNamespace(asset.objectKey!, 'assets'))
            if (!stored || stored.sizeBytes !== asset.sizeBytes) return imageFailure()
          } catch (error) {
            if (error instanceof ApiException) throw error
            return packagingCostFailure('MEDIA_STORAGE_UNAVAILABLE', '截图存储暂时不可用', 503)
          }
          await this.media.activate(tx, asset.id)
        }
        const { paymentRecipients, ...submission } = normalized
        const row = await tx.packagingCostRequest.create({ data: {
          ...submission, packagingVendor: normalized.packagingVendor as 'CHENGXIN' | 'OTHER', packagingTypeName: packagingType.label,
          shipmentNo: shipment.shipmentNo, shippingMarkText: shipment.shippingMarkText, purchaseOrderId: order.id, purchaseOrderNo: order.orderNo,
          salesOrderId: source.id, salesOrderNo: source.orderNo, ownerUserId: source.issuerUserId,
          currencyCode: 'CNY', submittedByUserId: context.actorUserId, idempotencyKeyHash, requestFingerprintHash,
        } })
        if (paymentRecipients) await this.recipients.createForRequest(tx, context.actorUserId, row.id, paymentRecipients)
        await this.audit.record(tx, { eventType: 'PACKAGING_COST_SUBMITTED', actorType: 'USER', actorUserId: context.actorUserId, requestId: context.requestId, outcome: 'SUCCESS', targetType: 'PACKAGING_COST_REQUEST', targetId: row.id, metadata: { shipmentId: row.shipmentId, amount: row.amount.toFixed(2), currencyCode: 'CNY' } })
        return row.id
      }, { timeout: 30_000 })
    } catch (error) {
      // 不同货件使用同一幂等键会在唯一约束竞争；只能在回滚后读取已提交结果。
      if (hasPersistenceCode(readPersistenceErrorFacts(error), 'P2002')) {
        const previous = await replay(this.prisma)
        if (previous) return this.queries.getById(previous.id, context.actorUserId)
      }
      return mapError(error)
    }
    return this.queries.getById(id, context.actorUserId)
  }
  async updateAmount(context: PackagingCostContext, rawId: string, input: PackagingCostRequestUpdateAmountDto) {
    const id = packagingCostUuid(rawId)
    const correction = normalizePackagingCostAmountUpdate(input)
    try {
      return await this.prisma.$transaction(async tx => {
        await applyTransactionTimeouts(tx)
        await this.authorize(tx, context, ['packaging-costs:create'])
        const scope = await this.dataScope.resolveInTransaction(tx, context.actorUserId)
        // 修改与付款竞争同一行锁并校验版本：先付款即禁止修改，先修改则旧金额付款必须重新核对。
        // SELF 下锁语句和读取都带归属人条件，他人提报与不存在同样返回 404。
        const scopeSql = scope === 'SELF' ? Prisma.sql`AND "owner_user_id" = CAST(${context.actorUserId} AS uuid)` : Prisma.sql``
        await tx.$queryRaw(Prisma.sql`SELECT id FROM packaging_cost_requests WHERE id = ${id}::uuid ${scopeSql} FOR UPDATE`)
        const row = await tx.packagingCostRequest.findFirst({ where: { id, ...packagingCostScopeWhere(scope, context.actorUserId) } })
        if (!row) return packagingCostFailure('PACKAGING_COST_NOT_FOUND', '打木架提报不存在', 404)
        if (row.status !== 'PENDING_PAYMENT' || row.version !== correction.expectedVersion) return stateChanged()
        if (!row.amount.equals(correction.amount)) {
          // 原提交指纹保持不变，使原请求的网络重试仍定位同一提报，不产生第二笔费用。
          await tx.packagingCostRequest.update({ where: { id }, data: { amount: correction.amount, version: { increment: 1 } } })
          await this.audit.record(tx, { eventType: 'PACKAGING_COST_AMOUNT_UPDATED', actorType: 'USER', actorUserId: context.actorUserId, requestId: context.requestId, outcome: 'SUCCESS', targetType: 'PACKAGING_COST_REQUEST', targetId: id,
            metadata: { previousAmount: row.amount.toFixed(2), amount: correction.amount, currencyCode: 'CNY', previousVersion: row.version, version: row.version + 1 } })
        }
        return this.queries.getSummaryById(id, tx)
      }, { timeout: 30_000 })
    } catch (error) { return mapError(error) }
  }
  async pay(context: PackagingCostContext, rawId: string, input: PackagingCostRequestPayDto) {
    const id = packagingCostUuid(rawId)
    const payment = normalizePackagingPayment(input)
    const fingerprint = hash(JSON.stringify({ format: 'packaging-cost.pay.v2', ...payment }))
    try {
      await this.prisma.$transaction(async tx => {
        await applyTransactionTimeouts(tx)
        await this.authorize(tx, context, ['packaging-costs:read', 'packaging-costs:pay'])
        const scope = await this.dataScope.resolveInTransaction(tx, context.actorUserId)
        // 财务等 ALL 角色保持全量付款；SELF 只能付款本人销售归属的提报。
        const scopeSql = scope === 'SELF' ? Prisma.sql`AND "owner_user_id" = CAST(${context.actorUserId} AS uuid)` : Prisma.sql``
        await tx.$queryRaw(Prisma.sql`SELECT id FROM packaging_cost_requests WHERE id = ${id}::uuid ${scopeSql} FOR UPDATE`)
        const row = await tx.packagingCostRequest.findFirst({ where: { id, ...packagingCostScopeWhere(scope, context.actorUserId) } })
        if (!row) return packagingCostFailure('PACKAGING_COST_NOT_FOUND', '打木架提报不存在', 404)
        // 同一付款人对同一版本的网络重试可重放；其他付款人或不同版本不能覆盖已付款事实。
        if (row.status === 'PAID' && row.paidByUserId === context.actorUserId && row.version === payment.expectedVersion + 1 && row.paymentFingerprintHash && Buffer.from(row.paymentFingerprintHash).equals(fingerprint)) return
        if (row.status !== 'PENDING_PAYMENT' || row.version !== payment.expectedVersion) return stateChanged()
        const recipient = await this.recipients.resolveForPayment(tx, row, payment)
        await tx.$queryRaw(Prisma.sql`SELECT id FROM media_assets WHERE id = ${payment.voucher.mediaAssetId}::uuid FOR UPDATE`)
        const voucher = await tx.mediaAsset.findFirst({ where: { id: payment.voucher.mediaAssetId, status: 'UPLOADING', createdByUserId: context.actorUserId, uploadExpiresAt: { gt: new Date() },
          uploadPurpose: 'PACKAGING_PAYMENT_VOUCHER', packagingCostUploadId: id, mediaType: 'IMAGE', mimeType: { in: ['image/jpeg', 'image/png', 'image/webp'] }, sizeBytes: { gt: 0n, lte: 10485760n },
          deletedAt: null, objectKey: { not: null }, checksumSha256: { not: null } } })
        if (!voucher?.objectKey) return imageFailure()
        try {
          const stored = await this.delivery.stat(requireMediaObjectKeyNamespace(voucher.objectKey, 'assets'))
          if (!stored || stored.sizeBytes !== voucher.sizeBytes) return imageFailure()
        } catch (error) {
          if (error instanceof ApiException) throw error
          return packagingCostFailure('MEDIA_STORAGE_UNAVAILABLE', '付款截图存储暂时不可用', 503)
        }
        await this.media.activate(tx, voucher.id)
        const fundContext = { ...context, sourceCode: 'PACKAGING_COST', consumerCode: 'PACKAGING_COST.PAY' }
        // 提报行只存单号，客户名需要回到销售单取；单条主键读取不会改变本事务的锁序。
        const salesOrder = await tx.salesOrder.findUnique({ where: { id: row.salesOrderId }, select: { customerName: true } })
        const customerName = salesOrder?.customerName ?? null
        const postingInput = {
          postingTypeCode: 'WOODEN_PACKING_COST', userId: row.ownerUserId, amount: row.amount.toFixed(2),
          businessId: row.id, businessNo: row.shipmentNo, summary: '打木架费用付款',
          source: {
            headline: `${row.shipmentNo} · 打木架费用`,
            ...(customerName === null ? {} : { subject: customerName }),
            action: '打木架费用',
            ...(customerName === null ? {} : { customerName }),
            documentNo: row.shipmentNo,
            link: { kind: 'PACKAGING_COST' as const, id: row.id },
            detail: [
              ...(row.packagingTypeName
                ? [{ label: '包装类型', value: row.packagingTypeName }]
                : []),
              ...(row.salesOrderNo
                ? [{ label: '销售单', value: row.salesOrderNo }]
                : []),
              ...(row.purchaseOrderNo
                ? [{ label: '采购单', value: row.purchaseOrderNo }]
                : []),
              ...(row.shippingMarkText
                ? [{ label: '唛头', value: truncateFundSourceText(row.shippingMarkText) }]
                : []),
            ],
          },
          idempotencyKey: row.id,
        }
        // 以提报时固定的销售出单人为资金归属，不能使用当前付款人。
        // 预览和入账共用当前事务及配置/账户锁；规则、比例、资金和付款审计任一失败均回滚。
        const preview = await this.funds.previewBusinessEventInTransaction(tx, fundContext, postingInput)
        const posting = await this.funds.postBusinessEventInTransaction(tx, fundContext, postingInput, preview)
        // 统一使用应用时钟，避免数据库时间经 Prisma 回写时被适配器按会话时区重解释。
        const now = new Date()
        await tx.packagingCostRequest.update({ where: { id }, data: { paymentVoucherMediaAssetId: voucher.id, recipientQrMediaAssetId: recipient.qrMediaAssetId, recipientSnapshot: recipient.snapshot as unknown as Prisma.InputJsonObject, paymentRemark: payment.remark, paymentFingerprintHash: fingerprint, status: 'PAID', paidByUserId: context.actorUserId, paidAt: now, version: { increment: 1 } } })
        await this.audit.record(tx, { eventType: 'PACKAGING_COST_PAID', actorType: 'USER', actorUserId: context.actorUserId, requestId: context.requestId, outcome: 'SUCCESS', targetType: 'PACKAGING_COST_REQUEST', targetId: id, metadata: { amount: row.amount.toFixed(2), currencyCode: 'CNY', fundPostingBatchId: posting.batchId } })
        await this.notifications.publish({
          eventType: 'PACKAGING_COST_PAID',
          source: { type: 'PACKAGING_COST_REQUEST', id },
          target: { kind: 'USERS', userIds: [row.submittedByUserId] },
          variables: {
            amount: row.amount.toFixed(2),
            currencyCode: 'CNY',
            shipmentNo: row.shipmentNo,
          },
          media: [
            { assetId: voucher.id, sourceKey: 'packaging.paymentVoucher' },
            { assetId: row.packagingImageMediaAssetId, sourceKey: 'packaging.packagingImage' },
            { assetId: row.quotationImageMediaAssetId, sourceKey: 'packaging.quotationImage' },
          ],
          dedupeKey: `packaging-cost-paid:${id}`,
          priority: 'NORMAL',
          requestedByUserId: context.actorUserId,
        }, { transaction: tx })
      }, { timeout: 30_000 })
    } catch (error) { return mapError(error) }
    return this.queries.getById(id, context.actorUserId)
  }
}
