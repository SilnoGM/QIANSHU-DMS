import { createHash } from 'node:crypto'
import { Injectable } from '@nestjs/common'
import { Prisma } from '../../generated/prisma/client'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { applyTransactionTimeouts } from '../../infrastructure/database/transaction-timeouts'
import { hasPersistenceCode, hasPersistenceConstraint, readPersistenceErrorFacts } from '../../infrastructure/database/persistence-error-facts'
import { ApiException } from '../../infrastructure/http/api.exception'
import { buildKeywordSearch, keywordContains } from '../../infrastructure/search/keyword-search'
import { AccessControlService } from '../access-control/access-control.service'
import { AuditService } from '../audit/audit.service'
import { DictionaryLookupService, DictionaryValueUnavailableError } from '../dictionaries/dictionary-lookup.service'
import { OceanFreightSourceFileService } from '../media/ocean-freight-source-file.service'
import { NumberingGeneratorService } from '../numbering/numbering-generator.service'
import { NumberingGenerationError } from '../numbering/numbering.errors'
import { calculateOceanVolume } from '../ocean-freight-calculation/ocean-freight-calculation'
import { serializeContainerBatch as serialize, serializeContainerItem as serializeItem, containerSummaryInclude } from './container-batch.serializer'
import { markShipmentsContainerLoaded } from './container-load-fact'
import { clearShipmentsContainerLoaded } from './container-unload-fact'
import { advanceSalesOrdersWhenAllShipmentsLoaded, lockSalesOrderChains, retreatSalesOrdersWhenShipmentsUnloaded, salesOrderIdsOfShipments } from '../purchase-orders/shipments/sales-order-container-load-progress'
import { resolveLoadGroupExpansion, resolveLoadGroupMembership } from '../purchase-orders/shipments/shipment-load-group.resolver'
import { buildContainerBatchListWhere, withContainerBindingFilter } from './container-binding-filter'
import { ContainerBindingFilterDto, ContainerLoadingItemReconciliationStatusDto, ContainerReconciliationFilterDto } from './container-batch.dto'
import type { ContainerBatchDto, ContainerBatchListQueryDto, ContainerBatchPageQueryDto, ContainerLoadingItemCreateDto, ContainerLoadingItemDto } from './container-batch.dto'
import { CONTAINER_RECONCILED_MEMBER_WHERE, withContainerReconciliationFilter } from './container-reconciliation-filter'
import { containerFailure, containerUuid, deriveContainerDate, normalizeContainerCreate, normalizeLoadingItemCreate, normalizeContainerUpdate, normalizeLoadingItemUpdate, requireContainerVersion, type ContainerCommandContext } from './container-batch.normalizer'
import { containerShipmentEligibilitySelect, resolveContainerShipmentEligibility } from './container-shipment-eligibility'

const hash = (input: unknown) => createHash('sha256').update(JSON.stringify(input)).digest('hex')
function mapError(error: unknown): never {
  if (error instanceof ApiException) throw error
  if (error instanceof DictionaryValueUnavailableError) return containerFailure('CONTAINER_WAREHOUSE_UNAVAILABLE', '目的地仓库当前不可用')
  if (error instanceof NumberingGenerationError) return containerFailure('CONTAINER_NUMBERING_UNAVAILABLE', '柜次编号暂时无法派发，请检查编号规则后重试', 409)
  const facts = readPersistenceErrorFacts(error)
  if (hasPersistenceConstraint(facts, 'container_loading_items_shipment_delivered_check')) return containerFailure('CONTAINER_SHIPMENT_DELIVERED', '货件已签收，不能装柜', 422)
  if (['P2002', '23505'].some(code => hasPersistenceCode(facts, code))) return containerFailure('CONTAINER_BATCH_CONFLICT', '该仓库同日同序号柜次或装柜记录已经存在', 409)
  if (['P2034', '40001', '40P01', '55P03', '57014'].some(code => hasPersistenceCode(facts, code))) return containerFailure('CONTAINER_STATE_CHANGED', '资料已变化或正在处理，请刷新后重试', 409)
  throw error
}

