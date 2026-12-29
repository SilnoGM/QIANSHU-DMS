import Auth
import Foundation
import Networking

/// 采购订单只读服务协议：待办采购与全部采购列表、状态计数、详情、图片与单据读取。
///
/// 视图模型只依赖此协议，便于注入测试替身；全部接口只读，不产生写操作。
public protocol PurchaseOrdersServing: Sendable {
    /// 分页查询采购订单列表。
    func list(query: PurchaseOrderListQuery) async throws -> PurchaseOrderPage
    /// 查询状态计数（不含状态筛选与分页）。
    func statusCounts(query: PurchaseOrderCountsQuery) async throws -> PurchaseOrderStatusCounts
    /// 读取采购订单完整详情。
    func detail(id: String) async throws -> PurchaseOrderDetail
    /// 读取列表/详情产品预览主图字节。
    func linePreviewImageData(orderID: String, lineID: String, mediaID: String) async throws -> Data
    /// 读取采购单单据内容字节。
    func documentData(orderID: String, documentID: String) async throws -> Data
    /// 读取供应商筛选字典选项（`service_provider.supplier`）。
    func supplierOptions() async throws -> [PurchaseOrderSupplierOption]
    /// 读取付款方式字典选项（`payment.method`），用于详情付款方式中文展示。
    func paymentMethodOptions() async throws -> [PurchaseOrderPaymentMethodOption]
    /// 读取仓库字典选项（如 `mainland.warehouse`）。
    func warehouseOptions(code: String) async throws -> [PurchaseOrderWarehouseOption]

    // MARK: - Phase 2 写操作

    /// 提交采购单工厂发货（无幂等键，版本冲突由详情刷新处理）。
    func submitFactoryShipment(
        orderID: String,
        submission: PurchaseOrderFactoryShipmentSubmission
    ) async throws -> PurchaseOrderFactoryShipmentResult
    /// 提交采购单仓库收货；返回更新后的完整详情。
    func submitWarehouseReceipt(
        orderID: String,
        submission: PurchaseOrderWarehouseReceiptSubmission
    ) async throws -> PurchaseOrderDetail
    /// 取消采购单；返回更新后的完整详情。
    func cancelOrder(orderID: String, reason: String) async throws -> PurchaseOrderDetail
}

/// 采购订单只读服务实现：负责 token 读取、DTO 映射与错误归一化，不持有页面状态。
public struct PurchaseOrderService: PurchaseOrdersServing, Sendable {
    private static let supplierDictionaryCode = "service_provider.supplier"
    private static let paymentMethodDictionaryCode = "payment.method"
    let api: any PurchaseOrdersAPI
    let tokenStore: any TokenStoring

    public init(api: any PurchaseOrdersAPI, tokenStore: any TokenStoring) {
        self.api = api
        self.tokenStore = tokenStore
    }

    public func list(query: PurchaseOrderListQuery) async throws -> PurchaseOrderPage {
        try await perform { token in
            let isPending = query.viewMode == .pending
            let response = try await api.listPurchaseOrders(
                token: token,
                view: isPending ? .pending : .all,
                pendingTask: isPending ? query.statusSelection.pendingTaskValue : nil,
                orderStatus: isPending ? nil : query.statusSelection.orderStatusValue,
                keyword: query.keyword,
                supplierValue: query.supplierValue,
                purchaseType: query.purchaseType.map(Self.networkPurchaseType),
                fulfillmentStatus: query.fulfillmentStatus.map(Self.networkFulfillmentStatus),
                paymentStatus: query.paymentStatus.map(Self.networkPaymentStatus),
                orderDateFrom: query.orderDateFrom,
                orderDateTo: query.orderDateTo,
                page: query.page,
                pageSize: query.pageSize
            )
            return PurchaseOrderPage(
                items: response.items.map(Self.mapListItem),
                page: response.page,
                pageSize: response.pageSize,
                total: response.total
            )
        }
    }

