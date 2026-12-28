import Foundation

/// 销售订单 Phase 4（终止/冲正/结单/工厂发货/入仓/采购/纠正）响应类型别名。
public typealias SalesOrderTerminationContextResponse = Components.Schemas.SalesOrderTerminationContextDto
public typealias SalesOrderTerminationReversalContextResponse = Components.Schemas.SalesOrderTerminationReversalContextDto
public typealias SalesOrderTerminationReversalResultResponse = Components.Schemas.SalesOrderTerminationReversalResultDto
public typealias SalesOrderCloseoutResponse = Components.Schemas.SalesOrderCloseoutDto
public typealias SalesOrderFundChangePageResponse = Components.Schemas.SalesOrderFundChangePageDto
public typealias SalesOrderFactoryShipmentContextResponse = Components.Schemas.SalesOrderFactoryShipmentContextDto
public typealias FactoryShipmentResultResponse = Components.Schemas.FactoryShipmentResultDto
public typealias SalesOrderWarehouseReceiptContextResponse = Components.Schemas.SalesOrderWarehouseReceiptContextDto
public typealias SalesOrderWarehouseReceiptResultResponse = Components.Schemas.SalesOrderWarehouseReceiptResultDto
public typealias SalesOrderPendingPurchaseProductsResponse = Components.Schemas.SalesOrderPendingPurchaseProductsDto
public typealias PurchaseCorrectionContextResponse = Components.Schemas.PurchaseCorrectionContextDto
public typealias PurchaseCorrectionResultResponse = Components.Schemas.PurchaseCorrectionResultDto
public typealias PurchaseOrderDetailResponse = Components.Schemas.PurchaseOrderDetailDto
public typealias PurchaseOrderShippingMarkResolutionResponse = Components.Schemas.PurchaseOrderShippingMarkResolutionDto
public typealias PurchaseOrderProductOptionsResponse = Components.Schemas.PurchaseOrderProductOptionsDto
public typealias PurchaseOrderSourceSalesOrderLinesResponse = Components.Schemas.PurchaseOrderSourceSalesOrderLinesDto
public typealias PaymentRecipientImageUploadResponse = Components.Schemas.PaymentRecipientImageUploadDto

/// 终止订单同票合并组释放方式。
public enum SalesOrderLoadGroupHandlingValue: String, Sendable, Equatable, CaseIterable {
    case revoke = "REVOKE"
    case keep = "KEEP"
}

/// 工厂发货模式。
public enum FactoryShipmentModeValue: String, Sendable, Equatable, CaseIterable {
    case selected = "SELECTED"
    case allPending = "ALL_PENDING"
}

/// 采购产品模式。
public enum PurchaseOrderProductModeValue: String, Sendable, Equatable, CaseIterable {
    case catalog = "CATALOG"
    case custom = "CUSTOM"
}

/// 收款人账户付款方式（与契约 `paymentMethod` 枚举对齐）。
public enum PaymentRecipientMethodValue: String, Sendable, Equatable, CaseIterable {
    case alipay = "ALIPAY"
    case wechat = "WECHAT"
    case bankTransfer = "BANK_TRANSFER"
}

/// 资金变更类别（含查询筛选用的 `ALL`）。
public enum SalesOrderFundChangeCategoryValue: String, Sendable, Equatable, CaseIterable {
    case all = "ALL"
    case receipt = "RECEIPT"
    case purchase = "PURCHASE"
    case packaging = "PACKAGING"
    case storage = "STORAGE"
    case slhSettlement = "SLH_SETTLEMENT"
    case seaExpress = "SEA_EXPRESS"
    case invoiceCost = "INVOICE_COST"
    case other = "OTHER"
}

/// 资金变更方向筛选（`ALL/IN/OUT`）。
public enum SalesOrderFundChangeDirectionFilterValue: String, Sendable, Equatable, CaseIterable {
    case all = "ALL"
    case inbound = "IN"
    case outbound = "OUT"
}

/// 终止订单写请求载荷。
public struct SalesOrderTerminationRequestInput: Sendable, Equatable {
    public let reason: String
    public let shipmentIDs: [String]?
    public let overseasWarehouseValue: String?
    public let loadGroupHandling: SalesOrderLoadGroupHandlingValue?