@Injectable()
export class ContainerBatchService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly numbering: NumberingGeneratorService,
    private readonly dictionary: DictionaryLookupService,
    private readonly sourceFiles: OceanFreightSourceFileService,
    private readonly access: AccessControlService,
    private readonly audit: AuditService,
  ) {}

  /**
   * 装柜组展开后的统一货件锁与资格校验：按货件 ID 排序取锁，逐个成员校验，
   * 避免只校验主货件而把不可装柜的成员带进装柜事实。
   */
  private async lockShipments(tx: Prisma.TransactionClient, shipmentIds: readonly string[]): Promise<void> {
    const ids = [...new Set(shipmentIds)].sort()
    if (ids.length === 0) return
    await tx.$queryRaw(Prisma.sql`
      SELECT id FROM purchase_order_parts
       WHERE id IN (${Prisma.join(ids.map(value => Prisma.sql`${value}::uuid`))})
       ORDER BY id FOR UPDATE`)
  }

  private async lockEligibleShipments(
    tx: Prisma.TransactionClient,
    shipmentIds: readonly string[],
    batchId: string,
    warehouseValue: string,
  ): Promise<void> {
    const ids = [...new Set(shipmentIds)].sort()
    if (ids.length === 0) return
    await this.lockShipments(tx, ids)
    for (const id of ids) {
      const row = await tx.purchaseOrderPart.findUnique({ where: { id }, select: containerShipmentEligibilitySelect })
      if (!row) return containerFailure('CONTAINER_SHIPMENT_UNAVAILABLE', '货件不存在或已经取消')
      const failure = resolveContainerShipmentEligibility(row, batchId, warehouseValue)
      if (failure) return containerFailure(failure.code, failure.message, failure.status)
    }
  }

  private async authorize(tx: Prisma.TransactionClient, actorUserId: string, permission: string) {
    containerUuid(actorUserId)
    const user = await tx.user.findUnique({ where: { id: actorUserId }, select: { status: true } })
    const codes = await this.access.getPermissionCodesInTransaction(tx, actorUserId)
    if (user?.status !== 'ACTIVE' || !this.access.hasAll(codes, [permission])) return containerFailure('FORBIDDEN', '权限不足', 403)
  }

  async create(context: ContainerCommandContext, input: unknown, key: unknown): Promise<ContainerBatchDto> {
    const normalized = normalizeContainerCreate(input), creationRequestKey = containerUuid(key)
    const creationPayloadHash = hash({ format: 'container.create.v1', ...normalized })
    try {
      return await this.prisma.$transaction(async tx => {
        await applyTransactionTimeouts(tx)
        await this.authorize(tx, context.actorUserId, 'container-batches:create')
        // 创建意图锁位于发号之前，网络重试只恢复同一对象，不再次消耗编号。
        await tx.$queryRaw(Prisma.sql`SELECT 1 AS locked FROM pg_advisory_xact_lock(hashtextextended(${`container.create:${context.actorUserId}:${creationRequestKey}`}, 0))`)
        const previous = await tx.containerBatch.findUnique({ where: { createdById_creationRequestKey: { createdById: context.actorUserId, creationRequestKey } }, include: containerSummaryInclude })
        if (previous) {
          if (previous.creationPayloadHash !== creationPayloadHash) return containerFailure('CONTAINER_IDEMPOTENCY_CONFLICT', '该提交标识已用于不同的柜次资料', 409)
          return serialize(previous)
        }
        const [{ now }] = await tx.$queryRaw<[{ now: Date }]>(Prisma.sql`SELECT transaction_timestamp() AS now`)
        const date = deriveContainerDate(normalized.containerBatchName, now)
        await this.dictionary.requireEffectiveValue(tx, { dictionaryCode: 'mainland.warehouse', value: normalized.warehouseValue })
        await this.sourceFiles.attach(tx, normalized.sourceFileId, context.actorUserId)
        const issuance = await this.numbering.generateScopedInTransaction(tx, { ruleCode: 'CONTAINER_BATCH_NO', consumerCode: 'CONTAINER_BATCH.CREATE', idempotencyKey: `${context.actorUserId}:${creationRequestKey}`, requestFingerprint: creationPayloadHash })
        const row = await tx.containerBatch.create({ data: { ...normalized, ...date, containerBatchNo: issuance.number, numberingIssuanceId: issuance.issuanceId, creationRequestKey, creationPayloadHash, createdById: context.actorUserId, updatedById: context.actorUserId } })
        await this.audit.record(tx, { eventType: 'CONTAINER_BATCH_CREATED', outcome: 'SUCCESS', actorType: 'USER', actorUserId: context.actorUserId, requestId: context.requestId, targetType: 'CONTAINER_BATCH', targetId: row.id, metadata: { containerBatchNo: row.containerBatchNo, warehouseValue: row.warehouseValue } })
        return serialize(row)
      }, { timeout: 30_000 })
    } catch (error) { return mapError(error) }
  }

  async get(id: string): Promise<ContainerBatchDto> {
    const row = await this.prisma.containerBatch.findUnique({ where: { id: containerUuid(id) }, include: containerSummaryInclude })
    if (!row) return containerFailure('CONTAINER_BATCH_NOT_FOUND', '柜次不存在', 404)
    return serialize(row)
  }
  async list(query: ContainerBatchPageQueryDto) {
    const selected = query.bindingState ?? ContainerBindingFilterDto.ALL
    const selectedReconciliation = query.reconciliationState ?? ContainerReconciliationFilterDto.ALL
    // 页签计数忽略本维度、保留另一维度；列表、总数与计数共用同一份条件与快照。
    const base = buildContainerBatchListWhere(query, { omitBindingState: true, omitReconciliationState: true })
    // 绑定页签的计数保留对账筛选，对账页签的计数保留绑定筛选，数字才能与切到该页签后的列表一致。
    const bindingBase = withContainerReconciliationFilter(base, selectedReconciliation)
    const reconciliationBase = withContainerBindingFilter(base, selected)
    const where = withContainerReconciliationFilter(reconciliationBase, selectedReconciliation)
    const [rows, total, bindAll, bindFull, bindPartial, bindNone, recAll, recFull, recPartial, recNone] = await this.prisma.$transaction([
      this.prisma.containerBatch.findMany({ where, include: containerSummaryInclude, skip: (query.page - 1) * query.pageSize, take: query.pageSize, orderBy: { containerBatchNo: 'desc' } }),
      // 两个筛选维度同时生效后，组合结果的 total 已经不等于任何单个页签的计数，必须单独取。
      this.prisma.containerBatch.count({ where }),
      this.prisma.containerBatch.count({ where: withContainerBindingFilter(bindingBase, ContainerBindingFilterDto.ALL) }),
      this.prisma.containerBatch.count({ where: withContainerBindingFilter(bindingBase, ContainerBindingFilterDto.FULL) }),
      this.prisma.containerBatch.count({ where: withContainerBindingFilter(bindingBase, ContainerBindingFilterDto.PARTIAL) }),
      this.prisma.containerBatch.count({ where: withContainerBindingFilter(bindingBase, ContainerBindingFilterDto.NONE) }),
      this.prisma.containerBatch.count({ where: withContainerReconciliationFilter(reconciliationBase, ContainerReconciliationFilterDto.ALL) }),
      this.prisma.containerBatch.count({ where: withContainerReconciliationFilter(reconciliationBase, ContainerReconciliationFilterDto.FULL) }),
      this.prisma.containerBatch.count({ where: withContainerReconciliationFilter(reconciliationBase, ContainerReconciliationFilterDto.PARTIAL) }),
      this.prisma.containerBatch.count({ where: withContainerReconciliationFilter(reconciliationBase, ContainerReconciliationFilterDto.NONE) }),
    ], { isolationLevel: 'RepeatableRead' })
    const counts: Record<ContainerBindingFilterDto, number> = { ALL: bindAll, FULL: bindFull, PARTIAL: bindPartial, NONE: bindNone }
    const reconciliationCounts: Record<ContainerReconciliationFilterDto, number> = { ALL: recAll, FULL: recFull, PARTIAL: recPartial, NONE: recNone }
    return {
      items: rows.map(serialize),
      total,
      bindingCounts: [
        { value: ContainerBindingFilterDto.ALL, count: counts[ContainerBindingFilterDto.ALL] },
        { value: ContainerBindingFilterDto.FULL, count: counts[ContainerBindingFilterDto.FULL] },
        { value: ContainerBindingFilterDto.PARTIAL, count: counts[ContainerBindingFilterDto.PARTIAL] },
        { value: ContainerBindingFilterDto.NONE, count: counts[ContainerBindingFilterDto.NONE] },
      ],
      reconciliationCounts: [
        { value: ContainerReconciliationFilterDto.ALL, count: reconciliationCounts[ContainerReconciliationFilterDto.ALL] },
        { value: ContainerReconciliationFilterDto.FULL, count: reconciliationCounts[ContainerReconciliationFilterDto.FULL] },
        { value: ContainerReconciliationFilterDto.PARTIAL, count: reconciliationCounts[ContainerReconciliationFilterDto.PARTIAL] },
        { value: ContainerReconciliationFilterDto.NONE, count: reconciliationCounts[ContainerReconciliationFilterDto.NONE] },
      ],
    }
  }
  async items(id: string, query: ContainerBatchListQueryDto, actorUserId?: string) {
    await this.get(id)
    const permissions = actorUserId ? await this.access.getPermissionCodes(actorUserId) : []
    const canPurchase = permissions.includes('purchase-orders:read'), canSales = permissions.includes('sales-orders:read')
    const keywordSearch = buildKeywordSearch(query.search)
    const where: Prisma.ContainerLoadingItemWhereInput = { containerBatchId: id, ...(keywordSearch.isEmpty ? {} : { OR: keywordSearch.variants.flatMap(variant => [
      { goodsName: keywordContains(variant) },
      { oceanShippingMarkText: keywordContains(variant) },
      { warehouseReceiptReference: keywordContains(variant) },
      { recipientName: keywordContains(variant) },
    ]) }) }
    const [rows, total] = await this.prisma.$transaction([
      this.prisma.containerLoadingItem.findMany({ where, include: { shipment: { select: { shipmentNo: true, shippingMarkText: true, purchaseOrder: { select: { id: true, orderNo: true, salesOrder: { select: { id: true, orderNo: true } } } }, ownershipCurrent: { select: { ownerSalesOrder: { select: { id: true, orderNo: true, customerName: true } } } } } }, reconciliationBatchLines: { where: CONTAINER_RECONCILED_MEMBER_WHERE, select: { id: true }, take: 1 } }, skip: (query.page - 1) * query.pageSize, take: query.pageSize, orderBy: { lineNumber: 'asc' } }),
      this.prisma.containerLoadingItem.count({ where }),
    ], { isolationLevel: 'RepeatableRead' })
    // 对账状态只由「已完成批次」的成员行决定；创建/更新响应不加载该关系，因此只在明细列表给出实际值。
    return { items: rows.map(row => serializeItem(row, canPurchase, canSales, row.reconciliationBatchLines.length > 0 ? ContainerLoadingItemReconciliationStatusDto.RECONCILED : ContainerLoadingItemReconciliationStatusDto.PENDING)), total }
  }

  async createItem(context: ContainerCommandContext, rawId: string, input: ContainerLoadingItemCreateDto, key: unknown): Promise<ContainerLoadingItemDto> {
    const id = containerUuid(rawId), creationRequestKey = containerUuid(key)
    const normalized = normalizeLoadingItemCreate(input), expectedVersion = requireContainerVersion(input.expectedVersion)
    // 新增可空来源字段不改变阶段 1 的请求身份，已创建明细仍可使用原请求重试。
    const { grossWeightKg, lengthCm, widthCm, heightCm, reportedVolumeCai, recipientName, recipientPhone, recipientAddress, codAmountTwd, ...legacy } = normalized
    const measurements = Object.fromEntries(Object.entries({ grossWeightKg, lengthCm, widthCm, heightCm, reportedVolumeCai, recipientName, recipientPhone, recipientAddress, codAmountTwd }).filter(([, value]) => value !== null))
    const creationPayloadHash = hash({ format: 'container.item.create.v1', actorUserId: context.actorUserId, ...legacy, ...measurements, expectedVersion })
    // 按完整尺寸表达式先乘件数再取整；缺值保留 null，越界在打开事务前拒绝。
    const { volumeCai, chargeableVolumeCai } = calculateOceanVolume(normalized)
    try {
      return await this.prisma.$transaction(async tx => {
        await applyTransactionTimeouts(tx)
        await this.authorize(tx, context.actorUserId, 'container-batches:update')
        await tx.$queryRaw(Prisma.sql`SELECT id FROM container_batches WHERE id = ${id}::uuid FOR UPDATE`)
        const batch = await tx.containerBatch.findUnique({ where: { id } })
        if (!batch) return containerFailure('CONTAINER_BATCH_NOT_FOUND', '柜次不存在', 404)
        const previous = await tx.containerLoadingItem.findUnique({ where: { containerBatchId_creationRequestKey: { containerBatchId: id, creationRequestKey } } })
        if (previous) {
          if (previous.creationPayloadHash !== creationPayloadHash) return containerFailure('CONTAINER_IDEMPOTENCY_CONFLICT', '该提交标识已用于不同的装柜明细', 409)
          return serializeItem(previous)
        }
        if (batch.version !== expectedVersion) return containerFailure('CONTAINER_STATE_CHANGED', '柜次已更新，请刷新后重试', 409)
        let salesOrderIds: readonly string[] = []
        let targetShipmentId: string | null = null
        let loadGroupId: string | null = null
        if (normalized.shipmentId) {
          // 装柜组把成员展开成同一票：装柜行只关联主货件，事实写入全部成员。
          const expansion = await resolveLoadGroupExpansion(tx, [normalized.shipmentId])
          targetShipmentId = expansion.primaryByShipment.get(normalized.shipmentId) ?? normalized.shipmentId
          loadGroupId = expansion.groupByShipment.get(normalized.shipmentId) ?? null
          // 销售链条先于货件加锁：装柜会推进销售履约，必须与发货、入仓保持同一加锁顺序。
          salesOrderIds = await salesOrderIdsOfShipments(tx, expansion.shipmentIds)
          await lockSalesOrderChains(tx, salesOrderIds)
          await this.lockEligibleShipments(tx, expansion.shipmentIds, id, batch.warehouseValue)
          // 关联即已装柜：先写一次装柜事实，再由数据库触发器保证关联前提。
          await markShipmentsContainerLoaded(tx, this.audit, { actorUserId: context.actorUserId, requestId: context.requestId, containerBatchId: id, shipmentIds: expansion.shipmentIds, source: 'ITEM_CREATE' })
        }
        const last = await tx.containerLoadingItem.aggregate({ where: { containerBatchId: id }, _max: { lineNumber: true } })
        const row = await tx.containerLoadingItem.create({ data: { ...normalized, shipmentId: targetShipmentId, volumeCai, chargeableVolumeCai, containerBatchId: id, lineNumber: (last._max.lineNumber ?? 0) + 1, creationRequestKey, creationPayloadHash, createdById: context.actorUserId, updatedById: context.actorUserId } })
        await tx.containerBatch.update({ where: { id }, data: { version: { increment: 1 }, updatedById: context.actorUserId } })
        await this.audit.record(tx, { eventType: 'CONTAINER_LOADING_ITEM_CREATED', outcome: 'SUCCESS', actorType: 'USER', actorUserId: context.actorUserId, requestId: context.requestId, targetType: 'CONTAINER_LOADING_ITEM', targetId: row.id, metadata: { containerBatchId: id, shipmentId: row.shipmentId, requestedShipmentId: normalized.shipmentId, loadGroupId, lineNumber: row.lineNumber } })
        // 全部货件装柜后销售订单进入海运在途；未达标时保持现状，下次装柜再评估。
        await advanceSalesOrdersWhenAllShipmentsLoaded(tx, this.audit, { actorUserId: context.actorUserId, requestId: context.requestId, containerBatchId: id, salesOrderIds })
        return serializeItem(row)
      }, { timeout: 30_000 })
    } catch (error) { return mapError(error) }
  }

  async update(context: ContainerCommandContext, rawId: string, input: unknown): Promise<ContainerBatchDto> {
    const id = containerUuid(rawId), { expectedVersion, ...normalized } = normalizeContainerUpdate(input)
    try {
      return await this.prisma.$transaction(async tx => {
        await applyTransactionTimeouts(tx)
        await this.authorize(tx, context.actorUserId, 'container-batches:update')
        await tx.$queryRaw(Prisma.sql`SELECT id FROM container_batches WHERE id = ${id}::uuid FOR UPDATE`)
        const previous = await tx.containerBatch.findUnique({ where: { id } })
        if (!previous) return containerFailure('CONTAINER_BATCH_NOT_FOUND', '柜次不存在', 404)
        if (previous.version !== expectedVersion) return containerFailure('CONTAINER_STATE_CHANGED', '柜次已更新，请刷新后重试', 409)
        // 编辑沿用首次派发时的年份；跨年修改不应把历史柜次变成本年度柜次。
        const date = deriveContainerDate(normalized.containerBatchName, previous.createdAt)
        if (previous.warehouseValue !== normalized.warehouseValue) await this.dictionary.requireEffectiveValue(tx, { dictionaryCode: 'mainland.warehouse', value: normalized.warehouseValue })
        if (previous.sourceFileId !== normalized.sourceFileId) {
          if (previous.sourceFileId !== null) return containerFailure('CONTAINER_SOURCE_FILE_LOCKED', '已有来源文件暂不支持移除或替换，请保留原文件')
          await this.sourceFiles.attach(tx, normalized.sourceFileId, context.actorUserId)
        }
        const row = await tx.containerBatch.update({ where: { id }, data: { ...normalized, ...date, version: { increment: 1 }, updatedById: context.actorUserId }, include: containerSummaryInclude })
        await this.audit.record(tx, { eventType: 'CONTAINER_BATCH_UPDATED', outcome: 'SUCCESS', actorType: 'USER', actorUserId: context.actorUserId, requestId: context.requestId, targetType: 'CONTAINER_BATCH', targetId: id, metadata: { previousVersion: previous.version, version: row.version, warehouseValue: row.warehouseValue } })
        return serialize(row)
      }, { timeout: 30_000 })
    } catch (error) { return mapError(error) }
  }

  async updateItem(context: ContainerCommandContext, rawId: string, rawItemId: string, input: unknown): Promise<ContainerLoadingItemDto> {
    const id = containerUuid(rawId), itemId = containerUuid(rawItemId)
    const { expectedVersion, itemExpectedVersion, ...normalized } = normalizeLoadingItemUpdate(input)
    const { volumeCai, chargeableVolumeCai } = calculateOceanVolume(normalized)
    try {
      return await this.prisma.$transaction(async tx => {
        await applyTransactionTimeouts(tx)
        await this.authorize(tx, context.actorUserId, 'container-batches:update')
        await tx.$queryRaw(Prisma.sql`SELECT id FROM container_batches WHERE id = ${id}::uuid FOR UPDATE`)
        const batch = await tx.containerBatch.findUnique({ where: { id } })
        if (!batch) return containerFailure('CONTAINER_BATCH_NOT_FOUND', '柜次不存在', 404)
        await tx.$queryRaw(Prisma.sql`SELECT id FROM container_loading_items WHERE id = ${itemId}::uuid AND container_batch_id = ${id}::uuid FOR UPDATE`)
        const previous = await tx.containerLoadingItem.findFirst({ where: { id: itemId, containerBatchId: id } })
        if (!previous) return containerFailure('CONTAINER_LOADING_ITEM_NOT_FOUND', '装柜明细不存在', 404)
        if (batch.version !== expectedVersion || previous.version !== itemExpectedVersion) return containerFailure('CONTAINER_STATE_CHANGED', '柜次或装柜明细已更新，请刷新后重试', 409)
        const requestedShipmentId = normalized.shipmentId
        const previousMembership = previous.shipmentId === null
          ? null
          : await resolveLoadGroupMembership(tx, previous.shipmentId)
        const nextExpansion = requestedShipmentId === null
          ? null
          : await resolveLoadGroupExpansion(tx, [requestedShipmentId])
        const nextShipmentId = requestedShipmentId === null
          ? null
          : nextExpansion!.primaryByShipment.get(requestedShipmentId) ?? requestedShipmentId
        const nextMemberIds = nextExpansion?.shipmentIds ?? (nextShipmentId === null ? [] : [nextShipmentId])
        const previousMemberIds = previousMembership?.memberShipmentIds
          ?? (previous.shipmentId === null ? [] : [previous.shipmentId])
        const unloadedMemberIds = previousMemberIds.filter(memberId => !nextMemberIds.includes(memberId))
        const loadGroupId = requestedShipmentId === null
          ? null
          : nextExpansion?.groupByShipment.get(requestedShipmentId) ?? null
        const sameMembership = nextMemberIds.length === previousMemberIds.length
          && nextMemberIds.every(memberId => previousMemberIds.includes(memberId))
        // 与新增同一加锁顺序：销售链条先于货件，装柜与撤销后都按现状重新评估销售履约。
        const loadedOrderIds = nextMemberIds.length === 0 ? [] : await salesOrderIdsOfShipments(tx, nextMemberIds)
        const unloadedOrderIds = unloadedMemberIds.length === 0 ? [] : await salesOrderIdsOfShipments(tx, unloadedMemberIds)
        await lockSalesOrderChains(tx, [...loadedOrderIds, ...unloadedOrderIds])
        await this.lockShipments(tx, [...nextMemberIds, ...unloadedMemberIds])
        if (nextShipmentId !== null) {
          // 只有真正换绑才复核资格；已有关联不因货件后续被签收/装柜而锁死其他字段的编辑。
          if (!sameMembership) {
            await this.lockEligibleShipments(tx, nextMemberIds, id, batch.warehouseValue)
          }
          await markShipmentsContainerLoaded(tx, this.audit, { actorUserId: context.actorUserId, requestId: context.requestId, containerBatchId: id, loadingItemId: itemId, shipmentIds: nextMemberIds, source: 'ITEM_UPDATE' })
        }
        if (unloadedMemberIds.length > 0) {
          // 已签收是终态：签收 CHECK 要求装柜事实非空，这里先于任何写入拒绝解绑。
          for (const memberId of unloadedMemberIds) {
            const unloading = await tx.purchaseOrderPart.findUnique({ where: { id: memberId }, select: { deliveredAt: true } })
            if (!unloading) return containerFailure('CONTAINER_SHIPMENT_UNAVAILABLE', '货件不存在或已经取消')
            if (unloading.deliveredAt !== null) return containerFailure('CONTAINER_SHIPMENT_UNLOAD_FORBIDDEN', '货件已签收，不能解除装柜关联')
          }
        }
        const row = await tx.containerLoadingItem.update({ where: { id: itemId }, data: { ...normalized, shipmentId: nextShipmentId, volumeCai, chargeableVolumeCai, version: { increment: 1 }, updatedById: context.actorUserId } })
        await tx.containerBatch.update({ where: { id }, data: { version: { increment: 1 }, updatedById: context.actorUserId } })
        await this.audit.record(tx, { eventType: 'CONTAINER_LOADING_ITEM_UPDATED', outcome: 'SUCCESS', actorType: 'USER', actorUserId: context.actorUserId, requestId: context.requestId, targetType: 'CONTAINER_LOADING_ITEM', targetId: itemId, metadata: { containerBatchId: id, previousVersion: previous.version, version: row.version, previousShipmentId: previous.shipmentId, requestedShipmentId, shipmentId: row.shipmentId, loadGroupId, unloadedShipmentIds: unloadedMemberIds.join(',') } })
        if (unloadedMemberIds.length > 0) {
          // 明细写完后复查：同一货件在本柜可能还有其它包装行，只要还有关联就不撤销事实。
          const clearedMemberIds: string[] = []
          for (const memberId of unloadedMemberIds) {
            const remaining = await tx.containerLoadingItem.count({ where: { shipmentId: memberId } })
            if (remaining === 0) clearedMemberIds.push(memberId)
          }
          if (clearedMemberIds.length > 0) {
            await clearShipmentsContainerLoaded(tx, this.audit, { actorUserId: context.actorUserId, requestId: context.requestId, containerBatchId: id, loadingItemId: itemId, shipmentIds: clearedMemberIds, source: 'ITEM_UPDATE' })
          }
        }
        // 换绑先按现状评估新货件所属销售订单；解绑/换出的旧订单随后按同一口径回退。
        await advanceSalesOrdersWhenAllShipmentsLoaded(tx, this.audit, { actorUserId: context.actorUserId, requestId: context.requestId, containerBatchId: id, salesOrderIds: loadedOrderIds })
        if (unloadedMemberIds.length > 0) {
          await retreatSalesOrdersWhenShipmentsUnloaded(tx, this.audit, { actorUserId: context.actorUserId, requestId: context.requestId, containerBatchId: id, shipmentIds: unloadedMemberIds, salesOrderIds: unloadedOrderIds })
        }
        return serializeItem(row)
      }, { timeout: 30_000 })
    } catch (error) { return mapError(error) }
  }
}
