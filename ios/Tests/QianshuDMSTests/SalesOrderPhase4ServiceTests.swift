import Auth
import Foundation
import Networking
import Testing
@testable import SalesOrders

@Suite("SalesOrderPhase4Service")
struct SalesOrderPhase4ServiceTests {
    private let tokenStore = SalesOrderTestTokenStore(token: "token-1")

    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        let decoder = JSONDecoder()
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let raw = try container.decode(String.self)
            if let date = formatter.date(from: raw) { return date }
            let fallback = ISO8601DateFormatter()
            if let date = fallback.date(from: raw) { return date }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "invalid date")
        }
        return try decoder.decode(type, from: Data(json.utf8))
    }

    @Test
    func mapsTerminationReversalFactoryWarehouseAndCorrectionContexts() async throws {
        let api = FakePhase4API()
        api.terminationContext = try decode(SalesOrderTerminationContextResponse.self, Self.terminationContextJSON)
        api.reversalContext = try decode(SalesOrderTerminationReversalContextResponse.self, Self.reversalContextJSON)
        api.factoryContext = try decode(SalesOrderFactoryShipmentContextResponse.self, Self.factoryContextJSON)
        api.warehouseContext = try decode(SalesOrderWarehouseReceiptContextResponse.self, Self.warehouseContextJSON)
        api.pendingProducts = try decode(SalesOrderPendingPurchaseProductsResponse.self, Self.pendingProductsJSON)
        api.correctionContext = try decode(PurchaseCorrectionContextResponse.self, Self.correctionContextJSON)
        api.dictionary = try decode(DictionaryCatalogResponse.self, Self.dictionaryJSON)
        let service = SalesOrderPhase4Service(api: api, tokenStore: tokenStore)

        let termination = try await service.terminationContext(orderID: "order-1")
        #expect(api.lastOrderID == "order-1")
        #expect(termination.pendingShipmentCount == 2)
        #expect(termination.pendingShipments.map(\.id) == ["s1", "s2"])
        #expect(termination.hasLoadedPendingShipment)

        let reversal = try await service.terminationReversalContext(orderID: "order-1")
        #expect(reversal.canApply)
        #expect(reversal.storageRecords.first?.warehouseDisplayName == "瑞锋-台中仓")
        #expect(reversal.storageRecords.first?.costCNY == "12.50")
        #expect(reversal.storageRecordIDs == ["storage-1"])

        let factory = try await service.factoryShipmentContext(orderID: "order-1")
        #expect(factory.purchaseOrders.count == 1)
        #expect(factory.purchaseOrders.first?.supplierLabel == "供应商A")
        #expect(factory.purchaseOrders.first?.eligibleParts.map(\.id) == ["p1"])
        #expect(factory.purchaseOrders.first?.parts.first?.itemsSummary == "第1行 × 2")

        let warehouse = try await service.warehouseReceiptContext(orderID: "order-1")
        #expect(warehouse.pendingReceiptPartCount == 1)
        #expect(warehouse.purchaseOrders.first?.eligibleParts.map(\.id) == ["p2"])
        #expect(warehouse.purchaseOrders.first?.parts.first?.shippedByName == "张三")

        let products = try await service.pendingPurchaseProducts(orderID: "order-1")
        #expect(products.map(\.productName) == ["破碎机"])
        #expect(products.first?.remainingQuantity == 2)

        let correction = try await service.correctionContext(orderID: "order-1")
        #expect(correction.version == 7)
        #expect(correction.purchaseOrders.map(\.version) == [3])
        #expect(correction.blockers.first?.targetID == "order-1")
        #expect(correction.deliveryReceipts.count == 0)

        let options = try await service.dictionaryOptions(code: "mainland.warehouse")
        #expect(api.lastDictionaryCode == "mainland.warehouse")
        #expect(options.map(\.value) == ["WH-1", "WH-2"])
        #expect(options.map(\.isEnabled) == [true, false])
    }

    @Test
    func mapsCloseoutAndFundChanges() async throws {
        let api = FakePhase4API()
        api.closeout = try decode(SalesOrderCloseoutResponse.self, Self.closeoutJSON)
        api.fundPage = try decode(SalesOrderFundChangePageResponse.self, Self.fundPageJSON)
        let service = SalesOrderPhase4Service(api: api, tokenStore: tokenStore)

        let closeout = try await service.closeout(orderID: "order-1")
        #expect(closeout.order.orderNo == "SO/1")
        #expect(closeout.order.currency == .twd)
        #expect(closeout.order.issuer.name == "张三")
        #expect(closeout.sales.agreedTotalAmount == "2000.00")
        #expect(closeout.purchases == nil)
        #expect(closeout.profit == nil)
        #expect(closeout.invoices == nil)
        #expect(closeout.receipts.payments.first?.isVoided == true)
        #expect(closeout.settlements.items.first?.statusTitle == "生效")
        #expect(closeout.settlements.totals.settlementAmountCNY == "400.00")
        #expect(closeout.settlements.attribution.ntd.originIssuerNames == ["原出单人"])

        let page = try await service.fundChanges(
            orderID: "order-1",
            page: 2,
            pageSize: 500,
            category: .receipt,
            direction: .inbound
        )
        #expect(api.lastFundQuery?.page == 2)
        #expect(api.lastFundQuery?.pageSize == 100)
        #expect(api.lastFundQuery?.category == "RECEIPT")
        #expect(api.lastFundQuery?.direction == "IN")
        #expect(page.items.count == 1)
        #expect(page.items.first?.category == .receipt)
        #expect(page.items.first?.direction == .inbound)
        #expect(page.items.first?.accountSummary == .currentIssuer)
        #expect(page.items.first?.reversalStatus == SalesOrderFundChangeReversalStatus.none)
        #expect(page.items.first?.source?.headline == "收款入账")
        #expect(page.items.first?.source?.details.first?.label == "收款方式")
        #expect(page.items.first?.entries.first?.accountTarget == .user)
        #expect(page.items.first?.entries.first?.direction == .credit)
        #expect(page.totals.businessNetCNY == "300.00")
        #expect(page.totals.personalHasEntries)
        #expect(page.categoryCounts[.receipt] == 1)
        #expect(page.categoryCounts[.invoiceCost] == 0)
        #expect(page.hiddenCategories == [.storage])
        #expect(page.references.sharedPurchases.first?.purchaseOrderNo == "PO-1")
        #expect(page.references.originTransfers.first?.issuerDisplayName == "李四")
    }

    @Test
    func mapsRequestsForReversalPurchaseCreateAndCorrection() async throws {
        let api = FakePhase4API()
        api.reverseError = true
        let service = SalesOrderPhase4Service(api: api, tokenStore: tokenStore)
        let key = "11111111-1111-4111-8111-111111111111"

        await #expect(throws: SalesOrderPhase4ValidationError.self) {
            _ = try await service.reverseTermination(
                orderID: "order-1",
                idempotencyKey: "bad",
                submission: SalesOrderTerminationReversalSubmission(
                    expectedVersion: 1,
                    confirmOrderNo: "SO/1",
                    reason: "x",
                    storageRecordIDs: ["s1"]
                )
            )
        }

        _ = try? await service.reverseTermination(
            orderID: "order-1",
            idempotencyKey: key,
            submission: SalesOrderTerminationReversalSubmission(
                expectedVersion: 5,
                confirmOrderNo: "SO/1",
                reason: "误终止",
                storageRecordIDs: ["storage-1"]
            )
        )
        #expect(api.lastReversalKey == key)
        #expect(api.lastReversalInput?.expectedVersion == 5)
        #expect(api.lastReversalInput?.storageRecordIDs == ["storage-1"])

        let partKey = "22222222-2222-4222-8222-222222222222"
        let submission = SalesOrderNewPurchaseSubmission(
            productMode: .custom,
            salesOrderID: "order-1",
            customSupplierName: "临时工厂",
            paymentAccounts: [
                SalesOrderPaymentRecipientAccountSubmission(
                    paymentMethod: .bankTransfer,
                    recipientName: "张三",
                    bankName: "某银行",
                    bankAccount: "6222",
                    bankBranch: "支行"
                ),
            ],
            orderDate: "2026-12-27",
            expectedShippingMarkResolution: String(repeating: "a", count: 64),
            lines: [
                SalesOrderNewPurchaseLineSubmission(
                    lineType: .custom,
                    sourceSalesOrderLineID: "line-2",
                    name: "自定义产品",
                    description: nil,
                    referencePurchaseUnitPriceAmount: "5.00",
                    actualPurchaseUnitPriceAmount: "5.00",
                    quantity: 1
                ),
            ],
            parts: [
                SalesOrderNewPurchasePartSubmission(
                    key: partKey,
                    items: [SalesOrderPurchasePartItem(purchaseOrderLineID: "", lineNumber: 1, quantity: 1)]
                ),
            ],
            purchaseTotalAmount: "5.00",
            depositDueAmount: "0.00",
            balanceDueAmount: "5.00",
            remark: nil
        )
        _ = try? await service.createPurchaseOrder(idempotencyKey: key, submission: submission)
        #expect(api.lastPurchaseKey == key)
        #expect(api.lastPurchaseInput?.productMode == .custom)
        #expect(api.lastPurchaseInput?.supplierValue == nil)
        #expect(api.lastPurchaseInput?.paymentAccounts?.first?.paymentMethod == .bankTransfer)
        #expect(api.lastPurchaseInput?.paymentAccounts?.first?.bankBranch == "支行")
        #expect(api.lastPurchaseInput?.lines.first?.name == "自定义产品")
        #expect(api.lastPurchaseInput?.lines.first?.productID == nil)
        #expect(api.lastPurchaseInput?.parts.first?.key == partKey)
        #expect(api.lastPurchaseInput?.parts.first?.items.first?.lineNumber == 1)

        let correction = PurchaseCorrectionRequestInput(
            salesOrderID: "order-1",
            expectedSalesOrderVersion: 7,
            purchaseOrders: [PurchaseCorrectionOrderVersionInput(purchaseOrderID: "po-1", expectedVersion: 3)],
            reason: "误建采购",
            confirmOrderNo: "SO/1"
        )
        _ = try? await service.applyPurchaseCorrection(
            idempotencyKey: key,
            submission: SalesOrderCorrectionSubmission(input: correction)
        )
        #expect(api.lastCorrectionKey == key)
        #expect(api.lastCorrectionInput?.expectedSalesOrderVersion == 7)
    }

    @Test
    func normalizesMissingTokenAndNetworkErrors() async {
        let api = FakePhase4API()
        let noToken = SalesOrderPhase4Service(api: api, tokenStore: SalesOrderTestTokenStore(token: nil))
        await #expect(throws: SalesOrderError.missingToken) {
            _ = try await noToken.terminationContext(orderID: "order-1")
        }
        let service = SalesOrderPhase4Service(api: api, tokenStore: tokenStore)
        api.contextError = NetworkError.api(APIErrorResponse(
            statusCode: 403,
            code: "FORBIDDEN",
            message: "无权限",
            fieldErrors: [:],
            requestId: nil
        ))
        do {
            _ = try await service.terminationContext(orderID: "order-1")
            Issue.record("应抛出权限错误")
        }
        catch let error as SalesOrderError {
            #expect(error.isForbidden)
            #expect(error.userMessage == "当前账号没有访问销售订单的权限")
        }
        catch {
            Issue.record("错误类型不符：\(error)")
        }
    }

    // MARK: - 夹具

    private static let terminationContextJSON = """
    {
      "orderId": "order-1",
      "orderStatus": "CONFIRMED",
      "fulfillmentStatus": "PREPARING",
      "pendingReceiptCount": 0,
      "pendingShipmentCount": 2,
      "processedShipmentCount": 1,
      "allShipmentsProcessed": false,
      "canTerminate": true,
      "shipments": [
        {"id":"s1","shipmentNo":"SHP-1","partNumber":1,"shippingMarkText":"MK","status":"ACTIVE","viewStatus":"待处理","loaded":true,"pending":true,"releasable":true},
        {"id":"s2","partNumber":2,"status":"ACTIVE","viewStatus":"待处理","loaded":false,"pending":true,"releasable":false},
        {"id":"s3","partNumber":3,"status":"ACTIVE","viewStatus":"已处理","loaded":false,"pending":false,"releasable":false}
      ]
    }
    """

    private static let reversalContextJSON = """
    {
      "orderId": "order-1",
      "orderNo": "SO/1",
      "orderStatus": "TERMINATED",
      "fulfillmentStatus": "PENDING",
      "version": 9,
      "canApply": true,
      "blockers": [{"code":"B1","message":"阻塞"}],
      "storageRecords": [{
        "id":"storage-1","shipmentId":"s1","shipmentNo":"SHP-1","locationScope":"OVERSEAS",
        "warehouseValue":"RF_TZ","warehouseLabel":"瑞锋-台中仓","status":"RESERVED","costCny":"12.50","originalFundBatchIds":[]
      }],
      "totalCostCny": "12.50"
    }
    """

    private static let factoryContextJSON = """
    {
      "salesOrder": {"id":"order-1","orderNo":"SO/1","customerName":"陈先生","fulfillmentStatus":"PREPARING","version":4},
      "purchaseOrders": [{
        "id":"po-1","orderNo":"PO-1","orderDate":"2026-12-27","productMode":"CATALOG",
        "supplier":{"source":"DICTIONARY","value":"supplier-a","label":"供应商A"},
        "fulfillmentStatus":"PREPARING","version":2,
        "lineSummary":{"lineCount":1,"totalQuantity":2,"previews":[{"lineId":"l1","productName":"破碎机","quantity":2}]},
        "parts":[
          {"id":"p1","status":"ACTIVE","partNumber":1,"items":[{"purchaseOrderLineId":"l1","lineNumber":1,"quantity":2}]},
          {"id":"p2","status":"ACTIVE","partNumber":2,"shippedAt":"2026-12-27T10:00:00Z","items":[]}
        ]
      }],
      "pendingShipmentCount": 1,
      "shipmentSatisfiedCount": 0
    }
    """

    private static let warehouseContextJSON = """
    {
      "salesOrder": {"id":"order-1","orderNo":"SO/1","customerName":"陈先生","fulfillmentStatus":"LAND_TRANSIT","version":4},
      "purchaseOrders": [{
        "id":"po-1","orderNo":"PO-1","orderDate":"2026-12-27",
        "supplier":{"source":"DICTIONARY","value":"supplier-a","label":"供应商A"},
        "fulfillmentStatus":"SHIPPED","version":2,"receivedPartCount":0,
        "lineSummary":{"lineCount":1,"totalQuantity":1,"previews":[{"lineId":"l1","productName":"破碎机","quantity":1}]},
        "parts":[{
          "id":"p2","status":"ACTIVE","partNumber":2,"shippedAt":"2026-12-27T10:00:00Z",
          "shippedBy":{"id":"u1","displayName":"张三"},
          "items":[{"purchaseOrderLineId":"l1","lineNumber":1,"quantity":1}]
        }]
      }],
      "pendingReceiptPartCount": 1
    }
    """

    private static let pendingProductsJSON = """
    {"items":[{"id":"line-1","productName":"破碎机","lineType":"CATALOG","remainingQuantity":2}]}
    """

    private static let correctionContextJSON = """
    {
      "salesOrderId":"order-1","salesOrderNo":"SO/1","orderStatus":"CONFIRMED","fulfillmentStatus":"PREPARING",
      "version":7,"signed":false,"deliveryReceipts":[],"salesPaymentCount":0,"salesPaidAmount":"0.00","settlementCount":0,
      "purchaseOrders":[{"id":"po-1","orderNo":"PO-1","orderStatus":"CONFIRMED","fulfillmentStatus":"ORDERED","paymentStatus":"UNPAID","version":3}],
      "payments":[],"totalPaymentAmount":"0.00","packagingCosts":[],"containerItems":[],"preservedReconciliations":[],
      "blockers":[{"code":"B1","message":"阻塞","targetType":"SALES_ORDER","targetId":"order-1"}],"canApply":false
    }
    """

    private static let closeoutJSON = """
    {
      "order":{"id":"order-1","orderNo":"SO/1","orderDate":"2026-12-27","currencyCode":"TWD","customerName":"陈先生","issuer":{"id":"u1","displayName":"张三"},"orderStatus":"COMPLETED"},
      "sales":{"standardSubtotalAmount":"2000.00","lineSubtotalAmount":"1900.00","agreedTotalAmount":"2000.00","depositDueAmount":"500.00","balanceDueAmount":"1500.00","receivedAmount":"2000.00","outstandingAmount":"0.00"},
      "receipts":{
        "payments":[{"id":"pay-1","paymentType":"DEPOSIT","origin":"LEGACY","amount":"500.00","receivedAt":"2026-12-27T10:00:00Z","voidedAt":"2026-12-27T11:00:00Z","voidReason":"重复"}],
        "receivedAmount":"2000.00","outstandingAmount":"0.00","inFlightCount":0,"inFlightAmount":"0.00",
        "inFlightStatusCounts":{"PENDING_REVIEW":0,"PENDING_CONFIRM":0,"PENDING_POSTING":0}
      },
      "settlements":{
        "items":[{"id":"set-1","status":"ACTIVE","slhBillNo":"CBILL/1","containerBatchNo":"C1","purchaseOrderNo":"PO-1","codAmountTwd":"1000.00","ntdSurchargeAmountTwd":"0.00","payableAmountCny":"220.00","settlementAmountCny":"200.00","salesAmount":"1000.00","salesCurrency":"TWD","foreignUnitsPerCny":"4.5","rateSource":"SYSTEM","createdAt":"2026-12-27T10:00:00Z"}],
        "totals":{"codAmountTwd":"1000.00","ntdSurchargeAmountTwd":"0.00","payableAmountCny":"220.00","settlementAmountCny":"400.00"},
        "attribution":{
          "ntd":{"totalTwd":"1000.00","currentTwd":"400.00","originTwd":"300.00","companyTwd":"200.00","legacyTwd":"100.00","legacyCount":1,"originIssuers":[{"displayName":"原出单人","amountTwd":"300.00"}]},
          "settlementAmount":{"totalCny":"200.00","currentCny":"80.00","originCny":"60.00","companyCny":"40.00","legacyCny":"20.00","legacyCount":1}
        },
        "supersededCount":0,"paymentFeeOnceCny":"0.00"
      }
    }
    """

    private static let dictionaryJSON = """
    {"code":"mainland.warehouse","name":"仓","enabled":true,"items":[
      {"value":"WH-1","label":"深圳仓","tone":"DEFAULT","enabled":true,"effectiveEnabled":true,"sortOrder":1},
      {"value":"WH-2","label":"停用仓","tone":"DEFAULT","enabled":false,"effectiveEnabled":false,"sortOrder":2}
    ]}
    """

    private static let fundPageJSON = """
    {
      "items":[{
        "batchId":"batch-1","batchNo":"FB/1","category":"RECEIPT","sourceRole":"CURRENT_ORDER",
        "summary":"收款","businessNo":"SR/1","postedAt":"2026-12-27T10:00:00Z","businessOccurredAt":"2026-12-27T09:00:00Z",
        "signedAmountCny":"300.00","direction":"IN","accountSummary":"CURRENT_ISSUER","reversalStatus":"NONE",
        "source":{"headline":"收款入账","details":[{"label":"收款方式","value":"转账"}]},
        "entries":[{"entryId":"entry-1","lineNo":1,"accountTarget":"USER","accountDisplayName":"张三","direction":"CREDIT","amount":"300.00"}]
      }],
      "page":2,"pageSize":20,"total":21,
      "totals":{
        "business":{"inflowCny":"500.00","outflowCny":"200.00","netCny":"300.00"},
        "personal":{"inflowCny":"300.00","outflowCny":"0.00","netCny":"300.00","hasEntries":true}
      },
      "categoryCounts":{"RECEIPT":1,"PURCHASE":0,"PACKAGING":0,"STORAGE":0,"SLH_SETTLEMENT":0,"SEA_EXPRESS":0,"OTHER":0},
      "hiddenCategories":["STORAGE"],
      "references":{
        "sharedPurchases":[{"purchaseOrderNo":"PO-1","paidAmountCny":"100.00","paymentCount":1,"latestPaidAt":"2026-12-27T10:00:00Z"}],
        "originTransfers":[{"issuerDisplayName":"李四","amountCny":"50.00","count":1}]
      }
    }
    """
}