    public func statusCounts(query: PurchaseOrderCountsQuery) async throws -> PurchaseOrderStatusCounts {
        try await perform { token in
            let response = try await api.purchaseOrderStatusCounts(
                token: token,
                view: query.viewMode == .pending ? .pending : .all,
                keyword: query.keyword,
                supplierValue: query.supplierValue,
                purchaseType: query.purchaseType.map(Self.networkPurchaseType),
                fulfillmentStatus: query.fulfillmentStatus.map(Self.networkFulfillmentStatus),
                paymentStatus: query.paymentStatus.map(Self.networkPaymentStatus),
                orderDateFrom: query.orderDateFrom,
                orderDateTo: query.orderDateTo
            )
            var counts: [PurchaseOrderStatusSelection: Int] = [:]
            for item in response.items {
                // 两个入口不展示派生 REJECTED 计数（属于采购审核工作台口径），直接忽略。
                guard let selection = PurchaseOrderStatusSelection(rawValue: item.value.rawValue) else {
                    continue
                }
                counts[selection] = item.count
            }
            let viewMode: PurchaseOrderViewMode = response.view == .pending ? .pending : .all
            return PurchaseOrderStatusCounts(viewMode: viewMode, counts: counts)
        }
    }

    public func detail(id: String) async throws -> PurchaseOrderDetail {
        try await perform { token in
            Self.mapDetail(try await api.getPurchaseOrder(token: token, id: id))
        }
    }

    public func linePreviewImageData(
        orderID: String,
        lineID: String,
        mediaID: String
    ) async throws -> Data {
        try await perform { token in
            try await api.purchaseOrderProductPreviewImageData(
                token: token,
                orderID: orderID,
                lineID: lineID,
                productMediaID: mediaID
            )
        }
    }

    public func documentData(orderID: String, documentID: String) async throws -> Data {
        try await perform { token in
            try await api.purchaseOrderDocumentData(
                token: token,
                orderID: orderID,
                documentID: documentID
            )
        }
    }

    public func supplierOptions() async throws -> [PurchaseOrderSupplierOption] {
        try await perform { token in
            let response = try await api.dictionaryCatalog(
                token: token,
                code: Self.supplierDictionaryCode
            )
            return response.items.map { item in
                PurchaseOrderSupplierOption(
                    value: item.value,
                    label: item.label,
                    isEnabled: item.effectiveEnabled
                )
            }
        }
    }

    public func paymentMethodOptions() async throws -> [PurchaseOrderPaymentMethodOption] {
        try await perform { token in
            let response = try await api.dictionaryCatalog(
                token: token,
                code: Self.paymentMethodDictionaryCode
            )
            return response.items.map { item in
                PurchaseOrderPaymentMethodOption(
                    value: item.value,
                    label: item.label,
                    isEnabled: item.effectiveEnabled
                )
            }
        }
    }

    public func submitFactoryShipment(
        orderID: String,
        submission: PurchaseOrderFactoryShipmentSubmission
    ) async throws -> PurchaseOrderFactoryShipmentResult {
        try await perform { token in
            let dto = try await api.submitPurchaseOrderFactoryShipment(
                token: token,
                orderID: orderID,
                expectedVersion: submission.expectedVersion,
                partIDs: submission.parts.map(\.partID),
                destinationWarehouses: submission.parts.map {
                    PurchaseOrderFactoryShipmentDestinationInput(
                        partID: $0.partID,
                        warehouseValue: $0.destinationWarehouseValue
                    )
                },
                trackingNumbers: submission.parts.compactMap { part in
                    guard let trackingNo = part.trackingNo else { return nil }
                    return PurchaseOrderFactoryShipmentTrackingInput(
                        partID: part.partID,
                        trackingNo: trackingNo
                    )
                },
                reason: submission.reason
            )
            return PurchaseOrderFactoryShipmentResult(
                changedPurchaseOrderCount: dto.changedPurchaseOrderCount,
                alreadySatisfiedCount: dto.alreadySatisfiedCount,
                remainingPendingShipmentCount: dto.remainingPendingShipmentCount,
                salesOrderAdvanced: dto.salesOrder?.value1.advancedToLandTransit
            )
        }
    }

