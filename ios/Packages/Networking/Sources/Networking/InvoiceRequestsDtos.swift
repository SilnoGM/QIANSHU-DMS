import Foundation

/// 开票申请列表响应（`invoice_requests_list`）。
public typealias InvoiceRequestPageResponse = Components.Schemas.InvoiceRequestPageDto
/// 开票申请详情/单条响应（`invoice_requests_get` 与写操作响应）。
public typealias InvoiceRequestDetailResponse = Components.Schemas.InvoiceRequestDto
/// 开票申请状态统计响应（`invoice_requests_status_counts`）。
public typealias InvoiceRequestStatusCountsResponse = Components.Schemas.InvoiceRequestStatusCountsDto
/// 汇率列表响应（`exchange_rates_list`，申请页预估成本取台币当前汇率）。
public typealias ExchangeRatePageResponse = Components.Schemas.ExchangeRatePageDto

/// 开票申请状态（与契约实体状态对齐，不含查询哨兵 `ALL`）。
public enum InvoiceRequestStatusValue: String, Sendable, Equatable, CaseIterable {
    /// 开票审核中。
    case pendingReview = "PENDING_REVIEW"
    /// 已退回。
    case returned = "RETURNED"
    /// 已通知开票。
    case notified = "NOTIFIED"
    /// 已开出邮寄。
    case issued = "ISSUED"
    /// 已结算入账。
    case settled = "SETTLED"
    /// 已取消。
    case cancelled = "CANCELLED"
}

/// 开票申请单据照片读取变体：原图不传 `variant`，列表缩略图传 `thumb`。
public enum InvoiceRequestDocumentVariantValue: String, Sendable, Equatable {
    /// WebP 缩略图变体。
    case thumb = "thumb"
}

/// 开票申请明细行提交输入。
public struct InvoiceRequestLineInput: Sendable, Equatable {
    /// 品名（1–200 码点，非空）。
    public let productName: String
    /// 数量（1–1,000,000）。
    public let quantity: Int
    /// 未税单价（正整数字符串，台币）。
    public let unitPrice: String

    public init(productName: String, quantity: Int, unitPrice: String) {
        self.productName = productName
        self.quantity = quantity
        self.unitPrice = unitPrice
    }
}

/// 开票申请创建/重新提交共用的表单输入。
public struct InvoiceRequestFormInput: Sendable, Equatable {
    /// 抬头名称。
    public let buyerName: String
    /// 统一编号（8 位数字）。
    public let buyerTaxID: String
    /// 发票备注（可空）。
    public let invoiceRemark: String?
    /// 申请单备注（仅内部可见，可空）。
    public let internalRemark: String?
    /// 关联销售单标识（可空）。
    public let salesOrderID: String?
    /// 寄送姓名。
    public let recipientName: String
    /// 寄送电话。
    public let recipientPhone: String
    /// 寄送地址。
    public let recipientAddress: String
    /// 明细行（1–5 行）。
    public let lines: [InvoiceRequestLineInput]
    /// 票面含税总计（正整数台币；nil 时由服务端按 5% 自动计算）。
    public let totalAmount: String?
    /// 疑似重复确认标记；仅用户确认重复后为 true。
    public let duplicateAcknowledged: Bool

    public init(
        buyerName: String,
        buyerTaxID: String,
        invoiceRemark: String?,
        internalRemark: String?,
        salesOrderID: String?,
        recipientName: String,
        recipientPhone: String,
        recipientAddress: String,
        lines: [InvoiceRequestLineInput],
        totalAmount: String?,
        duplicateAcknowledged: Bool
    ) {
        self.buyerName = buyerName
        self.buyerTaxID = buyerTaxID
        self.invoiceRemark = invoiceRemark
        self.internalRemark = internalRemark
        self.salesOrderID = salesOrderID
        self.recipientName = recipientName
        self.recipientPhone = recipientPhone
        self.recipientAddress = recipientAddress
        self.lines = lines
        self.totalAmount = totalAmount
        self.duplicateAcknowledged = duplicateAcknowledged
    }
}

/// 开票申请写操作最小响应确认（服务端返回完整 DTO，额外字段忽略）。
public struct InvoiceRequestMutationAck: Decodable, Sendable, Equatable {
    /// 开票申请标识。
    public let id: String
    /// 申请单号。
    public let invoiceNo: String
    /// 最新状态原文。
    public let status: String
    /// 最新版本号。
    public let version: Int

    public init(id: String, invoiceNo: String, status: String, version: Int) {
        self.id = id
        self.invoiceNo = invoiceNo
        self.status = status
        self.version = version
    }
}

/// 开票申请写请求显式 JSON 请求构造器。
///
/// 服务端要求严格字段白名单、CSRF 头与契约头；创建另需 `Idempotency-Key`。
/// 可空业务字段显式写 null，`totalAmount`、`duplicateAcknowledged` 仅在需要时携带。
public enum InvoiceRequestWriteRequest {
    /// 构造创建开票申请请求（POST `api/invoice-requests`，带幂等键）。
    public static func makeCreate(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        input: InvoiceRequestFormInput,
        requestKey: String
    ) throws -> URLRequest {
        try SalesOrderWriteRequest.make(
            method: "POST",
            path: "api/invoice-requests",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            idempotencyKey: requestKey,
            body: body(input)
        )
    }

    /// 构造重新提交开票申请请求（POST `api/invoice-requests/{id}/resubmissions`）。
    public static func makeResubmit(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        id: String,
        input: InvoiceRequestFormInput,
        expectedVersion: Int
    ) throws -> URLRequest {
        var payload = body(input)
        payload["expectedVersion"] = expectedVersion
        return try SalesOrderWriteRequest.make(
            method: "POST",
            path: "api/invoice-requests/\(id)/resubmissions",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            body: payload
        )
    }

    /// 构造关联/清空开票申请销售单请求（PATCH `api/invoice-requests/{id}/sales-order`）。
    public static func makeLinkSalesOrder(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        id: String,
        salesOrderID: String?,
        expectedVersion: Int
    ) throws -> URLRequest {
        try SalesOrderWriteRequest.make(
            method: "PATCH",
            path: "api/invoice-requests/\(id)/sales-order",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            body: [
                "salesOrderId": salesOrderID ?? NSNull(),
                "expectedVersion": expectedVersion,
            ]
        )
    }

    private static func body(_ input: InvoiceRequestFormInput) -> [String: Any] {
        var payload: [String: Any] = [
            "buyerName": input.buyerName,
            "buyerTaxId": input.buyerTaxID,
            "invoiceRemark": input.invoiceRemark ?? NSNull(),
            "internalRemark": input.internalRemark ?? NSNull(),
            "salesOrderId": input.salesOrderID ?? NSNull(),
            "recipientName": input.recipientName,
            "recipientPhone": input.recipientPhone,
            "recipientAddress": input.recipientAddress,
            "lines": input.lines.map { line in
                [
                    "productName": line.productName,
                    "quantity": line.quantity,
                    "unitPrice": line.unitPrice,
                ] as [String: Any]
            },
        ]
        if let totalAmount = input.totalAmount {
            payload["totalAmount"] = totalAmount
        }
        if input.duplicateAcknowledged {
            payload["duplicateAcknowledged"] = true
        }
        return payload
    }
}
