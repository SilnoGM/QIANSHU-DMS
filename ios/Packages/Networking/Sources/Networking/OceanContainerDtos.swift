import Foundation

/// 海运柜次列表响应（含数据范围、柜次概览与总数）。
public typealias OceanContainerPageResponse = Components.Schemas.OperationsOceanContainerPageDto
/// 个人范围装柜明细分页响应。
public typealias OceanContainerLinePageResponse = Components.Schemas.OperationsOceanContainerLinePageDto
/// 全部明细分页响应（每行含 `mine` 归属标识）。
public typealias OceanContainerAllLinePageResponse = Components.Schemas.OperationsOceanContainerAllLinePageDto
/// 个人范围装柜明细详情响应。
public typealias OceanContainerLineResponse = Components.Schemas.OperationsOceanContainerLineDto
/// 全部范围装柜明细详情响应（含 `mine` 归属标识）。
public typealias OceanContainerAllLineResponse = Components.Schemas.OperationsOceanContainerAllLineDto

/// 海运柜次数据范围（与契约 `dataScope` 对齐）。
public enum OceanContainerDataScopeValue: String, Sendable, Equatable, CaseIterable {
    /// 仅本人明细。
    case selfOnly = "SELF"
    /// 全部明细。
    case all = "ALL"
}

/// 海运柜次明细变更/撤销响应（最新个人明细与本次审计记录 ID）。
public typealias OceanContainerChangeResultResponse = Components.Schemas.OperationsOceanContainerChangeResultDto

/// 海运柜次明细变更类型（与契约 `kind` 对齐）。
public enum OceanContainerChangeKindValue: String, Sendable, Equatable {
    /// 修改收件人信息。
    case recipient = "RECIPIENT"
    /// 修改/取消代收款。
    case cod = "COD"
}
