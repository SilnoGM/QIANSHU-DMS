import Auth
import Foundation
import Networking

/// 采购审核服务协议：审核工作台列表/计数、审核上下文、图片草稿、审核通过与驳回。
///
/// 与 Phase 1/2 的 `PurchaseOrdersServing` 分开，避免既有列表/写操作测试替身被迫扩展。
public protocol PurchaseOrdersReviewServing: Sendable {
    /// 分页查询审核工作台列表。
    func list(query: PurchaseOrderReviewListQuery) async throws -> PurchaseOrderPage
    /// 读取采购单最新详情（用于审核前重读与失败后刷新）。
    func detail(orderID: String) async throws -> PurchaseOrderDetail
    /// 查询四个审核页签派生计数（仅受关键字影响）。
    func counts(keyword: String?) async throws -> PurchaseOrderReviewCounts
    /// 查询审核上下文可用性。
    func context(orderID: String) async throws -> PurchaseOrderReviewContext
    /// 读取当前审核图片草稿元数据（无草稿返回 nil）。
    func imageDraft(orderID: String) async throws -> PurchaseOrderImageDraft?
    /// 读取审核图片草稿 PNG 内容。
    func imageDraftData(orderID: String, draftID: String) async throws -> Data
    /// 准备审核发运唛头并返回更新后的详情（可能推进订单版本）。
    func prepareShippingMarks(orderID: String, expectedVersion: Int) async throws -> PurchaseOrderDetail
    /// 生成或重新生成审核图片草稿。
    func generateImageDraft(
        orderID: String,
        expectedVersion: Int,
        regenerate: Bool
    ) async throws -> PurchaseOrderImageDraft
    /// 审核通过采购单；返回更新后的完整详情。
    func reviewOrder(
        orderID: String,
        expectedVersion: Int,
        imageDraftID: String,
        reason: String?
    ) async throws -> PurchaseOrderDetail
    /// 驳回采购单；返回更新后的完整详情。
    func rejectOrder(
        orderID: String,
        expectedVersion: Int,
        reason: String
    ) async throws -> PurchaseOrderDetail
}

/// 采购审核服务实现：负责 token 读取、DTO 映射与错误归一化，不持有页面状态。
public struct PurchaseOrderReviewService: PurchaseOrdersReviewServing, Sendable {
    let api: any PurchaseOrdersReviewAPI
    let tokenStore: any TokenStoring

    public init(api: any PurchaseOrdersReviewAPI, tokenStore: any TokenStoring) {
        self.api = api
        self.tokenStore = tokenStore
    }

    public func list(query: PurchaseOrderReviewListQuery) async throws -> PurchaseOrderPage {
        try await perform { token in
            let response = try await api.listPurchaseOrdersForReview(
                token: token,
                reviewView: query.view.networkValue,
                keyword: query.keyword,
                page: query.page,
                pageSize: query.pageSize
            )
            return PurchaseOrderPage(
                items: response.items.map(PurchaseOrderService.mapListItem),
                page: response.page,
                pageSize: response.pageSize,
                total: response.total
            )
        }
    }

    public func detail(orderID: String) async throws -> PurchaseOrderDetail {
        try await perform { token in
            PurchaseOrderService.mapDetail(
                try await api.purchaseOrderReviewDetail(token: token, orderID: orderID)
            )
        }
    }

    public func counts(keyword: String?) async throws -> PurchaseOrderReviewCounts {
        try await perform { token in
            let response = try await api.reviewStatusCounts(token: token, keyword: keyword)
            var raw: [String: Int] = [:]
            for item in response.items {
                raw[item.value.rawValue] = item.count
            }
            let rejected = raw["REJECTED"] ?? 0
            // 驳回单在服务端持久化为 CANCELLED，同时返回 REJECTED 计数；
            // 必须从已取消中扣除，否则「已取消」页签会重复展示驳回单。
            let cancelled = max((raw["CANCELLED"] ?? 0) - rejected, 0)
            let approved = (raw["CONFIRMED"] ?? 0) + (raw["COMPLETED"] ?? 0)
            return PurchaseOrderReviewCounts(counts: [
                .pendingReview: raw["PENDING_REVIEW"] ?? 0,
                .approved: approved,
                .rejected: rejected,
                .cancelled: cancelled,
            ])
        }
    }

