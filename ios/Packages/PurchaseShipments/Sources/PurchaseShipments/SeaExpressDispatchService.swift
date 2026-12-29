import Auth
import Foundation
import Networking

/// 发海快服务协议。
public protocol SeaExpressDispatchServing: Sendable {
    /// 提交发海快（渠道由货件目的地仓库在服务端判定）。
    func dispatch(_ submission: SeaExpressDispatchSubmission) async throws -> SeaExpressDispatchResult
}

/// 发海快服务实现：token 读取、请求映射与错误归一化。
public struct SeaExpressDispatchService: SeaExpressDispatchServing, Sendable {
    let api: any PurchaseShipmentActionsAPI
    let tokenStore: any TokenStoring

    public init(api: any PurchaseShipmentActionsAPI, tokenStore: any TokenStoring) {
        self.api = api
        self.tokenStore = tokenStore
    }

    public func dispatch(
        _ submission: SeaExpressDispatchSubmission
    ) async throws -> SeaExpressDispatchResult {
        let input = SeaExpressDispatchRequestInput(
            shipmentID: submission.shipmentID,
            grossWeightKg: submission.vendor == .youji ? submission.grossWeightKg : nil,
            freightAmountCny: submission.vendor == .youji ? submission.freightAmountCny : nil,
            warehouseReceiptReference: submission.vendor == .youji
                ? submission.warehouseReceiptReference
                : nil,
            goodsName: submission.vendor == .youji ? submission.goodsName : nil
        )
        do {
            guard let token = try tokenStore.read() else {
                throw ShipmentError.missingToken
            }
            let dto = try await api.dispatchSeaExpress(token: token, input: input)
            return SeaExpressDispatchResult(
                id: dto.id,
                vendor: dto.vendor.rawValue,
                status: dto.status.rawValue,
                shipmentNo: dto.shipmentNo ?? ""
            )
        }
        catch is CancellationError {
            throw CancellationError()
        }
        catch let error as ShipmentError {
            throw error
        }
        catch let error as NetworkError {
            throw ShipmentError.network(error)
        }
        catch {
            throw ShipmentError.storage
        }
    }
}
