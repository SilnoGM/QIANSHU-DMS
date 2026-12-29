import Auth
import Foundation
import Networking
import Testing
@testable import PurchaseOrders

@Suite("PurchaseOrdersService")
struct PurchaseOrdersServiceTests {
    private let tokenStore = PurchaseOrderTestTokenStore(token: "token-1")

    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        let decoder = JSONDecoder()
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let raw = try container.decode(String.self)
            if let date = formatter.date(from: raw) {
                return date
            }
            let fallback = ISO8601DateFormatter()
            if let date = fallback.date(from: raw) {
                return date
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "invalid date")
        }
        return try decoder.decode(type, from: Data(json.utf8))
    }

    @Test
    func listMapsPendingQueryAndResponse() async throws {
        let api = FakePurchaseOrdersAPI()
        api.page = try decode(PurchaseOrderPageResponse.self, Self.pageJSON)
        let service = PurchaseOrderService(api: api, tokenStore: tokenStore)
        let filter = PurchaseOrderFilter(
            viewMode: .pending,
            keyword: "  PO/2026  ",
            statusSelection: .awaitingShipment,
            supplier: PurchaseOrderSupplierOption(value: "supplier-a", label: "供应商A", isEnabled: true),
            purchaseType: .salesLinked,
            fulfillmentStatus: .preparing,
            paymentStatus: .partiallyPaid,
            orderDateFrom: "2026-12-01",
            orderDateTo: "2026-12-31"
        )
        let page = try await service.list(query: PurchaseOrderListQuery(
            viewMode: .pending,
            filter: filter,
            page: 2,
            pageSize: 50
        ))
        #expect(api.lastList?.token == "token-1")
        #expect(api.lastList?.view == .pending)
        #expect(api.lastList?.pendingTask == .awaitingShipment)
        #expect(api.lastList?.orderStatus == nil)
        #expect(api.lastList?.keyword == "PO/2026")
        #expect(api.lastList?.supplierValue == "supplier-a")
        #expect(api.lastList?.purchaseType == .salesLinked)
        #expect(api.lastList?.fulfillmentStatus == .preparing)
        #expect(api.lastList?.paymentStatus == .partiallyPaid)
        #expect(api.lastList?.orderDateFrom == "2026-12-01")
        #expect(api.lastList?.orderDateTo == "2026-12-31")
        #expect(api.lastList?.page == 2)
        #expect(api.lastList?.pageSize == 50)

        #expect(page.total == 1)
        let item = try #require(page.items.first)
        #expect(item.orderNo == "PO/20261228-0001")
        #expect(item.purchaseType == .salesLinked)
        #expect(item.productMode == .catalog)
        #expect(item.supplier.label == "供应商A")
        #expect(item.supplier.source == .dictionary)
        #expect(item.createdBy.displayName == "张三")
        #expect(item.lineSummary.summaryText == "共 1 项 · 共 2 件")
        #expect(item.lineSummary.previews.first?.mainImage?.mediaID == "media-1")
        #expect(item.orderStatus == .confirmed)
        #expect(item.fulfillmentStatus == .preparing)
        #expect(item.paymentStatus == .partiallyPaid)
        #expect(item.shippingMarks == ["MK1", "MK2"])
        #expect(item.paymentRecordSummary.totalCount == 2)
        #expect(item.documentSummary.count == 1)
        #expect(item.changeSummary.totalCount == 2)
        #expect(item.reviewSummary?.decision == .approved)
        #expect(item.rejection == nil)
        #expect(!item.isRejected)
        #expect(item.version == 3)
    }

    @Test
    func listMapsAllQueryAndStatusCountsIgnoresRejected() async throws {
        let api = FakePurchaseOrdersAPI()
        api.page = try decode(PurchaseOrderPageResponse.self, Self.pageJSON)
        api.counts = try decode(PurchaseOrderStatusCountsResponse.self, Self.countsJSON)
        let service = PurchaseOrderService(api: api, tokenStore: tokenStore)

        _ = try await service.list(query: PurchaseOrderListQuery(
            viewMode: .all,
            filter: PurchaseOrderFilter(viewMode: .all, statusSelection: .confirmed),
            page: 1,
            pageSize: 20
        ))
        #expect(api.lastList?.view == .all)
        #expect(api.lastList?.pendingTask == nil)
        #expect(api.lastList?.orderStatus == .confirmed)

        let counts = try await service.statusCounts(query: PurchaseOrderCountsQuery(
            viewMode: .pending,
            filter: PurchaseOrderFilter(viewMode: .pending)
        ))
        #expect(api.lastCounts?.view == .pending)
        #expect(api.lastCounts?.keyword == nil)
        #expect(counts.viewMode == .pending)
        #expect(counts.count(for: .awaitingShipment) == 3)
        #expect(counts.count(for: .awaitingPayment) == 2)
        #expect(counts.counts[.all] == nil)

        api.counts = try decode(PurchaseOrderStatusCountsResponse.self, Self.allCountsJSON)
        let allCounts = try await service.statusCounts(query: PurchaseOrderCountsQuery(
            viewMode: .all,
            filter: PurchaseOrderFilter(viewMode: .all)
        ))
        #expect(allCounts.count(for: .all) == 10)
        #expect(allCounts.count(for: .confirmed) == 4)
        #expect(allCounts.counts.count == 5)
        #expect(allCounts.counts[.all] == 10)
        // 派生 REJECTED 不属于两入口状态选项，忽略不产生多余 key。
        #expect(!allCounts.counts.keys.contains { $0.rawValue == "REJECTED" })
    }

    @Test
    func detailMapsAllSections() async throws {
        let api = FakePurchaseOrdersAPI()
        api.detail = try decode(PurchaseOrderDetailResponse.self, Self.detailJSON)
        let service = PurchaseOrderService(api: api, tokenStore: tokenStore)
        let detail = try await service.detail(id: "po-1")
        #expect(api.lastDetailID == "po-1")
        #expect(detail.orderNo == "PO/20261228-0001")
        #expect(detail.orderStatus == .cancelled)
        #expect(detail.isRejected)
        #expect(detail.rejection?.reason == "价格有误")
        #expect(detail.rejection?.rejectedBy.displayName == "李四")
        #expect(detail.paymentRecipientProfile?.accounts.first?.paymentMethodTitle == "支付宝")
        #expect(detail.paymentRecipientProfile?.accounts.first?.recipientName == "张三")
        #expect(detail.sourceSalesOrder?.orderNo == "SO/1")
        #expect(detail.sourceSalesOrderDisplayNo == "SO/1")
        #expect(detail.customerDisplayName == "陈先生")
        #expect(detail.amounts.lineSubtotalAmount == "2400.00")
        #expect(detail.amounts.purchaseTotalAmount == "2000.00")
        #expect(detail.amounts.paidAmount == "500.00")

        let line = try #require(detail.lines.first)
        #expect(line.lineType == .catalog)
        #expect(line.productNo == "P001")
        #expect(line.attributes.map(\.title) == ["颜色"])
        #expect(line.referencePurchaseUnitPriceAmount == "1234.5678")
        #expect(line.actualPurchaseUnitPriceAmount == "1200.00")
        #expect(line.hasReferencePriceDifference)
        #expect(line.description == "行备注")

        let part = try #require(detail.parts.first)
        #expect(part.displayNo == "PKG/1")
        #expect(part.status == .active)
        #expect(part.shippedBy?.displayName == "张三")
        #expect(part.warehouseReceivedBy?.displayName == "李四")
        #expect(part.itemsSummary == "第1行 × 2")
        #expect(part.trackingNo == "SF123")

        let payment = try #require(detail.payments.first)
        #expect(payment.paymentType == .deposit)
        #expect(payment.amount == "500.00")
        #expect(payment.isVoided)
        #expect(payment.voidedBy?.displayName == "李四")
        #expect(payment.voidReason == "账号错误")

        let document = try #require(detail.documents.first)
        #expect(document.documentType == .orderIssuanceVoucher)
        #expect(document.mediaType == .document)
        #expect(document.displayTitle == "采购单")
        #expect(document.detachedAt == nil)
        #expect(detail.activeDocuments.count == 1)

        let history = try #require(detail.statusHistory.first)
        #expect(history.dimension == .order)
        #expect(history.fromStatus == "PENDING_REVIEW")
        #expect(history.toStatus == "CANCELLED")
        #expect(history.changedBy.displayName == "李四")

        let revision = try #require(detail.amountRevisions.first)
        #expect(revision.oldPurchaseTotalAmount == "2500.00")
        #expect(revision.newPurchaseTotalAmount == "2400.00")
        #expect(revision.lineChanges.first?.productName == "破碎机")
        #expect(revision.changedBy.displayName == "张三")
    }

    @Test
    func phase2WriteMutationsMapRequestsAndResponses() async throws {
        let api = FakePurchaseOrdersAPI()
        api.detail = try decode(PurchaseOrderDetailResponse.self, Self.detailJSON)
        api.factoryResult = try decode(FactoryShipmentResultResponse.self, Self.factoryResultJSON)
        let service = PurchaseOrderService(api: api, tokenStore: tokenStore)

        let factorySubmission = PurchaseOrderFactoryShipmentSubmission(
            expectedVersion: 4,
            parts: [
                PurchaseOrderFactoryShipmentPartSubmission(
                    partID: "part-1",
                    destinationWarehouseValue: "WH-1",
                    trackingNo: "SF123"
                ),
                PurchaseOrderFactoryShipmentPartSubmission(
                    partID: "part-2",
                    destinationWarehouseValue: "WH-2",
                    trackingNo: nil
                ),
            ],
            reason: "工厂直发"
        )
        let result = try await service.submitFactoryShipment(orderID: "po-1", submission: factorySubmission)
        #expect(api.lastFactoryShipment?.orderID == "po-1")
        #expect(api.lastFactoryShipment?.expectedVersion == 4)
        #expect(api.lastFactoryShipment?.partIDs == ["part-1", "part-2"])
        #expect(api.lastFactoryShipment?.destinationWarehouses.map(\.partID) == ["part-1", "part-2"])
        #expect(api.lastFactoryShipment?.destinationWarehouses.map(\.warehouseValue) == ["WH-1", "WH-2"])
        #expect(api.lastFactoryShipment?.trackingNumbers.map(\.partID) == ["part-1"])
        #expect(api.lastFactoryShipment?.trackingNumbers.first?.trackingNo == "SF123")
        #expect(api.lastFactoryShipment?.reason == "工厂直发")
        #expect(result.changedPurchaseOrderCount == 1)
        #expect(result.salesOrderAdvanced == true)
        #expect(result.successMessage == "所选货件已发货，关联销售订单已进入陆运中")

        let receiptSubmission = PurchaseOrderWarehouseReceiptSubmission(
            expectedVersion: 5,
            partIDs: ["part-1"],
            receivedAt: Date(timeIntervalSince1970: 1_800_000_000),
            remark: "已到仓"
        )
        let updatedByReceipt = try await service.submitWarehouseReceipt(
            orderID: "po-1",
            submission: receiptSubmission
        )
        #expect(api.lastWarehouseReceipt?.orderID == "po-1")
        #expect(api.lastWarehouseReceipt?.expectedVersion == 5)
        #expect(api.lastWarehouseReceipt?.partIDs == ["part-1"])
        #expect(api.lastWarehouseReceipt?.receivedAt == Date(timeIntervalSince1970: 1_800_000_000))
        #expect(api.lastWarehouseReceipt?.remark == "已到仓")
        #expect(updatedByReceipt.id == "po-1")

        let updatedByCancel = try await service.cancelOrder(orderID: "po-1", reason: "误建采购")
        #expect(api.lastCancel?.orderID == "po-1")
        #expect(api.lastCancel?.reason == "误建采购")
        #expect(updatedByCancel.id == "po-1")
    }

    @Test
    func supplierOptionsBinaryReadsAndErrors() async throws {
        let api = FakePurchaseOrdersAPI()
        api.dictionary = try decode(DictionaryCatalogResponse.self, Self.dictionaryJSON)
        api.paymentDictionary = try decode(DictionaryCatalogResponse.self, Self.paymentDictionaryJSON)
        api.imageData = Data([1, 2, 3])
        api.documentData = Data([4, 5])
        let service = PurchaseOrderService(api: api, tokenStore: tokenStore)

        let suppliers = try await service.supplierOptions()
        #expect(api.lastDictionaryCode == "service_provider.supplier")
        #expect(suppliers.map(\.value) == ["supplier-a", "supplier-b"])
        #expect(suppliers.map(\.isEnabled) == [true, false])
        #expect(suppliers.last?.title == "旧供应商（已停用）")

        let methods = try await service.paymentMethodOptions()
        #expect(api.lastPaymentDictionaryCode == "payment.method")
        #expect(methods.map(\.value) == ["BANK_TRANSFER", "ALIPAY"])
        #expect(methods.map(\.label) == ["银行转账", "支付宝"])

        let image = try await service.linePreviewImageData(orderID: "po-1", lineID: "line-1", mediaID: "media-1")
        #expect(image == Data([1, 2, 3]))
        #expect(api.lastImageArgs?.orderID == "po-1")
        #expect(api.lastImageArgs?.lineID == "line-1")
        #expect(api.lastImageArgs?.mediaID == "media-1")

        let document = try await service.documentData(orderID: "po-1", documentID: "doc-1")
        #expect(document == Data([4, 5]))
        #expect(api.lastDocumentArgs?.orderID == "po-1")
        #expect(api.lastDocumentArgs?.documentID == "doc-1")

        let noToken = PurchaseOrderService(api: api, tokenStore: PurchaseOrderTestTokenStore(token: nil))
        await #expect(throws: PurchaseOrderError.missingToken) {
            _ = try await noToken.detail(id: "po-1")
        }

        api.detailError = NetworkError.api(APIErrorResponse(
            statusCode: 404,
            code: "PURCHASE_ORDER_NOT_FOUND",
            message: "采购单不存在",
            fieldErrors: [:],
            requestId: nil
        ))
        do {
            _ = try await service.detail(id: "po-1")
            Issue.record("应抛出 404")
        }
        catch let error as PurchaseOrderError {
            #expect(error.isNotFound)
            #expect(error.userMessage == "采购单不存在")
        }
        catch {
            Issue.record("错误类型不符：\(error)")
        }
    }

    // MARK: - 夹具

    private static let pageJSON = """
    {
      "items": [{
        "reviewSummary": {"decision":"APPROVED","reviewedAt":"2026-12-27T09:00:00Z","reviewedBy":{"id":"u2","displayName":"李四"},"reason":"通过"},
        "rejection": null,
        "paymentRecordSummary": {"totalCount":2,"count":1,"byType":[{"paymentType":"DEPOSIT","count":1,"amount":"500.00"}]},
        "documentSummary": {"count":1,"byType":[{"documentType":"ORDER_ISSUANCE_VOUCHER","count":1}]},
        "changeSummary": {"statusCount":1,"amountCount":1,"latest":null},
        "id":"po-1","orderNo":"PO/20261228-0001","purchaseType":"SALES_LINKED","productMode":"CATALOG",
        "salesOrderNo":"SO/1","customerName":"陈先生",
        "supplier":{"source":"DICTIONARY","value":"supplier-a","label":"供应商A","tone":"DEFAULT","known":true,"effectiveEnabled":true},
        "createdBy":{"id":"u1","displayName":"张三","avatarUrl":"/avatar/u1"},
        "lineSummary":{"lineCount":1,"totalQuantity":2,"previews":[{"lineId":"line-1","productName":"破碎机","mainImage":{"id":"media-1","contentUrl":"/api/content"}}]},
        "orderDate":"2026-12-27","currencyCode":"CNY",
        "purchaseTotalAmount":"2000.00","depositDueAmount":"500.00","balanceDueAmount":"1500.00","paidAmount":"500.00","outstandingAmount":"1500.00",
        "orderStatus":"CONFIRMED","fulfillmentStatus":"PREPARING","paymentStatus":"PARTIALLY_PAID",
        "shippingMarkText":"MK1","shippingMarks":["MK1","MK2"],
        "partCount":2,"shippedPartCount":1,"pendingPartCount":1,"warehouseReceivedPartCount":0,"pendingWarehousePartCount":1,
        "remark":"尽快安排","version":3,"createdAt":"2026-12-27T10:00:00Z","updatedAt":"2026-12-27T11:00:00Z"
      }],
      "summariesByCurrency": [],
      "page": 2, "pageSize": 50, "total": 1
    }
    """

    private static let countsJSON = """
    {"view":"pending","items":[
      {"value":"AWAITING_REVIEW","count":1},
      {"value":"AWAITING_SHIPMENT","count":3},
      {"value":"AWAITING_WAREHOUSE","count":0},
      {"value":"AWAITING_PAYMENT","count":2}
    ]}
    """

    private static let allCountsJSON = """
    {"view":"all","items":[
      {"value":"ALL","count":10},
      {"value":"PENDING_REVIEW","count":1},
      {"value":"CONFIRMED","count":4},
      {"value":"COMPLETED","count":3},
      {"value":"CANCELLED","count":2},
      {"value":"REJECTED","count":1}
    ]}
    """

    private static let detailJSON = """
    {
      "reviewSummary": null,
      "rejection": {"rejectedAt":"2026-12-27T12:00:00Z","rejectedBy":{"id":"u2","displayName":"李四"},"reason":"价格有误"},
      "paymentRecordSummary": {"totalCount":1,"count":0,"byType":[]},
      "documentSummary": {"count":1,"byType":[]},
      "changeSummary": {"statusCount":1,"amountCount":1,"latest":null},
      "id":"po-1","orderNo":"PO/20261228-0001","purchaseType":"SALES_LINKED","productMode":"CATALOG",
      "salesOrderNo":"SO/1","customerName":"陈先生",
      "supplier":{"source":"DICTIONARY","value":"supplier-a","label":"供应商A","tone":"DEFAULT","known":true,"effectiveEnabled":true},
      "createdBy":{"id":"u1","displayName":"张三"},
      "lineSummary":{"lineCount":1,"totalQuantity":2,"previews":[{"lineId":"line-1","productName":"破碎机","mainImage":{"id":"media-1","contentUrl":"/api/content"}}]},
      "orderDate":"2026-12-27","currencyCode":"CNY",
      "purchaseTotalAmount":"2000.00","depositDueAmount":"500.00","balanceDueAmount":"1500.00","paidAmount":"500.00","outstandingAmount":"1500.00",
      "orderStatus":"CANCELLED","fulfillmentStatus":"ORDERED","paymentStatus":"PARTIALLY_PAID",
      "shippingMarkText":"MK1","shippingMarks":["MK1"],
      "partCount":1,"shippedPartCount":1,"pendingPartCount":0,"warehouseReceivedPartCount":1,"pendingWarehousePartCount":0,
      "remark":"尽快安排","version":4,"createdAt":"2026-12-27T10:00:00Z","updatedAt":"2026-12-27T11:00:00Z",
      "paymentRecipientProfile":{"id":"profile-1","version":1,"accounts":[{"id":"acc-1","paymentMethod":"ALIPAY","recipientName":"张三","qrContentUrl":"/api/qr"}]},
      "parts":[{"id":"part-1","shipmentNo":"PKG/1","partNumber":1,"status":"ACTIVE","shippingMarkText":"MK1",
        "shippedAt":"2026-12-27T12:00:00Z","shippedBy":{"id":"u1","displayName":"张三"},
        "trackingNo":"SF123","destinationWarehouseValue":"WH-1",
        "warehouseReceivedAt":"2026-12-27T14:00:00Z","warehouseReceivedBy":{"id":"u2","displayName":"李四"},
        "items":[{"purchaseOrderLineId":"line-1","lineNumber":1,"quantity":2}]}],
      "sourceSalesOrder":{"id":"so-1","orderNo":"SO/1","customerName":"陈先生","issuerPrefix":"谢"},
      "amounts":{"lineSubtotalAmount":"2400.00","purchaseTotalAmount":"2000.00","depositDueAmount":"500.00","balanceDueAmount":"1500.00","paidAmount":"500.00","outstandingAmount":"1500.00"},
      "lines":[{"id":"line-1","lineNumber":1,"lineType":"CATALOG","productId":"product-1","sourceSalesOrderLineId":"sol-1","productNo":"P001","productName":"破碎机",
        "productAttributes":[{"颜色":"红"}],"description":"行备注","referencePurchaseUnitPriceAmount":"1234.5678","actualPurchaseUnitPriceAmount":"1200.00","quantity":2,"lineTotalAmount":"2400.00"}],
      "payments":[{"id":"pay-1","paymentType":"DEPOSIT","amount":"500.00","paidAt":"2026-12-27T09:30:00Z","paymentMethod":"BANK_TRANSFER","remark":"首款",
        "createdBy":{"id":"u1","displayName":"张三"},"createdAt":"2026-12-27T09:35:00Z","voidedAt":"2026-12-27T10:00:00Z","voidedBy":{"id":"u2","displayName":"李四"},"voidReason":"账号错误"}],
      "documents":[{"id":"doc-1","mediaAssetId":"asset-1","documentType":"ORDER_ISSUANCE_VOUCHER","title":"采购单","originalFilename":"po.pdf","mimeType":"application/pdf","mediaType":"DOCUMENT","sizeBytes":"1024","contentUrl":"/api/doc",
        "createdBy":{"id":"u1","displayName":"张三"},"createdAt":"2026-12-27T09:40:00Z"}],
      "statusHistory":[{"id":"h1","dimension":"ORDER","fromStatus":"PENDING_REVIEW","toStatus":"CANCELLED","reason":"价格有误","changedBy":{"id":"u2","displayName":"李四"},"changedAt":"2026-12-27T12:00:00Z"}],
      "amountRevisions":[{"id":"r1","oldLineSubtotalAmount":"2500.00","oldPurchaseTotalAmount":"2500.00","oldDepositDueAmount":"500.00","oldBalanceDueAmount":"2000.00",
        "newLineSubtotalAmount":"2400.00","newPurchaseTotalAmount":"2400.00","newDepositDueAmount":"500.00","newBalanceDueAmount":"1900.00",
        "lineChanges":[{"lineId":"line-1","lineNumber":1,"productName":"破碎机","productNo":"P001","quantity":2,"oldUnitPriceAmount":"1250.00","newUnitPriceAmount":"1200.00","oldLineTotalAmount":"2500.00","newLineTotalAmount":"2400.00"}],
        "reason":"调价","changedBy":{"id":"u1","displayName":"张三"},"changedAt":"2026-12-27T09:00:00Z"}]
    }
    """

    private static let dictionaryJSON = """
    {"code":"service_provider.supplier","name":"供应商","enabled":true,"items":[
      {"value":"supplier-a","label":"供应商A","tone":"DEFAULT","enabled":true,"effectiveEnabled":true,"sortOrder":1},
      {"value":"supplier-b","label":"旧供应商","tone":"DEFAULT","enabled":false,"effectiveEnabled":false,"sortOrder":2}
    ]}
    """

    private static let factoryResultJSON = """
    {
      "purchaseOrders": [{"id":"po-1","orderNo":"PO/1","fulfillmentStatus":"SHIPPED","changed":true}],
      "changedPurchaseOrderCount": 1,
      "alreadySatisfiedCount": 0,
      "remainingPendingShipmentCount": 0,
      "salesOrder": {"id":"so-1","orderNo":"SO/1","fulfillmentStatus":"LAND_TRANSIT","advancedToLandTransit":true}
    }
    """

    private static let paymentDictionaryJSON = """
    {"code":"payment.method","name":"付款方式","enabled":true,"items":[
      {"value":"BANK_TRANSFER","label":"银行转账","tone":"DEFAULT","enabled":true,"effectiveEnabled":true,"sortOrder":1},
      {"value":"ALIPAY","label":"支付宝","tone":"DEFAULT","enabled":true,"effectiveEnabled":true,"sortOrder":2}
    ]}
    """
}