    public init(
        reason: String,
        shipmentIDs: [String]? = nil,
        overseasWarehouseValue: String? = nil,
        loadGroupHandling: SalesOrderLoadGroupHandlingValue? = nil
    ) {
        self.reason = reason
        self.shipmentIDs = shipmentIDs
        self.overseasWarehouseValue = overseasWarehouseValue
        self.loadGroupHandling = loadGroupHandling
    }
}

/// 撤销终止写请求载荷（同时由调用方冻结幂等键）。
public struct SalesOrderTerminationReversalRequestInput: Sendable, Equatable {
    public let expectedVersion: Int
    public let confirmOrderNo: String
    public let reason: String
    public let storageRecordIDs: [String]

    public init(
        expectedVersion: Int,
        confirmOrderNo: String,
        reason: String,
        storageRecordIDs: [String]
    ) {
        self.expectedVersion = expectedVersion
        self.confirmOrderNo = confirmOrderNo
        self.reason = reason
        self.storageRecordIDs = storageRecordIDs
    }
}

/// 作废收款写请求载荷。
public struct SalesOrderPaymentVoidRequestInput: Sendable, Equatable {
    public let expectedOrderVersion: Int
    public let reason: String

    public init(expectedOrderVersion: Int, reason: String) {
        self.expectedOrderVersion = expectedOrderVersion
        self.reason = reason
    }
}

/// 工厂发货目标货件的目的地仓库。
public struct FactoryShipmentDestinationWarehouseInput: Sendable, Equatable {
    public let partID: String
    public let warehouseValue: String

    public init(partID: String, warehouseValue: String) {
        self.partID = partID
        self.warehouseValue = warehouseValue
    }
}

/// 工厂发货目标货件的物流单号（仅非空单号应提交）。
public struct FactoryShipmentTrackingNumberInput: Sendable, Equatable {
    public let partID: String
    public let trackingNo: String

    public init(partID: String, trackingNo: String) {
        self.partID = partID
        self.trackingNo = trackingNo
    }
}

/// 工厂发货按采购单分组的写请求目标。
public struct FactoryShipmentTargetInput: Sendable, Equatable {
    public let purchaseOrderID: String
    public let expectedVersion: Int
    public let partIDs: [String]
    public let destinationWarehouses: [FactoryShipmentDestinationWarehouseInput]
    public let trackingNumbers: [FactoryShipmentTrackingNumberInput]

    public init(
        purchaseOrderID: String,
        expectedVersion: Int,
        partIDs: [String],
        destinationWarehouses: [FactoryShipmentDestinationWarehouseInput],
        trackingNumbers: [FactoryShipmentTrackingNumberInput] = []
    ) {
        self.purchaseOrderID = purchaseOrderID
        self.expectedVersion = expectedVersion
        self.partIDs = partIDs
        self.destinationWarehouses = destinationWarehouses
        self.trackingNumbers = trackingNumbers
    }
}

/// 发起销售订单工厂货件写请求载荷。
public struct SalesOrderFactoryShipmentRequestInput: Sendable, Equatable {
    public let mode: FactoryShipmentModeValue
    public let targets: [FactoryShipmentTargetInput]
    public let reason: String?

    public init(
        mode: FactoryShipmentModeValue,
        targets: [FactoryShipmentTargetInput],
        reason: String? = nil
    ) {
        self.mode = mode
        self.targets = targets
        self.reason = reason
    }
}

/// 仓库收货按采购单分组的写请求目标。
public struct SalesOrderWarehouseReceiptTargetInput: Sendable, Equatable {
    public let purchaseOrderID: String
    public let expectedVersion: Int
    public let partIDs: [String]

    public init(purchaseOrderID: String, expectedVersion: Int, partIDs: [String]) {
        self.purchaseOrderID = purchaseOrderID
        self.expectedVersion = expectedVersion
        self.partIDs = partIDs
    }
}

/// 销售订单仓库收货写请求载荷。
public struct SalesOrderWarehouseReceiptRequestInput: Sendable, Equatable {
    public let targets: [SalesOrderWarehouseReceiptTargetInput]
    public let receivedAt: Date?
    public let remark: String?

    public init(
        targets: [SalesOrderWarehouseReceiptTargetInput],
        receivedAt: Date? = nil,
        remark: String? = nil
    ) {
        self.targets = targets
        self.receivedAt = receivedAt
        self.remark = remark
    }
}

