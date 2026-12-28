import Auth
import Foundation
import Networking

/// 销售订单 Phase 4 服务协议：终止/冲正、结单核算、资金变更、工厂发货、入仓、采购与纠正。
///
/// 与 Phase 1–3 的 `SalesOrdersServing` 分离，避免旧页面测试替身被迫实现大量 Phase 4 方法；
/// 写操作失败统一归一化为 `SalesOrderError`，调用方依据 `isOutcomeUnknown` 决定是否刷新或原键重试。
public protocol SalesOrdersPhase4Serving: Sendable {
    /// 查询终止订单上下文。
    func terminationContext(orderID: String) async throws -> SalesOrderTerminationContext
    /// 提交终止；无待处理货件时走状态更新接口，否则调用专用终止接口。
    func terminateOrder(
        orderID: String,
        submission: SalesOrderTerminationSubmission
    ) async throws -> SalesOrderDetail
    /// 查询撤销终止上下文。
    func terminationReversalContext(orderID: String) async throws -> SalesOrderTerminationReversalContext
    /// 提交撤销终止（携带幂等键）。
    func reverseTermination(
        orderID: String,
        idempotencyKey: String,
        submission: SalesOrderTerminationReversalSubmission
    ) async throws -> SalesOrderTerminationReversalResult
    /// 查询结单核算。
    func closeout(orderID: String) async throws -> SalesOrderCloseout
    /// 查询资金账户变更分页。
    func fundChanges(
        orderID: String,
        page: Int,
        pageSize: Int,
        category: SalesOrderFundChangeCategoryFilter,
        direction: SalesOrderFundChangeDirectionFilter
    ) async throws -> SalesOrderFundChangePage
    /// 作废历史收款。
    func voidPayment(
        orderID: String,
        paymentID: String,
        expectedOrderVersion: Int,
        reason: String
    ) async throws -> SalesOrderDetail
    /// 查询工厂发货上下文。
    func factoryShipmentContext(orderID: String) async throws -> SalesOrderFactoryShipmentContext
    /// 提交工厂发货。
    func submitFactoryShipment(
        orderID: String,
        submission: SalesOrderFactoryShipmentSubmission
    ) async throws -> SalesOrderFactoryShipmentResult
    /// 查询仓库收货上下文。
    func warehouseReceiptContext(orderID: String) async throws -> SalesOrderWarehouseReceiptContext
    /// 提交仓库收货。
    func submitWarehouseReceipt(
        orderID: String,
        submission: SalesOrderWarehouseReceiptSubmission
    ) async throws -> SalesOrderWarehouseReceiptResult
    /// 查询待采购产品行。
    func pendingPurchaseProducts(orderID: String) async throws -> [SalesOrderPendingPurchaseProduct]
    /// 查询误建采购纠正上下文。
    func correctionContext(orderID: String) async throws -> SalesOrderCorrectionContext
    /// 提交误建采购纠正（携带幂等键）。
    func applyPurchaseCorrection(
        idempotencyKey: String,
        submission: SalesOrderCorrectionSubmission
    ) async throws -> SalesOrderCorrectionResult
    /// 查询动态字典选项（供应商、海内外仓等）。
    func dictionaryOptions(code: String) async throws -> [SalesOrderWarehouseOption]
    /// 查询采购来源销售订单行。
    func sourceSalesOrderLines(
        orderID: String,
        productMode: SalesOrderPurchaseProductMode,
        supplierValue: String?
    ) async throws -> [SalesOrderPurchaseSourceLine]
    /// 查询采购产品库可选项第一页（用于参考采购价）。
    func purchaseProductOptions(supplierValue: String) async throws -> [SalesOrderPurchaseProductOption]
    /// 查询采购唛头规则预检结果。
    func shippingMarkResolution(
        productMode: SalesOrderPurchaseProductMode,
        supplierValue: String?
    ) async throws -> SalesOrderShippingMarkResolution
    /// 上传收款人收款码图片。
    func uploadPaymentRecipientImage(
        data: Data,
        fileName: String,
        mimeType: String
    ) async throws -> SalesOrderPaymentRecipientImage
    /// 创建销售关联采购订单（携带幂等键）。
    func createPurchaseOrder(
        idempotencyKey: String,
        submission: SalesOrderNewPurchaseSubmission
    ) async throws -> SalesOrderCreatedPurchaseOrder
}

/// Phase 4 服务实现：负责 token 读取、DTO 映射与错误归一化。
public struct SalesOrderPhase4Service: SalesOrdersPhase4Serving, Sendable {
    let api: any SalesOrdersPhase4API
    let tokenStore: any TokenStoring

    public init(api: any SalesOrdersPhase4API, tokenStore: any TokenStoring) {
        self.api = api
        self.tokenStore = tokenStore
    }

    public func terminationContext(orderID: String) async throws -> SalesOrderTerminationContext {
        try await perform { token in
            let dto = try await api.salesOrderTerminationContext(token: token, orderID: orderID)
            return SalesOrderTerminationContext(
                orderID: dto.orderId,
                orderStatus: dto.orderStatus,
                fulfillmentStatus: dto.fulfillmentStatus,
                pendingReceiptCount: dto.pendingReceiptCount,
                pendingShipmentCount: dto.pendingShipmentCount,
                processedShipmentCount: dto.processedShipmentCount,
                allShipmentsProcessed: dto.allShipmentsProcessed,
                canTerminate: dto.canTerminate,
                blockedReason: dto.blockedReason,
                shipments: dto.shipments.map { item in
                    SalesOrderTerminationShipment(
                        id: item.id,
                        shipmentNo: item.shipmentNo,
                        partNumber: item.partNumber,
                        shippingMarkText: item.shippingMarkText,
                        status: item.status,
                        viewStatus: item.viewStatus,
                        loaded: item.loaded,
                        pending: item.pending,
                        releasable: item.releasable,
                        blockedReason: item.blockedReason,
                        storageStatus: item.storageStatus,
                        ownerType: item.ownerType,
                        deliveredAt: item.deliveredAt
                    )
                }
            )
        }
    }

