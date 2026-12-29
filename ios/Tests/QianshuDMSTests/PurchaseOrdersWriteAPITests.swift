import Foundation
import Networking
import Testing

@Suite("PurchaseOrdersPhase2WriteRequests")
struct PurchaseOrdersWriteAPITests {
    private let baseURL = URL(string: "https://test.invalid")!
    private let metadata = ClientMetadata(clientVersion: "0.2.0", contractVersion: "2.2.15")

    private func jsonBody(_ request: URLRequest) throws -> [String: Any] {
        let body = try #require(request.httpBody)
        return try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
    }

    @Test
    func factoryShipmentRequestEncodesTargetsAndOmitsEmptyTracking() throws {
        let request = try PurchaseOrderPhase2WriteRequest.makeFactoryShipment(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            orderID: "po-1",
            expectedVersion: 4,
            partIDs: ["p1", "p2"],
            destinationWarehouses: [
                PurchaseOrderFactoryShipmentDestinationInput(partID: "p1", warehouseValue: "WH-1"),
                PurchaseOrderFactoryShipmentDestinationInput(partID: "p2", warehouseValue: "WH-2"),
            ],
            trackingNumbers: [],
            reason: nil
        )
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == "https://test.invalid/api/purchase-orders/po-1/factory-shipments")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer token-1")
        #expect(request.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == nil)
        let json = try jsonBody(request)
        #expect((json["expectedVersion"] as? NSNumber)?.intValue == 4)
        #expect(json["partIds"] as? [String] == ["p1", "p2"])
        let destinations = try #require(json["destinationWarehouses"] as? [[String: Any]])
        #expect(destinations.count == 2)
        #expect(destinations[0]["partId"] as? String == "p1")
        #expect(destinations[0]["warehouseValue"] as? String == "WH-1")
        #expect(json["trackingNumbers"] == nil)
        #expect(json["reason"] == nil)

        let withTracking = try PurchaseOrderPhase2WriteRequest.makeFactoryShipment(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            orderID: "po-1",
            expectedVersion: 4,
            partIDs: ["p1"],
            destinationWarehouses: [
                PurchaseOrderFactoryShipmentDestinationInput(partID: "p1", warehouseValue: "WH-1"),
            ],
            trackingNumbers: [PurchaseOrderFactoryShipmentTrackingInput(partID: "p1", trackingNo: "SF1")],
            reason: "工厂直发"
        )
        let trackingJSON = try jsonBody(withTracking)
        let tracking = try #require(trackingJSON["trackingNumbers"] as? [[String: Any]])
        #expect(tracking.first?["partId"] as? String == "p1")
        #expect(tracking.first?["trackingNo"] as? String == "SF1")
        #expect(trackingJSON["reason"] as? String == "工厂直发")
    }

    @Test
    func warehouseReceiptRequestEncodesOptionalTimeAndRemark() throws {
        let receivedAt = Date(timeIntervalSince1970: 1_800_000_000)
        let request = try PurchaseOrderPhase2WriteRequest.makeWarehouseReceipt(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            orderID: "po-1",
            expectedVersion: 5,
            partIDs: ["p1"],
            receivedAt: receivedAt,
            remark: "已到仓"
        )
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == "https://test.invalid/api/purchase-orders/po-1/warehouse-receipts")
        #expect(request.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == nil)
        let json = try jsonBody(request)
        #expect((json["expectedVersion"] as? NSNumber)?.intValue == 5)
        #expect(json["partIds"] as? [String] == ["p1"])
        #expect((json["receivedAt"] as? String)?.contains("T") == true)
        #expect(json["remark"] as? String == "已到仓")

        let minimal = try PurchaseOrderPhase2WriteRequest.makeWarehouseReceipt(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            orderID: "po-1",
            expectedVersion: 5,
            partIDs: ["p1"],
            receivedAt: nil,
            remark: nil
        )
        let minimalJSON = try jsonBody(minimal)
        #expect(minimalJSON["receivedAt"] == nil)
        #expect(minimalJSON["remark"] == nil)
    }

    @Test
    func cancelRequestPatchesOrderStatusWithReason() throws {
        let request = try PurchaseOrderPhase2WriteRequest.makeCancel(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            orderID: "po-1",
            reason: "误建采购单"
        )
        #expect(request.httpMethod == "PATCH")
        #expect(request.url?.absoluteString == "https://test.invalid/api/purchase-orders/po-1/order-status")
        #expect(request.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == nil)
        let json = try jsonBody(request)
        #expect(json["toStatus"] as? String == "CANCELLED")
        #expect(json["reason"] as? String == "误建采购单")
        #expect(Set(json.keys) == ["toStatus", "reason"])
    }
}