private final class PurchaseOrderTestTokenStore: TokenStoring, @unchecked Sendable {
    let token: String?

    init(token: String?) {
        self.token = token
    }

    func read() throws -> String? { token }
    func save(_ token: String) throws {}
    func delete() throws {}
}

private final class FakePurchaseOrdersAPI: PurchaseOrdersAPI, @unchecked Sendable {
    struct ListCall {
        let token: String
        let view: PurchaseOrderListViewValue
        let pendingTask: PurchaseOrderPendingTaskValue?
        let orderStatus: PurchaseOrderOrderStatusValue?
        let keyword: String?
        let supplierValue: String?
        let purchaseType: PurchaseOrderPurchaseTypeValue?
        let fulfillmentStatus: PurchaseOrderFulfillmentStatusValue?
        let paymentStatus: PurchaseOrderPaymentStatusValue?
        let orderDateFrom: String?
        let orderDateTo: String?
        let page: Int
        let pageSize: Int
    }

    struct CountsCall {
        let view: PurchaseOrderListViewValue
        let keyword: String?
        let supplierValue: String?
        let purchaseType: PurchaseOrderPurchaseTypeValue?
        let fulfillmentStatus: PurchaseOrderFulfillmentStatusValue?
        let paymentStatus: PurchaseOrderPaymentStatusValue?
        let orderDateFrom: String?
        let orderDateTo: String?
    }