/// 误建采购纠正采购单版本载荷。
public struct PurchaseCorrectionOrderVersionInput: Sendable, Equatable {
    public let purchaseOrderID: String
    public let expectedVersion: Int

    public init(purchaseOrderID: String, expectedVersion: Int) {
        self.purchaseOrderID = purchaseOrderID
        self.expectedVersion = expectedVersion
    }
}

/// 误建采购纠正写请求载荷（同时由调用方冻结幂等键）。
public struct PurchaseCorrectionRequestInput: Sendable, Equatable {
    public let salesOrderID: String
    public let expectedSalesOrderVersion: Int
    public let purchaseOrders: [PurchaseCorrectionOrderVersionInput]
    public let reason: String
    public let confirmOrderNo: String

    public init(
        salesOrderID: String,
        expectedSalesOrderVersion: Int,
        purchaseOrders: [PurchaseCorrectionOrderVersionInput],
        reason: String,
        confirmOrderNo: String
    ) {
        self.salesOrderID = salesOrderID
        self.expectedSalesOrderVersion = expectedSalesOrderVersion
        self.purchaseOrders = purchaseOrders
        self.reason = reason
        self.confirmOrderNo = confirmOrderNo
    }
}

/// 新增采购收款账户载荷。
public struct PaymentRecipientAccountPayload: Sendable, Equatable {
    public let paymentMethod: PaymentRecipientMethodValue
    public let recipientName: String
    public let qrMediaAssetID: String?
    public let bankName: String?
    public let bankAccount: String?
    public let bankBranch: String?

    public init(
        paymentMethod: PaymentRecipientMethodValue,
        recipientName: String,
        qrMediaAssetID: String? = nil,
        bankName: String? = nil,
        bankAccount: String? = nil,
        bankBranch: String? = nil
    ) {
        self.paymentMethod = paymentMethod
        self.recipientName = recipientName
        self.qrMediaAssetID = qrMediaAssetID
        self.bankName = bankName
        self.bankAccount = bankAccount
        self.bankBranch = bankBranch
    }
}

/// 新增采购明细行载荷。
public struct PurchaseOrderLineCreatePayload: Sendable, Equatable {
    public let lineType: SalesOrderLineTypeValue
    public let productID: String?
    public let sourceSalesOrderLineID: String
    public let name: String?
    public let description: String?
    public let referencePurchaseUnitPriceAmount: String?
    public let actualPurchaseUnitPriceAmount: String
    public let quantity: Int

    public init(
        lineType: SalesOrderLineTypeValue,
        productID: String? = nil,
        sourceSalesOrderLineID: String,
        name: String? = nil,
        description: String? = nil,
        referencePurchaseUnitPriceAmount: String? = nil,
        actualPurchaseUnitPriceAmount: String,
        quantity: Int
    ) {
        self.lineType = lineType
        self.productID = productID
        self.sourceSalesOrderLineID = sourceSalesOrderLineID
        self.name = name
        self.description = description
        self.referencePurchaseUnitPriceAmount = referencePurchaseUnitPriceAmount
        self.actualPurchaseUnitPriceAmount = actualPurchaseUnitPriceAmount
        self.quantity = quantity
    }
}

/// 新增采购货件分配项。
public struct PurchaseOrderPartItemPayload: Sendable, Equatable {
    public let lineNumber: Int
    public let quantity: Int

    public init(lineNumber: Int, quantity: Int) {
        self.lineNumber = lineNumber
        self.quantity = quantity
    }
}

/// 新增采购货件配置。
public struct PurchaseOrderPartCreatePayload: Sendable, Equatable {
    public let key: String
    public let items: [PurchaseOrderPartItemPayload]

    public init(key: String, items: [PurchaseOrderPartItemPayload]) {
        self.key = key
        self.items = items
    }
}

/// 新增采购订单写请求载荷（同时由调用方冻结幂等键）。
public struct PurchaseOrderCreateRequestInput: Sendable, Equatable {
    public let productMode: PurchaseOrderProductModeValue
    public let salesOrderID: String
    public let supplierValue: String?
    public let customSupplierName: String?
    public let paymentAccounts: [PaymentRecipientAccountPayload]?
    public let orderDate: String
    public let expectedShippingMarkResolution: String
    public let lines: [PurchaseOrderLineCreatePayload]
    public let parts: [PurchaseOrderPartCreatePayload]
    public let purchaseTotalAmount: String
    public let depositDueAmount: String
    public let balanceDueAmount: String
    public let remark: String?