private final class FakePhase4API: SalesOrdersPhase4API, @unchecked Sendable {
    var terminationContext: SalesOrderTerminationContextResponse?
    var reversalContext: SalesOrderTerminationReversalContextResponse?
    var closeout: SalesOrderCloseoutResponse?
    var fundPage: SalesOrderFundChangePageResponse?
    var factoryContext: SalesOrderFactoryShipmentContextResponse?
    var warehouseContext: SalesOrderWarehouseReceiptContextResponse?
    var pendingProducts: SalesOrderPendingPurchaseProductsResponse?
    var correctionContext: PurchaseCorrectionContextResponse?
    var dictionary: DictionaryCatalogResponse?
    var contextError: NetworkError?
    var reverseError = false

    var lastOrderID: String?
    var lastDictionaryCode: String?
    var lastFundQuery: (page: Int, pageSize: Int, category: String, direction: String)?
    var lastReversalKey: String?
    var lastReversalInput: SalesOrderTerminationReversalRequestInput?
    var lastPurchaseKey: String?
    var lastPurchaseInput: PurchaseOrderCreateRequestInput?
    var lastCorrectionKey: String?
    var lastCorrectionInput: PurchaseCorrectionRequestInput?

    func dictionaryCatalog(token: String, code: String) async throws -> DictionaryCatalogResponse {
        lastDictionaryCode = code
        return try #require(dictionary)
    }

