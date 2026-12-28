import Auth
import Foundation
import Networking
import OpenAPIRuntime

/// 销售订单服务协议：Phase 1 只读查询闭环 + Phase 2 写操作。
///
/// 视图模型只依赖此协议，便于注入测试替身；写操作不自动重试，调用方负责冻结幂等键与刷新状态。
public protocol SalesOrdersServing: Sendable {
    /// 分页查询销售订单列表。
    func list(query: SalesOrderListQuery) async throws -> SalesOrderPage
    /// 查询状态计数（不含状态选择与分页）。
    func statusCounts(query: SalesOrderCountsQuery) async throws -> SalesOrderStatusCounts
    /// 查询出单人筛选项。
    func issuerOptions() async throws -> [SalesOrderIssuerOption]
    /// 读取订单完整详情。
    func detail(id: String) async throws -> SalesOrderDetail
    /// 查询订单侧收款申请列表。
    func receiptRequests(orderID: String, page: Int, pageSize: Int) async throws -> SalesReceiptRequestPage
    /// 读取订单列表行主图缩略图字节。
    func linePreviewImageData(orderID: String, lineID: String, productMediaID: String) async throws -> Data
    /// 读取订单单据内容字节。
    func documentData(orderID: String, documentID: String) async throws -> Data
    /// 读取收款申请凭证内容字节。
    func receiptVoucherData(orderID: String, requestID: String) async throws -> Data
    /// 读取收款方式动态字典选项（`payment.method`）。
    func paymentMethodOptions() async throws -> [SalesOrderPaymentMethodOption]
    /// 上传临时单据图片（签收单/收款凭证共用）。
    func uploadTemporaryDocument(
        purpose: SalesOrderUploadPurpose,
        data: Data,
        fileName: String,
        mimeType: String
    ) async throws -> SalesOrderTemporaryDocument
    /// 提交货物签收，返回更新后的完整订单详情。
    func submitDeliveryReceipt(
        orderID: String,
        input: SalesOrderDeliveryReceiptSubmission
    ) async throws -> SalesOrderDetail
    /// 提交表外收款申请（必须携带调用方冻结的幂等键），返回新申请详情。
    func submitReceiptRequest(
        orderID: String,
        idempotencyKey: String,
        input: SalesOrderReceiptRequestSubmission
    ) async throws -> SalesReceiptRequest
    /// 取消收款申请（携带版本号），返回更新后的申请详情。
    func cancelReceiptRequest(
        orderID: String,
        requestID: String,
        expectedVersion: Int,
        reason: String
    ) async throws -> SalesReceiptRequest
    /// 取消订单（仅全部订单入口），返回更新后的完整订单详情。
    func cancelOrder(orderID: String, reason: String) async throws -> SalesOrderDetail

    // MARK: - Phase 3 开单与改单

    /// 查询币种目录条目（TWD/MYR 启用状态）。
    func currencyCatalog() async throws -> [SalesOrderCurrencyCatalogItem]
    /// 查询地区选择子级选项；`parentID == nil` 返回国家地区。
    func regionOptions(parentID: String?) async throws -> [SalesOrderRegionOption]
    /// 搜索完整三级地区路径。
    func regionSearch(query: String, limit: Int) async throws -> SalesOrderRegionSearchPage
    /// 查询供应商字典选项（`service_provider.supplier`）。
    func supplierOptions() async throws -> [SalesOrderSupplierOption]
    /// 查询开单产品可选项（分组币种）；`query.currency` 必填。
    func productOptions(query: SalesOrderProductOptionsQuery) async throws -> SalesOrderProductOptionPage
    /// 读取开单产品选项主图字节。
    func productOptionImageData(
        productID: String,
        mediaID: String,
        currency: SalesOrderCurrency
    ) async throws -> Data
    /// 创建销售订单（必须携带幂等键），返回完整订单详情。
    func createOrder(
        idempotencyKey: String,
        input: SalesOrderCreateInput
    ) async throws -> SalesOrderDetail
    /// 读取订单信息编辑上下文。
    func editContext(orderID: String) async throws -> SalesOrderEditContext
    /// 更新订单信息并返回更新后的编辑上下文。
    func updateInfo(
        orderID: String,
        input: SalesOrderInfoUpdateInput
    ) async throws -> SalesOrderEditContext
    /// 读取订单产品编辑上下文。
    func productEditContext(orderID: String) async throws -> SalesOrderProductEditContext
    /// 查询改单产品可选项（固定订单币种）。
    func productEditOptions(
        orderID: String,
        query: SalesOrderProductOptionsQuery
    ) async throws -> SalesOrderProductOptionPage
    /// 读取改单产品选项主图字节。
    func productEditOptionImageData(
        orderID: String,
        productID: String,
        mediaID: String
    ) async throws -> Data
    /// 更新订单产品并返回新版本与金额摘要。
    func updateProducts(
        orderID: String,
        input: SalesOrderProductsUpdateInput
    ) async throws -> SalesOrderProductsUpdateResult
}