/// 采购审核 Phase 3A 写请求构造器测试：路径、头部、严格键集合与可选原因省略规则。
@Suite("PurchaseOrdersReviewWriteRequests")
struct PurchaseOrdersReviewWriteAPITests {
    private let baseURL = URL(string: "https://test.invalid")!
    private let metadata = ClientMetadata(clientVersion: "0.2.0", contractVersion: "2.2.15")

    private func jsonBody(_ request: URLRequest) throws -> [String: Any] {
        let body = try #require(request.httpBody)
        return try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
    }

    @Test
    func prepareShippingMarksSendsOnlyExpectedVersion() throws {
        let request = try PurchaseOrderReviewWriteRequest.makePrepareShippingMarks(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            orderID: "po-1",
            expectedVersion: 4
        )
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == "https://test.invalid/api/purchase-orders/po-1/prepare-review-shipping-marks")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer token-1")
        #expect(request.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == nil)
        let json = try jsonBody(request)
        #expect(Set(json.keys) == ["expectedVersion"])
        #expect((json["expectedVersion"] as? NSNumber)?.intValue == 4)
    }

    @Test
    func generateImageDraftAlwaysSendsRegenerateFlag() throws {
        let initial = try PurchaseOrderReviewWriteRequest.makeGenerateImageDraft(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            orderID: "po-1",
            expectedVersion: 5,
            regenerate: false
        )
        #expect(initial.httpMethod == "POST")
        #expect(initial.url?.absoluteString == "https://test.invalid/api/purchase-orders/po-1/order-image-drafts")
        #expect(initial.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        #expect(initial.value(forHTTPHeaderField: "Idempotency-Key") == nil)
        let initialJSON = try jsonBody(initial)
        #expect(Set(initialJSON.keys) == ["expectedVersion", "regenerate"])
        #expect((initialJSON["expectedVersion"] as? NSNumber)?.intValue == 5)
        #expect(initialJSON["regenerate"] as? Bool == false)

        let regenerate = try PurchaseOrderReviewWriteRequest.makeGenerateImageDraft(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            orderID: "po-1",
            expectedVersion: 6,
            regenerate: true
        )
        let regenerateJSON = try jsonBody(regenerate)
        #expect(regenerateJSON["regenerate"] as? Bool == true)
        #expect((regenerateJSON["expectedVersion"] as? NSNumber)?.intValue == 6)
    }

    @Test
    func reviewRequestOmitsNilReasonAndIncludesProvidedReason() throws {
        let minimal = try PurchaseOrderReviewWriteRequest.makeReview(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            orderID: "po-1",
            expectedVersion: 6,
            imageDraftID: "draft-1",
            reason: nil
        )
        #expect(minimal.httpMethod == "POST")
        #expect(minimal.url?.absoluteString == "https://test.invalid/api/purchase-orders/po-1/review")
        #expect(minimal.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        #expect(minimal.value(forHTTPHeaderField: "Idempotency-Key") == nil)
        let minimalJSON = try jsonBody(minimal)
        #expect(Set(minimalJSON.keys) == ["expectedVersion", "imageDraftId"])
        #expect((minimalJSON["expectedVersion"] as? NSNumber)?.intValue == 6)
        #expect(minimalJSON["imageDraftId"] as? String == "draft-1")
        #expect(minimalJSON["reason"] == nil)

        let withReason = try PurchaseOrderReviewWriteRequest.makeReview(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            orderID: "po-1",
            expectedVersion: 6,
            imageDraftID: "draft-1",
            reason: "核对无误"
        )
        let withReasonJSON = try jsonBody(withReason)
        #expect(Set(withReasonJSON.keys) == ["expectedVersion", "imageDraftId", "reason"])
        #expect(withReasonJSON["reason"] as? String == "核对无误")
    }

    @Test
    func rejectRequestAlwaysSendsRequiredReason() throws {
        let request = try PurchaseOrderReviewWriteRequest.makeReject(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            orderID: "po-1",
            expectedVersion: 7,
            reason: "价格有误"
        )
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == "https://test.invalid/api/purchase-orders/po-1/reject")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer token-1")
        #expect(request.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == nil)
        let json = try jsonBody(request)
        #expect(Set(json.keys) == ["expectedVersion", "reason"])
        #expect((json["expectedVersion"] as? NSNumber)?.intValue == 7)
        #expect(json["reason"] as? String == "价格有误")
    }
}

