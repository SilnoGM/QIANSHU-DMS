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
