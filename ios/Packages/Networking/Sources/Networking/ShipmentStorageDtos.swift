import Foundation

/// 货件寄仓列表响应。
public typealias ShipmentStoragePageResponse = Components.Schemas.ShipmentStoragePageDto
/// 货件寄仓状态计数响应。
public typealias ShipmentStorageStatusCountsResponse = Components.Schemas.ShipmentStorageStatusCountsDto
/// 货件寄仓详情响应。
public typealias ShipmentStorageDetailResponse = Components.Schemas.ShipmentStorageDetailDto

/// 货件寄仓状态（与契约 `status` 对齐）。
public enum ShipmentStorageStatusValue: String, Sendable, Equatable, CaseIterable {
    /// 寄仓中。
    case inStorage = "IN_STORAGE"
    /// 已预留（历史状态）。
    case reserved = "RESERVED"
    /// 已调货。
    case claimed = "CLAIMED"
    /// 已作废。
    case voided = "VOIDED"
}

/// 货件寄仓位置范围（与契约 `locationScope` 对齐）。
public enum ShipmentStorageLocationScopeValue: String, Sendable, Equatable, CaseIterable {
    /// 内地仓。
    case mainland = "MAINLAND"
    /// 海外仓。
    case overseas = "OVERSEAS"
}