    func salesOrderTerminationContext(token: String, orderID: String) async throws -> SalesOrderTerminationContextResponse {
        lastOrderID = orderID
        if let contextError { throw contextError }
        return try #require(terminationContext)
    }

    func salesOrderTerminationReversalContext(token: String, orderID: String) async throws -> SalesOrderTerminationReversalContextResponse {
        lastOrderID = orderID
        return try #require(reversalContext)
    }

    func salesOrderCloseout(token: String, orderID: String) async throws -> SalesOrderCloseoutResponse {
        lastOrderID = orderID
        return try #require(closeout)
    }

    func salesOrderFundChanges(
        token: String,
        orderID: String,
        page: Int,
        pageSize: Int,
        category: SalesOrderFundChangeCategoryValue,
        direction: SalesOrderFundChangeDirectionFilterValue
    ) async throws -> SalesOrderFundChangePageResponse {
        lastOrderID = orderID
        lastFundQuery = (page, pageSize, category.rawValue, direction.rawValue)
        return try #require(fundPage)
    }

    func salesOrderFactoryShipmentContext(token: String, orderID: String) async throws -> SalesOrderFactoryShipmentContextResponse {
        lastOrderID = orderID
        return try #require(factoryContext)
    }

    func salesOrderWarehouseReceiptContext(token: String, orderID: String) async throws -> SalesOrderWarehouseReceiptContextResponse {
        lastOrderID = orderID
        return try #require(warehouseContext)
    }