/// 销售订单服务实现：负责 token 读取、DTO 映射与错误归一化，不持有页面状态。
public struct SalesOrderService: SalesOrdersServing, Sendable {
    private static let paymentMethodDictionaryCode = "payment.method"
    let api: any SalesOrdersAPI
    let tokenStore: any TokenStoring

    public init(api: any SalesOrdersAPI, tokenStore: any TokenStoring) {
        self.api = api
        self.tokenStore = tokenStore
    }

    public func list(query: SalesOrderListQuery) async throws -> SalesOrderPage {
        try await perform { token in
            let response = try await api.listSalesOrders(
                token: token,
                view: Self.networkView(query.viewMode),
                statusSelection: Self.networkStatusSelection(query.statusSelection),
                keyword: query.keyword,
                currency: query.currency.map(Self.networkCurrency),
                issuerUserID: query.issuerUserID,
                paymentStatus: query.paymentStatus.map(Self.networkPaymentStatus),
                orderDateFrom: query.orderDateFrom,
                orderDateTo: query.orderDateTo,
                page: query.page,
                pageSize: query.pageSize
            )
            return SalesOrderPage(
                items: response.items.map(Self.mapListItem),
                page: response.page,
                pageSize: response.pageSize,
                total: response.total
            )
        }
    }

    public func statusCounts(query: SalesOrderCountsQuery) async throws -> SalesOrderStatusCounts {
        try await perform { token in
            let response = try await api.salesOrderStatusCounts(
                token: token,
                view: Self.networkView(query.viewMode),
                keyword: query.keyword,
                currency: query.currency.map(Self.networkCurrency),
                issuerUserID: query.issuerUserID,
                paymentStatus: query.paymentStatus.map(Self.networkPaymentStatus),
                orderDateFrom: query.orderDateFrom,
                orderDateTo: query.orderDateTo
            )
            var counts: [SalesOrderStatusSelection: Int] = [:]
            for item in response.items {
                guard let selection = SalesOrderStatusSelection(rawValue: item.value.rawValue) else {
                    continue
                }
                counts[selection] = item.count
            }
            let viewMode: SalesOrderViewMode = switch response.view {
            case .all: .all
            case .pending: .pending
            }
            return SalesOrderStatusCounts(viewMode: viewMode, counts: counts)
        }
    }

    public func issuerOptions() async throws -> [SalesOrderIssuerOption] {
        try await perform { token in
            let response = try await api.salesOrderIssuerOptions(token: token)
            return response.items.map { item in
                SalesOrderIssuerOption(
                    id: item.id,
                    displayName: item.displayName,
                    isDisabled: item.status == .disabled
                )
            }
        }
    }

    public func detail(id: String) async throws -> SalesOrderDetail {
        try await perform { token in
            Self.mapDetail(try await api.getSalesOrder(token: token, id: id))
        }
    }

