import Foundation

/// 采购单工厂发货目标货件目的仓输入。
public struct PurchaseOrderFactoryShipmentDestinationInput: Sendable, Equatable {
    public let partID: String
    public let warehouseValue: String

    public init(partID: String, warehouseValue: String) {
        self.partID = partID
        self.warehouseValue = warehouseValue
    }
}

/// 采购单工厂发货目标货件物流单号输入。
public struct PurchaseOrderFactoryShipmentTrackingInput: Sendable, Equatable {
    public let partID: String
    public let trackingNo: String

    public init(partID: String, trackingNo: String) {
        self.partID = partID
        self.trackingNo = trackingNo
    }
}

/// 采购订单 Phase 2 显式 JSON 写请求构造器（工厂发货、仓库收货、取消采购单）。
///
/// 服务端对采购写接口同样执行严格字段白名单：可选键未填写时省略而不是传 null，
/// 物流单号仅提交非空项；三类写请求均不携带幂等键，靠 `expectedVersion` 或当前状态校验。
public enum PurchaseOrderPhase2WriteRequest {
    /// 构造采购单工厂发货请求（POST `purchase-orders/:id/factory-shipments`）。
    public static func makeFactoryShipment(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        orderID: String,
        expectedVersion: Int,
        partIDs: [String],
        destinationWarehouses: [PurchaseOrderFactoryShipmentDestinationInput],
        trackingNumbers: [PurchaseOrderFactoryShipmentTrackingInput],
        reason: String?
    ) throws -> URLRequest {
        var body: [String: Any] = [
            "expectedVersion": expectedVersion,
            "partIds": partIDs,
            "destinationWarehouses": destinationWarehouses.map { item in
                [
                    "partId": item.partID,
                    "warehouseValue": item.warehouseValue,
                ]
            },
        ]
        if !trackingNumbers.isEmpty {
            body["trackingNumbers"] = trackingNumbers.map { item in
                [
                    "partId": item.partID,
                    "trackingNo": item.trackingNo,
                ]
            }
        }
        if let reason {
            body["reason"] = reason
        }
        return try SalesOrderWriteRequest.make(
            method: "POST",
            path: "api/purchase-orders/\(orderID)/factory-shipments",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            body: body
        )
    }

    /// 构造采购单仓库收货请求（POST `purchase-orders/:id/warehouse-receipts`）。
    public static func makeWarehouseReceipt(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        orderID: String,
        expectedVersion: Int,
        partIDs: [String],
        receivedAt: Date?,
        remark: String?
    ) throws -> URLRequest {
        var body: [String: Any] = [
            "expectedVersion": expectedVersion,
            "partIds": partIDs,
        ]
        if let receivedAt {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            body["receivedAt"] = formatter.string(from: receivedAt)
        }
        if let remark {
            body["remark"] = remark
        }
        return try SalesOrderWriteRequest.make(
            method: "POST",
            path: "api/purchase-orders/\(orderID)/warehouse-receipts",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            body: body
        )
    }

    /// 构造取消采购单请求（PATCH `purchase-orders/:id/order-status`，仅 CANCELLED）。
    public static func makeCancel(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        orderID: String,
        reason: String
    ) throws -> URLRequest {
        let body: [String: Any] = [
            "toStatus": "CANCELLED",
            "reason": reason,
        ]
        return try SalesOrderWriteRequest.make(
            method: "PATCH",
            path: "api/purchase-orders/\(orderID)/order-status",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            body: body
        )
    }
}

/// 采购订单 Phase 3A 显式 JSON 写请求构造器（审核、驳回、审核图片草稿与唛头准备）。
///
/// 四个接口与 Phase 2 相同，由服务端按严格字段白名单解析，未填写的可选键必须省略；
/// 请求均无幂等键，图片生成与审核结果可能改变订单版本，失败后必须重读详情确认。
public enum PurchaseOrderReviewWriteRequest {
    /// 构造准备审核发运唛头请求（POST `purchase-orders/:id/prepare-review-shipping-marks`）。
    public static func makePrepareShippingMarks(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        orderID: String,
        expectedVersion: Int
    ) throws -> URLRequest {
        let body: [String: Any] = ["expectedVersion": expectedVersion]
        return try SalesOrderWriteRequest.make(
            method: "POST",
            path: "api/purchase-orders/\(orderID)/prepare-review-shipping-marks",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            body: body
        )
    }