    public func submitWarehouseReceipt(
        orderID: String,
        submission: PurchaseOrderWarehouseReceiptSubmission
    ) async throws -> PurchaseOrderDetail {
        try await perform { token in
            let dto = try await api.submitPurchaseOrderWarehouseReceipt(
                token: token,
                orderID: orderID,
                expectedVersion: submission.expectedVersion,
                partIDs: submission.partIDs,
                receivedAt: submission.receivedAt,
                remark: submission.remark
            )
            return Self.mapDetail(dto)
        }
    }

    public func cancelOrder(orderID: String, reason: String) async throws -> PurchaseOrderDetail {
        try await perform { token in
            let dto = try await api.cancelPurchaseOrder(token: token, orderID: orderID, reason: reason)
            return Self.mapDetail(dto)
        }
    }

    public func warehouseOptions(code: String) async throws -> [PurchaseOrderWarehouseOption] {
        try await perform { token in
            let response = try await api.dictionaryCatalog(token: token, code: code)
            return response.items.map { item in
                PurchaseOrderWarehouseOption(
                    value: item.value,
                    label: item.label,
                    isEnabled: item.effectiveEnabled
                )
            }
        }
    }

    // MARK: - 错误归一化

    private func perform<T>(_ operation: (String) async throws -> T) async throws -> T {
        do {
            guard let token = try tokenStore.read() else {
                throw PurchaseOrderError.missingToken
            }
            return try await operation(token)
        }
        catch is CancellationError {
            throw CancellationError()
        }
        catch let error as PurchaseOrderError {
            throw error
        }
        catch let error as NetworkError {
            throw PurchaseOrderError.network(error)
        }
        catch {
            throw PurchaseOrderError.storage
        }
    }

    // MARK: - DTO 映射

    private static func mapListItem(_ dto: PurchaseOrderListItemResponse) -> PurchaseOrderListItem {
        PurchaseOrderListItem(
            id: dto.id,
            orderNo: dto.orderNo,
            purchaseType: mapPurchaseType(dto.purchaseType.rawValue),
            productMode: mapProductMode(dto.productMode.rawValue),
            salesOrderNo: dto.salesOrderNo,
            customerName: dto.customerName,
            supplier: mapSupplier(dto.supplier),
            createdBy: mapActor(dto.createdBy),
            lineSummary: mapLineSummary(dto.lineSummary),
            orderDate: dto.orderDate,
            currencyCode: dto.currencyCode.rawValue,
            purchaseTotalAmount: dto.purchaseTotalAmount,
            depositDueAmount: dto.depositDueAmount,
            balanceDueAmount: dto.balanceDueAmount,
            paidAmount: dto.paidAmount,
            outstandingAmount: dto.outstandingAmount,
            orderStatus: mapOrderStatus(dto.orderStatus.rawValue),
            fulfillmentStatus: mapFulfillmentStatus(dto.fulfillmentStatus.rawValue),
            paymentStatus: mapPaymentStatus(dto.paymentStatus.rawValue),
            shippingMarkText: dto.shippingMarkText,
            shippingMarks: dto.shippingMarks,
            partCount: dto.partCount,
            shippedPartCount: dto.shippedPartCount,
            pendingPartCount: dto.pendingPartCount,
            warehouseReceivedPartCount: dto.warehouseReceivedPartCount,
            pendingWarehousePartCount: dto.pendingWarehousePartCount,
            remark: dto.remark,
            version: dto.version,
            createdAt: dto.createdAt,
            updatedAt: dto.updatedAt,
            paymentRecordSummary: PurchaseOrderPaymentRecordSummary(
                totalCount: dto.paymentRecordSummary.totalCount,
                count: dto.paymentRecordSummary.count
            ),
            documentSummary: PurchaseOrderDocumentSummary(count: dto.documentSummary.count),
            changeSummary: PurchaseOrderChangeSummary(
                statusCount: dto.changeSummary.statusCount,
                amountCount: dto.changeSummary.amountCount
            ),
            reviewSummary: dto.reviewSummary.map { mapReviewSummary($0.value1) },
            rejection: dto.rejection.map { mapRejection($0.value1) }
        )
    }