    public func terminateOrder(
        orderID: String,
        submission: SalesOrderTerminationSubmission
    ) async throws -> SalesOrderDetail {
        try await perform { token in
            if submission.shipmentIDs.isEmpty {
                let dto = try await api.terminateSalesOrderWithoutPendingShipments(
                    token: token,
                    orderID: orderID,
                    reason: submission.reason
                )
                return SalesOrderService.mapDetail(dto)
            }
            let input = SalesOrderTerminationRequestInput(
                reason: submission.reason,
                shipmentIDs: submission.shipmentIDs,
                overseasWarehouseValue: submission.overseasWarehouseValue,
                loadGroupHandling: submission.loadGroupHandling.map { handling in
                    handling == .revoke ? .revoke : .keep
                }
            )
            let dto = try await api.terminateSalesOrder(token: token, orderID: orderID, input: input)
            return SalesOrderService.mapDetail(dto)
        }
    }

    public func terminationReversalContext(
        orderID: String
    ) async throws -> SalesOrderTerminationReversalContext {
        try await perform { token in
            let dto = try await api.salesOrderTerminationReversalContext(token: token, orderID: orderID)
            return SalesOrderTerminationReversalContext(
                orderID: dto.orderId,
                orderNo: dto.orderNo,
                orderStatus: dto.orderStatus,
                fulfillmentStatus: dto.fulfillmentStatus,
                version: dto.version,
                canApply: dto.canApply,
                blockers: dto.blockers.map {
                    SalesOrderPhase4Blocker(
                        code: $0.code,
                        message: $0.message,
                        targetType: nil,
                        targetID: nil
                    )
                },
                storageRecords: dto.storageRecords.map { record in
                    SalesOrderTerminationReversalStorageRecord(
                        id: record.id,
                        shipmentID: record.shipmentId,
                        shipmentNo: record.shipmentNo,
                        shippingMarkText: record.shippingMarkText,
                        locationScope: record.locationScope,
                        warehouseValue: record.warehouseValue,
                        warehouseLabel: record.warehouseLabel,
                        status: record.status,
                        costCNY: record.costCny
                    )
                },
                totalCostCNY: dto.totalCostCny
            )
        }
    }

    public func reverseTermination(
        orderID: String,
        idempotencyKey: String,
        submission: SalesOrderTerminationReversalSubmission
    ) async throws -> SalesOrderTerminationReversalResult {
        guard SalesOrderEditingSupport.isLowercaseUUIDv4(idempotencyKey) else {
            throw SalesOrderPhase4ValidationError(message: "幂等键无效，请重新打开表单")
        }
        return try await perform { token in
            let input = SalesOrderTerminationReversalRequestInput(
                expectedVersion: submission.expectedVersion,
                confirmOrderNo: submission.confirmOrderNo,
                reason: submission.reason,
                storageRecordIDs: submission.storageRecordIDs
            )
            let dto = try await api.reverseSalesOrderTermination(
                token: token,
                orderID: orderID,
                idempotencyKey: idempotencyKey,
                input: input
            )
            return SalesOrderTerminationReversalResult(
                reversalID: dto.reversalId,
                salesOrderID: dto.salesOrderId,
                salesOrderNo: dto.salesOrderNo,
                orderStatus: SalesOrderStatus(rawValue: dto.orderStatus) ?? .confirmed,
                fulfillmentStatus: SalesOrderFulfillmentStatus(rawValue: dto.fulfillmentStatus) ?? .pending,
                storageRecordIDs: dto.storageRecordIds,
                reversalFundBatchIDs: dto.reversalFundBatchIds,
                totalCostCNY: dto.totalCostCny,
                appliedAt: dto.appliedAt
            )
        }
    }

    public func closeout(orderID: String) async throws -> SalesOrderCloseout {
        try await perform { token in
            let dto = try await api.salesOrderCloseout(token: token, orderID: orderID)
            return Self.mapCloseout(dto)
        }
    }

    public func fundChanges(
        orderID: String,
        page: Int,
        pageSize: Int,
        category: SalesOrderFundChangeCategoryFilter,
        direction: SalesOrderFundChangeDirectionFilter
    ) async throws -> SalesOrderFundChangePage {
        try await perform { token in
            let dto = try await api.salesOrderFundChanges(
                token: token,
                orderID: orderID,
                page: max(page, 1),
                pageSize: min(max(pageSize, 1), 100),
                category: SalesOrderFundChangeCategoryValue(rawValue: category.rawValue) ?? .all,
                direction: SalesOrderFundChangeDirectionFilterValue(rawValue: direction.rawValue) ?? .all
            )
            return Self.mapFundChangePage(dto)
        }
    }

    public func voidPayment(
        orderID: String,
        paymentID: String,
        expectedOrderVersion: Int,
        reason: String
    ) async throws -> SalesOrderDetail {
        try await perform { token in
            let input = SalesOrderPaymentVoidRequestInput(
                expectedOrderVersion: expectedOrderVersion,
                reason: reason
            )
            let dto = try await api.voidSalesOrderPayment(
                token: token,
                orderID: orderID,
                paymentID: paymentID,
                input: input
            )
            return SalesOrderService.mapDetail(dto)
        }
    }

