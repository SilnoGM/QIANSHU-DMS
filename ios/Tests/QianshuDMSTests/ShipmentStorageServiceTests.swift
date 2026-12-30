import Auth
import Foundation
import Networking
import Testing
@testable import ShipmentStorage

@Suite("ShipmentStorageService")
struct ShipmentStorageServiceTests {
    private let tokenStore = ShipmentStorageTestTokenStore(token: "token-1")

    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let value = try container.decode(String.self)
            let fractional = ISO8601DateFormatter()
            fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = fractional.date(from: value) {
                return date
            }
            let plain = ISO8601DateFormatter()
            plain.formatOptions = [.withInternetDateTime]
            if let date = plain.date(from: value) {
                return date
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid date")
        }
        return try decoder.decode(type, from: Data(json.utf8))
    }

    @Test
    func listMapsQueryAndRecordFields() async throws {
        let api = FakeShipmentStorageAPI()
        api.pageResult = try decode(ShipmentStoragePageResponse.self, Self.pageJSON)
        let service = ShipmentStorageService(api: api, tokenStore: tokenStore)
        let page = try await service.list(query: ShipmentStorageQuery(
            page: 2,
            pageSize: 20,
            keyword: "PKG",
            status: .inStorage,
            locationScope: .mainland,
            warehouseValue: "WH-1"
        ))
        let call = try #require(api.lastList)
        #expect(call.token == "token-1")
        #expect(call.status == .inStorage)
        #expect(call.locationScope == .mainland)
        #expect(call.warehouseValue == "WH-1")
        #expect(call.keyword == "PKG")
        #expect(call.page == 2)
        #expect(call.pageSize == 20)
        #expect(page.page == 1)
        #expect(page.pageSize == 20)
        #expect(page.total == 1)
        let record = try #require(page.items.first)
        #expect(record.id == "rec-1")
        #expect(record.shipmentID == "ship-1")
        #expect(record.status == .inStorage)
        #expect(record.locationScope == .mainland)
        #expect(record.warehouseValue == "WH-1")
        #expect(record.warehouseLabel == "内地仓A")
        #expect(record.shipmentNo == "PKG/1")
        #expect(record.shippingMarkText == "M-1")
        #expect(record.containerMarks == ["J-1", "J-2"])
        #expect(record.lineSummary.lineCount == 2)
        #expect(record.lineSummary.totalQuantity == 3)
        #expect(record.lineSummary.previews.count == 2)
        let first = try #require(record.lineSummary.previews.first)
        #expect(first.lineID == "line-1")
        #expect(first.lineType == .catalog)
        #expect(first.productNo == "P-001")
        #expect(first.mainImage?.id == "media-1")
        #expect(first.mainImage?.contentURL == "/api/shipment-storage/rec-1/lines/line-1/main-image/media-1/content")
        #expect(record.lineSummary.previews[1].lineType == .custom)
        #expect(record.lineSummary.previews[1].mainImage == nil)
        #expect(record.originPurchaseOrderNo == "PO/1")
        #expect(record.originPurchaseCreator?.displayName == "采购员")
        #expect(record.originSalesOrderNo == "SO/1")
        #expect(record.originIssuer?.displayName == "出单人")
        #expect(record.originIssuer?.avatarURL == "/api/profile/avatar")
        #expect(record.originCustomerName == "客户甲")
        #expect(record.originSalesOrderID == "so-id")
        #expect(record.originIssuerUserID == "u2")
        #expect(record.cost.purchaseCostCny == "1600.00")
        #expect(record.cost.packagingCostCny == "30.00")
        #expect(record.cost.totalCostCny == "1630.00")
        #expect(record.claimRequest?.id == "req-1")
        #expect(record.claimRequest?.applicant.displayName == "申请人")
        #expect(record.claimRequest?.targetSalesOrderNo == "SO/2")
        #expect(record.claimRequest?.createdAt == Self.isoDate("2026-12-22T08:00:00.000Z"))
        #expect(record.createdAt == Self.isoDate("2026-12-22T07:59:16.742Z"))
    }

    @Test
    func statusCountsMapsAllStatusesWithoutStatusFilter() async throws {
        let api = FakeShipmentStorageAPI()
        api.countsResult = try decode(
            ShipmentStorageStatusCountsResponse.self,
            """
            {"items":[
              {"value":"ALL","count":55},
              {"value":"IN_STORAGE","count":1},
              {"value":"CLAIMED","count":51},
              {"value":"VOIDED","count":3}
            ]}
            """
        )
        let service = ShipmentStorageService(api: api, tokenStore: tokenStore)
        let counts = try await service.statusCounts(query: ShipmentStorageStatusQuery(
            keyword: "J-1",
            locationScope: .overseas,
            warehouseValue: "RF_LK"
        ))
        let call = try #require(api.lastCounts)
        #expect(call.token == "token-1")
        #expect(call.locationScope == .overseas)
        #expect(call.warehouseValue == "RF_LK")
        #expect(call.keyword == "J-1")
        #expect(counts == ShipmentStorageStatusCounts(all: 55, inStorage: 1, claimed: 51, voided: 3))
    }

    @Test
    func detailMapsContainerItemsEventsTransfersAndProductImage() async throws {
        let api = FakeShipmentStorageAPI()
        api.detailResult = try decode(ShipmentStorageDetailResponse.self, Self.detailJSON)
        api.imageResult = Data([0xFF, 0xD8, 0xFF])
        let service = ShipmentStorageService(api: api, tokenStore: tokenStore)
        let detail = try await service.detail(id: "rec-1")
        #expect(api.lastDetail == "rec-1")
        #expect(detail.record.id == "rec-1")
        #expect(detail.containerLoadingItems.count == 1)
        let item = try #require(detail.containerLoadingItems.first)
        #expect(item.version == 1)
        #expect(item.lineNumber == 1)
        #expect(item.oceanShippingMarkText == "J-1")
        #expect(item.goodsName == "产品甲")
        #expect(item.packageCount == 2)
        #expect(item.packageUnit == "箱")
        #expect(item.grossWeightKg == "11.00")
        #expect(item.lengthCm == "37")
        #expect(item.widthCm == "34")
        #expect(item.heightCm == "35")
        #expect(item.volumeCai == "1.55")
        #expect(item.chargeableVolumeCai == 2)
        #expect(item.reportedVolumeCai == nil)
        #expect(item.recipientName == "收件人甲")
        #expect(item.recipientPhone == "0900000001")
        #expect(item.recipientAddress == "地址甲")
        #expect(item.codAmountTwd == "100.00")
        #expect(item.warehouseReceiptReference == "RECEIPT-1")
        #expect(item.remark == "备注甲")
        #expect(item.containerBatch.containerBatchName == "0305柜")
        #expect(item.containerBatch.containerBatchNo == "CTN/2026-001")
        #expect(item.containerBatch.loadingDate == "2026-03-05")

        #expect(detail.locationEvents.count == 1)
        let event = try #require(detail.locationEvents.first)
        #expect(event.sequence == 1)
        #expect(event.fromLocationScope == .overseas)
        #expect(event.fromWarehouseValue == "RF_TZ")
        #expect(event.fromWarehouseLabel == "瑞锋-台中仓")
        #expect(event.locationScope == .overseas)
        #expect(event.warehouseValue == "RF_LK")
        #expect(event.warehouseLabel == "瑞锋-林口仓")
        #expect(event.reason == "移仓")
        #expect(event.occurredAt == Self.isoDate("2026-10-29T01:00:00.000Z"))

        #expect(detail.costTransfers.count == 2)
        let transfer = detail.costTransfers[0]
        #expect(transfer.direction == .release)
        #expect(transfer.amountCny == "100.00")
        #expect(transfer.batchNos == ["B-1"])
        #expect(detail.costTransfers[1].direction == .releaseReversal)

        let imageData = try await service.productImageData(
            storageRecordID: "rec-1",
            lineID: "line-1",
            productMediaID: "media-1"
        )
        #expect(imageData == Data([0xFF, 0xD8, 0xFF]))
        #expect(api.lastImage?.token == "token-1")
        #expect(api.lastImage?.recordID == "rec-1")
        #expect(api.lastImage?.lineID == "line-1")
        #expect(api.lastImage?.mediaID == "media-1")
    }

    @Test
    func warehouseDictionariesFilterEffectiveEnabledAndMapCodes() async throws {
        let api = FakeShipmentStorageAPI()
        api.dictionaryResults = [
            "mainland.warehouse": try decode(DictionaryCatalogResponse.self, Self.mainlandDictionaryJSON),
            "overseas.warehouse": try decode(DictionaryCatalogResponse.self, Self.overseasDictionaryJSON),
        ]
        let service = ShipmentStorageService(api: api, tokenStore: tokenStore)
        let dictionaries = try await service.warehouseDictionaries()
        #expect(Set(api.dictionaryCodes) == Set(["mainland.warehouse", "overseas.warehouse"]))
        #expect(dictionaries.mainland.map(\.value) == ["WH-1"])
        #expect(dictionaries.mainland.map(\.label) == ["顺联航 B5"])
        #expect(dictionaries.overseas.map(\.value) == ["RF_LK"])
        #expect(dictionaries.options(for: .all).map(\.value) == ["WH-1", "RF_LK"])
        #expect(dictionaries.options(for: .mainland).map(\.value) == ["WH-1"])
        #expect(dictionaries.options(for: .overseas).map(\.value) == ["RF_LK"])
    }

    @Test
    func claimCreateAndWithdrawMapPayloadAndClassifyErrors() async throws {
        let api = FakeShipmentStorageAPI()
        let service = ShipmentStorageService(api: api, tokenStore: tokenStore)
        try await service.createClaimRequest(
            storageRecordID: "rec-1",
            submission: ShipmentStorageClaimSubmission(
                salesOrderID: "order-1",
                lines: [
                    ShipmentStorageClaimLinePayload(
                        purchaseOrderLineID: "src-1",
                        salesOrderLineID: "line-1",
                        quantity: 2
                    ),
                    ShipmentStorageClaimLinePayload(
                        purchaseOrderLineID: "src-2",
                        salesOrderLineID: "line-2",
                        quantity: 1,
                        productMatchOverride: true,
                        productMatchNote: "同一产品"
                    ),
                ],
                containerChanges: [
                    ShipmentStorageClaimContainerChangePayload(
                        loadingItemID: "ci-1",
                        expectedVersion: 2,
                        recipientName: "陈先生",
                        recipientPhone: "0912345678",
                        recipientAddress: "新地址",
                        codTouched: false,
                        codAmountTwd: nil
                    ),
                    ShipmentStorageClaimContainerChangePayload(
                        loadingItemID: "ci-2",
                        expectedVersion: 3,
                        recipientName: "陈先生",
                        recipientPhone: "0912345678",
                        recipientAddress: "新地址",
                        codTouched: true,
                        codAmountTwd: nil
                    ),
                ],
                requestKey: "key-1"
            )
        )
        let call = try #require(api.lastClaimCreate)
        #expect(call.token == "token-1")
        #expect(call.recordID == "rec-1")
        #expect(call.input.salesOrderID == "order-1")
        #expect(call.input.requestKey == "key-1")
        #expect(call.input.lines.count == 2)
        #expect(call.input.lines[0].productMatchOverride == nil)
        #expect(call.input.lines[1].productMatchOverride == true)
        #expect(call.input.lines[1].productMatchNote == "同一产品")
        #expect(call.input.containerChanges.count == 2)
        #expect(call.input.containerChanges[0].codTouched == false)
        #expect(call.input.containerChanges[0].codAmountTwd == nil)
        #expect(call.input.containerChanges[1].codTouched == true)
        #expect(call.input.containerChanges[1].codAmountTwd == nil)

        try await service.withdrawClaimRequest(storageRecordID: "rec-1", requestID: "req-1")
        let withdraw = try #require(api.lastClaimWithdraw)
        #expect(withdraw.token == "token-1")
        #expect(withdraw.recordID == "rec-1")
        #expect(withdraw.requestID == "req-1")

        api.claimCreateError = .api(APIErrorResponse(
            statusCode: 409,
            code: "SHIPMENT_STORAGE_CLAIM_REQUEST_EXISTS",
            message: "该货件已有进行中的调货申请",
            fieldErrors: [:],
            requestId: nil
        ))
        do {
            try await service.createClaimRequest(
                storageRecordID: "rec-1",
                submission: ShipmentStorageClaimSubmission(
                    salesOrderID: "order-1",
                    lines: [],
                    containerChanges: [],
                    requestKey: "key-2"
                )
            )
            Issue.record("应抛出 409")
        }
        catch let error as ShipmentStorageError {
            #expect(error.isConflict)
            #expect(!error.isOutcomeUnknown)
            #expect(error.userMessage == "该货件已有进行中的调货申请")
        }

        api.claimWithdrawError = .api(APIErrorResponse(
            statusCode: 503,
            code: "SERVICE_UNAVAILABLE",
            message: "服务暂不可用",
            fieldErrors: [:],
            requestId: nil
        ))
        do {
            try await service.withdrawClaimRequest(storageRecordID: "rec-1", requestID: "req-1")
            Issue.record("应抛出 503")
        }
        catch let error as ShipmentStorageError {
            #expect(error.isOutcomeUnknown)
            #expect(error.userMessage == "服务暂不可用")
        }

        api.claimWithdrawError = .transport
        do {
            try await service.withdrawClaimRequest(storageRecordID: "rec-1", requestID: "req-1")
            Issue.record("应抛出传输错误")
        }
        catch let error as ShipmentStorageError {
            #expect(error.isOutcomeUnknown)
        }

        api.claimCreateError = .api(APIErrorResponse(
            statusCode: 403,
            code: "SHIPMENT_STORAGE_CLAIM_REQUEST_SALES_ORDER_FORBIDDEN",
            message: "只能选择本人负责的销售订单",
            fieldErrors: [:],
            requestId: nil
        ))
        do {
            try await service.createClaimRequest(
                storageRecordID: "rec-1",
                submission: ShipmentStorageClaimSubmission(
                    salesOrderID: "order-1",
                    lines: [],
                    containerChanges: [],
                    requestKey: "key-3"
                )
            )
            Issue.record("应抛出 403")
        }
        catch let error as ShipmentStorageError {
            #expect(error.isForbidden)
            #expect(!error.isOutcomeUnknown)
            #expect(error.apiError?.message == "只能选择本人负责的销售订单")
        }
    }

    @Test
    func errorsNormalizeAndMissingTokenReported() async throws {
        let api = FakeShipmentStorageAPI()
        api.listError = .transport
        let service = ShipmentStorageService(api: api, tokenStore: tokenStore)
        do {
            _ = try await service.list(query: ShipmentStorageLogic.makeQuery(
                page: 1,
                keyword: nil,
                statusTab: .inStorage,
                scopeFilter: .all,
                warehouseValue: nil
            ))
            Issue.record("应抛出传输错误")
        }
        catch let error as ShipmentStorageError {
            #expect(error.userMessage == NetworkError.transport.userMessage)
        }

        api.detailError = .api(APIErrorResponse(
            statusCode: 404,
            code: "SHIPMENT_STORAGE_NOT_FOUND",
            message: "寄仓记录不存在",
            fieldErrors: [:],
            requestId: nil
        ))
        do {
            _ = try await service.detail(id: "missing")
            Issue.record("应抛出 404")
        }
        catch let error as ShipmentStorageError {
            #expect(error.isNotFound)
            #expect(error.userMessage == "寄仓记录不存在")
        }

        api.countsError = .api(APIErrorResponse(
            statusCode: 403,
            code: "FORBIDDEN",
            message: "权限不足",
            fieldErrors: [:],
            requestId: nil
        ))
        do {
            _ = try await service.statusCounts(query: ShipmentStorageStatusQuery(
                keyword: nil,
                locationScope: nil,
                warehouseValue: nil
            ))
            Issue.record("应抛出 403")
        }
        catch let error as ShipmentStorageError {
            #expect(error.userMessage == "当前账号没有查看货物寄仓的权限")
        }

        let missingToken = ShipmentStorageService(
            api: api,
            tokenStore: ShipmentStorageTestTokenStore(token: nil)
        )
        do {
            _ = try await missingToken.detail(id: "rec-1")
            Issue.record("应抛出缺少 token")
        }
        catch let error as ShipmentStorageError {
            #expect(error == .missingToken)
            #expect(error.isUnauthorized)
        }
    }

    private static func isoDate(_ value: String) -> Date {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: value) ?? ISO8601DateFormatter().date(from: value)!
    }

    static let pageJSON = """
    {
      "items": [\(listItemJSON)],
      "page": 1,
      "pageSize": 20,
      "total": 1
    }
    """

    static let detailJSON = """
    {
      \(listItemFields(includeLeadingBrace: false)),
      "originAllocations": [],
      "containerSnapshot": null,
      "containerLoadingItems": [{
        "id": "ci-1",
        "version": 1,
        "lineNumber": 1,
        "oceanShippingMarkText": "J-1",
        "goodsName": "产品甲",
        "packageCount": 2,
        "packageUnit": "箱",
        "grossWeightKg": "11.00",
        "lengthCm": "37",
        "widthCm": "34",
        "heightCm": "35",
        "volumeCai": "1.55",
        "chargeableVolumeCai": 2,
        "reportedVolumeCai": null,
        "recipientName": "收件人甲",
        "recipientPhone": "0900000001",
        "recipientAddress": "地址甲",
        "codAmountTwd": "100.00",
        "warehouseReceiptReference": "RECEIPT-1",
        "remark": "备注甲",
        "containerBatch": {
          "id": "batch-1",
          "containerBatchNo": "CTN/2026-001",
          "containerBatchName": "0305柜",
          "loadingDate": "2026-03-05"
        }
      }],
      "locationEvents": [{
        "sequence": 1,
        "fromLocationScope": "OVERSEAS",
        "fromWarehouseValue": "RF_TZ",
        "fromWarehouseLabel": "瑞锋-台中仓",
        "locationScope": "OVERSEAS",
        "warehouseValue": "RF_LK",
        "warehouseLabel": "瑞锋-林口仓",
        "reason": "移仓",
        "occurredAt": "2026-10-29T01:00:00.000Z"
      }],
      "costTransfers": [
        {"direction": "RELEASE", "amountCny": "100.00", "batchNos": ["B-1"], "occurredAt": "2026-10-29T01:00:00.000Z"},
        {"direction": "RELEASE_REVERSAL", "amountCny": "30.00", "batchNos": [], "occurredAt": "2026-10-29T02:00:00.000Z"}
      ]
    }
    """

    static let listItemJSON = "{\(listItemFields(includeLeadingBrace: false))}"

    private static func listItemFields(includeLeadingBrace: Bool) -> String {
        """
        "id": "rec-1",
        "shipmentId": "ship-1",
        "status": "IN_STORAGE",
        "locationScope": "MAINLAND",
        "warehouseValue": "WH-1",
        "warehouseLabel": "内地仓A",
        "shipmentNo": "PKG/1",
        "shippingMarkText": "M-1",
        "containerMarks": ["J-1", "J-2"],
        "lineSummary": {
          "lineCount": 2,
          "totalQuantity": 3,
          "previews": [
            {
              "lineId": "line-1",
              "lineNumber": 1,
              "lineType": "CATALOG",
              "productId": "prod-1",
              "productNo": "P-001",
              "productName": "产品甲",
              "productDescription": "描述",
              "sourceSalesProductName": "来源甲",
              "normalizedNames": [],
              "quantity": 2,
              "mainImage": {"id": "media-1", "contentUrl": "/api/shipment-storage/rec-1/lines/line-1/main-image/media-1/content"}
            },
            {
              "lineId": "line-2",
              "lineNumber": 2,
              "lineType": "CUSTOM",
              "productId": null,
              "productNo": null,
              "productName": "自定义",
              "productDescription": null,
              "sourceSalesProductName": null,
              "normalizedNames": ["自定义"],
              "quantity": 1,
              "mainImage": null
            }
          ]
        },
        "originPurchaseOrderNo": "PO/1",
        "originPurchaseCreator": {"id": "u1", "displayName": "采购员", "avatarUrl": null},
        "originSalesOrderNo": "SO/1",
        "originIssuer": {"id": "u2", "displayName": "出单人", "avatarUrl": "/api/profile/avatar"},
        "originCustomerName": "客户甲",
        "originSalesOrderId": "so-id",
        "originIssuerUserId": "u2",
        "cost": {"purchaseCostCny": "1600.00", "packagingCostCny": "30.00", "totalCostCny": "1630.00"},
        "claimRequest": {
          "id": "req-1",
          "applicant": {"id": "u3", "displayName": "申请人", "avatarUrl": null},
          "targetSalesOrderNo": "SO/2",
          "createdAt": "2026-12-22T08:00:00.000Z"
        },
        "snapshotAt": "2026-12-22T07:59:16.740Z",
        "locationUpdatedAt": "2026-12-22T07:59:16.740Z",
        "claimedAt": null,
        "claimedSalesOrderId": null,
        "createdAt": "2026-12-22T07:59:16.742Z"
        """
    }

    static let mainlandDictionaryJSON = """
    {
      "code": "mainland.warehouse",
      "name": "内地仓",
      "enabled": true,
      "items": [
        {"value": "WH-1", "label": "顺联航 B5", "tone": "DEFAULT", "enabled": true, "effectiveEnabled": true, "sortOrder": 1},
        {"value": "WH-2", "label": "停用仓", "tone": "DEFAULT", "enabled": false, "effectiveEnabled": false, "sortOrder": 2}
      ]
    }
    """

    static let overseasDictionaryJSON = """
    {
      "code": "overseas.warehouse",
      "name": "海外仓",
      "enabled": true,
      "items": [
        {"value": "RF_LK", "label": "瑞锋-林口仓", "tone": "DEFAULT", "enabled": true, "effectiveEnabled": true, "sortOrder": 1}
      ]
    }
    """
}