    /// 构造生成/重新生成采购单审核图片草稿请求（POST `purchase-orders/:id/order-image-drafts`）。
    ///
    /// Web 端每次都会显式提交 `regenerate`（首次为 false、重新生成为 true），这里保持一致。
    public static func makeGenerateImageDraft(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        orderID: String,
        expectedVersion: Int,
        regenerate: Bool
    ) throws -> URLRequest {
        let body: [String: Any] = [
            "expectedVersion": expectedVersion,
            "regenerate": regenerate,
        ]
        return try SalesOrderWriteRequest.make(
            method: "POST",
            path: "api/purchase-orders/\(orderID)/order-image-drafts",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            body: body
        )
    }

    /// 构造审核通过采购单请求（POST `purchase-orders/:id/review`）。
    ///
    /// 可选原因未填写时省略，不传 null；图片草稿必须与当前订单版本一致。
    public static func makeReview(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        orderID: String,
        expectedVersion: Int,
        imageDraftID: String,
        reason: String?
    ) throws -> URLRequest {
        var body: [String: Any] = [
            "expectedVersion": expectedVersion,
            "imageDraftId": imageDraftID,
        ]
        if let reason {
            body["reason"] = reason
        }
        return try SalesOrderWriteRequest.make(
            method: "POST",
            path: "api/purchase-orders/\(orderID)/review",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            body: body
        )
    }

    /// 构造驳回采购单请求（POST `purchase-orders/:id/reject`）；原因必填。
    public static func makeReject(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        orderID: String,
        expectedVersion: Int,
        reason: String
    ) throws -> URLRequest {
        let body: [String: Any] = [
            "expectedVersion": expectedVersion,
            "reason": reason,
        ]
        return try SalesOrderWriteRequest.make(
            method: "POST",
            path: "api/purchase-orders/\(orderID)/reject",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            body: body
        )
    }
}

/// 采购金额修订单行价格输入。
public struct PurchaseOrderAmountRevisionLineRequest: Sendable, Equatable {
    public let lineID: String
    public let actualUnitPriceAmount: String

    public init(lineID: String, actualUnitPriceAmount: String) {
        self.lineID = lineID
        self.actualUnitPriceAmount = actualUnitPriceAmount
    }
}

/// 采购订单 Phase 3B 显式 JSON 写请求构造器（自动审核设置、金额修订）。
///
/// 自动审核设置为全量替换 PUT（只含 enabled/expectedVersion）；金额修订必须提交全部
/// 采购行与规范化后的两位小数金额。两类请求均携带 CSRF、不带幂等键，靠版本号乐观锁。
public enum PurchaseOrderPhase3BWriteRequest {
    /// 构造更新自动审核设置请求（PUT `purchase-orders/auto-review-setting`）。
    public static func makeUpdateAutoReviewSetting(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        enabled: Bool,
        expectedVersion: Int
    ) throws -> URLRequest {
        let body: [String: Any] = [
            "enabled": enabled,
            "expectedVersion": expectedVersion,
        ]
        return try SalesOrderWriteRequest.make(
            method: "PUT",
            path: "api/purchase-orders/auto-review-setting",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            body: body
        )
    }

    /// 构造采购金额修订请求（POST `purchase-orders/:id/amount-revisions`）。
    public static func makeReviseAmount(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        orderID: String,
        expectedVersion: Int,
        depositDueAmount: String,
        lines: [PurchaseOrderAmountRevisionLineRequest],
        reason: String
    ) throws -> URLRequest {
        let body: [String: Any] = [
            "expectedVersion": expectedVersion,
            "reason": reason,
            "depositDueAmount": depositDueAmount,
            "lines": lines.map { line in
                [
                    "lineId": line.lineID,
                    "actualUnitPriceAmount": line.actualUnitPriceAmount,
                ]
            },
        ]
        return try SalesOrderWriteRequest.make(
            method: "POST",
            path: "api/purchase-orders/\(orderID)/amount-revisions",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            body: body
        )
    }
}