    public func factoryShipmentContext(
        orderID: String
    ) async throws -> SalesOrderFactoryShipmentContext {
        try await perform { token in
            let dto = try await api.salesOrderFactoryShipmentContext(token: token, orderID: orderID)
            return SalesOrderFactoryShipmentContext(
                salesOrderID: dto.salesOrder.id,
                orderNo: dto.salesOrder.orderNo,
                customerName: dto.salesOrder.customerName,
                fulfillmentStatus: SalesOrderFulfillmentStatus(
                    rawValue: dto.salesOrder.fulfillmentStatus.rawValue
                ) ?? .preparing,
                version: dto.salesOrder.version,
                purchaseOrders: dto.purchaseOrders.map { po in
                    SalesOrderFactoryShipmentContextPurchaseOrder(
                        id: po.id,
                        orderNo: po.orderNo,
                        orderDate: po.orderDate,
                        productMode: po.productMode.rawValue,
                        supplierLabel: po.supplier.label,
                        supplierValue: po.supplier.value,
                        fulfillmentStatus: po.fulfillmentStatus.rawValue,
                        version: po.version,
                        lineSummary: SalesOrderPurchaseLineSummary(
                            lineCount: po.lineSummary.lineCount,
                            totalQuantity: po.lineSummary.totalQuantity,
                            previews: po.lineSummary.previews.map { preview in
                                SalesOrderPurchaseProductPreview(
                                    lineID: preview.lineId,
                                    productName: preview.productName,
                                    quantity: preview.quantity
                                )
                            }
                        ),
                        shippingMarkText: po.shippingMarkText,
                        parts: po.parts.map(Self.mapPart)
                    )
                },
                pendingShipmentCount: dto.pendingShipmentCount,
                shipmentSatisfiedCount: dto.shipmentSatisfiedCount
            )
        }
    }

    public func submitFactoryShipment(
        orderID: String,
        submission: SalesOrderFactoryShipmentSubmission
    ) async throws -> SalesOrderFactoryShipmentResult {
        try await perform { token in
            let input = SalesOrderFactoryShipmentRequestInput(
                mode: submission.mode == .allPending ? .allPending : .selected,
                targets: submission.targets.map { target in
                    FactoryShipmentTargetInput(
                        purchaseOrderID: target.purchaseOrderID,
                        expectedVersion: target.expectedVersion,
                        partIDs: target.selectedParts.map(\.partID),
                        destinationWarehouses: target.selectedParts.map { part in
                            FactoryShipmentDestinationWarehouseInput(
                                partID: part.partID,
                                warehouseValue: part.destinationWarehouseValue
                            )
                        },
                        trackingNumbers: target.selectedParts.compactMap { part in
                            guard let tracking = part.trackingNo else { return nil }
                            return FactoryShipmentTrackingNumberInput(
                                partID: part.partID,
                                trackingNo: tracking
                            )
                        }
                    )
                },
                reason: submission.reason
            )
            let dto = try await api.submitSalesOrderFactoryShipment(
                token: token,
                orderID: orderID,
                input: input
            )
            return SalesOrderFactoryShipmentResult(
                changedPurchaseOrderCount: dto.changedPurchaseOrderCount,
                alreadySatisfiedCount: dto.alreadySatisfiedCount,
                remainingPendingShipmentCount: dto.remainingPendingShipmentCount,
                advancedToLandTransit: dto.salesOrder?.value1.advancedToLandTransit ?? false,
                salesOrderFulfillmentStatus: dto.salesOrder.map { payload in
                    SalesOrderFulfillmentStatus(rawValue: payload.value1.fulfillmentStatus.rawValue)
                        ?? .preparing
                },
                purchaseOrders: dto.purchaseOrders.map { po in
                    SalesOrderFactoryShipmentPurchaseOrderResult(
                        id: po.id,
                        orderNo: po.orderNo,
                        fulfillmentStatus: po.fulfillmentStatus.rawValue,
                        changed: po.changed
                    )
                }
            )
        }
    }

    public func warehouseReceiptContext(
        orderID: String
    ) async throws -> SalesOrderWarehouseReceiptContext {
        try await perform { token in
            let dto = try await api.salesOrderWarehouseReceiptContext(token: token, orderID: orderID)
            return SalesOrderWarehouseReceiptContext(
                salesOrderID: dto.salesOrder.id,
                orderNo: dto.salesOrder.orderNo,
                customerName: dto.salesOrder.customerName,
                fulfillmentStatus: SalesOrderFulfillmentStatus(
                    rawValue: dto.salesOrder.fulfillmentStatus.rawValue
                ) ?? .landTransit,
                version: dto.salesOrder.version,
                purchaseOrders: dto.purchaseOrders.map { po in
                    SalesOrderWarehouseReceiptContextPurchaseOrder(
                        id: po.id,
                        orderNo: po.orderNo,
                        orderDate: po.orderDate,
                        supplierLabel: po.supplier.label,
                        fulfillmentStatus: po.fulfillmentStatus.rawValue,
                        version: po.version,
                        shippingMarkText: po.shippingMarkText,
                        lineSummary: SalesOrderPurchaseLineSummary(
                            lineCount: po.lineSummary.lineCount,
                            totalQuantity: po.lineSummary.totalQuantity,
                            previews: po.lineSummary.previews.map { preview in
                                SalesOrderPurchaseProductPreview(
                                    lineID: preview.lineId,
                                    productName: preview.productName,
                                    quantity: preview.quantity
                                )
                            }
                        ),
                        receivedPartCount: po.receivedPartCount,
                        parts: po.parts.map(Self.mapPart)
                    )
                },
                pendingReceiptPartCount: dto.pendingReceiptPartCount
            )
        }
    }

