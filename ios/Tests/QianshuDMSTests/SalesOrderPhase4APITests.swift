import Foundation
import HTTPTypes
import Networking
import OpenAPIRuntime
import Testing

@Suite("SalesOrdersPhase4WriteRequests")
struct SalesOrderPhase4APITests {
    private let baseURL = URL(string: "https://test.invalid")!
    private let metadata = ClientMetadata(clientVersion: "0.2.0", contractVersion: "2.2.15")

    private func jsonBody(_ request: URLRequest) throws -> [String: Any] {
        let body = try #require(request.httpBody)
        return try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
    }

    @Test
    func terminationRequestIncludesOnlyProvidedOptionalKeys() throws {
        let input = SalesOrderTerminationRequestInput(
            reason: "客户取消",
            shipmentIDs: ["s1", "s2"],
            overseasWarehouseValue: "RF_TZ",
            loadGroupHandling: .keep
        )
        let request = try SalesOrderPhase4WriteRequest.makeTermination(
            baseURL: baseURL,
            metadata: metadata,
            token: "mobile-token",
            orderID: "order-1",
            input: input
        )
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == "https://test.invalid/api/sales-orders/order-1/termination")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer mobile-token")
        #expect(request.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == nil)
        let json = try jsonBody(request)
        #expect(json["reason"] as? String == "客户取消")
        #expect(json["shipmentIds"] as? [String] == ["s1", "s2"])
        #expect(json["overseasWarehouseValue"] as? String == "RF_TZ")
        #expect(json["loadGroupHandling"] as? String == "KEEP")

