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
