import Auth
import Foundation
import Networking
import Testing
@testable import PurchaseOrders

@Suite("PurchaseOrderPaymentService")
struct PurchaseOrderPaymentServiceTests {
    private let tokenStore = PurchaseOrderPaymentTestTokenStore(token: "token-1")

    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        let decoder = JSONDecoder()
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let raw = try container.decode(String.self)
            if let date = formatter.date(from: raw) {
                return date
            }
            let fallback = ISO8601DateFormatter()
            if let date = fallback.date(from: raw) {
                return date
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "invalid date")
        }
        return try decoder.decode(type, from: Data(json.utf8))
    }

    @Test
    func payablesMapItemsAndStatuses() async throws {
        let api = FakePurchaseOrderPayablesAPI()
        api.response = try decode(PurchaseOrderPayableOrderResponse.self, Self.orderJSON)
        let service = PurchaseOrderPaymentService(api: api, tokenStore: tokenStore)
        let order = try await service.payables(orderID: "po-1")
        #expect(api.lastOrderID == "po-1")
        #expect(order.id == "po-1")
        #expect(order.orderNo == "PO/20261229-0001")
        #expect(order.items.count == 3)
        #expect(order.items[0].id == "payable-deposit")
        #expect(order.items[0].paymentType == .deposit)
        #expect(order.items[0].remainingAmount == "80.50")
        #expect(order.items[0].status == .pendingPayment)
        #expect(order.items[1].paymentType == .balance)
        #expect(order.items[1].status == .paid)
        #expect(order.items[2].status == .noPayment)
        #expect(PurchaseOrderPaymentLogic.orderedItems(order.items).map(\.id) == ["payable-deposit", "payable-balance", "payable-none"])
    }

    @Test
    func errorsAreNormalizedAndMissingTokenReported() async throws {
        let api = FakePurchaseOrderPayablesAPI()
        api.error = NetworkError.api(APIErrorResponse(
            statusCode: 403,
            code: "FORBIDDEN",
            message: "无权限",
            fieldErrors: [:],
            requestId: nil
        ))
        let service = PurchaseOrderPaymentService(api: api, tokenStore: tokenStore)
        do {
            _ = try await service.payables(orderID: "po-1")
            Issue.record("应抛出权限错误")
        }
        catch let error as PurchaseOrderError {
            #expect(error.apiError?.statusCode == 403)
            #expect(error.userMessage == "当前账号没有访问采购订单的权限")
        }
        catch {
            Issue.record("错误类型不符：\(error)")
        }

        let missingTokenService = PurchaseOrderPaymentService(
            api: api,
            tokenStore: PurchaseOrderPaymentTestTokenStore(token: nil)
        )
        do {
            _ = try await missingTokenService.payables(orderID: "po-1")
            Issue.record("应抛出缺少 token 错误")
        }
        catch let error as PurchaseOrderError {
            #expect(error == .missingToken)
        }
        catch {
            Issue.record("错误类型不符：\(error)")
        }
    }

    private static let orderJSON = """
    {
      "paymentRecipientProfile": null,
      "id": "po-1",
      "orderNo": "PO/20261229-0001",
      "orderDate": "2026-12-29",
      "purchaseType": "SALES_LINKED",
      "supplierName": "供应商A",
      "salesOrderNo": "SO/1",
      "purchaseTotalAmount": "100.00",
      "currencyCode": "CNY",
      "accountOwnerType": "COMPANY",
      "owner": null,
      "shippingMarks": [],
      "shippingMarkSuffix": "",
      "shippingMarkCount": 0,
      "items": [
        {
          "paymentReceipt": null,
          "id": "payable-deposit",
          "paymentType": "DEPOSIT",
          "dueAmount": "100.00",
          "paidAmount": "19.50",
          "remainingAmount": "80.50",
          "status": "PENDING_PAYMENT",
          "version": 1,
          "paidAt": null,
          "paidBy": null
        },
        {
          "paymentReceipt": null,
          "id": "payable-balance",
          "paymentType": "BALANCE",
          "dueAmount": "200.00",
          "paidAmount": "200.00",
          "remainingAmount": "0.00",
          "status": "PAID",
          "version": 2,
          "paidAt": "2026-12-29T02:03:04Z",
          "paidBy": null
        },
        {
          "paymentReceipt": null,
          "id": "payable-none",
          "paymentType": "BALANCE",
          "dueAmount": "0.00",
          "paidAmount": "0.00",
          "remainingAmount": "0.00",
          "status": "NO_PAYMENT",
          "version": 1,
          "paidAt": null,
          "paidBy": null
        }
      ]
    }
    """
}

private final class PurchaseOrderPaymentTestTokenStore: TokenStoring, @unchecked Sendable {
    let token: String?

    init(token: String?) {
        self.token = token
    }

    func read() throws -> String? { token }
    func save(_ token: String) throws {}
    func delete() throws {}
}

private final class FakePurchaseOrderPayablesAPI: PurchaseOrderPayablesAPI, @unchecked Sendable {
    var response: PurchaseOrderPayableOrderResponse?
    var error: NetworkError?
    private(set) var lastOrderID: String?

    func purchaseOrderPayablesOrder(
        token: String,
        orderID: String
    ) async throws -> PurchaseOrderPayableOrderResponse {
        lastOrderID = orderID
        if let error { throw error }
        return try #require(response)
    }
}