    var page: PurchaseOrderPageResponse?
    var counts: PurchaseOrderStatusCountsResponse?
    var detail: PurchaseOrderDetailResponse?
    var detailError: NetworkError?
    var dictionary: DictionaryCatalogResponse?
    var paymentDictionary: DictionaryCatalogResponse?
    var imageData = Data()
    var documentData = Data()
    var factoryResult: FactoryShipmentResultResponse?

    private(set) var lastList: ListCall?
    private(set) var lastCounts: CountsCall?
    private(set) var lastDetailID: String?
    private(set) var lastDictionaryCode: String?
    private(set) var lastPaymentDictionaryCode: String?
    private(set) var lastImageArgs: (orderID: String, lineID: String, mediaID: String)?
    private(set) var lastDocumentArgs: (orderID: String, documentID: String)?
    private(set) var lastFactoryShipment: (
        orderID: String,
        expectedVersion: Int,
        partIDs: [String],
        destinationWarehouses: [PurchaseOrderFactoryShipmentDestinationInput],
        trackingNumbers: [PurchaseOrderFactoryShipmentTrackingInput],
        reason: String?
    )?
    private(set) var lastWarehouseReceipt: (
        orderID: String,
        expectedVersion: Int,
        partIDs: [String],
        receivedAt: Date?,
        remark: String?
    )?
    private(set) var lastCancel: (orderID: String, reason: String)?