private final class ShipmentStorageTestTokenStore: TokenStoring, @unchecked Sendable {
    let token: String?

    init(token: String?) {
        self.token = token
    }

    func read() throws -> String? { token }
    func save(_ token: String) throws {}
    func delete() throws {}
}

private final class FakeShipmentStorageAPI: ShipmentStorageAPI, @unchecked Sendable {
    var pageResult: ShipmentStoragePageResponse?
    var countsResult: ShipmentStorageStatusCountsResponse?
    var detailResult: ShipmentStorageDetailResponse?
    var imageResult: Data?
    var dictionaryResults: [String: DictionaryCatalogResponse] = [:]
    var claimCreateResult = ShipmentStorageClaimRequestAck(id: "req-1", status: "PENDING")
    var claimWithdrawResult = ShipmentStorageClaimRequestAck(id: "req-1", status: "WITHDRAWN")

    var listError: NetworkError?
    var countsError: NetworkError?
    var detailError: NetworkError?
    var imageError: NetworkError?
    var dictionaryError: NetworkError?
    var claimCreateError: NetworkError?
    var claimWithdrawError: NetworkError?

    private(set) var lastList: (
        token: String,
        status: ShipmentStorageStatusValue?,
        locationScope: ShipmentStorageLocationScopeValue?,
        warehouseValue: String?,
        keyword: String?,
        page: Int,
        pageSize: Int
    )?
    private(set) var lastCounts: (
        token: String,
        locationScope: ShipmentStorageLocationScopeValue?,
        warehouseValue: String?,
        keyword: String?
    )?
    private(set) var lastDetail: String?
    private(set) var lastImage: (token: String, recordID: String, lineID: String, mediaID: String)?
    private(set) var lastClaimCreate: (token: String, recordID: String, input: ShipmentStorageClaimRequestInput)?
    private(set) var lastClaimWithdraw: (token: String, recordID: String, requestID: String)?
    private let lock = NSLock()
    private var recordedCodes: [String] = []

