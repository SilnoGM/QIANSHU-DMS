import Auth
import Foundation
import Networking

/// 采购审核 Phase 3B 服务协议：自动托管设置读取/更新与金额修订。
///
/// 与 Phase 3A 审核协议分离，避免既有审核测试替身扩展；批量审核与复制信息复用
/// Phase 3A 的 `PurchaseOrdersReviewServing` 及本地纯逻辑，不增加服务端接口。
public protocol PurchaseOrdersReviewExtrasServing: Sendable {
    /// 读取采购审核自动托管设置。
    func autoReviewSetting() async throws -> PurchaseAutoReviewSetting
    /// 更新自动托管开关（乐观锁 expectedVersion）。
    func updateAutoReviewSetting(enabled: Bool, expectedVersion: Int) async throws -> PurchaseAutoReviewSetting
    /// 修订采购订单金额；返回更新后的完整详情。
    func reviseAmount(
        orderID: String,
        submission: PurchaseOrderAmountRevisionSubmission
    ) async throws -> PurchaseOrderDetail
}

/// 采购审核 Phase 3B 服务实现：token 读取、DTO 映射与错误归一化。
public struct PurchaseOrderReviewExtrasService: PurchaseOrdersReviewExtrasServing, Sendable {
    let api: any PurchaseOrdersReviewExtrasAPI
    let tokenStore: any TokenStoring

    public init(api: any PurchaseOrdersReviewExtrasAPI, tokenStore: any TokenStoring) {
        self.api = api
        self.tokenStore = tokenStore
    }

    public func autoReviewSetting() async throws -> PurchaseAutoReviewSetting {
        try await perform { token in
            Self.mapSetting(try await api.purchaseOrderAutoReviewSetting(token: token))
        }
    }

    public func updateAutoReviewSetting(
        enabled: Bool,
        expectedVersion: Int
    ) async throws -> PurchaseAutoReviewSetting {
        try await perform { token in
            Self.mapSetting(
                try await api.updatePurchaseOrderAutoReviewSetting(
                    token: token,
                    enabled: enabled,
                    expectedVersion: expectedVersion
                )
            )
        }
    }

    public func reviseAmount(
        orderID: String,
        submission: PurchaseOrderAmountRevisionSubmission
    ) async throws -> PurchaseOrderDetail {
        try await perform { token in
            let dto = try await api.revisePurchaseOrderAmount(
                token: token,
                orderID: orderID,
                expectedVersion: submission.expectedVersion,
                depositDueAmount: submission.depositDueAmount,
                lines: submission.lines.map {
                    PurchaseOrderAmountRevisionLineRequest(
                        lineID: $0.lineID,
                        actualUnitPriceAmount: $0.actualUnitPriceAmount
                    )
                },
                reason: submission.reason
            )
            return PurchaseOrderService.mapDetail(dto)
        }
    }

    private static func mapSetting(
        _ dto: PurchaseAutoReviewSettingResponse
    ) -> PurchaseAutoReviewSetting {
        PurchaseAutoReviewSetting(
            enabled: dto.enabled,
            version: dto.version,
            updatedAt: dto.updatedAt,
            updatedBy: dto.updatedBy.map { payload in
                let actor = payload.value1
                return PurchaseOrderActor(
                    id: actor.id,
                    name: actor.displayName,
                    avatarURL: actor.avatarUrl ?? ""
                )
            },
            lastScanAt: dto.lastScanAt,
            pendingJobCount: dto.pendingJobCount,
            failedJobCount: dto.failedJobCount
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