    func listPurchaseOrders(
        token: String,
        view: PurchaseOrderListViewValue,
        pendingTask: PurchaseOrderPendingTaskValue?,
        orderStatus: PurchaseOrderOrderStatusValue?,
        keyword: String?,
        supplierValue: String?,
        purchaseType: PurchaseOrderPurchaseTypeValue?,
        fulfillmentStatus: PurchaseOrderFulfillmentStatusValue?,
        paymentStatus: PurchaseOrderPaymentStatusValue?,
        orderDateFrom: String?,
        orderDateTo: String?,
        page: Int,
        pageSize: Int
    ) async throws -> PurchaseOrderPageResponse {
        lastList = ListCall(
            token: token,
            view: view,
            pendingTask: pendingTask,
            orderStatus: orderStatus,
            keyword: keyword,
            supplierValue: supplierValue,
            purchaseType: purchaseType,
            fulfillmentStatus: fulfillmentStatus,
            paymentStatus: paymentStatus,
            orderDateFrom: orderDateFrom,
            orderDateTo: orderDateTo,
            page: page,
            pageSize: pageSize
        )
        return try #require(self.page)
    }

    func purchaseOrderStatusCounts(
        token: String,
        view: PurchaseOrderListViewValue,
        keyword: String?,
        supplierValue: String?,
        purchaseType: PurchaseOrderPurchaseTypeValue?,
        fulfillmentStatus: PurchaseOrderFulfillmentStatusValue?,
        paymentStatus: PurchaseOrderPaymentStatusValue?,
        orderDateFrom: String?,
        orderDateTo: String?
    ) async throws -> PurchaseOrderStatusCountsResponse {
        lastCounts = CountsCall(
            view: view,
            keyword: keyword,
            supplierValue: supplierValue,
            purchaseType: purchaseType,
            fulfillmentStatus: fulfillmentStatus,
            paymentStatus: paymentStatus,
            orderDateFrom: orderDateFrom,
            orderDateTo: orderDateTo
        )
        return try #require(self.counts)
    }

