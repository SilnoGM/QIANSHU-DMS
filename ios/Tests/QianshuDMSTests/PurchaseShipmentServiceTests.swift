import Auth
import Foundation
import Networking
import Testing
@testable import PurchaseShipments

@Suite("PurchaseShipmentService")
struct PurchaseShipmentServiceTests {
    private let tokenStore = PurchaseShipmentTestTokenStore(token: "token-1")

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
            let plain = ISO8601DateFormatter()
            if let date = plain.date(from: raw) {
                return date
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "invalid date")
        }
        return try decoder.decode(type, from: Data(json.utf8))
    }

    @Test
    func listMapsQueryAndResponse() async throws {
        let api = FakePurchaseShipmentsAPI()
        api.page = try decode(PurchaseShipmentPageResponse.self, PurchaseShipmentsAPIClientTests.listJSON)
        let service = PurchaseShipmentService(api: api, tokenStore: tokenStore)
        let query = ShipmentListQuery(
            view: .warehouseReceived,
            keyword: " SH/2026 ",
            destinationWarehouseValue: "WH-1",
            page: 2,
            pageSize: 50
        )
        let page = try await service.list(query: query)
        #expect(api.lastList?.token == "token-1")
        #expect(api.lastList?.view == .warehouseReceived)
        #expect(api.lastList?.sort == .warehouseReceivedDesc)
        #expect(api.lastList?.keyword == "SH/2026")
        #expect(api.lastList?.destinationWarehouseValue == "WH-1")
        #expect(api.lastList?.page == 2)
        #expect(api.lastList?.pageSize == 50)
        #expect(page.total == 1)
        let item = try #require(page.items.first)
        #expect(item.id == "part-1")
        #expect(item.shipmentNo == "SH/20261229-0001")
        #expect(item.partNumber == 1)
        #expect(item.viewStatus == .warehouseReceived)
        #expect(item.shippingMarkText == "MK-1")
        #expect(item.shippedBy?.displayName == "张三")
        #expect(item.shipmentRemark == "封装说明")
        #expect(item.trackingNo == "SF123")
        #expect(item.destinationWarehouseValue == "WH-1")
        #expect(item.destinationWarehouse?.label == "顺联航 B5")
        #expect(item.destinationWarehouse?.known == true)
        #expect(item.warehouseReceivedBy?.name == "张三")
        #expect(item.purchaseOrder.id == "po-1")
        #expect(item.purchaseOrder.orderNo == "PO/20261229-0001")
        #expect(item.purchaseOrder.orderDate == "2026-12-29")
        #expect(item.purchaseOrder.purchaseType == .salesLinked)
        #expect(item.purchaseOrder.productMode == .catalog)
        #expect(item.purchaseOrder.shippingMarkText == "BASE-MK")
        #expect(item.purchaseOrder.createdBy.displayName == "张三")
        #expect(item.supplier.label == "供应商A")
        #expect(item.salesSource?.id == "so-1")
        #expect(item.salesSource?.orderNo == "SO/1")
        #expect(item.salesSource?.customerName == "陈先生")
        #expect(item.salesSource?.issuerPrefix == "谢")
        #expect(item.lineSummary.summaryText == "1 项产品 · 共 2 件")
        #expect(item.lineSummary.previews.first?.mainImage?.mediaID == "media-1")
    }

    @Test
    func statusCountsAndWarehouseCountsMap() async throws {
        let api = FakePurchaseShipmentsAPI()
        api.counts = try decode(
            PurchaseShipmentStatusCountsResponse.self,
            PurchaseShipmentsAPIClientTests.countsJSON
        )
        let service = PurchaseShipmentService(api: api, tokenStore: tokenStore)
        let counts = try await service.statusCounts(keyword: "MK")
        #expect(api.lastCountsKeyword == "MK")
        #expect(counts.count(for: .shipped) == 3)
        #expect(counts.count(for: .warehouseReceived) == 5)
        #expect(counts.warehouseCount(for: "WH-1", view: .shipped) == 2)
        #expect(counts.warehouseCount(for: "WH-1", view: .warehouseReceived) == 4)
        #expect(counts.warehouseCount(for: "WH-2", view: .warehouseReceived) == nil)
    }

    @Test
    func detailMapsItemsMovesAndActors() async throws {
        let api = FakePurchaseShipmentsAPI()
        api.detail = try decode(
            PurchaseShipmentDetailResponse.self,
            PurchaseShipmentsAPIClientTests.detailJSON
        )
        let service = PurchaseShipmentService(api: api, tokenStore: tokenStore)
        let detail = try await service.detail(id: "part-1")
        #expect(api.lastDetailID == "part-1")
        #expect(detail.id == "part-1")
        #expect(detail.hasActivePackagingCost)
        #expect(detail.hasShipmentInformation)
        #expect(detail.loadedAt == nil)
        #expect(detail.deliveredAt == nil)
        let item = try #require(detail.items.first)
        #expect(item.purchaseOrderLineID == "line-1")
        #expect(item.lineType == .catalog)
        #expect(item.productNo == "P1")
        #expect(item.productName == "破碎机")
        #expect(item.quantity == 2)
        #expect(item.description == "行备注")
        #expect(item.attributes.map(\.title) == ["颜色", "尺寸"])
        #expect(item.attributes.map(\.value) == ["红", "1"])
        #expect(item.mainImage?.mediaID == "media-1")
        let move = try #require(detail.warehouseMoves.first)
        #expect(move.fromWarehouseLabel == "旧仓")
        #expect(move.toWarehouseLabel == "顺联航 B5")
        #expect(move.reason == "仓位调整")
        #expect(move.actor.displayName == "张三")
    }

    @Test
    func warehouseDictionaryMapsEnabledState() async throws {
        let api = FakePurchaseShipmentsAPI()
        api.dictionary = try decode(
            DictionaryCatalogResponse.self,
            PurchaseShipmentsAPIClientTests.dictionaryJSON
        )
        let service = PurchaseShipmentService(api: api, tokenStore: tokenStore)
        let items = try await service.warehouseDictionary()
        #expect(api.lastDictionaryCode == "mainland.warehouse")
        #expect(items.count == 1)
        #expect(items.first?.value == "WH-1")
        #expect(items.first?.label == "顺联航 B5")
        #expect(items.first?.isEnabled == true)
    }

    @Test
    func errorsAreNormalizedAndMissingTokenReported() async throws {
        let api = FakePurchaseShipmentsAPI()
        api.detailError = NetworkError.api(APIErrorResponse(
            statusCode: 404,
            code: "PURCHASE_ORDER_PART_NOT_FOUND",
            message: "采购货件不存在",
            fieldErrors: [:],
            requestId: nil
        ))
        let service = PurchaseShipmentService(api: api, tokenStore: tokenStore)
        do {
            _ = try await service.detail(id: "part-1")
            Issue.record("应抛出 404 错误")
        }
        catch let error as ShipmentError {
            #expect(error.isNotFound)
            #expect(error.userMessage == "采购货件不存在")
        }
        catch {
            Issue.record("错误类型不符：\(error)")
        }

        api.listError = NetworkError.api(APIErrorResponse(
            statusCode: 401,
            code: "UNAUTHORIZED",
            message: "登录已失效",
            fieldErrors: [:],
            requestId: nil
        ))
        do {
            _ = try await service.list(query: ShipmentListQuery(
                view: .shipped,
                keyword: nil,
                destinationWarehouseValue: nil,
                page: 1
            ))
            Issue.record("应抛出未授权错误")
        }
        catch let error as ShipmentError {
            #expect(error.isUnauthorized)
        }
        catch {
            Issue.record("错误类型不符：\(error)")
        }

        let missingTokenService = PurchaseShipmentService(
            api: api,
            tokenStore: PurchaseShipmentTestTokenStore(token: nil)
        )
        do {
            _ = try await missingTokenService.statusCounts(keyword: nil)
            Issue.record("应抛出缺少 token 错误")
        }
        catch let error as ShipmentError {
            #expect(error == .missingToken)
        }
        catch {
            Issue.record("错误类型不符：\(error)")
        }
    }
}