    var dictionaryCodes: [String] {
        lock.lock()
        defer { lock.unlock() }
        return recordedCodes
    }

    func listShipmentStorage(
        token: String,
        status: ShipmentStorageStatusValue?,
        locationScope: ShipmentStorageLocationScopeValue?,
        warehouseValue: String?,
        keyword: String?,
        page: Int,
        pageSize: Int
    ) async throws -> ShipmentStoragePageResponse {
        lastList = (token, status, locationScope, warehouseValue, keyword, page, pageSize)
        if let listError { throw listError }
        return try #require(pageResult)
    }

    func shipmentStorageStatusCounts(
        token: String,
        locationScope: ShipmentStorageLocationScopeValue?,
        warehouseValue: String?,
        keyword: String?
    ) async throws -> ShipmentStorageStatusCountsResponse {
        lastCounts = (token, locationScope, warehouseValue, keyword)
        if let countsError { throw countsError }
        return try #require(countsResult)
    }

    func shipmentStorageDetail(
        token: String,
        storageRecordID: String
    ) async throws -> ShipmentStorageDetailResponse {
        lastDetail = storageRecordID
        if let detailError { throw detailError }
        return try #require(detailResult)
    }

    func shipmentStorageProductMainImageData(
        token: String,
        storageRecordID: String,
        lineID: String,
        productMediaID: String
    ) async throws -> Data {
        lastImage = (token, storageRecordID, lineID, productMediaID)
        if let imageError { throw imageError }
        return try #require(imageResult)
    }

    func shipmentStorageDictionaryCatalog(
        token: String,
        code: String
    ) async throws -> DictionaryCatalogResponse {
        recordCode(code)
        if let dictionaryError { throw dictionaryError }
        return try #require(dictionaryResults[code])
    }

    func createShipmentStorageClaimRequest(
        token: String,
        storageRecordID: String,
        input: ShipmentStorageClaimRequestInput
    ) async throws -> ShipmentStorageClaimRequestAck {
        lastClaimCreate = (token, storageRecordID, input)
        if let claimCreateError { throw claimCreateError }
        return claimCreateResult
    }

    func withdrawShipmentStorageClaimRequest(
        token: String,
        storageRecordID: String,
        requestID: String
    ) async throws -> ShipmentStorageClaimRequestAck {
        lastClaimWithdraw = (token, storageRecordID, requestID)
        if let claimWithdrawError { throw claimWithdrawError }
        return claimWithdrawResult
    }

    private func recordCode(_ code: String) {
        lock.lock()
        recordedCodes.append(code)
        lock.unlock()
    }
}