    func getPurchaseOrder(token: String, id: String) async throws -> PurchaseOrderDetailResponse {
        lastDetailID = id
        if let detailError { throw detailError }
        return try #require(detail)
    }

    func purchaseOrderProductPreviewImageData(
        token: String,
        orderID: String,
        lineID: String,
        productMediaID: String
    ) async throws -> Data {
        lastImageArgs = (orderID, lineID, productMediaID)
        return imageData
    }

    func purchaseOrderDocumentData(token: String, orderID: String, documentID: String) async throws -> Data {
        lastDocumentArgs = (orderID, documentID)
        return documentData
    }

    func submitPurchaseOrderFactoryShipment(
        token: String,
        orderID: String,
        expectedVersion: Int,
        partIDs: [String],
        destinationWarehouses: [PurchaseOrderFactoryShipmentDestinationInput],
        trackingNumbers: [PurchaseOrderFactoryShipmentTrackingInput],
        reason: String?
    ) async throws -> FactoryShipmentResultResponse {
        lastFactoryShipment = (orderID, expectedVersion, partIDs, destinationWarehouses, trackingNumbers, reason)
        return try #require(factoryResult)
    }

    func submitPurchaseOrderWarehouseReceipt(
        token: String,
        orderID: String,
        expectedVersion: Int,
        partIDs: [String],
        receivedAt: Date?,
        remark: String?
    ) async throws -> PurchaseOrderDetailResponse {
        lastWarehouseReceipt = (orderID, expectedVersion, partIDs, receivedAt, remark)
        return try #require(detail)
    }

    func cancelPurchaseOrder(
        token: String,
        orderID: String,
        reason: String
    ) async throws -> PurchaseOrderDetailResponse {
        lastCancel = (orderID, reason)
        return try #require(detail)
    }

    func dictionaryCatalog(token: String, code: String) async throws -> DictionaryCatalogResponse {
        if code == "payment.method" {
            lastPaymentDictionaryCode = code
            return try #require(paymentDictionary)
        }
        lastDictionaryCode = code
        return try #require(dictionary)
    }
}
