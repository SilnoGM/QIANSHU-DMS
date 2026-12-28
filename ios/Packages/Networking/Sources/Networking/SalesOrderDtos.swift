import Foundation

/// 销售订单接口响应类型别名（查询闭环 + Phase 2 写操作响应）。
public typealias SalesOrderPageResponse = Components.Schemas.SalesOrderPageDto
public typealias SalesOrderListItemResponse = Components.Schemas.SalesOrderListItemDto
public typealias SalesOrderDetailResponse = Components.Schemas.SalesOrderDetailDto
public typealias SalesOrderStatusCountsResponse = Components.Schemas.SalesOrderStatusCountsDto
public typealias SalesOrderIssuerOptionsResponse = Components.Schemas.SalesOrderIssuerOptionsDto
public typealias SalesReceiptRequestPageResponse = Components.Schemas.SalesReceiptRequestPageDto
public typealias SalesReceiptRequestDetailResponse = Components.Schemas.SalesReceiptRequestDetailDto
public typealias SalesOrderTemporaryDocumentResponse = Components.Schemas.SalesOrderTemporaryDocumentDto

/// 列表视图值（与契约 `view` 对齐）。
public enum SalesOrderListViewValue: String, Sendable, Equatable, CaseIterable {
    case all
    case pending
}

/// 列表状态分桶值（与契约 `statusSelection` 对齐）。
public enum SalesOrderStatusSelectionValue: String, Sendable, Equatable, CaseIterable {
    case all = "ALL"
    case pending = "PENDING"
    case awaitingPurchaseReview = "AWAITING_PURCHASE_REVIEW"
    case preparing = "PREPARING"
    case landTransit = "LAND_TRANSIT"
    case warehouseArrived = "WAREHOUSE_ARRIVED"
    case seaTransit = "SEA_TRANSIT"
    case waitingPayment = "WAITING_PAYMENT"
    case confirmed = "CONFIRMED"
    case pendingReconciliation = "PENDING_RECONCILIATION"
    case cancelled = "CANCELLED"
    case completed = "COMPLETED"
    case terminated = "TERMINATED"
}

/// 订单币种值（与契约 `currencyCode` 对齐）。
public enum SalesOrderCurrencyValue: String, Sendable, Equatable, CaseIterable {
    case twd = "TWD"
    case myr = "MYR"
}

/// 付款状态值（与契约 `paymentStatus` 对齐）。
public enum SalesOrderPaymentStatusValue: String, Sendable, Equatable, CaseIterable {
    case unpaid = "UNPAID"
    case partiallyPaid = "PARTIALLY_PAID"
    case paid = "PAID"
}

/// 表外收款申请的付款类型（与契约 `SalesReceiptRequestCreateDto.paymentType` 对齐，不含 COD_BALANCE）。
public enum SalesReceiptPaymentTypeValue: String, Sendable, Equatable, CaseIterable {
    case deposit = "DEPOSIT"
    case progress = "PROGRESS"
    case invoiceTax = "INVOICE_TAX"
    case balance = "BALANCE"
    case other = "OTHER"
}

/// 订单状态写请求的目标状态值（与契约 `SalesOrderStatusRequestDto.toStatus` 对齐）。
public enum SalesOrderOrderStatusValue: String, Sendable, Equatable, CaseIterable {
    case draft = "DRAFT"
    case confirmed = "CONFIRMED"
    case pendingReconciliation = "PENDING_RECONCILIATION"
    case completed = "COMPLETED"
    case cancelled = "CANCELLED"
    case terminated = "TERMINATED"
}

/// 临时单据上传用途（与契约 `purpose` 对齐）。
public enum SalesOrderTemporaryDocumentPurpose: String, Sendable, Equatable, CaseIterable {
    case paymentVoucher = "PAYMENT_VOUCHER"
    case deliveryReceipt = "DELIVERY_RECEIPT"
}

/// 货物签收提交载荷。
public struct SalesOrderDeliveryReceiptInput: Sendable, Equatable {
    public let mediaAssetID: String
    public let remark: String?