    private static func mapDetail(_ dto: PurchaseOrderDetailResponse) -> PurchaseOrderDetail {
        PurchaseOrderDetail(
            id: dto.id,
            orderNo: dto.orderNo,
            purchaseType: mapPurchaseType(dto.purchaseType.rawValue),
            productMode: mapProductMode(dto.productMode.rawValue),
            salesOrderNo: dto.salesOrderNo,
            customerName: dto.customerName,
            supplier: mapSupplier(dto.supplier),
            createdBy: mapActor(dto.createdBy),
            lineSummary: mapLineSummary(dto.lineSummary),
            orderDate: dto.orderDate,
            currencyCode: dto.currencyCode.rawValue,
            orderStatus: mapOrderStatus(dto.orderStatus.rawValue),
            fulfillmentStatus: mapFulfillmentStatus(dto.fulfillmentStatus.rawValue),
            paymentStatus: mapPaymentStatus(dto.paymentStatus.rawValue),
            shippingMarkText: dto.shippingMarkText,
            shippingMarks: dto.shippingMarks,
            partCount: dto.partCount,
            shippedPartCount: dto.shippedPartCount,
            pendingPartCount: dto.pendingPartCount,
            warehouseReceivedPartCount: dto.warehouseReceivedPartCount,
            pendingWarehousePartCount: dto.pendingWarehousePartCount,
            remark: dto.remark,
            version: dto.version,
            createdAt: dto.createdAt,
            updatedAt: dto.updatedAt,
            paymentRecordSummary: PurchaseOrderPaymentRecordSummary(
                totalCount: dto.paymentRecordSummary.totalCount,
                count: dto.paymentRecordSummary.count
            ),
            documentSummary: PurchaseOrderDocumentSummary(count: dto.documentSummary.count),
            changeSummary: PurchaseOrderChangeSummary(
                statusCount: dto.changeSummary.statusCount,
                amountCount: dto.changeSummary.amountCount
            ),
            reviewSummary: dto.reviewSummary.map { mapReviewSummary($0.value1) },
            rejection: dto.rejection.map { mapRejection($0.value1) },
            paymentRecipientProfile: dto.paymentRecipientProfile.map { payload in
                let profile = payload.value1
                return PurchaseOrderPaymentRecipientProfile(
                    id: profile.id,
                    version: Int(profile.version),
                    accounts: profile.accounts.map { account in
                        PurchaseOrderPaymentRecipientAccount(
                            id: account.id,
                            paymentMethod: account.paymentMethod.rawValue,
                            recipientName: account.recipientName,
                            qrContentURL: account.qrContentUrl,
                            bankName: account.bankName,
                            bankAccount: account.bankAccount,
                            bankBranch: account.bankBranch
                        )
                    }
                )
            },
            parts: dto.parts.map(mapPart),
            sourceSalesOrder: dto.sourceSalesOrder.map { payload in
                let source = payload.value1
                return PurchaseOrderSourceSalesOrder(
                    id: source.id,
                    orderNo: source.orderNo,
                    customerName: source.customerName,
                    issuerPrefix: source.issuerPrefix
                )
            },
            amounts: PurchaseOrderAmounts(
                lineSubtotalAmount: dto.amounts.lineSubtotalAmount,
                purchaseTotalAmount: dto.amounts.purchaseTotalAmount,
                depositDueAmount: dto.amounts.depositDueAmount,
                balanceDueAmount: dto.amounts.balanceDueAmount,
                paidAmount: dto.amounts.paidAmount,
                outstandingAmount: dto.amounts.outstandingAmount
            ),
            lines: dto.lines
                .map(mapLine)
                .sorted { $0.lineNumber < $1.lineNumber },
            payments: dto.payments.map(mapPayment),
            documents: dto.documents.map(mapDocument),
            statusHistory: dto.statusHistory.map(mapStatusHistory),
            amountRevisions: dto.amountRevisions.map(mapAmountRevision)
        )
    }

