import Foundation

/// 调货申请的产品行映射输入（提交服务端校验与库存分配）。
public struct ShipmentStorageClaimLineInput: Sendable, Equatable {
    /// 库存分配行（来源采购行）标识。
    public let purchaseOrderLineID: String
    /// 目标销售订单行标识。
    public let salesOrderLineID: String
    /// 认领数量（整件认领下为分配数量）。
    public let quantity: Int
    /// 自定义产品跨产品人工确认标记；仅跨产品映射时携带 true。
    public let productMatchOverride: Bool?
    /// 跨产品人工确认原因；仅跨产品映射时携带。
    public let productMatchNote: String?

    public init(
        purchaseOrderLineID: String,
        salesOrderLineID: String,
        quantity: Int,
        productMatchOverride: Bool? = nil,
        productMatchNote: String? = nil
    ) {
        self.purchaseOrderLineID = purchaseOrderLineID
        self.salesOrderLineID = salesOrderLineID
        self.quantity = quantity
        self.productMatchOverride = productMatchOverride
        self.productMatchNote = productMatchNote
    }
}

/// 调货申请的装柜收件人/代收变更输入。
public struct ShipmentStorageClaimContainerChangeInput: Sendable, Equatable {
    /// 装柜明细标识。
    public let loadingItemID: String
    /// 提交时看到的装柜明细版本。
    public let expectedVersion: Int
    /// 收件人姓名（必填，服务端会 trim 并校验控制字符与长度）。
    public let recipientName: String
    /// 收件人电话。
    public let recipientPhone: String
    /// 收件地址。
    public let recipientAddress: String
    /// 是否主动编辑过代收；未编辑时服务端保持当前值。
    public let codTouched: Bool
    /// 编辑后的代收金额（nil 表示未填写/清空；仅 codTouched 为 true 时发送）。
    public let codAmountTwd: String?

    public init(
        loadingItemID: String,
        expectedVersion: Int,
        recipientName: String,
        recipientPhone: String,
        recipientAddress: String,
        codTouched: Bool,
        codAmountTwd: String?
    ) {
        self.loadingItemID = loadingItemID
        self.expectedVersion = expectedVersion
        self.recipientName = recipientName
        self.recipientPhone = recipientPhone
        self.recipientAddress = recipientAddress
        self.codTouched = codTouched
        self.codAmountTwd = codAmountTwd
    }
}

/// 创建调货申请请求输入。
public struct ShipmentStorageClaimRequestInput: Sendable, Equatable {
    /// 目标销售订单标识（仅本人负责的待采购订单）。
    public let salesOrderID: String
    /// 产品行映射（覆盖全部库存分配行）。
    public let lines: [ShipmentStorageClaimLineInput]
    /// 装柜明细收件人/代收信息（每条装柜明细都必须携带；空数组表示无装柜明细）。
    public let containerChanges: [ShipmentStorageClaimContainerChangeInput]
    /// 本次申请幂等标识（小写 UUID v4）。
    public let requestKey: String

    public init(
        salesOrderID: String,
        lines: [ShipmentStorageClaimLineInput],
        containerChanges: [ShipmentStorageClaimContainerChangeInput],
        requestKey: String
    ) {
        self.salesOrderID = salesOrderID
        self.lines = lines
        self.containerChanges = containerChanges
        self.requestKey = requestKey
    }
}

/// 调货申请创建/撤回响应最小确认（服务端返回完整申请 DTO，仅取标识与状态）。
public struct ShipmentStorageClaimRequestAck: Decodable, Sendable, Equatable {
    /// 申请标识。
    public let id: String
    /// 申请状态。
    public let status: String

    public init(id: String, status: String) {
        self.id = id
        self.status = status
    }
}

/// 调货申请创建/撤回显式 JSON 请求构造器。
///
/// 服务端要求 CSRF 头并通过严格字段白名单校验；撤回无业务请求体，但仍发送 `{}`
/// 以携带 JSON Content-Type。
public enum ShipmentStorageClaimWriteRequest {
    /// 构造创建调货申请请求（POST `.../claim-requests`）。
    public static func makeCreate(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        storageRecordID: String,
        input: ShipmentStorageClaimRequestInput
    ) throws -> URLRequest {
        let lines: [[String: Any]] = input.lines.map { line in
            var object: [String: Any] = [
                "purchaseOrderLineId": line.purchaseOrderLineID,
                "salesOrderLineId": line.salesOrderLineID,
                "quantity": line.quantity,
            ]
            if let override = line.productMatchOverride {
                object["productMatchOverride"] = override
            }
            if let note = line.productMatchNote {
                object["productMatchNote"] = note
            }
            return object
        }
        let containerChanges: [[String: Any]] = input.containerChanges.map { change in
            var object: [String: Any] = [
                "loadingItemId": change.loadingItemID,
                "expectedVersion": change.expectedVersion,
                "recipientName": change.recipientName,
                "recipientPhone": change.recipientPhone,
                "recipientAddress": change.recipientAddress,
                "codTouched": change.codTouched,
            ]
            // 未编辑代收时不发送金额；明确编辑为空时显式写 null 代表取消代收。
            if change.codTouched {
                object["codAmountTwd"] = change.codAmountTwd ?? NSNull()
            }
            return object
        }
        let body: [String: Any] = [
            "salesOrderId": input.salesOrderID,
            "lines": lines,
            "containerChanges": containerChanges,
            "requestKey": input.requestKey,
        ]
        return try SalesOrderWriteRequest.make(
            method: "POST",
            path: "api/shipment-storage/\(storageRecordID)/claim-requests",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            body: body
        )
    }

    /// 构造撤回调货申请请求（POST `.../claim-requests/{requestId}/withdraw`，空 JSON 对象）。
    public static func makeWithdraw(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        storageRecordID: String,
        requestID: String
    ) throws -> URLRequest {
        try SalesOrderWriteRequest.make(
            method: "POST",
            path: "api/shipment-storage/\(storageRecordID)/claim-requests/\(requestID)/withdraw",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            body: [:]
        )
    }
}

extension MobileAuthAPIClient {
    /// 创建调货申请（显式 JSON 写请求，严格字段编码并解析错误）。
    public func createShipmentStorageClaimRequest(
        token: String,
        storageRecordID: String,
        input: ShipmentStorageClaimRequestInput
    ) async throws -> ShipmentStorageClaimRequestAck {
        let request = try ShipmentStorageClaimWriteRequest.makeCreate(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            storageRecordID: storageRecordID,
            input: input
        )
        return try await sendSalesOrderWrite(request, as: ShipmentStorageClaimRequestAck.self)
    }

    /// 撤回调货申请（空 JSON 写请求，严格解析错误）。
    public func withdrawShipmentStorageClaimRequest(
        token: String,
        storageRecordID: String,
        requestID: String
    ) async throws -> ShipmentStorageClaimRequestAck {
        let request = try ShipmentStorageClaimWriteRequest.makeWithdraw(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            storageRecordID: storageRecordID,
            requestID: requestID
        )
        return try await sendSalesOrderWrite(request, as: ShipmentStorageClaimRequestAck.self)
    }
}