    func salesOrderPendingPurchaseProducts(token: String, orderID: String) async throws -> SalesOrderPendingPurchaseProductsResponse {
        lastOrderID = orderID
        return try #require(pendingProducts)
    }

    func purchaseOrderCorrectionContext(token: String, orderID: String) async throws -> PurchaseCorrectionContextResponse {
        lastOrderID = orderID
        return try #require(correctionContext)
    }

    func purchaseOrderShippingMarkResolution(token: String, productMode: PurchaseOrderProductModeValue, supplierValue: String?) async throws -> PurchaseOrderShippingMarkResolutionResponse {
        throw NetworkError.transport
    }

    func purchaseOrderProductOptions(token: String, supplierValue: String, page: Int, pageSize: Int) async throws -> PurchaseOrderProductOptionsResponse {
        throw NetworkError.transport
    }

    func purchaseOrderSourceSalesOrderLines(token: String, orderID: String, productMode: PurchaseOrderProductModeValue, supplierValue: String?) async throws -> PurchaseOrderSourceSalesOrderLinesResponse {
        throw NetworkError.transport
    }

    func terminateSalesOrder(token: String, orderID: String, input: SalesOrderTerminationRequestInput) async throws -> SalesOrderDetailResponse {
        throw NetworkError.transport
    }