    private static func mapSupplier(
        _ dto: Components.Schemas.PurchaseOrderSupplierDto
    ) -> PurchaseOrderSupplier {
        PurchaseOrderSupplier(
            source: dto.source == .dictionary ? .dictionary : .customText,
            value: dto.value,
            label: dto.label,
            effectiveEnabled: dto.effectiveEnabled ?? false
        )
    }

    private static func mapActor(
        _ dto: Components.Schemas.PurchaseOrderActorDto
    ) -> PurchaseOrderActor {
        PurchaseOrderActor(
            id: dto.id,
            name: dto.displayName,
            avatarURL: dto.avatarUrl ?? ""
        )
    }

    private static func mapLineSummary(
        _ dto: Components.Schemas.PurchaseOrderLineSummaryDto
    ) -> PurchaseOrderLineSummary {
        PurchaseOrderLineSummary(
            lineCount: dto.lineCount,
            totalQuantity: dto.totalQuantity,
            previews: dto.previews.map { preview in
                PurchaseOrderLinePreview(
                    lineID: preview.lineId,
                    productName: preview.productName,
                    mainImage: preview.mainImage.map { payload in
                        PurchaseOrderLineImage(
                            mediaID: payload.value1.id,
                            contentURL: payload.value1.contentUrl
                        )
                    }
                )
            }
        )
    }

    private static func mapPart(
        _ dto: Components.Schemas.PurchaseOrderPartDto
    ) -> PurchaseOrderPart {
        PurchaseOrderPart(
            id: dto.id,
            shipmentNo: dto.shipmentNo,
            partNumber: dto.partNumber,
            status: PurchaseOrderPartStatus(rawValue: dto.status.rawValue) ?? .pendingReview,
            shippingMarkText: dto.shippingMarkText,
            shippingMarkSuffix: dto.shippingMarkSuffix,
            shippedAt: dto.shippedAt,
            shippedBy: dto.shippedBy.map { mapActor($0.value1) },
            shipmentRecordedAt: dto.shipmentRecordedAt,
            shipmentRemark: dto.shipmentRemark,
            trackingNo: dto.trackingNo,
            destinationWarehouseValue: dto.destinationWarehouseValue,
            warehouseReceivedAt: dto.warehouseReceivedAt,
            warehouseReceivedBy: dto.warehouseReceivedBy.map { mapActor($0.value1) },
            warehouseRecordedAt: dto.warehouseRecordedAt,
            warehouseRemark: dto.warehouseRemark,
            items: dto.items
                .map { item in
                    PurchaseOrderPartItem(
                        purchaseOrderLineID: item.purchaseOrderLineId,
                        lineNumber: item.lineNumber,
                        quantity: item.quantity
                    )
                }
                .sorted { $0.lineNumber < $1.lineNumber }
        )
    }

    private static func mapLine(
        _ dto: Components.Schemas.PurchaseOrderLineDto
    ) -> PurchaseOrderLineItem {
        let attributes = dto.productAttributes
            .flatMap { payload in
                payload.additionalProperties.value.compactMap { key, value -> PurchaseOrderLineAttribute? in
                    guard let text = displayText(value), !text.isEmpty else { return nil }
                    return PurchaseOrderLineAttribute(title: key, value: text)
                }
            }
            .sorted { $0.title < $1.title }
        return PurchaseOrderLineItem(
            id: dto.id,
            lineNumber: dto.lineNumber,
            lineType: dto.lineType == .catalog ? .catalog : .custom,
            productID: dto.productId,
            sourceSalesOrderLineID: dto.sourceSalesOrderLineId,
            productNo: dto.productNo,
            productName: dto.productName,
            attributes: attributes,
            description: dto.description,
            referencePurchaseUnitPriceAmount: dto.referencePurchaseUnitPriceAmount,
            actualPurchaseUnitPriceAmount: dto.actualPurchaseUnitPriceAmount,
            quantity: dto.quantity,
            lineTotalAmount: dto.lineTotalAmount
        )
    }