    public func receiptRequests(
        orderID: String,
        page: Int,
        pageSize: Int
    ) async throws -> SalesReceiptRequestPage {
        try await perform { token in
            let response = try await api.listSalesOrderReceiptRequests(
                token: token,
                salesOrderID: orderID,
                page: page,
                pageSize: pageSize
            )
            return SalesReceiptRequestPage(
                items: response.items.compactMap(Self.mapReceiptRequest),
                pendingAmount: response.pendingAmount,
                total: Int(response.total),
                page: Int(response.page),
                pageSize: Int(response.pageSize)
            )
        }
    }

    public func linePreviewImageData(
        orderID: String,
        lineID: String,
        productMediaID: String
    ) async throws -> Data {
        try await perform { token in
            try await api.salesOrderLinePreviewImageData(
                token: token,
                salesOrderID: orderID,
                lineID: lineID,
                productMediaID: productMediaID
            )
        }
    }

    public func documentData(orderID: String, documentID: String) async throws -> Data {
        try await perform { token in
            try await api.salesOrderDocumentData(
                token: token,
                salesOrderID: orderID,
                documentID: documentID
            )
        }
    }

    public func receiptVoucherData(orderID: String, requestID: String) async throws -> Data {
        try await perform { token in
            try await api.salesOrderReceiptVoucherData(
                token: token,
                salesOrderID: orderID,
                requestID: requestID
            )
        }
    }

    public func paymentMethodOptions() async throws -> [SalesOrderPaymentMethodOption] {
        try await perform { token in
            let response = try await api.dictionaryCatalog(token: token, code: Self.paymentMethodDictionaryCode)
            return response.items.map { item in
                SalesOrderPaymentMethodOption(
                    value: item.value,
                    label: item.label,
                    isEnabled: item.effectiveEnabled
                )
            }
        }
    }

    public func uploadTemporaryDocument(
        purpose: SalesOrderUploadPurpose,
        data: Data,
        fileName: String,
        mimeType: String
    ) async throws -> SalesOrderTemporaryDocument {
        try await perform { token in
            let response = try await api.uploadSalesOrderTemporaryDocument(
                token: token,
                data: data,
                fileName: fileName,
                mimeType: mimeType,
                purpose: purpose.networkPurpose
            )
            return SalesOrderTemporaryDocument(
                mediaAssetID: response.mediaAssetId,
                mimeType: response.mimeType,
                sizeBytes: response.sizeBytes,
                originalFilename: response.originalFilename
            )
        }
    }

    public func submitDeliveryReceipt(
        orderID: String,
        input: SalesOrderDeliveryReceiptSubmission
    ) async throws -> SalesOrderDetail {
        try await perform { token in
            let response = try await api.submitSalesOrderDeliveryReceipt(
                token: token,
                salesOrderID: orderID,
                input: SalesOrderDeliveryReceiptInput(
                    mediaAssetID: input.mediaAssetID,
                    remark: input.remark
                )
            )
            return Self.mapDetail(response)
        }
    }

    public func submitReceiptRequest(
        orderID: String,
        idempotencyKey: String,
        input: SalesOrderReceiptRequestSubmission
    ) async throws -> SalesReceiptRequest {
        let paymentType: SalesReceiptPaymentTypeValue = switch input.paymentType {
        case .deposit: .deposit
        case .progress: .progress
        case .invoiceTax: .invoiceTax
        case .balance: .balance
        case .other: .other
        case .codBalance:
            throw SalesOrderError.network(.invalidResponse(statusCode: 422))
        }
        return try await perform { token in
            let response = try await api.submitSalesOrderReceiptRequest(
                token: token,
                salesOrderID: orderID,
                idempotencyKey: idempotencyKey,
                input: SalesOrderReceiptRequestInput(
                    paymentType: paymentType,
                    amount: input.amount,
                    receivedAt: input.receivedAt,
                    paymentMethod: input.paymentMethod,
                    remark: input.remark,
                    voucherMediaAssetID: input.voucherMediaAssetID
                )
            )
            guard let request = Self.mapReceiptRequest(response) else {
                throw SalesOrderError.network(.decoding)
            }
            return request
        }
    }