    public init(
        productMode: PurchaseOrderProductModeValue,
        salesOrderID: String,
        supplierValue: String? = nil,
        customSupplierName: String? = nil,
        paymentAccounts: [PaymentRecipientAccountPayload]? = nil,
        orderDate: String,
        expectedShippingMarkResolution: String,
        lines: [PurchaseOrderLineCreatePayload],
        parts: [PurchaseOrderPartCreatePayload],
        purchaseTotalAmount: String,
        depositDueAmount: String,
        balanceDueAmount: String,
        remark: String? = nil
    ) {
        self.productMode = productMode
        self.salesOrderID = salesOrderID
        self.supplierValue = supplierValue
        self.customSupplierName = customSupplierName
        self.paymentAccounts = paymentAccounts
        self.orderDate = orderDate
        self.expectedShippingMarkResolution = expectedShippingMarkResolution
        self.lines = lines
        self.parts = parts
        self.purchaseTotalAmount = purchaseTotalAmount
        self.depositDueAmount = depositDueAmount
        self.balanceDueAmount = balanceDueAmount
        self.remark = remark
    }
}

/// Phase 4 显式 JSON 写请求构造器。
///
/// 服务端对 Phase 4 写接口同样执行严格字段白名单与空值规则；所有请求使用显式字典编码，
/// 仅写入当前业务模式允许的键（互斥字段不出现，不用 null 占位），并由调用方冻结幂等键后传入。
public enum SalesOrderPhase4WriteRequest {
    /// 构造终止订单请求（POST；无待处理货件时调用方应改用 PATCH order-status）。
    public static func makeTermination(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        orderID: String,
        input: SalesOrderTerminationRequestInput
    ) throws -> URLRequest {
        var body: [String: Any] = ["reason": input.reason]
        if let shipmentIDs = input.shipmentIDs {
            body["shipmentIds"] = shipmentIDs
        }
        if let overseasWarehouseValue = input.overseasWarehouseValue {
            body["overseasWarehouseValue"] = overseasWarehouseValue
        }
        if let loadGroupHandling = input.loadGroupHandling {
            body["loadGroupHandling"] = loadGroupHandling.rawValue
        }
        return try SalesOrderWriteRequest.make(
            method: "POST",
            path: "api/sales-orders/\(orderID)/termination",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            body: body
        )
    }

    /// 构造撤销终止请求（POST；契约未声明 Idempotency-Key，但服务端强校验，需手工补头）。
    public static func makeTerminationReversal(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        orderID: String,
        idempotencyKey: String,
        input: SalesOrderTerminationReversalRequestInput
    ) throws -> URLRequest {
        let body: [String: Any] = [
            "expectedVersion": input.expectedVersion,
            "confirmOrderNo": input.confirmOrderNo,
            "reason": input.reason,
            "storageRecordIds": input.storageRecordIDs,
        ]
        return try SalesOrderWriteRequest.make(
            method: "POST",
            path: "api/sales-orders/\(orderID)/termination-reversals",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            idempotencyKey: idempotencyKey,
            body: body
        )
    }

    /// 构造作废收款请求（POST）。
    public static func makePaymentVoid(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        orderID: String,
        paymentID: String,
        input: SalesOrderPaymentVoidRequestInput
    ) throws -> URLRequest {
        let body: [String: Any] = [
            "expectedOrderVersion": input.expectedOrderVersion,
            "reason": input.reason,
        ]
        return try SalesOrderWriteRequest.make(
            method: "POST",
            path: "api/sales-orders/\(orderID)/payments/\(paymentID)/void",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            body: body
        )
    }

