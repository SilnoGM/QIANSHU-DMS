import Foundation
import Networking
import Testing

@Suite("PurchaseOrdersReviewClientWrites")
struct PurchaseOrderReviewClientWriteTests {
    private let baseURL = URL(string: "https://test.invalid")!
    private let metadata = ClientMetadata(clientVersion: "0.2.0", contractVersion: "2.2.15")

    private func makeClient() -> MobileAuthAPIClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [PurchaseOrderReviewWriteURLProtocolStub.self]
        let session = URLSession(configuration: configuration)
        return MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, session: session)
    }

    @Test
    func generateImageDraftAcceptsCreatedAndSendsExplicitJSON() async throws {
        let draftJSON = """
        {
          "id": "draft-1",
          "purchaseOrderId": "po-1",
          "orderVersion": 5,
          "templateVersion": "v1",
          "generatedAt": "2026-12-29T01:02:03Z",
          "generatedBy": {"id": "u1", "displayName": "张三"},
          "contentUrl": "/api/purchase-orders/po-1/order-image-drafts/draft-1/content",
          "isCurrent": true
        }
        """
        PurchaseOrderReviewWriteURLProtocolStub.state.reset(
            status: 201,
            body: Data(draftJSON.utf8)
        )
        let client = makeClient()
        let draft = try await client.generatePurchaseOrderImageDraft(
            token: "token-1",
            orderID: "po-1",
            expectedVersion: 5,
            regenerate: true
        )
        #expect(draft.id == "draft-1")
        #expect(draft.orderVersion == 5)
        #expect(draft.generatedBy.displayName == "张三")

        let request = try #require(PurchaseOrderReviewWriteURLProtocolStub.state.lastRequest)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path == "/api/purchase-orders/po-1/order-image-drafts")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer token-1")
        #expect(request.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == nil)
        let body = try #require(PurchaseOrderReviewWriteURLProtocolStub.state.lastBody)
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(Set(json.keys) == ["expectedVersion", "regenerate"])
        #expect((json["expectedVersion"] as? NSNumber)?.intValue == 5)
        #expect(json["regenerate"] as? Bool == true)
    }

    @Test
    func reviewConflictMapsApiErrorAndSendsExpectedBody() async throws {
        PurchaseOrderReviewWriteURLProtocolStub.state.reset(
            status: 409,
            body: Data(#"{"code":"PURCHASE_ORDER_VERSION_CONFLICT","message":"采购单版本已变化","requestId":"req-1"}"#.utf8)
        )
        let client = makeClient()
        do {
            _ = try await client.reviewPurchaseOrder(
                token: "token-1",
                orderID: "po-1",
                expectedVersion: 6,
                imageDraftID: "draft-1",
                reason: "核对无误"
            )
            Issue.record("应抛出 409 错误")
        }
        catch let error as NetworkError {
            guard case .api(let payload) = error else {
                Issue.record("应为 API 错误：\(error)")
                return
            }
            #expect(payload.statusCode == 409)
            #expect(payload.code == "PURCHASE_ORDER_VERSION_CONFLICT")
            #expect(payload.message == "采购单版本已变化")
        }

        let request = try #require(PurchaseOrderReviewWriteURLProtocolStub.state.lastRequest)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path == "/api/purchase-orders/po-1/review")
        #expect(request.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        let body = try #require(PurchaseOrderReviewWriteURLProtocolStub.state.lastBody)
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(Set(json.keys) == ["expectedVersion", "imageDraftId", "reason"])
        #expect((json["expectedVersion"] as? NSNumber)?.intValue == 6)
        #expect(json["imageDraftId"] as? String == "draft-1")
        #expect(json["reason"] as? String == "核对无误")
    }

    @Test
    func autoReviewSettingUpdateSendsPutAndDecodesSetting() async throws {
        let settingJSON = """
        {
          "enabled": true,
          "version": 4,
          "updatedAt": "2026-12-29T02:03:04.000Z",
          "updatedBy": {"id": "u1", "displayName": "张三"},
          "lastScanAt": null,
          "pendingJobCount": 0,
          "failedJobCount": 0
        }
        """
        PurchaseOrderReviewWriteURLProtocolStub.state.reset(
            status: 200,
            body: Data(settingJSON.utf8)
        )
        let client = makeClient()
        let setting = try await client.updatePurchaseOrderAutoReviewSetting(
            token: "token-1",
            enabled: true,
            expectedVersion: 3
        )
        #expect(setting.enabled)
        #expect(setting.version == 4)
        #expect(setting.lastScanAt == nil)

        let request = try #require(PurchaseOrderReviewWriteURLProtocolStub.state.lastRequest)
        #expect(request.httpMethod == "PUT")
        #expect(request.url?.path == "/api/purchase-orders/auto-review-setting")
        #expect(request.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == nil)
        let body = try #require(PurchaseOrderReviewWriteURLProtocolStub.state.lastBody)
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(Set(json.keys) == ["enabled", "expectedVersion"])
        #expect(json["enabled"] as? Bool == true)
        #expect((json["expectedVersion"] as? NSNumber)?.intValue == 3)
    }

    @Test
    func reviseAmountConflictMapsApiErrorAndSendsExpectedBody() async throws {
        PurchaseOrderReviewWriteURLProtocolStub.state.reset(
            status: 409,
            body: Data(#"{"code":"PURCHASE_ORDER_STATE_CHANGED","message":"采购订单已变化，请刷新后重新核对","requestId":"req-2"}"#.utf8)
        )
        let client = makeClient()
        do {
            _ = try await client.revisePurchaseOrderAmount(
                token: "token-1",
                orderID: "po-1",
                expectedVersion: 5,
                depositDueAmount: "1000.00",
                lines: [
                    PurchaseOrderAmountRevisionLineRequest(
                        lineID: "line-1",
                        actualUnitPriceAmount: "1200.00"
                    ),
                ],
                reason: "供应商涨价"
            )
            Issue.record("应抛出 409 错误")
        }
        catch let error as NetworkError {
            guard case .api(let payload) = error else {
                Issue.record("应为 API 错误：\(error)")
                return
            }
            #expect(payload.statusCode == 409)
            #expect(payload.code == "PURCHASE_ORDER_STATE_CHANGED")
        }

        let request = try #require(PurchaseOrderReviewWriteURLProtocolStub.state.lastRequest)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path == "/api/purchase-orders/po-1/amount-revisions")
        #expect(request.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == nil)
        let body = try #require(PurchaseOrderReviewWriteURLProtocolStub.state.lastBody)
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(Set(json.keys) == ["expectedVersion", "reason", "depositDueAmount", "lines"])
        #expect((json["expectedVersion"] as? NSNumber)?.intValue == 5)
        #expect(json["depositDueAmount"] as? String == "1000.00")
    }
}

private final class PurchaseOrderReviewWriteURLProtocolState: @unchecked Sendable {
    private let lock = NSLock()
    private var status = 200
    private var body = Data()
    private var request: URLRequest?
    private var requestBody: Data?

    func reset(status: Int, body: Data) {
        lock.lock()
        self.status = status
        self.body = body
        self.request = nil
        self.requestBody = nil
        lock.unlock()
    }

    func respond(to request: URLRequest, requestBody: Data?) -> (Int, Data) {
        lock.lock()
        defer { lock.unlock() }
        self.request = request
        self.requestBody = requestBody
        return (status, body)
    }

    var lastRequest: URLRequest? {
        lock.lock()
        defer { lock.unlock() }
        return request
    }

    var lastBody: Data? {
        lock.lock()
        defer { lock.unlock() }
        return requestBody
    }
}

private final class PurchaseOrderReviewWriteURLProtocolStub: URLProtocol {
    nonisolated(unsafe) static let state = PurchaseOrderReviewWriteURLProtocolState()

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        let requestBody = Self.readBody(from: request)
        let (status, body) = Self.state.respond(to: request, requestBody: requestBody)
        let response = HTTPURLResponse(
            url: request.url ?? URL(string: "https://test.invalid")!,
            statusCode: status,
            httpVersion: nil,
            headerFields: [
                "Content-Type": "application/json; charset=utf-8",
                "X-Request-Id": "req_review",
            ]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    /// URLSession 可能把 httpBody 转为 httpBodyStream，测试中读取 stream 以核对 JSON 请求体。
    private static func readBody(from request: URLRequest) -> Data? {
        if let httpBody = request.httpBody {
            return httpBody
        }
        guard let stream = request.httpBodyStream else {
            return nil
        }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count > 0 {
                data.append(buffer, count: count)
            }
            else if count < 0 {
                return nil
            }
            else {
                break
            }
        }
        return data
    }
}