    public func submitWarehouseReceipt(
        orderID: String,
        submission: SalesOrderWarehouseReceiptSubmission
    ) async throws -> SalesOrderWarehouseReceiptResult {
        try await perform { token in
            let input = SalesOrderWarehouseReceiptRequestInput(
                targets: submission.targets.map { target in
                    SalesOrderWarehouseReceiptTargetInput(
                        purchaseOrderID: target.purchaseOrderID,
                        expectedVersion: target.expectedVersion,
                        partIDs: target.partIDs
                    )
                },
                receivedAt: submission.receivedAt,
                remark: submission.remark
            )
            let dto = try await api.submitSalesOrderWarehouseReceipt(
                token: token,
                orderID: orderID,
                input: input
            )
            return SalesOrderWarehouseReceiptResult(
                receivedPartCount: dto.receivedPartCount,
                changedPurchaseOrderCount: dto.changedPurchaseOrderCount,
                remainingPendingReceiptCount: dto.remainingPendingReceiptCount,
                advancedToWarehouseArrived: dto.salesOrder.advancedToWarehouseArrived,
                salesOrderFulfillmentStatus: SalesOrderFulfillmentStatus(
                    rawValue: dto.salesOrder.fulfillmentStatus.rawValue
                ) ?? .landTransit
            )
        }
    }

    public func pendingPurchaseProducts(
        orderID: String
    ) async throws -> [SalesOrderPendingPurchaseProduct] {
        try await perform { token in
            let dto = try await api.salesOrderPendingPurchaseProducts(token: token, orderID: orderID)
            return dto.items.map { item in
                SalesOrderPendingPurchaseProduct(
                    id: item.id,
                    productName: item.productName,
                    lineType: item.lineType.rawValue == "CATALOG" ? .catalog : .custom,
                    remainingQuantity: item.remainingQuantity
                )
            }
        }
    }

    public func correctionContext(orderID: String) async throws -> SalesOrderCorrectionContext {
        try await perform { token in
            let dto = try await api.purchaseOrderCorrectionContext(token: token, orderID: orderID)
            return SalesOrderCorrectionContext(
                salesOrderID: dto.salesOrderId,
                salesOrderNo: dto.salesOrderNo,
                orderStatus: dto.orderStatus,
                fulfillmentStatus: dto.fulfillmentStatus,
                version: Int(dto.version),
                signed: dto.signed,
                deliveryReceipts: dto.deliveryReceipts.map {
                    SalesOrderCorrectionDeliveryReceipt(id: $0.id, createdAt: $0.createdAt)
                },
                salesPaymentCount: Int(dto.salesPaymentCount),
                salesPaidAmount: dto.salesPaidAmount,
                settlementCount: Int(dto.settlementCount),
                purchaseOrders: dto.purchaseOrders.map { po in
                    SalesOrderCorrectionPurchaseOrder(
                        id: po.id,
                        orderNo: po.orderNo,
                        orderStatus: po.orderStatus,
                        fulfillmentStatus: po.fulfillmentStatus,
                        paymentStatus: po.paymentStatus,
                        version: Int(po.version)
                    )
                },
                payments: dto.payments.map(Self.mapCorrectionPayment),
                totalPaymentAmount: dto.totalPaymentAmount,
                packagingCosts: dto.packagingCosts.map(Self.mapCorrectionPackaging),
                containerItems: dto.containerItems.map { item in
                    SalesOrderCorrectionContainerItem(
                        id: item.id,
                        shipmentNo: item.shipmentNo,
                        containerBatchNo: item.containerBatchNo,
                        hasChanges: item.hasChanges,
                        action: item.action.rawValue
                    )
                },
                preservedReconciliations: dto.preservedReconciliations.map {
                    SalesOrderCorrectionReconciliation(
                        id: $0.id,
                        batchNo: $0.batchNo,
                        completedAt: $0.completedAt
                    )
                },
                blockers: dto.blockers.map {
                    SalesOrderPhase4Blocker(
                        code: $0.code,
                        message: $0.message,
                        targetType: $0.targetType.rawValue,
                        targetID: $0.targetId
                    )
                },
                canApply: dto.canApply
            )
        }
    }

    public func applyPurchaseCorrection(
        idempotencyKey: String,
        submission: SalesOrderCorrectionSubmission
    ) async throws -> SalesOrderCorrectionResult {
        guard SalesOrderEditingSupport.isLowercaseUUIDv4(idempotencyKey) else {
            throw SalesOrderPhase4ValidationError(message: "幂等键无效，请重新打开表单")
        }
        return try await perform { token in
            let dto = try await api.applyPurchaseCorrection(
                token: token,
                idempotencyKey: idempotencyKey,
                input: submission.input
            )
            return SalesOrderCorrectionResult(
                correctionID: dto.correctionId,
                salesOrderID: dto.salesOrderId,
                salesOrderNo: dto.salesOrderNo,
                fulfillmentStatus: SalesOrderFulfillmentStatus(rawValue: dto.fulfillmentStatus)
                    ?? .pending,
                signed: dto.signed,
                detachedDeliveryReceiptCount: dto.detachedDeliveryReceipts.count,
                cancelledPurchaseOrders: dto.cancelledPurchaseOrders.map {
                    SalesOrderCorrectionCancelledOrder(id: $0.id, orderNo: $0.orderNo)
                },
                reversedPayments: dto.reversedPayments.map(Self.mapCorrectionPayment),
                totalReversedAmount: dto.totalReversedAmount,
                cancelledPackagingCosts: dto.cancelledPackagingCosts.map(Self.mapCorrectionPackaging),
                deletedContainerItemCount: dto.deletedContainerItems.count,
                detachedContainerItemCount: dto.detachedContainerItems.count,
                preservedReconciliations: dto.preservedReconciliations.map {
                    SalesOrderCorrectionReconciliation(
                        id: $0.id,
                        batchNo: $0.batchNo,
                        completedAt: $0.completedAt
                    )
                }
            )
        }
    }

    public func dictionaryOptions(code: String) async throws -> [SalesOrderWarehouseOption] {
        try await perform { token in
            let dto = try await api.dictionaryCatalog(token: token, code: code)
            return dto.items.map { item in
                SalesOrderWarehouseOption(
                    value: item.value,
                    label: item.label,
                    isEnabled: item.effectiveEnabled
                )
            }
        }
    }