    /// 构造工厂发货请求（POST；服务端运行时返回 201，显式请求解码兼容全部 2xx）。
    public static func makeFactoryShipment(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        orderID: String,
        input: SalesOrderFactoryShipmentRequestInput
    ) throws -> URLRequest {
        var body: [String: Any] = [
            "mode": input.mode.rawValue,
            "targets": input.targets.map { target -> [String: Any] in
                var object: [String: Any] = [
                    "purchaseOrderId": target.purchaseOrderID,
                    "expectedVersion": target.expectedVersion,
                    "partIds": target.partIDs,
                    "destinationWarehouses": target.destinationWarehouses.map { item in
                        [
                            "partId": item.partID,
                            "warehouseValue": item.warehouseValue,
                        ]
                    },
                ]
                if !target.trackingNumbers.isEmpty {
                    object["trackingNumbers"] = target.trackingNumbers.map { item in
                        [
                            "partId": item.partID,
                            "trackingNo": item.trackingNo,
                        ]
                    }
                }
                return object
            },
        ]
        if let reason = input.reason {
            body["reason"] = reason
        }
        return try SalesOrderWriteRequest.make(
            method: "POST",
            path: "api/sales-orders/\(orderID)/factory-shipments",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            body: body
        )
    }

    /// 构造销售订单仓库收货请求（POST；`receivedAt` 省略时由服务端取当前时间）。
    public static func makeWarehouseReceipt(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        orderID: String,
        input: SalesOrderWarehouseReceiptRequestInput
    ) throws -> URLRequest {
        var body: [String: Any] = [
            "targets": input.targets.map { target -> [String: Any] in
                [
                    "purchaseOrderId": target.purchaseOrderID,
                    "expectedVersion": target.expectedVersion,
                    "partIds": target.partIDs,
                ]
            },
        ]
        if let receivedAt = input.receivedAt {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            body["receivedAt"] = formatter.string(from: receivedAt)
        }
        if let remark = input.remark {
            body["remark"] = remark
        }
        return try SalesOrderWriteRequest.make(
            method: "POST",
            path: "api/sales-orders/\(orderID)/warehouse-receipts",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            body: body
        )
    }

    /// 构造误建采购纠正请求（POST，携带幂等键）。
    public static func makePurchaseCorrection(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        idempotencyKey: String,
        input: PurchaseCorrectionRequestInput
    ) throws -> URLRequest {
        let body: [String: Any] = [
            "salesOrderId": input.salesOrderID,
            "expectedSalesOrderVersion": input.expectedSalesOrderVersion,
            "purchaseOrders": input.purchaseOrders.map { item in
                [
                    "purchaseOrderId": item.purchaseOrderID,
                    "expectedVersion": item.expectedVersion,
                ]
            },
            "reason": input.reason,
            "confirmOrderNo": input.confirmOrderNo,
        ]
        return try SalesOrderWriteRequest.make(
            method: "POST",
            path: "api/purchase-order-corrections",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            idempotencyKey: idempotencyKey,
            body: body
        )
    }

    /// 构造新增采购订单请求（POST，携带幂等键；按产品模式严格省略互斥键）。
    public static func makePurchaseOrderCreate(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        idempotencyKey: String,
        input: PurchaseOrderCreateRequestInput
    ) throws -> URLRequest {
        var body: [String: Any] = [
            "purchaseType": "SALES_LINKED",
            "productMode": input.productMode.rawValue,
            "salesOrderId": input.salesOrderID,
            "orderDate": input.orderDate,
            "expectedShippingMarkResolution": input.expectedShippingMarkResolution,
            "lines": input.lines.map { line -> [String: Any] in
                var object: [String: Any] = [
                    "lineType": line.lineType.rawValue,
                    "sourceSalesOrderLineId": line.sourceSalesOrderLineID,
                    "description": line.description ?? NSNull(),
                    "actualPurchaseUnitPriceAmount": line.actualPurchaseUnitPriceAmount,
                    "quantity": line.quantity,
                ]
                switch line.lineType {
                case .catalog:
                    if let productID = line.productID {
                        object["productId"] = productID
                    }
                case .custom:
                    if let name = line.name {
                        object["name"] = name
                    }
                    if let reference = line.referencePurchaseUnitPriceAmount {
                        object["referencePurchaseUnitPriceAmount"] = reference
                    }
                }
                return object
            },
            "parts": input.parts.map { part -> [String: Any] in
                [
                    "key": part.key,
                    "items": part.items.map { item in
                        [
                            "lineNumber": item.lineNumber,
                            "quantity": item.quantity,
                        ]
                    },
                ]
            },
            "purchaseTotalAmount": input.purchaseTotalAmount,
            "depositDueAmount": input.depositDueAmount,
            "balanceDueAmount": input.balanceDueAmount,
        ]
        switch input.productMode {
        case .catalog:
            if let supplierValue = input.supplierValue {
                body["supplierValue"] = supplierValue
            }
        case .custom:
            if let customSupplierName = input.customSupplierName {
                body["customSupplierName"] = customSupplierName
            }
            if let paymentAccounts = input.paymentAccounts, !paymentAccounts.isEmpty {
                body["paymentAccounts"] = paymentAccounts.map { account -> [String: Any] in
                    var object: [String: Any] = [
                        "paymentMethod": account.paymentMethod.rawValue,
                        "recipientName": account.recipientName,
                    ]
                    switch account.paymentMethod {
                    case .alipay, .wechat:
                        if let qrMediaAssetID = account.qrMediaAssetID {
                            object["qrMediaAssetId"] = qrMediaAssetID
                        }
                    case .bankTransfer:
                        if let bankName = account.bankName {
                            object["bankName"] = bankName
                        }
                        if let bankAccount = account.bankAccount {
                            object["bankAccount"] = bankAccount
                        }
                        if let bankBranch = account.bankBranch {
                            object["bankBranch"] = bankBranch
                        }
                    }
                    return object
                }
            }
        }
        if let remark = input.remark {
            body["remark"] = remark
        }
        return try SalesOrderWriteRequest.make(
            method: "POST",
            path: "api/purchase-orders",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            idempotencyKey: idempotencyKey,
            body: body
        )
    }
}

