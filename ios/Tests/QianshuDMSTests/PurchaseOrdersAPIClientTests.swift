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

    @Test
    func reviewListContextDraftAndContentUseExpectedQueriesAndPaths() async throws {
        let emptyPage = Data(#"{"items":[],"summariesByCurrency":[],"page":2,"pageSize":50,"total":0}"#.utf8)
        let transport = PurchaseOrderStubTransport(body: emptyPage)
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)

        _ = try await client.listPurchaseOrdersForReview(
            token: "token-1",
            reviewView: .pendingReview,
            keyword: "PO/2026",
            page: 2,
            pageSize: 50
        )
        #expect(transport.lastRequest?.method == .get)
        let listPath = transport.lastRequest?.path ?? ""
        #expect(listPath.contains("/api/purchase-orders"))
        #expect(listPath.contains("view=all"))
        #expect(listPath.contains("reviewView=PENDING_REVIEW"))
        #expect(listPath.contains("keyword="))
        #expect(listPath.contains("page=2"))
        #expect(listPath.contains("pageSize=50"))
        #expect(!listPath.contains("pendingTask="))
        #expect(!listPath.contains("orderStatus="))
        #expect(!listPath.contains("supplierValue="))

        transport.reset(body: Data(#"{"available":false,"message":"采购单有待处理付款"}"#.utf8))
        let context = try await client.purchaseOrderReviewContext(token: "token-1", orderID: "po-1")
        #expect(context.available == false)
        #expect(context.message == "采购单有待处理付款")
        #expect((transport.lastRequest?.path ?? "").contains("/api/purchase-orders/po-1/review-context"))

        let draftJSON = """
        {
          "draft": {
            "id": "draft-1",
            "purchaseOrderId": "po-1",
            "orderVersion": 4,
            "templateVersion": "v1",
            "generatedAt": "2026-12-29T01:02:03.000Z",
            "generatedBy": {"id": "u1", "displayName": "张三"},
            "contentUrl": "/api/purchase-orders/po-1/order-image-drafts/draft-1/content",
            "isCurrent": true
          }
        }
        """
        transport.reset(body: Data(draftJSON.utf8))
        let envelope = try await client.purchaseOrderImageDraft(token: "token-1", orderID: "po-1")
        #expect(envelope.draft?.value1.id == "draft-1")
        #expect(envelope.draft?.value1.orderVersion == 4)
        #expect(envelope.draft?.value1.generatedBy.displayName == "张三")
        #expect((transport.lastRequest?.path ?? "").contains("/api/purchase-orders/po-1/order-image-draft"))

        let pngData = Data([0x89, 0x50, 0x4E, 0x47])
        transport.reset(body: pngData, contentType: "image/png")
        let content = try await client.purchaseOrderImageDraftContent(
            token: "token-1",
            orderID: "po-1",
            draftID: "draft-1"
        )
        #expect(content == pngData)
        #expect((transport.lastRequest?.path ?? "").contains("/api/purchase-orders/po-1/order-image-drafts/draft-1/content"))
    }

    @Test
    func autoReviewSettingReadUsesExpectedPath() async throws {
        let settingJSON = """
        {
          "enabled": true,
          "version": 3,
          "updatedAt": "2026-12-29T02:03:04.000Z",
          "updatedBy": {"id": "u1", "displayName": "张三", "avatarUrl": "/avatar/u1"},
          "lastScanAt": "2026-12-29T02:04:05.000Z",
          "pendingJobCount": 2,
          "failedJobCount": 1
        }
        """
        let transport = PurchaseOrderStubTransport(body: Data(settingJSON.utf8))
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)
        let setting = try await client.purchaseOrderAutoReviewSetting(token: "token-1")
        #expect(setting.enabled)
        #expect(setting.version == 3)
        #expect(setting.updatedBy?.value1.displayName == "张三")
        #expect(setting.lastScanAt != nil)
        #expect(setting.pendingJobCount == 2)
        #expect(setting.failedJobCount == 1)
        #expect(transport.lastRequest?.method == .get)
        #expect((transport.lastRequest?.path ?? "").contains("/api/purchase-orders/auto-review-setting"))
    }

    @Test
    func payableOrderDetailUsesExpectedPathAndDecodesItems() async throws {
        let json = """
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
              "dueAmount": "30.00",
              "paidAmount": "0.00",
              "remainingAmount": "30.00",
              "status": "PENDING_PAYMENT",
              "version": 1,
              "paidAt": null,
              "paidBy": null
            }
          ]
        }
        """
        let transport = PurchaseOrderStubTransport(body: Data(json.utf8))
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)
        let response = try await client.purchaseOrderPayablesOrder(token: "token-1", orderID: "po-1")
        #expect(response.id == "po-1")
        #expect(response.items.count == 1)
        #expect(response.items.first?.paymentType.rawValue == "DEPOSIT")
        #expect(response.items.first?.remainingAmount == "30.00")
        #expect(response.items.first?.status.rawValue == "PENDING_PAYMENT")
        #expect(transport.lastRequest?.method == .get)
        #expect((transport.lastRequest?.path ?? "").contains("/api/purchase-order-payables/orders/po-1"))
        #expect(transport.lastRequest?.headerFields[.authorization] == "Bearer token-1")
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