    public func sourceSalesOrderLines(
        orderID: String,
        productMode: SalesOrderPurchaseProductMode,
        supplierValue: String?
    ) async throws -> [SalesOrderPurchaseSourceLine] {
        try await perform { token in
            let dto = try await api.purchaseOrderSourceSalesOrderLines(
                token: token,
                orderID: orderID,
                productMode: productMode == .catalog ? .catalog : .custom,
                supplierValue: productMode == .catalog ? supplierValue : nil
            )
            return dto.items
                .filter { $0.remainingQuantity > 0 }
                .map { item in
                    SalesOrderPurchaseSourceLine(
                        id: item.id,
                        lineNumber: item.lineNumber,
                        lineType: item.lineType.rawValue == "CATALOG" ? .catalog : .custom,
                        productID: item.productId,
                        productNo: item.productNo,
                        productName: item.productName,
                        description: item.description,
                        quantity: item.quantity,
                        purchasedQuantity: item.purchasedQuantity,
                        claimedQuantity: item.claimedQuantity,
                        remainingQuantity: item.remainingQuantity
                    )
                }
        }
    }

    public func purchaseProductOptions(
        supplierValue: String
    ) async throws -> [SalesOrderPurchaseProductOption] {
        try await perform { token in
            let dto = try await api.purchaseOrderProductOptions(
                token: token,
                supplierValue: supplierValue,
                page: 1,
                pageSize: 100
            )
            return dto.items.map { item in
                SalesOrderPurchaseProductOption(
                    id: item.id,
                    productNo: item.productNo,
                    name: item.name,
                    supplierValue: item.supplierValue,
                    referencePurchaseUnitPriceAmount: item.referencePurchaseUnitPriceAmount
                )
            }
        }
    }

    public func shippingMarkResolution(
        productMode: SalesOrderPurchaseProductMode,
        supplierValue: String?
    ) async throws -> SalesOrderShippingMarkResolution {
        try await perform { token in
            let dto = try await api.purchaseOrderShippingMarkResolution(
                token: token,
                productMode: productMode == .catalog ? .catalog : .custom,
                supplierValue: productMode == .catalog ? supplierValue : nil
            )
            return SalesOrderShippingMarkResolution(
                isAvailable: dto.availability == .available,
                message: dto.message,
                resolutionToken: dto.availability == .available ? dto.resolutionToken : nil
            )
        }
    }

    public func uploadPaymentRecipientImage(
        data: Data,
        fileName: String,
        mimeType: String
    ) async throws -> SalesOrderPaymentRecipientImage {
        try await perform { token in
            let dto = try await api.uploadPaymentRecipientImage(
                token: token,
                data: data,
                fileName: fileName,
                mimeType: mimeType
            )
            return SalesOrderPaymentRecipientImage(
                mediaAssetID: dto.mediaAssetId,
                mimeType: dto.mimeType,
                sizeBytes: dto.sizeBytes,
                originalFilename: dto.originalFilename
            )
        }
    }

    public func createPurchaseOrder(
        idempotencyKey: String,
        submission: SalesOrderNewPurchaseSubmission
    ) async throws -> SalesOrderCreatedPurchaseOrder {
        guard SalesOrderEditingSupport.isLowercaseUUIDv4(idempotencyKey) else {
            throw SalesOrderPhase4ValidationError(message: "幂等键无效，请重新打开表单")
        }
        return try await perform { token in
            let input = PurchaseOrderCreateRequestInput(
                productMode: submission.productMode == .catalog ? .catalog : .custom,
                salesOrderID: submission.salesOrderID,
                supplierValue: submission.supplierValue,
                customSupplierName: submission.customSupplierName,
                paymentAccounts: submission.productMode == .custom
                    ? submission.paymentAccounts.map(Self.mapPaymentAccount)
                    : nil,
                orderDate: submission.orderDate,
                expectedShippingMarkResolution: submission.expectedShippingMarkResolution,
                lines: submission.lines.map(Self.mapNewPurchaseLine),
                parts: submission.parts.map { part in
                    PurchaseOrderPartCreatePayload(
                        key: part.key,
                        items: part.items.map { item in
                            PurchaseOrderPartItemPayload(
                                lineNumber: item.lineNumber,
                                quantity: item.quantity
                            )
                        }
                    )
                },
                purchaseTotalAmount: submission.purchaseTotalAmount,
                depositDueAmount: submission.depositDueAmount,
                balanceDueAmount: submission.balanceDueAmount,
                remark: submission.remark
            )
            let dto = try await api.createPurchaseOrder(
                token: token,
                idempotencyKey: idempotencyKey,
                input: input
            )
            return SalesOrderCreatedPurchaseOrder(
                id: dto.id,
                orderNo: dto.orderNo,
                orderStatus: dto.orderStatus.rawValue,
                fulfillmentStatus: dto.fulfillmentStatus.rawValue,
                purchaseTotalAmount: dto.purchaseTotalAmount
            )
        }
    }

    // MARK: - 通用错误映射

    private func perform<T>(_ operation: (String) async throws -> T) async throws -> T {
        do {
            guard let token = try tokenStore.read() else {
                throw SalesOrderError.missingToken
            }
            return try await operation(token)
        }
        catch is CancellationError {
            throw CancellationError()
        }
        catch let error as SalesOrderError {
            throw error
        }
        catch let error as SalesOrderPhase4ValidationError {
            throw error
        }
        catch let error as NetworkError {
            throw SalesOrderError.network(error)
        }
        catch {
            throw SalesOrderError.storage
        }
    }

    // MARK: - DTO 映射