    public func cancelReceiptRequest(
        orderID: String,
        requestID: String,
        expectedVersion: Int,
        reason: String
    ) async throws -> SalesReceiptRequest {
        try await perform { token in
            let response = try await api.cancelSalesOrderReceiptRequest(
                token: token,
                salesOrderID: orderID,
                requestID: requestID,
                input: SalesOrderReceiptCancelInput(
                    expectedVersion: expectedVersion,
                    reason: reason
                )
            )
            guard let request = Self.mapReceiptRequest(response) else {
                throw SalesOrderError.network(.decoding)
            }
            return request
        }
    }

    public func cancelOrder(orderID: String, reason: String) async throws -> SalesOrderDetail {
        try await perform { token in
            let response = try await api.updateSalesOrderStatus(
                token: token,
                salesOrderID: orderID,
                toStatus: .cancelled,
                reason: reason
            )
            return Self.mapDetail(response)
        }
    }

    // MARK: - DTO 映射

    private static func mapListItem(_ dto: SalesOrderListItemResponse) -> SalesOrderListItem {
        SalesOrderListItem(
            id: dto.id,
            orderNo: dto.orderNo,
            orderDate: dto.orderDate,
            issuer: mapActor(dto.issuer),
            currency: mapCurrency(dto.currencyCode),
            customerName: dto.customerName,
            customerPhone: dto.customerPhone,
            customerProvinceStateName: dto.customerProvinceStateName,
            customerCityName: dto.customerCityName,
            customerFullAddress: dto.customerFullAddress,
            standardSubtotalAmount: dto.standardSubtotalAmount,
            lineSubtotalAmount: dto.lineSubtotalAmount,
            agreedTotalAmount: dto.agreedTotalAmount,
            depositDueAmount: dto.depositDueAmount,
            balanceDueAmount: dto.balanceDueAmount,
            receivedAmount: dto.receivedAmount,
            outstandingAmount: dto.outstandingAmount,
            remark: dto.remark ?? "",
            isReplacementParts: dto.isReplacementParts,
            orderStatus: mapOrderStatus(dto.orderStatus),
            fulfillmentStatus: mapFulfillmentStatus(dto.fulfillmentStatus),
            paymentStatus: mapPaymentStatus(dto.paymentStatus),
            completionHold: dto.completionHold.map { mapCompletionHold($0.value1) },
            purchaseHold: dto.purchaseHold.map { mapPurchaseHold($0.value1) },
            activePurchaseOrderCount: dto.activePurchaseOrderCount,
            paymentRecordCount: dto.paymentRecordCount,
            validPaymentRecordCount: dto.validPaymentRecordCount,
            pendingReceiptRequestCount: dto.pendingReceiptRequestCount,
            statusChangeRecordCount: dto.statusChangeRecordCount,
            amountChangeRecordCount: dto.amountChangeRecordCount,
            version: dto.version,
            lineSummary: SalesOrderLineSummary(
                lineCount: dto.lineSummary.lineCount,
                totalQuantity: dto.lineSummary.totalQuantity,
                catalogCount: dto.lineSummary.catalogCount,
                customCount: dto.lineSummary.customCount,
                previews: dto.lineSummary.previews.map { preview in
                    SalesOrderLinePreview(
                        lineID: preview.lineId,
                        productName: preview.productName,
                        mainImage: preview.mainImage.map { image in
                            SalesOrderLineImage(
                                mediaID: image.value1.id,
                                contentURL: image.value1.contentUrl
                            )
                        }
                    )
                }
            ),
            documentSummary: SalesOrderDocumentSummary(
                count: dto.documentSummary.count,
                imageCount: dto.documentSummary.imageCount,
                previews: dto.documentSummary.previews.map(mapDocumentPreview)
            ),
            createdAt: dto.createdAt,
            updatedAt: dto.updatedAt
        )
    }