    public init(mediaAssetID: String, remark: String? = nil) {
        self.mediaAssetID = mediaAssetID
        self.remark = remark
    }
}

/// 表外收款申请提交载荷；由调用方冻结 payload 与 `Idempotency-Key` 后显式重试。
public struct SalesOrderReceiptRequestInput: Sendable, Equatable {
    public let paymentType: SalesReceiptPaymentTypeValue
    public let amount: String
    public let receivedAt: Date
    public let paymentMethod: String
    public let remark: String?
    public let voucherMediaAssetID: String
    public let resubmittedFromID: String?

    public init(
        paymentType: SalesReceiptPaymentTypeValue,
        amount: String,
        receivedAt: Date,
        paymentMethod: String,
        remark: String? = nil,
        voucherMediaAssetID: String,
        resubmittedFromID: String? = nil
    ) {
        self.paymentType = paymentType
        self.amount = amount
        self.receivedAt = receivedAt
        self.paymentMethod = paymentMethod
        self.remark = remark
        self.voucherMediaAssetID = voucherMediaAssetID
        self.resubmittedFromID = resubmittedFromID
    }
}

/// 取消收款申请载荷：原因必填，携带客户端读取到的申请版本号。
public struct SalesOrderReceiptCancelInput: Sendable, Equatable {
    public let expectedVersion: Int
    public let reason: String

    public init(expectedVersion: Int, reason: String) {
        self.expectedVersion = expectedVersion
        self.reason = reason
    }
}

/// 销售订单临时单据上传请求构造器。
///
/// 与服务端流式 parser 约定保持一致：`mediaType` 必须位于 `purpose` 与 `file` 之前，
/// 文件 part 使用真实 MIME 类型（生成客户端会固定为 application/octet-stream，服务端按 MIME 校验）。
public enum SalesOrderDocumentUploadRequest {
    public static let maxUploadBytes = 10 * 1024 * 1024
    private static let allowedMimeTypes: Set<String> = ["image/jpeg", "image/png", "image/webp"]

    /// 构造上传销售订单临时单据的 multipart 请求（仅图片，≤10 MiB）。
    public static func make(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        data: Data,
        fileName: String,
        mimeType: String,
        purpose: SalesOrderTemporaryDocumentPurpose?,
        boundary: String = "QsSalesOrderDocumentBoundary-\(UUID().uuidString)"
    ) throws -> URLRequest {
        guard allowedMimeTypes.contains(mimeType), data.count <= maxUploadBytes else {
            throw NetworkError.invalidResponse(statusCode: 422)
        }
        let url = baseURL.appending(path: "api/sales-orders/document-uploads")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = multipartBody(
            data: data,
            fileName: fileName,
            mimeType: mimeType,
            purpose: purpose,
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
        purpose: SalesOrderTemporaryDocumentPurpose?,
        boundary: String
    ) -> Data {
        let safeFileName = sanitizeFileName(fileName)
        var body = Data()
        body.reserveCapacity(data.count + 420)
        body.appendString("--\(boundary)\r\n")
        body.appendString("Content-Disposition: form-data; name=\"mediaType\"\r\n")
        body.appendString("Content-Type: text/plain; charset=utf-8\r\n\r\n")
        body.appendString("IMAGE\r\n")
        if let purpose {
            body.appendString("--\(boundary)\r\n")
            body.appendString("Content-Disposition: form-data; name=\"purpose\"\r\n")
            body.appendString("Content-Type: text/plain; charset=utf-8\r\n\r\n")
            body.appendString("\(purpose.rawValue)\r\n")
        }
        body.appendString("--\(boundary)\r\n")
        body.appendString("Content-Disposition: form-data; name=\"file\"; filename=\"\(safeFileName)\"\r\n")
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
        if trimmed.isEmpty {
            return "sales-order-document.jpg"
        }
        return String(trimmed.prefix(160))
    }
}

private extension Data {
    mutating func appendString(_ value: String) {
        append(contentsOf: value.utf8)
    }
}