    private static func mapPart(_ dto: Components.Schemas.PurchaseOrderPartDto) -> SalesOrderPurchasePart {
        SalesOrderPurchasePart(
            id: dto.id,
            status: dto.status.rawValue,
            shipmentNo: dto.shipmentNo,
            partNumber: dto.partNumber,
            shippingMarkText: dto.shippingMarkText,
            shippingMarkSuffix: dto.shippingMarkSuffix,
            shippedAt: dto.shippedAt,
            shippedByName: dto.shippedBy?.value1.displayName,
            shipmentRecordedAt: dto.shipmentRecordedAt,
            shipmentRemark: dto.shipmentRemark,
            trackingNo: dto.trackingNo,
            destinationWarehouseValue: dto.destinationWarehouseValue,
            warehouseReceivedAt: dto.warehouseReceivedAt,
            warehouseReceivedByName: dto.warehouseReceivedBy?.value1.displayName,
            warehouseRecordedAt: dto.warehouseRecordedAt,
            warehouseRemark: dto.warehouseRemark,
            items: dto.items.map { item in
                SalesOrderPurchasePartItem(
                    purchaseOrderLineID: item.purchaseOrderLineId,
                    lineNumber: item.lineNumber,
                    quantity: item.quantity
                )
            }
        )
    }

    private static func mapCorrectionPayment(
        _ dto: Components.Schemas.PurchaseCorrectionPaymentDto
    ) -> SalesOrderCorrectionPayment {
        SalesOrderCorrectionPayment(
            id: dto.id,
            purchaseOrderID: dto.purchaseOrderId,
            purchaseOrderNo: dto.purchaseOrderNo,
            paymentType: dto.paymentType,
            amount: dto.amount,
            paidAt: dto.paidAt,
            paymentMethod: dto.paymentMethod
        )
    }

    private static func mapCorrectionPackaging(
        _ dto: Components.Schemas.PurchaseCorrectionPackagingDto
    ) -> SalesOrderCorrectionPackagingCost {
        SalesOrderCorrectionPackagingCost(
            id: dto.id,
            purchaseOrderID: dto.purchaseOrderId,
            shipmentID: dto.shipmentId,
            shipmentNo: dto.shipmentNo,
            amount: dto.amount,
            status: dto.status.rawValue
        )
    }

    private static func mapPaymentAccount(
        _ account: SalesOrderPaymentRecipientAccountSubmission
    ) -> PaymentRecipientAccountPayload {
        let method: PaymentRecipientMethodValue = switch account.paymentMethod {
        case .alipay: .alipay
        case .wechat: .wechat
        case .bankTransfer: .bankTransfer
        }
        return PaymentRecipientAccountPayload(
            paymentMethod: method,
            recipientName: account.recipientName,
            qrMediaAssetID: account.qrMediaAssetID,
            bankName: account.bankName,
            bankAccount: account.bankAccount,
            bankBranch: account.bankBranch
        )
    }

    private static func mapNewPurchaseLine(
        _ line: SalesOrderNewPurchaseLineSubmission
    ) -> PurchaseOrderLineCreatePayload {
        PurchaseOrderLineCreatePayload(
            lineType: line.lineType == .catalog ? .catalog : .custom,
            productID: line.productID,
            sourceSalesOrderLineID: line.sourceSalesOrderLineID,
            name: line.name,
            description: line.description,
            referencePurchaseUnitPriceAmount: line.referencePurchaseUnitPriceAmount,
            actualPurchaseUnitPriceAmount: line.actualPurchaseUnitPriceAmount,
            quantity: line.quantity
        )
    }