    private static func mapDocumentPreview(
        _ dto: Components.Schemas.SalesOrderDocumentPreviewDto
    ) -> SalesOrderDocument {
        SalesOrderDocument(
            id: dto.id,
            mediaAssetID: "",
            paymentID: nil,
            documentType: mapDocumentType(dto.documentType),
            title: dto.title ?? "",
            remark: "",
            originalFilename: "",
            mimeType: "",
            mediaType: mapDocumentMediaType(dto.mediaType),
            sizeBytes: "",
            contentURL: dto.contentUrl,
            createdBy: SalesOrderPerson(id: "", name: "", avatarURL: ""),
            createdAt: Date(timeIntervalSince1970: 0),
            detachedAt: nil,
            detachedBy: nil
        )
    }

    static func mapDetail(_ dto: SalesOrderDetailResponse) -> SalesOrderDetail {
        SalesOrderDetail(
            id: dto.id,
            orderNo: dto.orderNo,
            orderDate: dto.orderDate,
            issuer: mapActor(dto.issuer),
            currency: mapCurrency(dto.currencyCode),
            customer: SalesOrderCustomer(
                name: dto.customer.name,
                phone: dto.customer.phone,
                fbName: dto.customer.fbName ?? "",
                lineName: dto.customer.lineName ?? "",
                countryRegionName: dto.customer.countryRegion.name,
                provinceStateName: dto.customer.provinceState.name,
                cityName: dto.customer.city.name,
                addressDetail: dto.customer.addressDetail,
                fullAddress: dto.customer.fullAddress
            ),
            amounts: SalesOrderAmounts(
                lineSubtotalAmount: dto.amounts.lineSubtotalAmount,
                agreedTotalAmount: dto.amounts.agreedTotalAmount,
                depositDueAmount: dto.amounts.depositDueAmount,
                balanceDueAmount: dto.amounts.balanceDueAmount,
                receivedAmount: dto.amounts.receivedAmount,
                outstandingAmount: dto.amounts.outstandingAmount
            ),
            orderStatus: mapOrderStatus(dto.orderStatus),
            fulfillmentStatus: mapFulfillmentStatus(dto.fulfillmentStatus),
            paymentStatus: mapPaymentStatus(dto.paymentStatus),
            completionHold: dto.completionHold.map { mapCompletionHold($0.value1) },
            remark: dto.remark ?? "",
            isReplacementParts: dto.isReplacementParts,
            version: dto.version,
            lines: dto.lines
                .map(mapLine)
                .sorted { $0.lineNumber < $1.lineNumber },
            payments: dto.payments.map(mapPayment),
            documents: dto.documents.map(mapDocument),
            statusHistory: dto.statusHistory.map(mapStatusHistory),
            amountRevisions: dto.amountRevisions.map(mapAmountRevision),
            createdAt: dto.createdAt,
            updatedAt: dto.updatedAt
        )
    }