/// 付款收款人二维码图片上传请求构造器（`POST /api/payment-recipient-images`）。
public enum PaymentRecipientImageUploadRequest {
    public static let maxUploadBytes = SalesOrderDocumentUploadRequest.maxUploadBytes
    private static let allowedMimeTypes: Set<String> = ["image/jpeg", "image/png", "image/webp"]

    /// 构造 multipart 上传请求：`mediaType=IMAGE` 必须在 `file` part 之前。
    public static func make(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        data: Data,
        fileName: String,
        mimeType: String,
        boundary: String = "QsPaymentRecipientImageBoundary-\(UUID().uuidString)"
    ) throws -> URLRequest {
        guard allowedMimeTypes.contains(mimeType), data.count <= maxUploadBytes else {
            throw NetworkError.invalidResponse(statusCode: 422)
        }
        let url = baseURL.appending(path: "api/payment-recipient-images")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = multipartBody(
            data: data,
            fileName: fileName,
            mimeType: mimeType,
            boundary: boundary
        )
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("1", forHTTPHeaderField: "X-Qianshu-CSRF")
        request.setValue(metadata.clientVersion, forHTTPHeaderField: "X-Client-Version")
        request.setValue(metadata.platform, forHTTPHeaderField: "X-Client-Platform")
        request.setValue(metadata.contractVersion, forHTTPHeaderField: "X-Contract-Version")
        return request
    }

    static func multipartBody(
        data: Data,
        fileName: String,
        mimeType: String,
        boundary: String
    ) -> Data {
        var body = Data()
        body.reserveCapacity(data.count + 320)
        body.appendString("--\(boundary)\r\n")
        body.appendString("Content-Disposition: form-data; name=\"mediaType\"\r\n")
        body.appendString("Content-Type: text/plain; charset=utf-8\r\n\r\n")
        body.appendString("IMAGE\r\n")
        body.appendString("--\(boundary)\r\n")
        body.appendString("Content-Disposition: form-data; name=\"file\"; filename=\"\(sanitizeFileName(fileName))\"\r\n")
        body.appendString("Content-Type: \(mimeType)\r\n\r\n")
        body.append(data)
        body.appendString("\r\n--\(boundary)--\r\n")
        return body
    }

    private static func sanitizeFileName(_ value: String) -> String {
        let cleaned = value.unicodeScalars
            .filter { scalar in
                scalar.value >= 0x20
                    && scalar != "\""
                    && scalar != "\\"
                    && scalar != "/"
                    && scalar != "\r"
                    && scalar != "\n"
            }
            .map(String.init)
            .joined()
        let trimmed = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        return String((trimmed.isEmpty ? "payment-recipient-qr.jpg" : trimmed).prefix(160))
    }
}

private extension Data {
    mutating func appendString(_ value: String) {
        append(contentsOf: value.utf8)
    }
}