        let minimal = try SalesOrderPhase4WriteRequest.makeTermination(
            baseURL: baseURL,
            metadata: metadata,
            token: "mobile-token",
            orderID: "order-1",
            input: SalesOrderTerminationRequestInput(reason: "无货件")
        )
        let minimalJSON = try jsonBody(minimal)
        #expect(minimalJSON["shipmentIds"] == nil)
        #expect(minimalJSON["overseasWarehouseValue"] == nil)
        #expect(minimalJSON["loadGroupHandling"] == nil)
    }

    @Test
    func reversalAndCorrectionRequestsCarryIdempotencyKey() throws {
        let reversal = try SalesOrderPhase4WriteRequest.makeTerminationReversal(
            baseURL: baseURL,
            metadata: metadata,
            token: "mobile-token",
            orderID: "order-1",
            idempotencyKey: "11111111-1111-4111-8111-111111111111",
            input: SalesOrderTerminationReversalRequestInput(
                expectedVersion: 9,
                confirmOrderNo: "SO/1",
                reason: "误终止",
                storageRecordIDs: ["storage-1"]
            )
        )
        #expect(reversal.httpMethod == "POST")
        #expect(reversal.url?.absoluteString == "https://test.invalid/api/sales-orders/order-1/termination-reversals")
        #expect(reversal.value(forHTTPHeaderField: "Idempotency-Key") == "11111111-1111-4111-8111-111111111111")
        let reversalJSON = try jsonBody(reversal)
        #expect((reversalJSON["expectedVersion"] as? NSNumber)?.intValue == 9)
        #expect(reversalJSON["confirmOrderNo"] as? String == "SO/1")
        #expect(reversalJSON["storageRecordIds"] as? [String] == ["storage-1"])

        let correction = try SalesOrderPhase4WriteRequest.makePurchaseCorrection(
            baseURL: baseURL,
            metadata: metadata,
            token: "mobile-token",
            idempotencyKey: "22222222-2222-4222-8222-222222222222",
            input: PurchaseCorrectionRequestInput(
                salesOrderID: "order-1",
                expectedSalesOrderVersion: 7,
                purchaseOrders: [
                    PurchaseCorrectionOrderVersionInput(purchaseOrderID: "po-1", expectedVersion: 3),
                ],
                reason: "误建采购",
                confirmOrderNo: "SO/1"
            )
        )
        #expect(correction.httpMethod == "POST")
        #expect(correction.url?.absoluteString == "https://test.invalid/api/purchase-order-corrections")
        #expect(correction.value(forHTTPHeaderField: "Idempotency-Key") == "22222222-2222-4222-8222-222222222222")
        let correctionJSON = try jsonBody(correction)
        #expect(correctionJSON["salesOrderId"] as? String == "order-1")
        let pos = try #require(correctionJSON["purchaseOrders"] as? [[String: Any]])
        #expect((pos.first?["expectedVersion"] as? NSNumber)?.intValue == 3)
    }

    @Test
    func paymentVoidRequestHasNoIdempotencyKeyAndExactVersion() throws {
        let request = try SalesOrderPhase4WriteRequest.makePaymentVoid(
            baseURL: baseURL,
            metadata: metadata,
            token: "mobile-token",
            orderID: "order-1",
            paymentID: "payment-1",
            input: SalesOrderPaymentVoidRequestInput(expectedOrderVersion: 5, reason: "重复收款")
        )
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == "https://test.invalid/api/sales-orders/order-1/payments/payment-1/void")
        #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == nil)
        let json = try jsonBody(request)
        #expect((json["expectedOrderVersion"] as? NSNumber)?.intValue == 5)
        #expect(json["reason"] as? String == "重复收款")
    }

    @Test
    func factoryShipmentRequestGroupsTargetsAndOmitsEmptyTracking() throws {
        let input = SalesOrderFactoryShipmentRequestInput(
            mode: .allPending,
            targets: [
                FactoryShipmentTargetInput(
                    purchaseOrderID: "po-1",
                    expectedVersion: 3,
                    partIDs: ["p1", "p2"],
                    destinationWarehouses: [
                        FactoryShipmentDestinationWarehouseInput(partID: "p1", warehouseValue: "WH-1"),
                        FactoryShipmentDestinationWarehouseInput(partID: "p2", warehouseValue: "WH-2"),
                    ],
                    trackingNumbers: [
                        FactoryShipmentTrackingNumberInput(partID: "p1", trackingNo: "SF1"),
                    ]
                ),
                FactoryShipmentTargetInput(
                    purchaseOrderID: "po-2",
                    expectedVersion: 4,
                    partIDs: ["p3"],
                    destinationWarehouses: [
                        FactoryShipmentDestinationWarehouseInput(partID: "p3", warehouseValue: "WH-1"),
                    ],
                    trackingNumbers: []
                ),
            ],
            reason: nil
        )
        let request = try SalesOrderPhase4WriteRequest.makeFactoryShipment(
            baseURL: baseURL,
            metadata: metadata,
            token: "mobile-token",
            orderID: "order-1",
            input: input
        )
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == "https://test.invalid/api/sales-orders/order-1/factory-shipments")
        #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == nil)
        let json = try jsonBody(request)
        #expect(json["mode"] as? String == "ALL_PENDING")
        #expect(json["reason"] == nil)
        let targets = try #require(json["targets"] as? [[String: Any]])
        #expect(targets.count == 2)
        #expect(targets[0]["partIds"] as? [String] == ["p1", "p2"])
        #expect((targets[0]["expectedVersion"] as? NSNumber)?.intValue == 3)
        let tracking = try #require(targets[0]["trackingNumbers"] as? [[String: Any]])
        #expect(tracking.count == 1)
        #expect(tracking.first?["partId"] as? String == "p1")
        #expect(tracking.first?["trackingNo"] as? String == "SF1")
        #expect(targets[1]["trackingNumbers"] == nil)
    }

    @Test
    func warehouseReceiptRequestEncodesOptionalTimeAndRemark() throws {
        let receivedAt = Date(timeIntervalSince1970: 1_800_000_000)
        let request = try SalesOrderPhase4WriteRequest.makeWarehouseReceipt(
            baseURL: baseURL,
            metadata: metadata,
            token: "mobile-token",
            orderID: "order-1",
            input: SalesOrderWarehouseReceiptRequestInput(
                targets: [
                    SalesOrderWarehouseReceiptTargetInput(
                        purchaseOrderID: "po-1",
                        expectedVersion: 3,
                        partIDs: ["p1"]
                    ),
                ],
                receivedAt: receivedAt,
                remark: "已到仓"
            )
        )
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == "https://test.invalid/api/sales-orders/order-1/warehouse-receipts")
        #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == nil)
        let json = try jsonBody(request)
        #expect((json["receivedAt"] as? String)?.contains("T") == true)
        #expect(json["remark"] as? String == "已到仓")

        let minimal = try SalesOrderPhase4WriteRequest.makeWarehouseReceipt(
            baseURL: baseURL,
            metadata: metadata,
            token: "mobile-token",
            orderID: "order-1",
            input: SalesOrderWarehouseReceiptRequestInput(targets: [])
        )
        let minimalJSON = try jsonBody(minimal)
        #expect(minimalJSON["receivedAt"] == nil)
        #expect(minimalJSON["remark"] == nil)
    }

    @Test
    func purchaseOrderCreateEncodesCatalogAndCustomStrictKeys() throws {
        let token = String(repeating: "a", count: 64)
        let partKey = "11111111-1111-4111-8111-111111111111"
        let idempotency = "22222222-2222-4222-8222-222222222222"
        let catalog = PurchaseOrderCreateRequestInput(
            productMode: .catalog,
            salesOrderID: "order-1",
            supplierValue: "supplier-a",
            orderDate: "2026-12-27",
            expectedShippingMarkResolution: token,
            lines: [
                PurchaseOrderLineCreatePayload(
                    lineType: .catalog,
                    productID: "product-1",
                    sourceSalesOrderLineID: "line-1",
                    description: nil,
                    actualPurchaseUnitPriceAmount: "10.00",
                    quantity: 2
                ),
            ],
            parts: [
                PurchaseOrderPartCreatePayload(
                    key: partKey,
                    items: [PurchaseOrderPartItemPayload(lineNumber: 1, quantity: 2)]
                ),
            ],
            purchaseTotalAmount: "20.00",
            depositDueAmount: "20.00",
            balanceDueAmount: "0.00"
        )
        let catalogRequest = try SalesOrderPhase4WriteRequest.makePurchaseOrderCreate(
            baseURL: baseURL,
            metadata: metadata,
            token: "mobile-token",
            idempotencyKey: idempotency,
            input: catalog
        )
        #expect(catalogRequest.url?.absoluteString == "https://test.invalid/api/purchase-orders")
        #expect(catalogRequest.value(forHTTPHeaderField: "Idempotency-Key") == idempotency)
        let catalogJSON = try jsonBody(catalogRequest)
        #expect(catalogJSON["purchaseType"] as? String == "SALES_LINKED")
        #expect(catalogJSON["productMode"] as? String == "CATALOG")
        #expect(catalogJSON["supplierValue"] as? String == "supplier-a")
        #expect(catalogJSON["customSupplierName"] == nil)
        #expect(catalogJSON["paymentAccounts"] == nil)
        #expect(catalogJSON["remark"] == nil)
        let catalogLines = try #require(catalogJSON["lines"] as? [[String: Any]])
        #expect(catalogLines.first?["productId"] as? String == "product-1")
        #expect(catalogLines.first?["name"] == nil)
        #expect(catalogLines.first?["referencePurchaseUnitPriceAmount"] == nil)
        #expect(catalogLines.first?["description"] is NSNull)
        let parts = try #require(catalogJSON["parts"] as? [[String: Any]])
        #expect(parts.first?["key"] as? String == partKey)
        let items = try #require(parts.first?["items"] as? [[String: Any]])
        #expect((items.first?["lineNumber"] as? NSNumber)?.intValue == 1)
        #expect((items.first?["quantity"] as? NSNumber)?.intValue == 2)

        let custom = PurchaseOrderCreateRequestInput(
            productMode: .custom,
            salesOrderID: "order-1",
            customSupplierName: "临时工厂",
            paymentAccounts: [
                PaymentRecipientAccountPayload(
                    paymentMethod: .alipay,
                    recipientName: "张三",
                    qrMediaAssetID: "33333333-3333-4333-8333-333333333333",
                    bankName: "不应出现",
                    bankAccount: "不应出现",
                    bankBranch: "不应出现"
                ),
                PaymentRecipientAccountPayload(
                    paymentMethod: .bankTransfer,
                    recipientName: "李四",
                    bankName: "某银行",
                    bankAccount: "6222",
                    bankBranch: "某支行"
                ),
            ],
            orderDate: "2026-12-27",
            expectedShippingMarkResolution: token,
            lines: [
                PurchaseOrderLineCreatePayload(
                    lineType: .custom,
                    sourceSalesOrderLineID: "line-2",
                    name: "自定义产品",
                    description: "备注",
                    referencePurchaseUnitPriceAmount: "5.00",
                    actualPurchaseUnitPriceAmount: "5.00",
                    quantity: 1
                ),
            ],
            parts: [
                PurchaseOrderPartCreatePayload(
                    key: partKey,
                    items: [PurchaseOrderPartItemPayload(lineNumber: 1, quantity: 1)]
                ),
            ],
            purchaseTotalAmount: "5.00",
            depositDueAmount: "0.00",
            balanceDueAmount: "5.00",
            remark: "整单备注"
        )
        let customRequest = try SalesOrderPhase4WriteRequest.makePurchaseOrderCreate(
            baseURL: baseURL,
            metadata: metadata,
            token: "mobile-token",
            idempotencyKey: idempotency,
            input: custom
        )
        let customJSON = try jsonBody(customRequest)
        #expect(customJSON["productMode"] as? String == "CUSTOM")
        #expect(customJSON["supplierValue"] == nil)
        #expect(customJSON["customSupplierName"] as? String == "临时工厂")
        #expect(customJSON["remark"] as? String == "整单备注")
        let customLines = try #require(customJSON["lines"] as? [[String: Any]])
        #expect(customLines.first?["name"] as? String == "自定义产品")
        #expect(customLines.first?["productId"] == nil)
        #expect(customLines.first?["referencePurchaseUnitPriceAmount"] as? String == "5.00")
        let accounts = try #require(customJSON["paymentAccounts"] as? [[String: Any]])
        #expect(accounts.count == 2)
        #expect(accounts[0]["paymentMethod"] as? String == "ALIPAY")
        #expect(accounts[0]["qrMediaAssetId"] as? String == "33333333-3333-4333-8333-333333333333")
        #expect(accounts[0]["bankName"] == nil)
        #expect(accounts[1]["paymentMethod"] as? String == "BANK_TRANSFER")
        #expect(accounts[1]["bankName"] as? String == "某银行")
        #expect(accounts[1]["bankAccount"] as? String == "6222")
        #expect(accounts[1]["bankBranch"] as? String == "某支行")
    }

    @Test
    func paymentRecipientImageMultipartPlacesMediaTypeBeforeFile() throws {
        let data = Data([0xFF, 0xD8, 0xFF, 0x01])
        let request = try PaymentRecipientImageUploadRequest.make(
            baseURL: baseURL,
            metadata: metadata,
            token: "mobile-token",
            data: data,
            fileName: "qr 码.jpg",
            mimeType: "image/jpeg",
            boundary: "BOUNDARY"
        )
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == "https://test.invalid/api/payment-recipient-images")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "multipart/form-data; boundary=BOUNDARY")
        #expect(request.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        let body = String(decoding: try #require(request.httpBody), as: UTF8.self)
        let mediaIndex = try #require(body.range(of: "name=\"mediaType\""))
        let fileIndex = try #require(body.range(of: "name=\"file\""))
        #expect(mediaIndex.lowerBound < fileIndex.lowerBound)
        #expect(body.contains("IMAGE"))
        #expect(body.contains("filename=\"qr 码.jpg\""))

        #expect(throws: NetworkError.self) {
            _ = try PaymentRecipientImageUploadRequest.make(
                baseURL: baseURL,
                metadata: metadata,
                token: "mobile-token",
                data: data,
                fileName: "qr.gif",
                mimeType: "image/gif"
            )
        }
    }

    /// 工厂发货运行时返回 201 而契约仅声明 200；显式 JSON 写请求必须接受全部 2xx。
    @Test
    func rawFactoryShipmentAcceptsCreatedStatus() async throws {
        let body = Data(#"{"purchaseOrders":[],"changedPurchaseOrderCount":1,"alreadySatisfiedCount":0,"remainingPendingShipmentCount":0,"salesOrder":{"id":"order-1","orderNo":"SO-1","fulfillmentStatus":"LAND_TRANSIT","advancedToLandTransit":true}}"#.utf8)
        Phase4URLProtocolStub.state.reset(status: 201, body: body)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [Phase4URLProtocolStub.self]
        let session = URLSession(configuration: configuration)
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, session: session)
        let response = try await client.submitSalesOrderFactoryShipment(
            token: "mobile-token",
            orderID: "order-1",
            input: SalesOrderFactoryShipmentRequestInput(mode: .selected, targets: [])
        )
        #expect(response.changedPurchaseOrderCount == 1)
        #expect(response.salesOrder?.value1.advancedToLandTransit == true)
        let lastRequest = try #require(Phase4URLProtocolStub.state.lastRequest)
        #expect(lastRequest.httpMethod == "POST")
        #expect(lastRequest.url?.absoluteString == "https://test.invalid/api/sales-orders/order-1/factory-shipments")
        #expect(lastRequest.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        #expect(lastRequest.value(forHTTPHeaderField: "Authorization") == "Bearer mobile-token")
    }
}

private final class Phase4URLProtocolStubState: @unchecked Sendable {
    private let lock = NSLock()
    private var status = 200
    private var body = Data()
    private var request: URLRequest?

    func reset(status: Int, body: Data) {
        lock.lock()
        self.status = status
        self.body = body
        self.request = nil
        lock.unlock()
    }

    var lastRequest: URLRequest? {
        lock.lock()
        defer { lock.unlock() }
        return request
    }

    func recordAndFetch(_ request: URLRequest) -> (Int, Data) {
        lock.lock()
        self.request = request
        let status = self.status
        let body = self.body
        lock.unlock()
        return (status, body)
    }
}

private final class Phase4URLProtocolStub: URLProtocol {
    nonisolated(unsafe) static let state = Phase4URLProtocolStubState()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let (status, body) = Self.state.recordAndFetch(request)
        let response = HTTPURLResponse(
            url: request.url ?? URL(string: "https://test.invalid")!,
            statusCode: status,
            httpVersion: "HTTP/1.1",
            headerFields: [
                "Content-Type": "application/json; charset=utf-8",
                "X-Request-Id": "req_test",
            ]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