    private static func mapCloseout(
        _ dto: SalesOrderCloseoutResponse
    ) -> SalesOrderCloseout {
        let order = SalesOrderCloseoutOrder(
            id: dto.order.id,
            orderNo: dto.order.orderNo,
            orderDate: dto.order.orderDate,
            currency: SalesOrderCurrency(rawValue: dto.order.currencyCode.rawValue) ?? .twd,
            customerName: dto.order.customerName,
            issuer: SalesOrderPerson(
                id: dto.order.issuer.id,
                name: dto.order.issuer.displayName,
                avatarURL: dto.order.issuer.avatarUrl ?? ""
            ),
            orderStatus: SalesOrderStatus(rawValue: dto.order.orderStatus.rawValue) ?? .completed,
            completedAt: dto.order.completedAt
        )
        let sales = SalesOrderCloseoutSales(
            standardSubtotalAmount: dto.sales.standardSubtotalAmount,
            lineSubtotalAmount: dto.sales.lineSubtotalAmount,
            agreedTotalAmount: dto.sales.agreedTotalAmount,
            depositDueAmount: dto.sales.depositDueAmount,
            balanceDueAmount: dto.sales.balanceDueAmount,
            receivedAmount: dto.sales.receivedAmount,
            outstandingAmount: dto.sales.outstandingAmount
        )
        let purchases = dto.purchases.map { payload -> SalesOrderCloseoutPurchases in
            let value = payload.value1
            return SalesOrderCloseoutPurchases(
                orders: value.orders.map { item in
                    SalesOrderCloseoutPurchaseOrder(
                        id: item.id,
                        orderNo: item.orderNo,
                        purchaseType: item.purchaseType.rawValue,
                        orderStatus: item.orderStatus.rawValue,
                        paymentStatus: item.paymentStatus.rawValue,
                        purchaseTotalAmount: item.purchaseTotalAmount,
                        paidAmount: item.paidAmount,
                        outstandingAmount: item.outstandingAmount,
                        ownedShipmentCount: item.ownedShipmentCount,
                        ownedCostAmount: item.ownedCostAmount
                    )
                },
                shipments: value.shipments.map { item in
                    SalesOrderCloseoutShipment(
                        id: item.id,
                        shipmentNo: item.shipmentNo,
                        purchaseOrderID: item.purchaseOrderId,
                        purchaseOrderNo: item.purchaseOrderNo,
                        costAmount: item.costAmount
                    )
                },
                totals: SalesOrderCloseoutPurchaseTotals(
                    ownedCostAmount: value.totals.ownedCostAmount,
                    purchaseTotalAmount: value.totals.purchaseTotalAmount,
                    paidAmount: value.totals.paidAmount,
                    outstandingAmount: value.totals.outstandingAmount
                ),
                costIncompleteShipmentCount: value.costIncompleteShipmentCount,
                packagingCosts: value.packagingCosts.map { item in
                    SalesOrderCloseoutPackagingCost(
                        id: item.id,
                        shipmentNo: item.shipmentNo,
                        packagingTypeName: item.packagingTypeName,
                        amount: item.amount,
                        status: item.status.rawValue
                    )
                },
                packagingTotals: SalesOrderCloseoutPackagingTotals(
                    amount: value.packagingTotals.amount,
                    pendingAmount: value.packagingTotals.pendingAmount
                )
            )
        }
        let receipts = SalesOrderCloseoutReceipts(
            payments: dto.receipts.payments.map { item in
                SalesOrderCloseoutPayment(
                    id: item.id,
                    paymentType: SalesOrderPaymentType(rawValue: item.paymentType.rawValue) ?? .other,
                    origin: item.origin.rawValue,
                    amount: item.amount,
                    receivedAt: item.receivedAt,
                    paymentMethod: item.paymentMethod,
                    remark: item.remark,
                    voidedAt: item.voidedAt,
                    voidReason: item.voidReason
                )
            },
            receivedAmount: dto.receipts.receivedAmount,
            outstandingAmount: dto.receipts.outstandingAmount,
            inFlightCount: dto.receipts.inFlightCount,
            inFlightAmount: dto.receipts.inFlightAmount,
            inFlightStatusCounts: SalesOrderCloseoutReceiptStatusCounts(
                pendingReview: dto.receipts.inFlightStatusCounts.pendingReview,
                pendingConfirm: dto.receipts.inFlightStatusCounts.pendingConfirm,
                pendingPosting: dto.receipts.inFlightStatusCounts.pendingPosting
            )
        )
        let attribution = dto.settlements.attribution.value1
        let settlements = SalesOrderCloseoutSettlements(
            items: dto.settlements.items.map { item in
                SalesOrderCloseoutSettlementItem(
                    id: item.id,
                    status: item.status.rawValue,
                    slhBillNo: item.slhBillNo,
                    containerBatchNo: item.containerBatchNo,
                    shipmentNo: item.shipmentNo,
                    purchaseOrderNo: item.purchaseOrderNo,
                    codAmountTWD: item.codAmountTwd,
                    ntdSurchargeAmountTWD: item.ntdSurchargeAmountTwd,
                    payableAmountCNY: item.payableAmountCny,
                    settlementAmountCNY: item.settlementAmountCny,
                    salesAmount: item.salesAmount,
                    salesCurrency: item.salesCurrency,
                    paymentFeeAmountCNY: item.paymentFeeAmountCny,
                    foreignUnitsPerCNY: item.foreignUnitsPerCny,
                    rateSource: item.rateSource.rawValue,
                    createdAt: item.createdAt
                )
            },
            totals: SalesOrderCloseoutSettlementTotals(
                codAmountTWD: dto.settlements.totals.value1.codAmountTwd,
                ntdSurchargeAmountTWD: dto.settlements.totals.value1.ntdSurchargeAmountTwd,
                payableAmountCNY: dto.settlements.totals.value1.payableAmountCny,
                settlementAmountCNY: dto.settlements.totals.value1.settlementAmountCny
            ),
            attribution: SalesOrderCloseoutAttribution(
                ntd: SalesOrderCloseoutNTDAttribution(
                    totalTWD: attribution.ntd.totalTwd,
                    currentTWD: attribution.ntd.currentTwd,
                    originTWD: attribution.ntd.originTwd,
                    companyTWD: attribution.ntd.companyTwd,
                    legacyTWD: attribution.ntd.legacyTwd,
                    legacyCount: attribution.ntd.legacyCount,
                    originIssuerNames: attribution.ntd.originIssuers.map(\.displayName)
                ),
                settlementAmount: SalesOrderCloseoutSettlementAmountAttribution(
                    totalCNY: attribution.settlementAmount.totalCny,
                    currentCNY: attribution.settlementAmount.currentCny,
                    originCNY: attribution.settlementAmount.originCny,
                    companyCNY: attribution.settlementAmount.companyCny,
                    legacyCNY: attribution.settlementAmount.legacyCny,
                    legacyCount: attribution.settlementAmount.legacyCount
                )
            ),
            supersededCount: dto.settlements.supersededCount,
            paymentFeeOnceCNY: dto.settlements.paymentFeeOnceCny
        )
        let profit = dto.closeout.map { payload in
            let value = payload.value1
            return SalesOrderCloseoutProfit(
                convertible: value.convertible,
                rateNote: value.rateNote?.rawValue,
                rate: value.rate,
                rateSource: value.rateSource?.rawValue,
                revenueCNY: value.revenueCny,
                purchaseCostCNY: value.purchaseCostCny,
                packagingCostCNY: value.packagingCostCny,
                freightPayableCNY: value.freightPayableCny,
                ntdSurchargeCNY: value.ntdSurchargeCny,
                paymentFeeCNY: value.paymentFeeCny,
                invoiceCostCNY: value.invoiceCostCny,
                grossProfitCNY: value.grossProfitCny,
                grossMarginPercent: value.grossMarginPercent,
                purchaseCostIncomplete: value.purchaseCostIncomplete
            )
        }
        let invoices = dto.invoices.map { payload -> SalesOrderCloseoutInvoices in
            let value = payload.value1
            return SalesOrderCloseoutInvoices(
                items: value.items.map { item in
                    SalesOrderCloseoutInvoice(
                        id: item.id,
                        invoiceNo: item.invoiceNo,
                        status: item.status.rawValue,
                        totalAmount: item.totalAmount,
                        settleAmountCNY: item.settleAmountCny,
                        settledAt: item.settledAt,
                        submittedAt: item.submittedAt,
                        creatorName: item.creatorName
                    )
                },
                totals: SalesOrderCloseoutInvoiceTotals(
                    invoiceCostCNY: value.totals.invoiceCostCny,
                    linkedCount: value.totals.linkedCount,
                    settledCount: value.totals.settledCount,
                    unsettledCount: value.totals.unsettledCount,
                    cancelledCount: value.totals.cancelledCount
                )
            )
        }
        return SalesOrderCloseout(
            order: order,
            sales: sales,
            purchases: purchases,
            receipts: receipts,
            settlements: settlements,
            profit: profit,
            invoices: invoices
        )
    }

