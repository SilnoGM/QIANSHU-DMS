import Foundation
import HTTPTypes
import Networking
import OpenAPIRuntime
import Testing

@Suite("PurchaseOrdersAPIClient")
struct PurchaseOrdersAPIClientTests {
    private let baseURL = URL(string: "https://test.invalid")!
    private let metadata = ClientMetadata(clientVersion: "0.2.0", contractVersion: "2.2.15")

    @Test
    func listEncodesPendingTaskAndAllOrderStatusWithoutMixing() async throws {
        let body = Data(#"{"items":[],"summariesByCurrency":[],"page":1,"pageSize":20,"total":0}"#.utf8)
        let transport = PurchaseOrderStubTransport(body: body)
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)

        let pending = try await client.listPurchaseOrders(
            token: "token-1",
            view: .pending,
            pendingTask: .awaitingShipment,
            orderStatus: nil,
            keyword: "采购 编号",
            supplierValue: "supplier-a",
            purchaseType: .salesLinked,
            fulfillmentStatus: .preparing,
            paymentStatus: .partiallyPaid,
            orderDateFrom: "2026-12-01",
            orderDateTo: "2026-12-31",
            page: 2,
            pageSize: 50
        )
        #expect(pending.total == 0)
        #expect(transport.lastRequest?.method == .get)
        let pendingPath = transport.lastRequest?.path ?? ""
        #expect(pendingPath.contains("/api/purchase-orders"))
        #expect(pendingPath.contains("view=pending"))
        #expect(pendingPath.contains("pendingTask=AWAITING_SHIPMENT"))
        #expect(!pendingPath.contains("orderStatus="))
        #expect(pendingPath.contains("supplierValue=supplier-a"))
        #expect(pendingPath.contains("purchaseType=SALES_LINKED"))
        #expect(pendingPath.contains("fulfillmentStatus=PREPARING"))
        #expect(pendingPath.contains("paymentStatus=PARTIALLY_PAID"))
        #expect(pendingPath.contains("page=2"))
        #expect(pendingPath.contains("pageSize=50"))
        #expect(pendingPath.contains("keyword="))
        #expect(transport.lastRequest?.headerFields[.authorization] == "Bearer token-1")

        _ = try await client.listPurchaseOrders(
            token: "token-1",
            view: .all,
            pendingTask: nil,
            orderStatus: .confirmed,
            keyword: nil,
            supplierValue: nil,
            purchaseType: nil,
            fulfillmentStatus: nil,
            paymentStatus: nil,
            orderDateFrom: nil,
            orderDateTo: nil,
            page: 1,
            pageSize: 20
        )
        let allPath = transport.lastRequest?.path ?? ""
        #expect(allPath.contains("view=all"))
        #expect(allPath.contains("orderStatus=CONFIRMED"))
        #expect(!allPath.contains("pendingTask="))
    }

    @Test
    func statusCountsAndDetailUseExpectedPaths() async throws {
        let countsBody = Data(#"{"view":"pending","items":[{"value":"AWAITING_SHIPMENT","count":3}]}"#.utf8)
        let transport = PurchaseOrderStubTransport(body: countsBody)
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)

        let counts = try await client.purchaseOrderStatusCounts(
            token: "token-1",
            view: .pending,
            keyword: "PO",
            supplierValue: "supplier-a",
            purchaseType: .stock,
            fulfillmentStatus: .ordered,
            paymentStatus: .unpaid,
            orderDateFrom: "2026-12-01",
            orderDateTo: nil
        )
        #expect(counts.items.first?.count == 3)
        let countsPath = transport.lastRequest?.path ?? ""
        #expect(countsPath.contains("/api/purchase-orders/status-counts"))
        #expect(countsPath.contains("view=pending"))
        #expect(!countsPath.contains("pendingTask="))
        #expect(!countsPath.contains("orderStatus="))
        #expect(countsPath.contains("supplierValue=supplier-a"))
        #expect(countsPath.contains("purchaseType=STOCK"))

        transport.reset(
            body: Data(#"{"code":"PURCHASE_ORDER_NOT_FOUND","message":"采购单不存在","requestId":"req-1"}"#.utf8),
            status: .notFound
        )
        do {
            _ = try await client.getPurchaseOrder(token: "token-1", id: "po-1")
            Issue.record("应抛出 404 错误")
        }
        catch let error as NetworkError {
            guard case .api(let payload) = error else {
                Issue.record("应为 API 错误：\(error)")
                return
            }
            #expect(payload.statusCode == 404)
            #expect(payload.code == "PURCHASE_ORDER_NOT_FOUND")
            #expect(payload.message == "采购单不存在")
        }
        #expect((transport.lastRequest?.path ?? "").contains("/api/purchase-orders/po-1"))
    }

    @Test
    func previewImageAndDocumentContentReadBinaryBodies() async throws {
        let imageData = Data([0xFF, 0xD8, 0xFF, 0x01])
        let transport = PurchaseOrderStubTransport(
            body: imageData,
            contentType: "image/jpeg"
        )
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)

        let image = try await client.purchaseOrderProductPreviewImageData(
            token: "token-1",
            orderID: "po-1",
            lineID: "line-1",
            productMediaID: "media-1"
        )
        #expect(image == imageData)
        let imagePath = transport.lastRequest?.path ?? ""
        #expect(imagePath.contains("/api/purchase-orders/po-1/lines/line-1/main-image/media-1/content"))
        #expect(imagePath.contains("variant=thumb"))

        let pdfData = Data("%PDF-1.7".utf8)
        transport.reset(body: pdfData, contentType: "application/pdf")
        let document = try await client.purchaseOrderDocumentData(
            token: "token-1",
            orderID: "po-1",
            documentID: "doc-1"
        )
        #expect(document == pdfData)
        #expect((transport.lastRequest?.path ?? "").contains("/api/purchase-orders/po-1/documents/doc-1/content"))
    }
}

private final class PurchaseOrderStubTransport: ClientTransport, @unchecked Sendable {
    private(set) var body: Data
    private(set) var contentType: String
    private(set) var status: HTTPResponse.Status
    private(set) var lastRequest: HTTPRequest?

    init(body: Data, contentType: String = "application/json; charset=utf-8", status: HTTPResponse.Status = .ok) {
        self.body = body
        self.contentType = contentType
        self.status = status
    }

    func reset(body: Data, contentType: String = "application/json; charset=utf-8", status: HTTPResponse.Status = .ok) {
        self.body = body
        self.contentType = contentType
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
        headers[.contentType] = contentType
        headers[HTTPField.Name("Cache-Control")!] = "private, no-store"
        headers[HTTPField.Name("X-Request-Id")!] = "req_test"
        return (HTTPResponse(status: status, headerFields: headers), HTTPBody(self.body))
    }
}
