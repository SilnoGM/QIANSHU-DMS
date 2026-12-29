import Foundation

/// 采购货件只读接口响应类型别名（列表、状态计数与详情）。
public typealias PurchaseShipmentPageResponse = Components.Schemas.PurchaseShipmentPageDto
public typealias PurchaseShipmentStatusCountsResponse = Components.Schemas.PurchaseShipmentStatusCountsDto
public typealias PurchaseShipmentDetailResponse = Components.Schemas.PurchaseShipmentDetailDto

/// 到仓货件页签视图（与契约 `view` 对齐）。
public enum PurchaseShipmentViewValue: String, Sendable, Equatable, CaseIterable {
    case shipped = "SHIPPED"
    case warehouseReceived = "WAREHOUSE_RECEIVED"
}

/// 到仓货件列表固定排序（与契约 `sort` 对齐）。
public enum PurchaseShipmentSortValue: String, Sendable, Equatable, CaseIterable {
    case shippedDesc = "SHIPPED_DESC"
    case warehouseReceivedDesc = "WAREHOUSE_RECEIVED_DESC"
}