    private static func mapPayment(
        _ dto: Components.Schemas.PurchaseOrderPaymentDto
    ) -> PurchaseOrderPayment {
        PurchaseOrderPayment(
            id: dto.id,
            paymentType: PurchaseOrderPaymentType(rawValue: dto.paymentType.rawValue) ?? .other,
            amount: dto.amount,
            paidAt: dto.paidAt,
            paymentMethod: dto.paymentMethod,
            remark: dto.remark,
            createdBy: mapActor(dto.createdBy),
            createdAt: dto.createdAt,
            voidedAt: dto.voidedAt,
            voidedBy: dto.voidedBy.map { mapActor($0.value1) },
            voidReason: dto.voidReason
        )
    }

    private static func mapDocument(
        _ dto: Components.Schemas.PurchaseOrderDocumentDto
    ) -> PurchaseOrderDocument {
        PurchaseOrderDocument(
            id: dto.id,
            mediaAssetID: dto.mediaAssetId,
            paymentID: dto.paymentId,
            documentType: PurchaseOrderDocumentType(rawValue: dto.documentType.rawValue)
                ?? .paymentVoucher,
            title: dto.title,
            remark: dto.remark,
            originalFilename: dto.originalFilename,
            mimeType: dto.mimeType,
            mediaType: PurchaseOrderDocumentMediaType(rawValue: dto.mediaType.rawValue) ?? .document,
            sizeBytes: dto.sizeBytes,
            contentURL: dto.contentUrl,
            createdBy: mapActor(dto.createdBy),
            createdAt: dto.createdAt,
            detachedAt: dto.detachedAt,
            detachedBy: dto.detachedBy.map { mapActor($0.value1) }
        )
    }

    private static func mapStatusHistory(
        _ dto: Components.Schemas.PurchaseOrderStatusHistoryDto
    ) -> PurchaseOrderStatusHistory {
        PurchaseOrderStatusHistory(
            id: dto.id,
            dimension: PurchaseOrderStatusDimension(rawValue: dto.dimension.rawValue) ?? .order,
            fromStatus: dto.fromStatus,
            toStatus: dto.toStatus,
            reason: dto.reason ?? "",
            changedBy: mapActor(dto.changedBy),
            changedAt: dto.changedAt
        )
    }

    private static func mapAmountRevision(
        _ dto: Components.Schemas.PurchaseOrderAmountRevisionDto
    ) -> PurchaseOrderAmountRevision {
        PurchaseOrderAmountRevision(
            id: dto.id,
            oldLineSubtotalAmount: dto.oldLineSubtotalAmount,
            oldPurchaseTotalAmount: dto.oldPurchaseTotalAmount,
            oldDepositDueAmount: dto.oldDepositDueAmount,
            oldBalanceDueAmount: dto.oldBalanceDueAmount,
            newLineSubtotalAmount: dto.newLineSubtotalAmount,
            newPurchaseTotalAmount: dto.newPurchaseTotalAmount,
            newDepositDueAmount: dto.newDepositDueAmount,
            newBalanceDueAmount: dto.newBalanceDueAmount,
            lineChanges: dto.lineChanges
                .map { change in
                    PurchaseOrderAmountRevisionLineChange(
                        lineID: change.lineId,
                        lineNumber: change.lineNumber,
                        productName: change.productName,
                        productNo: change.productNo,
                        quantity: change.quantity,
                        oldUnitPriceAmount: change.oldUnitPriceAmount,
                        newUnitPriceAmount: change.newUnitPriceAmount,
                        oldLineTotalAmount: change.oldLineTotalAmount,
                        newLineTotalAmount: change.newLineTotalAmount
                    )
                }
                .sorted { $0.lineNumber < $1.lineNumber },
            reason: dto.reason,
            changedBy: mapActor(dto.changedBy),
            changedAt: dto.changedAt
        )
    }

