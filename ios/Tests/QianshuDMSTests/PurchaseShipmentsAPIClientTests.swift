import Foundation
import HTTPTypes
import Networking
import OpenAPIRuntime
import Testing

@Suite("PurchaseShipmentsAPIClient")
struct PurchaseShipmentsAPIClientTests {
    private let baseURL = URL(string: "https://test.invalid")!
    private let metadata = ClientMetadata(clientVersion: "0.2.0", contractVersion: "2.2.15")

    @Test
    func listEncodesViewSortWarehouseAndStorageExclusion() async throws {
        let transport = PurchaseShipmentStubTransport(body: Data(Self.listJSON.utf8))
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)
        let page = try await client.listPurchaseShipments(
            token: "token-1",
            view: .warehouseReceived,
            sort: .warehouseReceivedDesc,
            keyword: "SH/2026",
            destinationWarehouseValue: "WH-1",
            page: 2,
            pageSize: 50
        )
        #expect(page.total == 1)
        #expect(page.items.first?.id == "part-1")
        #expect(transport.lastRequest?.method == .get)
        let path = transport.lastRequest?.path ?? ""
        #expect(path.contains("/api/purchase-order-parts"))
        #expect(path.contains("view=WAREHOUSE_RECEIVED"))
        #expect(path.contains("sort=WAREHOUSE_RECEIVED_DESC"))
        #expect(path.contains("destinationWarehouseValue=WH-1"))
        #expect(path.contains("excludeStoragePool=true"))
        #expect(path.contains("keyword="))
        #expect(path.contains("page=2"))
        #expect(path.contains("pageSize=50"))
        #expect(!path.contains("supplierValue="))
        #expect(!path.contains("orderStatus="))
        #expect(transport.lastRequest?.headerFields[.authorization] == "Bearer token-1")
    }

    @Test
    func statusCountsAndDictionaryUseExpectedPaths() async throws {
        let transport = PurchaseShipmentStubTransport(body: Data(Self.countsJSON.utf8))
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)
        let counts = try await client.purchaseShipmentStatusCounts(token: "token-1", keyword: "MK")
        #expect(counts.items.first { $0.value.rawValue == "WAREHOUSE_RECEIVED" }?.count == 5)
        #expect(counts.warehouseCounts?.first?.value == "WH-1")
        let countsPath = transport.lastRequest?.path ?? ""
        #expect(countsPath.contains("/api/purchase-order-parts/status-counts"))
        #expect(countsPath.contains("excludeStoragePool=true"))
        #expect(countsPath.contains("keyword="))
        #expect(!countsPath.contains("view="))
        #expect(!countsPath.contains("sort="))
        #expect(!countsPath.contains("destinationWarehouseValue="))

        transport.reset(body: Data(Self.dictionaryJSON.utf8))
        let dictionary = try await client.shipmentDictionaryCatalog(token: "token-1", code: "mainland.warehouse")
        #expect(dictionary.items.first?.value == "WH-1")
        #expect(dictionary.items.first?.effectiveEnabled == true)
        let dictPath = transport.lastRequest?.path ?? ""
        #expect(dictPath.contains("/api/dictionaries/mainland.warehouse") || dictPath.contains("/api/dictionary-catalog/mainland.warehouse"))
    }

    @Test
    func detailReadsPayloadAndMapsNotFound() async throws {
        let transport = PurchaseShipmentStubTransport(body: Data(Self.detailJSON.utf8))
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)
        let detail = try await client.purchaseShipmentDetail(token: "token-1", partID: "part-1")
        #expect(detail.id == "part-1")
        #expect(detail.items.count == 1)
        #expect(detail.warehouseMoves.count == 1)
        #expect(detail.hasActivePackagingCost)
        let detailPath = transport.lastRequest?.path ?? ""
        #expect(detailPath.contains("/api/purchase-order-parts/part-1"))

        transport.reset(
            body: Data(#"{"code":"PURCHASE_ORDER_PART_NOT_FOUND","message":"采购货件不存在","requestId":"req-1"}"#.utf8),
            status: .notFound
        )
        do {
            _ = try await client.purchaseShipmentDetail(token: "token-1", partID: "missing")
            Issue.record("应抛出 404 错误")
        }
        catch let error as NetworkError {
            guard case .api(let payload) = error else {
                Issue.record("应为 API 错误：\(error)")
                return
            }
            #expect(payload.statusCode == 404)
            #expect(payload.code == "PURCHASE_ORDER_PART_NOT_FOUND")
        }
    }

    // MARK: - 夹具

    static let listJSON = """
    {
      "items": [\(coreItemJSON)],
      "page": 1,
      "pageSize": 20,
      "total": 1
    }
    """

    static let detailJSON = """
    {
      \(coreFieldsJSON),
      "items": [{
        "purchaseOrderLineId": "line-1",
        "lineNumber": 1,
        "lineType": "CATALOG",
        "productId": "product-1",
        "productNo": "P1",
        "productName": "破碎机",
        "productAttributes": [{"title":"颜色","value":"红"},{"title":"尺寸","value":1}],
        "description": "行备注",
        "quantity": 2,
        "mainImage": {"id":"media-1","contentUrl":"/api/purchase-orders/po-1/lines/line-1/main-image/media-1/content"}
      }],
      "warehouseMoves": [{
        "id": "move-1",
        "sequence": 1,
        "fromWarehouseValue": "WH-0",
        "fromWarehouseLabel": "旧仓",
        "toWarehouseValue": "WH-1",
        "toWarehouseLabel": "顺联航 B5",
        "reason": "仓位调整",
        "occurredAt": "2026-12-29T03:00:00.000Z",
        "actor": {"id":"u1","displayName":"张三","avatarUrl":null}
      }],
      "hasActivePackagingCost": true
    }
    """

    static let countsJSON = """
    {
      "items": [
        {"value":"ALL","count":8},
        {"value":"SHIPPED","count":3},
        {"value":"WAREHOUSE_RECEIVED","count":5}
      ],
      "buyerOptions": [{"id":"u1","displayName":"张三","avatarUrl":null}],
      "warehouseCounts": [
        {"value":"WH-1","items":[{"value":"SHIPPED","count":2},{"value":"WAREHOUSE_RECEIVED","count":4}]}
      ]
    }
    """

    static let dictionaryJSON = """
    {"code":"mainland.warehouse","name":"仓库","enabled":true,"items":[
      {"value":"WH-1","label":"顺联航 B5","tone":"DEFAULT","enabled":true,"effectiveEnabled":true,"sortOrder":1}
    ]}
    """

    private static let coreItemJSON = """
    {
      \(coreFieldsJSON)
    }
    """

    static let coreFieldsJSON = """
      "id":"part-1",
      "shipmentNo":"SH/20261229-0001",
      "partNumber":1,
      "status":"ACTIVE",
      "viewStatus":"WAREHOUSE_RECEIVED",
      "shippingMarkText":"MK-1",
      "createdAt":"2026-12-29T01:00:00.000Z",
      "shippedAt":"2026-12-29T01:01:00.000Z",
      "shippedBy":{"id":"u1","displayName":"张三","avatarUrl":null},
      "shipmentRecordedAt":"2026-12-29T01:02:00.000Z",
      "shipmentRemark":"封装说明",
      "trackingNo":"SF123",
      "destinationWarehouseValue":"WH-1",
      "destinationWarehouse":{"value":"WH-1","label":"顺联航 B5","known":true,"effectiveEnabled":true},
      "warehouseReceivedAt":"2026-12-29T02:00:00.000Z",
      "warehouseReceivedById":"u1",
      "warehouseRecordedAt":"2026-12-29T02:01:00.000Z",
      "warehouseRemark":"已到仓",
      "warehouseReceivedBy":{"id":"u1","displayName":"张三","avatarUrl":null},
      "loadedAt":null,
      "loadedBy":null,
      "loadedRecordedAt":null,
      "deliveredAt":null,
      "deliveredBy":null,
      "deliveredRecordedAt":null,
      "deliveryRemark":null,
      "containerBatch":null,
      "containerLoadingMarks":[],
      "loadGroup":null,
      "storage":null,
      "purchaseOrder":{
        "id":"po-1","version":2,"orderNo":"PO/20261229-0001","orderDate":"2026-12-29",
        "purchaseType":"SALES_LINKED","productMode":"CATALOG","orderStatus":"CONFIRMED",
        "shippingMarkText":"BASE-MK",
        "createdBy":{"id":"u1","displayName":"张三","avatarUrl":null}
      },
      "supplier":{"source":"DICTIONARY","value":"s1","label":"供应商A","tone":"DEFAULT","known":true,"effectiveEnabled":true},
      "salesSource":{"id":"so-1","orderNo":"SO/1","customerName":"陈先生","issuerPrefix":"谢"},
      "lineSummary":{"lineCount":1,"totalQuantity":2,"previews":[{
        "lineId":"line-1","lineNumber":1,"productNo":"P1","productName":"破碎机","quantity":2,
        "mainImage":{"id":"media-1","contentUrl":"/api/purchase-orders/po-1/lines/line-1/main-image/media-1/content"}
      }]}
    """
}

private final class PurchaseShipmentStubTransport: ClientTransport, @unchecked Sendable {
    private(set) var body: Data
    private(set) var status: HTTPResponse.Status
    private(set) var lastRequest: HTTPRequest?

    init(body: Data, status: HTTPResponse.Status = .ok) {
        self.body = body
        self.status = status
    }

    func reset(body: Data, status: HTTPResponse.Status = .ok) {
        self.body = body
        self.status = status
    }

    func send(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String
    ) async throws -> (HTTPResponse, HTTPBody?) {
        lastRequest = request
        if let body {
            _ = try? await Data(collecting: body, upTo: 1_024 * 1_024)
        }
        var headers = HTTPFields()
        headers[.contentType] = "application/json; charset=utf-8"
        headers[HTTPField.Name("Cache-Control")!] = "private, no-store"
        headers[HTTPField.Name("X-Request-Id")!] = "req_test"
        return (HTTPResponse(status: status, headerFields: headers), HTTPBody(self.body))
    }
}
