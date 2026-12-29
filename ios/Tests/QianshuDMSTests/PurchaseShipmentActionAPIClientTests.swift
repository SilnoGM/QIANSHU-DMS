import Foundation
import HTTPTypes
import Networking
import OpenAPIRuntime
import Testing

@Suite("PurchaseShipmentActionAPIClient")
struct PurchaseShipmentActionAPIClientTests {
    private let baseURL = URL(string: "https://test.invalid")!
    private let metadata = ClientMetadata(clientVersion: "0.2.0", contractVersion: "2.2.15")

    // MARK: - 显式请求构造

    @Test
    func packagingCreateRequestUsesStrictKeysAndIdempotencyHeader() throws {
        let input = PackagingCostCreateRequestInput(
            shipmentID: "part-1",
            packagingType: "WOODEN_FRAME",
            packagingVendor: .chengxin,
            amount: "3680.00",
            packagingImageMediaAssetID: "media-1",
            quotationImageMediaAssetID: "media-2",
            remark: nil,
            paymentRecipients: [
                PackagingCostRecipientInput(
                    paymentMethod: "ALIPAY",
                    recipientName: "不应发送",
                    qrMediaAssetID: "qr-1"
                ),
            ]
        )
        let request = try PurchaseShipmentActionWriteRequest.makePackagingCreate(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            idempotencyKey: "00000000-0000-4000-8000-000000000001",
            input: input
        )
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == "https://test.invalid/api/packaging-cost-requests")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer token-1")
        #expect(request.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == "00000000-0000-4000-8000-000000000001")
        #expect(request.value(forHTTPHeaderField: "X-Client-Version") == "0.2.0")
        #expect(request.value(forHTTPHeaderField: "X-Contract-Version") == "2.2.15")
        let bodyData = try #require(request.httpBody)
        let body = try #require(JSONSerialization.jsonObject(with: bodyData) as? [String: Any])
        #expect(Set(body.keys) == [
            "shipmentId", "packagingType", "packagingVendor", "amount",
            "packagingImageMediaAssetId", "quotationImageMediaAssetId",
        ])
        #expect(body["packagingVendor"] as? String == "CHENGXIN")

        let otherInput = PackagingCostCreateRequestInput(
            shipmentID: "part-1",
            packagingType: "WOODEN_BOX",
            packagingVendor: .other,
            amount: "100.00",
            packagingImageMediaAssetID: "media-1",
            quotationImageMediaAssetID: "media-2",
            remark: "说明",
            paymentRecipients: [
                PackagingCostRecipientInput(
                    paymentMethod: "WECHAT",
                    recipientName: "李四",
                    qrMediaAssetID: "qr-2"
                ),
            ]
        )
        let otherRequest = try PurchaseShipmentActionWriteRequest.makePackagingCreate(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            idempotencyKey: "00000000-0000-4000-8000-000000000002",
            input: otherInput
        )
        let otherBodyData = try #require(otherRequest.httpBody)
        let otherBody = try #require(JSONSerialization.jsonObject(with: otherBodyData) as? [String: Any])
        #expect(otherBody["remark"] as? String == "说明")
        let recipients = try #require(otherBody["paymentRecipients"] as? [[String: Any]])
        #expect(recipients.count == 1)
        #expect(Set(recipients[0].keys) == ["paymentMethod", "recipientName", "qrMediaAssetId"])
        #expect(recipients[0]["paymentMethod"] as? String == "WECHAT")
        #expect(recipients[0]["recipientName"] as? String == "李四")
        #expect(recipients[0]["qrMediaAssetId"] as? String == "qr-2")
    }

    @Test
    func updateAmountRequestUsesPatchWithoutIdempotencyKey() throws {
        let request = try PurchaseShipmentActionWriteRequest.makePackagingUpdateAmount(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            requestID: "req-1",
            input: PackagingCostUpdateAmountInput(amount: "100.50", expectedVersion: 3)
        )
        #expect(request.httpMethod == "PATCH")
        #expect(request.url?.absoluteString == "https://test.invalid/api/packaging-cost-requests/req-1/amount")
        #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == nil)
        #expect(request.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        let bodyData = try #require(request.httpBody)
        let body = try #require(JSONSerialization.jsonObject(with: bodyData) as? [String: Any])
        #expect(Set(body.keys) == ["amount", "expectedVersion"])
        #expect(body["amount"] as? String == "100.50")
        #expect(body["expectedVersion"] as? Int == 3)
    }

    @Test
    func seaExpressDispatchRequestOmitsUnusedFields() throws {
        let slh = try PurchaseShipmentActionWriteRequest.makeSeaExpressDispatch(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            input: SeaExpressDispatchRequestInput(shipmentID: "part-1")
        )
        #expect(slh.httpMethod == "POST")
        #expect(slh.url?.absoluteString == "https://test.invalid/api/sea-express/dispatch")
        #expect(slh.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        let slhBodyData = try #require(slh.httpBody)
        let slhBody = try #require(JSONSerialization.jsonObject(with: slhBodyData) as? [String: Any])
        #expect(Set(slhBody.keys) == ["shipmentId"])

        let youji = try PurchaseShipmentActionWriteRequest.makeSeaExpressDispatch(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            input: SeaExpressDispatchRequestInput(
                shipmentID: "part-1",
                grossWeightKg: "12.5",
                freightAmountCny: "95",
                warehouseReceiptReference: "W1",
                goodsName: "充电器"
            )
        )
        let youjiBodyData = try #require(youji.httpBody)
        let youjiBody = try #require(JSONSerialization.jsonObject(with: youjiBodyData) as? [String: Any])
        #expect(Set(youjiBody.keys) == [
            "shipmentId", "grossWeightKg", "freightAmountCny",
            "warehouseReceiptReference", "goodsName",
        ])
        #expect(youjiBody["grossWeightKg"] as? String == "12.5")
        #expect(youjiBody["goodsName"] as? String == "充电器")
    }

    @Test
    func packagingImageUploadMultipartOrderAndValidation() throws {
        let data = Data([0xFF, 0xD8, 0xFF, 0xD9])
        let request = try PackagingCostImageUploadRequest.make(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            data: data,
            fileName: "a.jpg",
            mimeType: "image/jpeg",
            boundary: "Boundary123"
        )
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == "https://test.invalid/api/packaging-cost-requests/images")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "multipart/form-data; boundary=Boundary123")
        #expect(request.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == nil)
        let bodyString = String(decoding: try #require(request.httpBody), as: UTF8.self)
        let mediaRange = try #require(bodyString.range(of: "name=\"mediaType\""))
        let fileRange = try #require(bodyString.range(of: "name=\"file\""))
        #expect(mediaRange.lowerBound < fileRange.lowerBound)
        #expect(bodyString.contains("IMAGE\r\n"))
        #expect(bodyString.contains("filename=\"a.jpg\""))

        #expect(throws: NetworkError.self) {
            _ = try PackagingCostImageUploadRequest.make(
                baseURL: baseURL,
                metadata: metadata,
                token: "token-1",
                data: data,
                fileName: "a.gif",
                mimeType: "image/gif"
            )
        }
        let oversized = Data(count: 10 * 1024 * 1024 + 1)
        #expect(throws: NetworkError.self) {
            _ = try PackagingCostImageUploadRequest.make(
                baseURL: baseURL,
                metadata: metadata,
                token: "token-1",
                data: oversized,
                fileName: "large.jpg",
                mimeType: "image/jpeg"
            )
        }
    }

    // MARK: - 生成客户端读接口

    @Test
    func contextAndProfileReadExpectedPaths() async throws {
        let transport = ShipmentActionStubTransport(body: Data(Self.contextJSON.utf8))
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)
        let context = try await client.packagingCostShipmentContext(token: "token-1", shipmentID: "part-1")
        #expect(context.shipmentId == "part-1")
        #expect(context.existingRequests.count == 1)
        #expect(context.owner?.value1.name == "张三")
        #expect(context.unavailableReason == nil)
        #expect(transport.lastRequest?.path?.contains("/api/packaging-cost-requests/shipment-context/part-1") == true)
        #expect(transport.lastRequest?.headerFields[.authorization] == "Bearer token-1")

        transport.reset(body: Data(Self.profileJSON.utf8))
        let profile = try await client.packagingPaymentProfile(token: "token-1")
        #expect(profile.vendor.rawValue == "CHENGXIN")
        #expect(profile.accounts.first?.paymentMethod.rawValue == "ALIPAY")
        #expect(profile.accounts.first?.qrMediaAssetId == "media-1")
        #expect(transport.lastRequest?.path?.contains("/api/packaging-payment-profiles/CHENGXIN") == true)

        transport.reset(body: Data(Self.dictionaryJSON.utf8))
        let catalog = try await client.packagingTypeCatalog(token: "token-1", code: "warehouse.packaging_type")
        #expect(catalog.items.first?.value == "WOODEN_FRAME")
        #expect(catalog.items.first?.effectiveEnabled == true)
        #expect(transport.lastRequest?.path?.contains("warehouse.packaging_type") == true)
    }

    @Test
    func recipientImageContentReturnsBinaryAndMapsAPIError() async throws {
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        let transport = ShipmentActionStubTransport(body: png, contentType: "image/png")
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)
        let mediaID = "00000000-0000-4000-8000-000000000001"
        let data = try await client.paymentRecipientImageData(token: "token-1", mediaAssetID: mediaID)
        #expect(data == png)
        #expect(transport.lastRequest?.path?.contains("/api/payment-recipient-images/\(mediaID)/content") == true)
        #expect(transport.lastRequest?.headerFields[.authorization] == "Bearer token-1")

        transport.reset(
            body: Data(#"{"code":"PAYMENT_RECIPIENT_IMAGE_NOT_FOUND","message":"收款码不存在","requestId":"req-1"}"#.utf8),
            status: .notFound,
            contentType: "application/json"
        )
        do {
            _ = try await client.paymentRecipientImageData(
                token: "token-1",
                mediaAssetID: "00000000-0000-4000-8000-000000000099"
            )
            Issue.record("应抛出 404 错误")
        }
        catch let error as NetworkError {
            guard case .api(let payload) = error else {
                Issue.record("应为 API 错误：\(error)")
                return
            }
            #expect(payload.statusCode == 404)
            #expect(payload.code == "PAYMENT_RECIPIENT_IMAGE_NOT_FOUND")
        }
    }

    // MARK: - 夹具

    static let contextJSON = """
    {
      "shipmentId": "part-1",
      "shipmentNo": "SH/1",
      "shippingMarkText": "MK-1",
      "purchaseOrderNo": "PO/1",
      "salesOrderNo": "SO/1",
      "owner": {"id":"u1","name":"张三","avatarUrl":"/avatar"},
      "existingRequests": [{
        "version": 1,
        "id": "req-1",
        "packagingTypeName": "打木架",
        "packagingVendor": "CHENGXIN",
        "amount": "3680.00",
        "currencyCode": "CNY",
        "status": "PENDING_PAYMENT",
        "submittedBy": {"id":"u1","name":"张三","avatarUrl":null},
        "submittedAt": "2026-12-29T02:00:00.000Z",
        "paidBy": null,
        "paidAt": null,
        "remark": "备注"
      }],
      "eligible": true,
      "unavailableReason": null
    }
    """

    static let profileJSON = """
    {
      "vendor": "CHENGXIN",
      "vendorName": "沙井·诚信木箱",
      "version": 2,
      "accounts": [{
        "id": "a1",
        "paymentMethod": "ALIPAY",
        "recipientName": "张三",
        "qrMediaAssetId": "media-1",
        "qrContentUrl": "/api/payment-recipient-images/media-1/content",
        "bankName": null,
        "bankAccount": null,
        "bankBranch": null
      }],
      "updatedAt": null,
      "updatedBy": null
    }
    """

    static let dictionaryJSON = """
    {"code":"warehouse.packaging_type","name":"包装类型","enabled":true,"items":[
      {"value":"WOODEN_FRAME","label":"打木架","tone":"DEFAULT","enabled":true,"effectiveEnabled":true,"sortOrder":1},
      {"value":"WOODEN_BOX","label":"打木箱","tone":"DEFAULT","enabled":false,"effectiveEnabled":false,"sortOrder":2}
    ]}
    """
}

private final class ShipmentActionStubTransport: ClientTransport, @unchecked Sendable {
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
