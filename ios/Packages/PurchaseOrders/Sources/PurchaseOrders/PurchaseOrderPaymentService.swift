import Auth
import Foundation
import Networking

/// 采购付款只读服务协议：仅读取按订单聚合的应付款项，不做付款提交或财务工作台。
public protocol PurchaseOrderPaymentsServing: Sendable {
    /// 读取采购订单的定金/尾款应付明细。
    func payables(orderID: String) async throws -> PurchaseOrderPayableOrder
}

/// 采购付款只读服务实现：token 读取、DTO 映射与错误归一化。
public struct PurchaseOrderPaymentService: PurchaseOrderPaymentsServing, Sendable {
    let api: any PurchaseOrderPayablesAPI
    let tokenStore: any TokenStoring

    public init(api: any PurchaseOrderPayablesAPI, tokenStore: any TokenStoring) {
        self.api = api
        self.tokenStore = tokenStore
    }

    public func payables(orderID: String) async throws -> PurchaseOrderPayableOrder {
        do {
            guard let token = try tokenStore.read() else {
                throw PurchaseOrderError.missingToken
            }
            let dto = try await api.purchaseOrderPayablesOrder(token: token, orderID: orderID)
            return PurchaseOrderPayableOrder(
                id: dto.id,
                orderNo: dto.orderNo,
                items: dto.items.map { item in
                    PurchaseOrderPayable(
                        id: item.id,
                        paymentType: item.paymentType.rawValue == "DEPOSIT" ? .deposit : .balance,
                        dueAmount: item.dueAmount,
                        remainingAmount: item.remainingAmount,
                        status: PurchaseOrderPayableStatus(rawValue: item.status.rawValue) ?? .cancelled
                    )
                }
            )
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