    private static func mapReviewSummary(
        _ dto: Components.Schemas.PurchaseOrderReviewSummaryDto
    ) -> PurchaseOrderReviewSummary {
        PurchaseOrderReviewSummary(
            decision: dto.decision == .approved ? .approved : .rejected,
            reviewedAt: dto.reviewedAt,
            reviewedBy: mapActor(dto.reviewedBy),
            reason: dto.reason ?? ""
        )
    }

    private static func mapRejection(
        _ dto: Components.Schemas.PurchaseOrderRejectionDto
    ) -> PurchaseOrderRejection {
        PurchaseOrderRejection(
            rejectedAt: dto.rejectedAt,
            rejectedBy: mapActor(dto.rejectedBy),
            reason: dto.reason
        )
    }

    private static func mapPurchaseType(_ raw: String) -> PurchaseOrderType {
        PurchaseOrderType(rawValue: raw) ?? .salesLinked
    }

    private static func mapProductMode(_ raw: String) -> PurchaseOrderProductMode {
        PurchaseOrderProductMode(rawValue: raw) ?? .catalog
    }

    private static func mapOrderStatus(_ raw: String) -> PurchaseOrderOrderStatus {
        PurchaseOrderOrderStatus(rawValue: raw) ?? .pendingReview
    }

    private static func mapFulfillmentStatus(_ raw: String) -> PurchaseOrderFulfillmentStatus {
        PurchaseOrderFulfillmentStatus(rawValue: raw) ?? .ordered
    }

    private static func mapPaymentStatus(_ raw: String) -> PurchaseOrderPaymentStatus {
        PurchaseOrderPaymentStatus(rawValue: raw) ?? .unpaid
    }

    private static func networkPurchaseType(_ value: PurchaseOrderType) -> PurchaseOrderPurchaseTypeValue {
        value == .stock ? .stock : .salesLinked
    }

    private static func networkFulfillmentStatus(
        _ value: PurchaseOrderFulfillmentStatus
    ) -> PurchaseOrderFulfillmentStatusValue {
        switch value {
        case .ordered: .ordered
        case .preparing: .preparing
        case .partiallyShipped: .partiallyShipped
        case .shipped: .shipped
        case .signed: .signed
        }
    }

    private static func networkPaymentStatus(
        _ value: PurchaseOrderPaymentStatus
    ) -> PurchaseOrderPaymentStatusValue {
        switch value {
        case .unpaid: .unpaid
        case .partiallyPaid: .partiallyPaid
        case .paid: .paid
        }
    }

    /// 动态属性值转展示文本：仅接受标量；数组用顿号连接，对象跳过避免输出 JSON 噪声。
    private static func displayText(_ value: (any Sendable)?) -> String? {
        guard let value else { return nil }
        switch value {
        case let text as String:
            return text.trimmingCharacters(in: .whitespacesAndNewlines)
        case let intValue as Int:
            return String(intValue)
        case let doubleValue as Double:
            if doubleValue.rounded() == doubleValue {
                return String(Int(doubleValue))
            }
            return String(doubleValue)
        case let boolValue as Bool:
            return boolValue ? "是" : "否"
        case let array as [(any Sendable)?]:
            let parts = array.compactMap(displayText)
            return parts.isEmpty ? nil : parts.joined(separator: "、")
        case let dictionary as [String: (any Sendable)?]:
            let parts = dictionary
                .sorted { $0.key < $1.key }
                .compactMap { key, item in
                    displayText(item).map { "\(key)：\($0)" }
                }
            return parts.isEmpty ? nil : parts.joined(separator: "、")
        default:
            return nil
        }
    }
}

/// 网络层返回的列表条目 DTO 别名，避免在服务内部重复长类型名。
private typealias PurchaseOrderListItemResponse = Components.Schemas.PurchaseOrderListItemDto