private final class PurchaseShipmentTestTokenStore: TokenStoring, @unchecked Sendable {
    let token: String?

    init(token: String?) {
        self.token = token
    }

    func read() throws -> String? { token }
    func save(_ token: String) throws {}
    func delete() throws {}
}

private final class FakePurchaseShipmentsAPI: PurchaseShipmentsAPI, @unchecked Sendable {
    var page: PurchaseShipmentPageResponse?
    var counts: PurchaseShipmentStatusCountsResponse?
    var detail: PurchaseShipmentDetailResponse?
    var dictionary: DictionaryCatalogResponse?
    var listError: NetworkError?
    var detailError: NetworkError?

    private(set) var lastList: (
        token: String,
        view: PurchaseShipmentViewValue,
        sort: PurchaseShipmentSortValue,
        keyword: String?,
        destinationWarehouseValue: String?,
        page: Int,
        pageSize: Int
    )?
    private(set) var lastCountsKeyword: String?
    private(set) var lastDetailID: String?
    private(set) var lastDictionaryCode: String?

    func listPurchaseShipments(
        token: String,
        view: PurchaseShipmentViewValue,
        sort: PurchaseShipmentSortValue,
        keyword: String?,
        destinationWarehouseValue: String?,
        page: Int,
        pageSize: Int
    ) async throws -> PurchaseShipmentPageResponse {
        lastList = (token, view, sort, keyword, destinationWarehouseValue, page, pageSize)
        if let listError { throw listError }
        return try #require(self.page)
    }

    func purchaseShipmentStatusCounts(
        token: String,
        keyword: String?
    ) async throws -> PurchaseShipmentStatusCountsResponse {
        lastCountsKeyword = keyword
        return try #require(counts)
    }

    func purchaseShipmentDetail(
        token: String,
        partID: String
    ) async throws -> PurchaseShipmentDetailResponse {
        lastDetailID = partID
        if let detailError { throw detailError }
        return try #require(detail)
    }

    func shipmentDictionaryCatalog(
        token: String,
        code: String
    ) async throws -> DictionaryCatalogResponse {
        lastDictionaryCode = code
        return try #require(dictionary)
    }
}
