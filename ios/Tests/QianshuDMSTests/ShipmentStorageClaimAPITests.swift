import Foundation
import Networking
import Testing

@Suite("ShipmentStorageClaimAPI")
struct ShipmentStorageClaimAPITests {
    private let baseURL = URL(string: "https://test.invalid")!
    private let metadata = ClientMetadata(clientVersion: "0.2.0", contractVersion: "2.2.15")

    @Test
    func createRequestBuildsStrictPayloadAndOmitsUntouchedCod() throws {
        let request = try ShipmentStorageClaimWriteRequest.makeCreate(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            storageRecordID: "rec-1",
            input: ShipmentStorageClaimRequestInput(
                salesOrderID: "order-1",
                lines: [
                    ShipmentStorageClaimLineInput(
                        purchaseOrderLineID: "src-1",
                        salesOrderLineID: "line-1",
                        quantity: 2
                    ),
                    ShipmentStorageClaimLineInput(
                        purchaseOrderLineID: "src-2",
                        salesOrderLineID: "line-2",
                        quantity: 1,
                        productMatchOverride: true,
                        productMatchNote: "同一产品"
                    ),
                ],
                containerChanges: [
                    ShipmentStorageClaimContainerChangeInput(
                        loadingItemID: "ci-1",
                        expectedVersion: 2,
                        recipientName: "陈先生",
                        recipientPhone: "0912345678",
                        recipientAddress: "新地址",
                        codTouched: false,
                        codAmountTwd: "999.00"
                    ),
                    ShipmentStorageClaimContainerChangeInput(
                        loadingItemID: "ci-2",
                        expectedVersion: 3,
                        recipientName: "陈先生",
                        recipientPhone: "0912345678",
                        recipientAddress: "新地址",
                        codTouched: true,
                        codAmountTwd: nil
                    ),
                    ShipmentStorageClaimContainerChangeInput(
                        loadingItemID: "ci-3",
                        expectedVersion: 1,
                        recipientName: "陈先生",
                        recipientPhone: "0912345678",
                        recipientAddress: "新地址",
                        codTouched: true,
                        codAmountTwd: "0.00"
                    ),
                ],
                requestKey: "00000000-0000-4000-8000-000000000001"
            )
        )
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path == "/api/shipment-storage/rec-1/claim-requests")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer token-1")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(request.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        #expect(request.value(forHTTPHeaderField: "X-Contract-Version") == "2.2.15")

        let body = try #require(decodeBody(request))
        #expect(Set(body.keys) == Set(["salesOrderId", "lines", "containerChanges", "requestKey"]))
        #expect(body["salesOrderId"] as? String == "order-1")
        #expect(body["requestKey"] as? String == "00000000-0000-4000-8000-000000000001")

        let lines = try #require(body["lines"] as? [[String: Any]])
        #expect(lines.count == 2)
        #expect(Set(lines[0].keys) == Set(["purchaseOrderLineId", "salesOrderLineId", "quantity"]))
        #expect(lines[0]["purchaseOrderLineId"] as? String == "src-1")
        #expect(lines[0]["salesOrderLineId"] as? String == "line-1")
        #expect(lines[0]["quantity"] as? Int == 2)
        #expect(lines[1]["purchaseOrderLineId"] as? String == "src-2")
        #expect(lines[1]["salesOrderLineId"] as? String == "line-2")
        #expect(lines[1]["productMatchOverride"] as? Bool == true)
        #expect(lines[1]["productMatchNote"] as? String == "同一产品")

        let changes = try #require(body["containerChanges"] as? [[String: Any]])
        #expect(changes.count == 3)
        #expect(Set(changes[0].keys) == Set([
            "loadingItemId",
            "expectedVersion",
            "recipientName",
            "recipientPhone",
            "recipientAddress",
            "codTouched",
        ]))
        #expect(changes[0]["loadingItemId"] as? String == "ci-1")
        #expect(changes[0]["expectedVersion"] as? Int == 2)
        #expect(changes[0]["codTouched"] as? Bool == false)
        #expect(changes[0]["codAmountTwd"] == nil)
        #expect(changes[1]["codTouched"] as? Bool == true)
        #expect(changes[1]["codAmountTwd"] is NSNull)
        #expect(changes[2]["codTouched"] as? Bool == true)
        #expect(changes[2]["codAmountTwd"] as? String == "0.00")
    }

    @Test
    func createRequestAlwaysIncludesEmptyContainerChanges() throws {
        let request = try ShipmentStorageClaimWriteRequest.makeCreate(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            storageRecordID: "rec-1",
            input: ShipmentStorageClaimRequestInput(
                salesOrderID: "order-1",
                lines: [
                    ShipmentStorageClaimLineInput(
                        purchaseOrderLineID: "src-1",
                        salesOrderLineID: "line-1",
                        quantity: 1
                    ),
                ],
                containerChanges: [],
                requestKey: "00000000-0000-4000-8000-000000000002"
            )
        )
        let body = try #require(decodeBody(request))
        let changes = try #require(body["containerChanges"] as? [Any])
        #expect(changes.isEmpty)
    }

    @Test
    func withdrawRequestSendsEmptyJSONBodyAndCSRF() throws {
        let request = try ShipmentStorageClaimWriteRequest.makeWithdraw(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            storageRecordID: "rec-1",
            requestID: "req-1"
        )
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path == "/api/shipment-storage/rec-1/claim-requests/req-1/withdraw")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer token-1")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(request.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        let body = try #require(decodeBody(request))
        #expect(body.isEmpty)
    }

    private func decodeBody(_ request: URLRequest) -> [String: Any]? {
        guard let data = request.httpBody else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }
}