/// 采购审核 Phase 3B 写请求构造器测试：自动托管设置与金额修订。
@Suite("PurchaseOrdersPhase3BWriteRequests")
struct PurchaseOrdersPhase3BWriteAPITests {
    private let baseURL = URL(string: "https://test.invalid")!
    private let metadata = ClientMetadata(clientVersion: "0.2.0", contractVersion: "2.2.15")

    private func jsonBody(_ request: URLRequest) throws -> [String: Any] {
        let body = try #require(request.httpBody)
        return try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
    }

    @Test
    func autoReviewSettingUpdateSendsStrictPutBody() throws {
        let request = try PurchaseOrderPhase3BWriteRequest.makeUpdateAutoReviewSetting(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            enabled: true,
            expectedVersion: 3
        )
        #expect(request.httpMethod == "PUT")
        #expect(request.url?.absoluteString == "https://test.invalid/api/purchase-orders/auto-review-setting")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer token-1")
        #expect(request.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == nil)
        let json = try jsonBody(request)
        #expect(Set(json.keys) == ["enabled", "expectedVersion"])
        #expect(json["enabled"] as? Bool == true)
        #expect((json["expectedVersion"] as? NSNumber)?.intValue == 3)
    }

    @Test
    func amountRevisionRequestSendsAllLinesAndDeposit() throws {
        let request = try PurchaseOrderPhase3BWriteRequest.makeReviseAmount(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            orderID: "po-1",
            expectedVersion: 5,
            depositDueAmount: "1000.00",
            lines: [
                PurchaseOrderAmountRevisionLineRequest(lineID: "line-1", actualUnitPriceAmount: "1200.00"),
                PurchaseOrderAmountRevisionLineRequest(lineID: "line-2", actualUnitPriceAmount: "800.00"),
            ],
            reason: "供应商涨价"
        )
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == "https://test.invalid/api/purchase-orders/po-1/amount-revisions")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer token-1")
        #expect(request.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == nil)
        let json = try jsonBody(request)
        #expect(Set(json.keys) == ["expectedVersion", "reason", "depositDueAmount", "lines"])
        #expect((json["expectedVersion"] as? NSNumber)?.intValue == 5)
        #expect(json["reason"] as? String == "供应商涨价")
        #expect(json["depositDueAmount"] as? String == "1000.00")
        let lines = try #require(json["lines"] as? [[String: Any]])
        #expect(lines.count == 2)
        #expect(Set(lines[0].keys) == ["lineId", "actualUnitPriceAmount"])
        #expect(lines[0]["lineId"] as? String == "line-1")
        #expect(lines[0]["actualUnitPriceAmount"] as? String == "1200.00")
        #expect(lines[1]["lineId"] as? String == "line-2")
        #expect(lines[1]["actualUnitPriceAmount"] as? String == "800.00")
    }
}