    private static func mapLine(_ dto: Components.Schemas.SalesOrderLineDto) -> SalesOrderLine {
        let attributes = dto.productAttributes.flatMap { payload -> [SalesOrderLineAttribute] in
            payload.additionalProperties.value.compactMap { key, value in
                guard let text = displayText(value), !text.isEmpty else { return nil }
                return SalesOrderLineAttribute(title: key, value: text)
            }
        }
        return SalesOrderLine(
            id: dto.id,
            lineNumber: dto.lineNumber,
            lineType: dto.lineType == .catalog ? .catalog : .custom,
            productID: dto.productId,
            productNo: dto.productNo ?? "",
            productName: dto.productName,
            attributes: attributes,
            description: dto.description ?? "",
            standardUnitPriceAmount: dto.standardUnitPriceAmount ?? "",
            actualUnitPriceAmount: dto.actualUnitPriceAmount,
            quantity: dto.quantity,
            lineTotalAmount: dto.lineTotalAmount
        )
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

    private static func mapPayment(_ dto: Components.Schemas.SalesOrderPaymentDto) -> SalesOrderPayment {
        SalesOrderPayment(
            id: dto.id,
            origin: mapPaymentOrigin(dto.origin),
            paymentType: mapPaymentType(dto.paymentType),
            amount: dto.amount,
            receivedAt: dto.receivedAt,
            paymentMethod: dto.paymentMethod ?? "",
            remark: dto.remark ?? "",
            createdBy: mapActor(dto.createdBy),
            createdAt: dto.createdAt,
            voidedAt: dto.voidedAt,
            voidedBy: dto.voidedBy.map { mapActor($0.value1) },
            voidReason: dto.voidReason ?? "",
            voucher: dto.voucher.map { mapDocument($0.value1) }
        )
    }

    private static func mapDocument(_ dto: Components.Schemas.SalesOrderDocumentDto) -> SalesOrderDocument {
        SalesOrderDocument(
            id: dto.id,
            mediaAssetID: dto.mediaAssetId,
            paymentID: dto.paymentId,
            documentType: mapDocumentType(dto.documentType),
            title: dto.title ?? "",
            remark: dto.remark ?? "",
            originalFilename: dto.originalFilename,
            mimeType: dto.mimeType ?? "",
            mediaType: mapDocumentMediaType(dto.mediaType),
            sizeBytes: dto.sizeBytes ?? "",
            contentURL: dto.contentUrl,
            createdBy: mapActor(dto.createdBy),
            createdAt: dto.createdAt,
            detachedAt: dto.detachedAt,
            detachedBy: dto.detachedBy.map { mapActor($0.value1) }
        )
    }

    private static func mapStatusHistory(
        _ dto: Components.Schemas.SalesOrderStatusHistoryDto
    ) -> SalesOrderStatusHistory {
        SalesOrderStatusHistory(
            id: dto.id,
            dimension: mapStatusDimension(dto.dimension),
            fromStatus: dto.fromStatus,
            toStatus: dto.toStatus,
            reason: dto.reason ?? "",
            changedBy: mapActor(dto.changedBy),
            changedAt: dto.changedAt
        )
    }

    private static func mapAmountRevision(
        _ dto: Components.Schemas.SalesOrderAmountRevisionDto
    ) -> SalesOrderAmountRevision {
        SalesOrderAmountRevision(
            id: dto.id,
            oldLineSubtotalAmount: dto.oldLineSubtotalAmount,
            oldAgreedTotalAmount: dto.oldAgreedTotalAmount,
            oldDepositDueAmount: dto.oldDepositDueAmount,
            oldBalanceDueAmount: dto.oldBalanceDueAmount,
            newLineSubtotalAmount: dto.newLineSubtotalAmount,
            newAgreedTotalAmount: dto.newAgreedTotalAmount,
            newDepositDueAmount: dto.newDepositDueAmount,
            newBalanceDueAmount: dto.newBalanceDueAmount,
            reason: dto.reason,
            changedBy: mapActor(dto.changedBy),
            changedAt: dto.changedAt
        )
    }

    private static func mapReceiptRequest(
        _ dto: Components.Schemas.SalesReceiptRequestDetailDto
    ) -> SalesReceiptRequest? {
        guard let paymentType = mapPaymentType(dto.paymentType) else {
            return nil
        }
        let voucher = dto.voucher
        return SalesReceiptRequest(
            id: dto.id,
            collectionNo: dto.collectionNo,
            paymentType: paymentType,
            amount: dto.amount,
            currency: SalesOrderCurrency(rawValue: dto.currencyCode) ?? .twd,
            receivedAt: dto.receivedAt,
            paymentMethodName: dto.paymentMethodNameSnapshot,
            remark: dto.remark ?? "",
            status: mapReceiptStatus(dto.status),
            submittedAt: dto.submittedAt,
            submittedBy: SalesOrderPerson(
                id: dto.submittedBy.id,
                name: dto.submittedBy.name,
                avatarURL: dto.submittedBy.avatarUrl ?? ""
            ),
            reviewedAt: dto.reviewedAt,
            reviewRemark: dto.reviewRemark ?? "",
            cancelledAt: dto.cancelledAt,
            cancelReason: dto.cancelReason ?? "",
            voucher: SalesReceiptVoucher(
                mediaAssetID: voucher.mediaAssetId,
                title: voucher.title,
                mimeType: voucher.mimeType ?? "",
                mediaType: mapDocumentMediaType(voucher.mediaType)
            ),
            version: Int(dto.version),
            voucherSendSkipped: dto.voucherSendSkipped
        )
    }

    // MARK: - 枚举映射

    private static func mapActor(_ dto: Components.Schemas.SalesOrderActorDto) -> SalesOrderPerson {
        SalesOrderPerson(id: dto.id, name: dto.displayName, avatarURL: dto.avatarUrl ?? "")
    }

    private static func mapCurrency(
        _ payload: SalesOrderListItemResponse.CurrencyCodePayload
    ) -> SalesOrderCurrency {
        SalesOrderCurrency(rawValue: payload.rawValue) ?? .twd
    }

    private static func mapCurrency(
        _ payload: SalesOrderDetailResponse.CurrencyCodePayload
    ) -> SalesOrderCurrency {
        SalesOrderCurrency(rawValue: payload.rawValue) ?? .twd
    }

    private static func mapOrderStatus(
        _ payload: SalesOrderListItemResponse.OrderStatusPayload
    ) -> SalesOrderStatus {
        SalesOrderStatus(rawValue: payload.rawValue) ?? .confirmed
    }

    private static func mapOrderStatus(
        _ payload: SalesOrderDetailResponse.OrderStatusPayload
    ) -> SalesOrderStatus {
        SalesOrderStatus(rawValue: payload.rawValue) ?? .confirmed
    }

    private static func mapFulfillmentStatus(
        _ payload: SalesOrderListItemResponse.FulfillmentStatusPayload
    ) -> SalesOrderFulfillmentStatus {
        SalesOrderFulfillmentStatus(rawValue: payload.rawValue) ?? .pending
    }

    private static func mapFulfillmentStatus(
        _ payload: SalesOrderDetailResponse.FulfillmentStatusPayload
    ) -> SalesOrderFulfillmentStatus {
        SalesOrderFulfillmentStatus(rawValue: payload.rawValue) ?? .pending
    }

    private static func mapPaymentStatus(
        _ payload: SalesOrderListItemResponse.PaymentStatusPayload
    ) -> SalesOrderPaymentStatus {
        SalesOrderPaymentStatus(rawValue: payload.rawValue) ?? .unpaid
    }

    private static func mapPaymentStatus(
        _ payload: SalesOrderDetailResponse.PaymentStatusPayload
    ) -> SalesOrderPaymentStatus {
        SalesOrderPaymentStatus(rawValue: payload.rawValue) ?? .unpaid
    }

    private static func mapCompletionHold(
        _ dto: Components.Schemas.SalesOrderCompletionHoldDto
    ) -> SalesOrderCompletionHold {
        let reason: SalesOrderCompletionHoldReason = switch dto.reason {
        case .paymentIncomplete: .paymentIncomplete
        case .reconciliationInProgress: .reconciliationInProgress
        case .awaitingReconciliationCoverage: .awaitingReconciliationCoverage
        }
        return SalesOrderCompletionHold(reason: reason)
    }

    private static func mapPurchaseHold(
        _ dto: Components.Schemas.SalesOrderPurchaseHoldDto
    ) -> SalesOrderPurchaseHold {
        SalesOrderPurchaseHold(
            reason: .awaitingPurchaseReview,
            pendingReviewOrderCount: dto.pendingReviewOrderCount
        )
    }

    private static func mapPaymentOrigin(
        _ payload: Components.Schemas.SalesOrderPaymentDto.OriginPayload
    ) -> SalesOrderPaymentOrigin {
        switch payload {
        case .legacy: .legacy
        case .reviewed: .reviewed
        case .codSettlement: .codSettlement
        }
    }

    private static func mapPaymentType(
        _ payload: Components.Schemas.SalesOrderPaymentDto.PaymentTypePayload
    ) -> SalesOrderPaymentType {
        SalesOrderPaymentType(rawValue: payload.rawValue) ?? .other
    }

    private static func mapPaymentType(
        _ payload: Components.Schemas.SalesReceiptRequestDetailDto.PaymentTypePayload
    ) -> SalesOrderPaymentType? {
        SalesOrderPaymentType(rawValue: payload.rawValue)
    }

    private static func mapDocumentType(
        _ payload: Components.Schemas.SalesOrderDocumentDto.DocumentTypePayload
    ) -> SalesOrderDocumentType {
        switch payload {
        case .orderIssuanceVoucher: .orderIssuanceVoucher
        case .paymentVoucher: .paymentVoucher
        case .deliveryReceipt: .deliveryReceipt
        }
    }

    private static func mapDocumentType(
        _ payload: Components.Schemas.SalesOrderDocumentPreviewDto.DocumentTypePayload
    ) -> SalesOrderDocumentType {
        switch payload {
        case .orderIssuanceVoucher: .orderIssuanceVoucher
        case .paymentVoucher: .paymentVoucher
        case .deliveryReceipt: .deliveryReceipt
        }
    }

    private static func mapDocumentMediaType(
        _ payload: Components.Schemas.SalesOrderDocumentDto.MediaTypePayload
    ) -> SalesOrderDocumentMediaType {
        mapDocumentMediaType(rawValue: payload.rawValue)
    }

    private static func mapDocumentMediaType(
        _ payload: Components.Schemas.SalesOrderDocumentPreviewDto.MediaTypePayload
    ) -> SalesOrderDocumentMediaType {
        mapDocumentMediaType(rawValue: payload.rawValue)
    }

    private static func mapDocumentMediaType(
        _ payload: Components.Schemas.SalesReceiptVoucherDto.MediaTypePayload
    ) -> SalesOrderDocumentMediaType {
        mapDocumentMediaType(rawValue: payload.rawValue)
    }

    private static func mapDocumentMediaType(rawValue: String) -> SalesOrderDocumentMediaType {
        SalesOrderDocumentMediaType(rawValue: rawValue) ?? .document
    }

    private static func mapStatusDimension(
        _ payload: Components.Schemas.SalesOrderStatusHistoryDto.DimensionPayload
    ) -> SalesOrderStatusDimension {
        switch payload {
        case .order: .order
        case .fulfillment: .fulfillment
        case .payment: .payment
        case .customer: .customer
        case .salesInfo: .salesInfo
        }
    }

    private static func mapReceiptStatus(
        _ payload: Components.Schemas.SalesReceiptRequestDetailDto.StatusPayload
    ) -> SalesReceiptRequestStatus {
        switch payload {
        case .pendingReview: .pendingReview
        case .pendingConfirm: .pendingConfirm
        case .pendingPosting: .pendingPosting
        case .approved: .approved
        case .rejected: .rejected
        case .cancelled: .cancelled
        }
    }

    // MARK: - 网络值映射

    private static func networkView(_ mode: SalesOrderViewMode) -> SalesOrderListViewValue {
        switch mode {
        case .all: .all
        case .pending: .pending
        }
    }

    private static func networkStatusSelection(
        _ selection: SalesOrderStatusSelection
    ) -> SalesOrderStatusSelectionValue {
        SalesOrderStatusSelectionValue(rawValue: selection.rawValue) ?? .all
    }

    private static func networkCurrency(_ currency: SalesOrderCurrency) -> SalesOrderCurrencyValue {
        SalesOrderCurrencyValue(rawValue: currency.rawValue) ?? .twd
    }

    private static func networkPaymentStatus(
        _ status: SalesOrderPaymentStatus
    ) -> SalesOrderPaymentStatusValue {
        SalesOrderPaymentStatusValue(rawValue: status.rawValue) ?? .unpaid
    }

    /// 统一读取本地 token 并转换错误；取消错误原样抛出，便于筛选切换时取消旧请求。
    func perform<T>(_ operation: (String) async throws -> T) async throws -> T {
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
        catch let error as NetworkError {
            throw SalesOrderError.network(error)
        }
        catch {
            throw SalesOrderError.storage
        }
    }
}
