import Auth
import Foundation
import Networking
import Testing
@testable import PurchaseShipments

@Suite("PackagingPaymentService")
struct PackagingPaymentServiceTests {
    private let tokenStore = ShipmentActionTestTokenStore(token: "token-1")

    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        let decoder = JSONDecoder()
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let raw = try container.decode(String.self)
            if let date = fractional.date(from: raw) {
                return date
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "invalid date")
        }
        return try decoder.decode(type, from: Data(json.utf8))
    }

    @Test
    func listMapsQueryItemsAndCounts() async throws {
        let api = FakePackagingPaymentsAPI()
        api.listResult = try decode(
            PackagingCostListResponse.self,
            PackagingPaymentAPIClientTests.pageJSON
        )
        let service = PackagingPaymentService(api: api, tokenStore: tokenStore)
        let page = try await service.list(query: PackagingPaymentQuery(
            page: 2,
            pageSize: 20,
            status: .pendingPayment,
            keyword: "  SH/1  "
        ))
        #expect(api.lastList?.token == "token-1")
        #expect(api.lastList?.page == 2)
        #expect(api.lastList?.pageSize == 20)
        #expect(api.lastList?.status == .pendingPayment)
        #expect(api.lastList?.keyword == "SH/1")
        #expect(page.page == 2)
        #expect(page.pageSize == 20)
        #expect(page.total == 2)
        #expect(page.statusCounts.pendingPayment == 1)
        #expect(page.statusCounts.paid == 1)
        #expect(page.statusCounts.cancelled == 0)
        #expect(page.items.count == 2)

        let first = page.items[0]
        #expect(first.id == "req-1")
        #expect(first.shipmentID == "part-1")
        #expect(first.shipmentNo == "SH/1")
        #expect(first.shippingMarkText == "MK-1")
        #expect(first.purchaseOrderNo == "PO/1")
        #expect(first.salesOrderNo == "SO/1")
        #expect(first.owner.name == "张三")
        #expect(first.owner.avatarURL == "")
        #expect(first.packagingTypeName == "打木架")
        #expect(first.packagingVendor == .chengxin)
        #expect(first.amount == "45.00")
        #expect(first.currencyCode == "CNY")
        #expect(first.remark == nil)
        #expect(first.status == .pendingPayment)
        #expect(first.submittedBy.name == "李四")
        #expect(first.paidBy == nil)
        #expect(first.paidAt == nil)
        #expect(first.version == 1)
        #expect(first.packagingImage.mediaAssetID == "media-1")
        #expect(first.packagingImage.mimeType == "image/png")
        #expect(first.packagingImage.originalFilename == "a.png")
        #expect(first.quotationImage.mediaAssetID == "media-2")
        #expect(first.paymentReceipt == nil)

        let second = page.items[1]
        #expect(second.status == .paid)
        #expect(second.packagingVendor == .other)
        #expect(second.remark == "备注")
        #expect(second.paidBy?.name == "王五")
        #expect(second.paidAt != nil)
        #expect(second.version == 2)
        #expect(second.paymentReceipt?.voucher?.mediaAssetID == "voucher-1")
        #expect(second.paymentReceipt?.voucher?.mimeType == "image/jpeg")
        #expect(second.paymentReceipt?.remark == "已付")

        _ = try await service.list(query: PackagingPaymentQuery(
            page: 1,
            pageSize: 20,
            status: .all,
            keyword: "   "
        ))
        #expect(api.lastList?.status == nil)
        #expect(api.lastList?.keyword == nil)

        _ = try await service.list(query: PackagingPaymentQuery(
            page: 1,
            pageSize: 20,
            status: .paid,
            keyword: nil
        ))
        #expect(api.lastList?.status == .paid)
        #expect(api.lastList?.keyword == nil)
    }

    @Test
    func imageDataMapsKindAndNormalizesErrors() async throws {
        let api = FakePackagingPaymentsAPI()
        api.imageResult = Data([1, 2, 3])
        let service = PackagingPaymentService(api: api, tokenStore: tokenStore)
        let data = try await service.requestImageData(requestID: "req-1", kind: .payment)
        #expect(data == Data([1, 2, 3]))
        #expect(api.lastImage?.token == "token-1")
        #expect(api.lastImage?.requestID == "req-1")
        #expect(api.lastImage?.kind == .payment)

        for kind in PackagingProofKind.allCases {
            api.imageResult = Data([0])
            _ = try await service.requestImageData(requestID: "req-1", kind: kind)
            let expected: PackagingPaymentImageKindValue = switch kind {
            case .packaging: .packaging
            case .quotation: .quotation
            case .payment: .payment
            }
            #expect(api.lastImage?.kind == expected)
        }

        api.listError = .transport
        do {
            _ = try await service.list(query: PackagingPaymentQuery(
                page: 1,
                pageSize: 20,
                status: .all,
                keyword: nil
            ))
            Issue.record("应抛出传输错误")
        }
        catch let error as ShipmentError {
            #expect(error.isOutcomeUnknown)
        }

        api.imageError = .api(APIErrorResponse(
            statusCode: 401,
            code: "UNAUTHORIZED",
            message: "登录已失效",
            fieldErrors: [:],
            requestId: nil
        ))
        do {
            _ = try await service.requestImageData(requestID: "req-1", kind: .packaging)
            Issue.record("应抛出 401")
        }
        catch let error as ShipmentError {
            #expect(error.isUnauthorized)
        }

        let missing = PackagingPaymentService(
            api: api,
            tokenStore: ShipmentActionTestTokenStore(token: nil)
        )
        do {
            _ = try await missing.requestImageData(requestID: "req-1", kind: .quotation)
            Issue.record("应抛出缺少 token")
        }
        catch let error as ShipmentError {
            #expect(error == .missingToken)
        }
    }
}