    func terminateSalesOrderWithoutPendingShipments(token: String, orderID: String, reason: String) async throws -> SalesOrderDetailResponse {
        throw NetworkError.transport
    }

    func reverseSalesOrderTermination(token: String, orderID: String, idempotencyKey: String, input: SalesOrderTerminationReversalRequestInput) async throws -> SalesOrderTerminationReversalResultResponse {
        lastReversalKey = idempotencyKey
        lastReversalInput = input
        if reverseError { throw NetworkError.transport }
        throw NetworkError.transport
    }

    func voidSalesOrderPayment(token: String, orderID: String, paymentID: String, input: SalesOrderPaymentVoidRequestInput) async throws -> SalesOrderDetailResponse {
        throw NetworkError.transport
    }

    func submitSalesOrderFactoryShipment(token: String, orderID: String, input: SalesOrderFactoryShipmentRequestInput) async throws -> FactoryShipmentResultResponse {
        throw NetworkError.transport
    }

    func submitSalesOrderWarehouseReceipt(token: String, orderID: String, input: SalesOrderWarehouseReceiptRequestInput) async throws -> SalesOrderWarehouseReceiptResultResponse {
        throw NetworkError.transport
    }

    func applyPurchaseCorrection(token: String, idempotencyKey: String, input: PurchaseCorrectionRequestInput) async throws -> PurchaseCorrectionResultResponse {
        lastCorrectionKey = idempotencyKey
        lastCorrectionInput = input
        throw NetworkError.transport
    }

    func createPurchaseOrder(token: String, idempotencyKey: String, input: PurchaseOrderCreateRequestInput) async throws -> PurchaseOrderDetailResponse {
        lastPurchaseKey = idempotencyKey
        lastPurchaseInput = input
        throw NetworkError.transport
    }

    func uploadPaymentRecipientImage(token: String, data: Data, fileName: String, mimeType: String) async throws -> PaymentRecipientImageUploadResponse {
        throw NetworkError.transport
    }
}