    public func context(orderID: String) async throws -> PurchaseOrderReviewContext {
        try await perform { token in
            let dto = try await api.purchaseOrderReviewContext(token: token, orderID: orderID)
            return PurchaseOrderReviewContext(available: dto.available, message: dto.message)
        }
    }

    public func imageDraft(orderID: String) async throws -> PurchaseOrderImageDraft? {
        try await perform { token in
            let response = try await api.purchaseOrderImageDraft(token: token, orderID: orderID)
            return response.draft.map { Self.mapDraft($0.value1) }
        }
    }

    public func imageDraftData(orderID: String, draftID: String) async throws -> Data {
        try await perform { token in
            try await api.purchaseOrderImageDraftContent(
                token: token,
                orderID: orderID,
                draftID: draftID
            )
        }
    }

    public func prepareShippingMarks(
        orderID: String,
        expectedVersion: Int
    ) async throws -> PurchaseOrderDetail {
        try await perform { token in
            let dto = try await api.preparePurchaseOrderReviewShippingMarks(
                token: token,
                orderID: orderID,
                expectedVersion: expectedVersion
            )
            return PurchaseOrderService.mapDetail(dto)
        }
    }

    public func generateImageDraft(
        orderID: String,
        expectedVersion: Int,
        regenerate: Bool
    ) async throws -> PurchaseOrderImageDraft {
        try await perform { token in
            let dto = try await api.generatePurchaseOrderImageDraft(
                token: token,
                orderID: orderID,
                expectedVersion: expectedVersion,
                regenerate: regenerate
            )
            return Self.mapDraft(dto)
        }
    }

    public func reviewOrder(
        orderID: String,
        expectedVersion: Int,
        imageDraftID: String,
        reason: String?
    ) async throws -> PurchaseOrderDetail {
        try await perform { token in
            let dto = try await api.reviewPurchaseOrder(
                token: token,
                orderID: orderID,
                expectedVersion: expectedVersion,
                imageDraftID: imageDraftID,
                reason: reason
            )
            return PurchaseOrderService.mapDetail(dto)
        }
    }

    public func rejectOrder(
        orderID: String,
        expectedVersion: Int,
        reason: String
    ) async throws -> PurchaseOrderDetail {
        try await perform { token in
            let dto = try await api.rejectPurchaseOrder(
                token: token,
                orderID: orderID,
                expectedVersion: expectedVersion,
                reason: reason
            )
            return PurchaseOrderService.mapDetail(dto)
        }
    }

    private static func mapDraft(
        _ dto: PurchaseOrderImageDraftResponse
    ) -> PurchaseOrderImageDraft {
        PurchaseOrderImageDraft(
            id: dto.id,
            purchaseOrderID: dto.purchaseOrderId,
            orderVersion: dto.orderVersion,
            templateVersion: dto.templateVersion,
            generatedAt: dto.generatedAt,
            generatedBy: PurchaseOrderActor(
                id: dto.generatedBy.id,
                name: dto.generatedBy.displayName,
                avatarURL: dto.generatedBy.avatarUrl ?? ""
            ),
            contentURL: dto.contentUrl,
            isCurrent: dto.isCurrent
        )
    }

    private func perform<T>(_ operation: (String) async throws -> T) async throws -> T {
        do {
            guard let token = try tokenStore.read() else {
                throw PurchaseOrderError.missingToken
            }
            return try await operation(token)
        }
        catch is CancellationError {
            throw CancellationError()
        }
        catch let error as PurchaseOrderError {
            throw error
        }
        catch let error as NetworkError {
            throw PurchaseOrderError.network(error)
        }
        catch {
            throw PurchaseOrderError.storage
        }
    }
}