    private static func mapFundChangePage(
        _ dto: SalesOrderFundChangePageResponse
    ) -> SalesOrderFundChangePage {
        let counts = dto.categoryCounts.value1
        let categoryCounts: [SalesOrderFundChangeCategory: Int] = [
            .receipt: counts.receipt,
            .purchase: counts.purchase,
            .packaging: counts.packaging,
            .storage: counts.storage,
            .slhSettlement: counts.slhSettlement,
            .seaExpress: counts.seaExpress,
            .invoiceCost: counts.invoiceCost ?? 0,
            .other: counts.other,
        ]
        let hiddenCategories = dto.hiddenCategories.compactMap {
            SalesOrderFundChangeCategory(rawValue: $0.rawValue)
        }
        return SalesOrderFundChangePage(
            items: dto.items.map { item in
                let source = item.source?.value1
                return SalesOrderFundChangeItem(
                    batchID: item.batchId,
                    batchNo: item.batchNo,
                    category: SalesOrderFundChangeCategory(rawValue: item.category.rawValue) ?? .other,
                    sourceRole: item.sourceRole.rawValue,
                    summary: item.summary,
                    businessNo: item.businessNo,
                    postedAt: item.postedAt,
                    businessOccurredAt: item.businessOccurredAt,
                    signedAmountCNY: item.signedAmountCny,
                    direction: mapFundDirection(item.direction),
                    accountSummary: mapAccountSummary(item.accountSummary),
                    reversalStatus: mapReversalStatus(item.reversalStatus),
                    reversalReason: item.reversalReason,
                    source: source.map { value in
                        SalesOrderFundChangeSource(
                            headline: value.headline,
                            subjectName: value.subjectName,
                            actionLabel: value.actionLabel,
                            documentNo: value.documentNo,
                            linkKind: value.link?.value1.kind,
                            linkID: value.link?.value1.id,
                            details: value.details.map {
                                SalesOrderFundChangeSourceDetail(label: $0.label, value: $0.value)
                            }
                        )
                    },
                    entries: item.entries.map { entry in
                        SalesOrderFundChangeEntry(
                            entryID: entry.entryId,
                            lineNo: entry.lineNo,
                            accountTarget: entry.accountTarget.rawValue == "USER" ? .user : .company,
                            accountDisplayName: entry.accountDisplayName,
                            accountAvatarURL: entry.accountAvatarUrl,
                            direction: entry.direction.rawValue == "CREDIT" ? .credit : .debit,
                            amount: entry.amount
                        )
                    },
                    note: item.note
                )
            },
            page: dto.page,
            pageSize: dto.pageSize,
            total: dto.total,
            totals: SalesOrderFundChangeTotals(
                businessInflowCNY: dto.totals.business.value1.inflowCny,
                businessOutflowCNY: dto.totals.business.value1.outflowCny,
                businessNetCNY: dto.totals.business.value1.netCny,
                personalInflowCNY: dto.totals.personal.value1.inflowCny,
                personalOutflowCNY: dto.totals.personal.value1.outflowCny,
                personalNetCNY: dto.totals.personal.value1.netCny,
                personalHasEntries: dto.totals.personal.value1.hasEntries
            ),
            categoryCounts: categoryCounts,
            hiddenCategories: hiddenCategories,
            references: SalesOrderFundChangeReferences(
                sharedPurchases: dto.references.sharedPurchases.map { item in
                    SalesOrderFundChangeSharedPurchaseReference(
                        purchaseOrderNo: item.purchaseOrderNo,
                        paidAmountCNY: item.paidAmountCny,
                        paymentCount: item.paymentCount,
                        latestPaidAt: item.latestPaidAt
                    )
                },
                originTransfers: dto.references.originTransfers.map { item in
                    SalesOrderFundChangeOriginTransferReference(
                        issuerDisplayName: item.issuerDisplayName,
                        amountCNY: item.amountCny,
                        count: item.count
                    )
                }
            )
        )
    }

    private static func mapFundDirection(
        _ value: Components.Schemas.SalesOrderFundChangeItemDto.DirectionPayload
    ) -> SalesOrderFundChangeDirection {
        switch value {
        case ._in: .inbound
        case .out: .outbound
        case .none: .none
        }
    }

    private static func mapAccountSummary(
        _ value: Components.Schemas.SalesOrderFundChangeItemDto.AccountSummaryPayload
    ) -> SalesOrderFundChangeAccountSummary {
        switch value {
        case .currentIssuer: .currentIssuer
        case .companyOnly: .companyOnly
        case .currentAndCompany: .currentAndCompany
        case .otherAccount: .otherAccount
        }
    }

    private static func mapReversalStatus(
        _ value: Components.Schemas.SalesOrderFundChangeItemDto.ReversalStatusPayload
    ) -> SalesOrderFundChangeReversalStatus {
        switch value {
        case .none: .none
        case .reversed: .reversed
        case .reversal: .reversal
        }
    }
}
