import Foundation
import HTTPTypes
import Networking
import OpenAPIRuntime
import Testing

@Suite("PackagingPaymentsAPIClient")
struct PackagingPaymentAPIClientTests {
    private let baseURL = URL(string: "https://test.invalid")!
    private let metadata = ClientMetadata(clientVersion: "0.2.0", contractVersion: "2.2.15")

    @Test
    func listEncodesQueryAndDecodesPage() async throws {
        let transport = PackagingPaymentStubTransport(body: Data(Self.pageJSON.utf8))
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)
        let page = try await client.listPackagingCosts(
            token: "token-1",
            page: 2,
            pageSize: 20,
            status: .pendingPayment,
            keyword: "SH/1"
        )
        #expect(page.total == 2)
        #expect(page.page == 2)
        #expect(page.pageSize == 20)
        #expect(page.statusCounts.pendingPayment == 1)
        #expect(page.statusCounts.paid == 1)
        #expect(page.statusCounts.cancelled == 0)
        #expect(page.items.first?.id == "req-1")
        let path = transport.lastRequest?.path ?? ""
        #expect(path.contains("/api/packaging-cost-requests"))
        #expect(path.contains("page=2"))
        #expect(path.contains("pageSize=20"))
        #expect(path.contains("status=PENDING_PAYMENT"))
        #expect(path.contains("keyword=SH"))
        #expect(transport.lastRequest?.headerFields[.authorization] == "Bearer token-1")

        transport.reset(body: Data(Self.pageJSON.utf8))
        _ = try await client.listPackagingCosts(
            token: "token-1",
            page: 1,
            pageSize: 20,
            status: nil,
            keyword: nil
        )
        let allPath = transport.lastRequest?.path ?? ""
        #expect(allPath.contains("page=1"))
        #expect(allPath.contains("pageSize=20"))
        #expect(!allPath.contains("status="))
        #expect(!allPath.contains("keyword="))
    }

    @Test
    func imageReadsBinaryAndMapsErrors() async throws {
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        let transport = PackagingPaymentStubTransport(body: png, contentType: "image/png")
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)
        let data = try await client.packagingCostImageData(
            token: "token-1",
            requestID: "req-1",
            kind: .packaging
        )
        #expect(data == png)
        let path = transport.lastRequest?.path ?? ""
        #expect(path.contains("/api/packaging-cost-requests/req-1/images/PACKAGING"))
        #expect(transport.lastRequest?.headerFields[.authorization] == "Bearer token-1")

        transport.reset(
            body: Data(#"{"code":"MEDIA_STORAGE_UNAVAILABLE","message":"截图存储暂时不可用","requestId":"req-1"}"#.utf8),
            status: .serviceUnavailable,
            contentType: "application/json"
        )
        do {
            _ = try await client.packagingCostImageData(
                token: "token-1",
                requestID: "req-1",
                kind: .payment
            )
            Issue.record("应抛出 503 错误")
        }
        catch let error as NetworkError {
            guard case .api(let payload) = error else {
                Issue.record("应为 API 错误：\(error)")
                return
            }
            #expect(payload.statusCode == 503)
            #expect(payload.code == "MEDIA_STORAGE_UNAVAILABLE")
        }
        #expect(transport.lastRequest?.path?.contains("/images/PAYMENT") == true)
    }

    static let pageJSON = """
    {
      "items": [
        {
          "paymentRecipientProfile": null,
          "paymentReceipt": null,
          "id": "req-1",
          "shipmentId": "part-1",
          "shipmentNo": "SH/1",
          "shippingMarkText": "MK-1",
          "purchaseOrderId": "po-1",
          "purchaseOrderNo": "PO/1",
          "salesOrderId": "so-1",
          "salesOrderNo": "SO/1",
          "owner": {"id":"u1","name":"张三","avatarUrl":null},
          "packagingType": "WOODEN_FRAME",
          "packagingTypeName": "打木架",
          "packagingVendor": "CHENGXIN",
          "amount": "45.00",
          "currencyCode": "CNY",
          "remark": null,
          "status": "PENDING_PAYMENT",
          "submittedBy": {"id":"u2","name":"李四","avatarUrl":null},
          "submittedAt": "2026-12-29T02:00:00.000Z",
          "paidBy": null,
          "paidAt": null,
          "version": 1,
          "packagingImage": {"mediaAssetId":"media-1","mimeType":"image/png","originalFilename":"a.png"},
          "quotationImage": {"mediaAssetId":"media-2","mimeType":"image/png","originalFilename":"b.png"}
        },
        {
          "paymentRecipientProfile": null,
          "paymentReceipt": {
            "recipient": null,
            "voucher": {"mediaAssetId":"voucher-1","mimeType":"image/jpeg","originalFilename":"pay.jpg"},
            "remark": "已付"
          },
          "id": "req-2",
          "shipmentId": "part-2",
          "shipmentNo": "SH/2",
          "shippingMarkText": "MK-2",
          "purchaseOrderId": "po-2",
          "purchaseOrderNo": "PO/2",
          "salesOrderId": "so-2",
          "salesOrderNo": "SO/2",
          "owner": {"id":"u1","name":"张三","avatarUrl":null},
          "packagingType": "WOODEN_BOX",
          "packagingTypeName": "打木箱",
          "packagingVendor": "OTHER",
          "amount": "100.00",
          "currencyCode": "CNY",
          "remark": "备注",
          "status": "PAID",
          "submittedBy": {"id":"u2","name":"李四","avatarUrl":null},
          "submittedAt": "2026-12-29T02:00:00.000Z",
          "paidBy": {"id":"u3","name":"王五","avatarUrl":null},
          "paidAt": "2026-12-29T03:00:00.000Z",
          "version": 2,
          "packagingImage": {"mediaAssetId":"media-3","mimeType":"image/png","originalFilename":"c.png"},
          "quotationImage": {"mediaAssetId":"media-4","mimeType":"image/png","originalFilename":"d.png"}
        }
      ],
      "total": 2,
      "page": 2,
      "pageSize": 20,
      "statusCounts": {"PENDING_PAYMENT":1,"PAID":1,"CANCELLED":0}
    }
    """
}

private final class PackagingPaymentStubTransport: ClientTransport, @unchecked Sendable {
    private(set) var body: Data
    private(set) var status: HTTPResponse.Status
    private(set) var contentType: String
    private(set) var lastRequest: HTTPRequest?

    init(body: Data, status: HTTPResponse.Status = .ok, contentType: String = "application/json; charset=utf-8") {
        self.body = body
        self.status = status
        self.contentType = contentType
    }

    func reset(body: Data, status: HTTPResponse.Status = .ok, contentType: String = "application/json; charset=utf-8") {
        self.body = body
        self.status = status
        self.contentType = contentType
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
