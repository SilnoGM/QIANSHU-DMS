import Auth
import Foundation
import Networking
import Testing
@testable import PurchaseOrders

@Suite("PurchaseOrderReviewExtrasService")
struct PurchaseOrderReviewExtrasServiceTests {
    private let tokenStore = PurchaseOrderExtrasTestTokenStore(token: "token-1")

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
    func autoReviewSettingMappingAndUpdate() async throws {
        let api = FakePurchaseOrdersReviewExtrasAPI()
        let updatedAt = Date(timeIntervalSince1970: 1_800_000_000)
        api.setting = PurchaseAutoReviewSettingResponse(
            enabled: false,
            version: 3,
            updatedAt: updatedAt,
            updatedBy: .init(value1: .init(id: "u1", displayName: "张三", avatarUrl: "/avatar/u1")),
            lastScanAt: nil,
            pendingJobCount: 2,
            failedJobCount: 1
        )
        let service = PurchaseOrderReviewExtrasService(api: api, tokenStore: tokenStore)
        let setting = try await service.autoReviewSetting()
        #expect(api.settingReadCount == 1)
        #expect(!setting.enabled)
        #expect(setting.version == 3)
        #expect(setting.updatedAt == updatedAt)
        #expect(setting.updatedBy?.displayName == "张三")
        #expect(setting.updatedBy?.avatarURL == "/avatar/u1")
        #expect(setting.lastScanAt == nil)
        #expect(setting.pendingJobCount == 2)
        #expect(setting.failedJobCount == 1)

        api.setting = PurchaseAutoReviewSettingResponse(
            enabled: true,
            version: 4,
            updatedAt: updatedAt,
            updatedBy: .init(value1: .init(id: "u1", displayName: "张三", avatarUrl: nil)),
            lastScanAt: updatedAt,
            pendingJobCount: 0,
            failedJobCount: 0
        )
        let updated = try await service.updateAutoReviewSetting(enabled: true, expectedVersion: 3)
        #expect(api.lastUpdateArgs?.enabled == true)
        #expect(api.lastUpdateArgs?.expectedVersion == 3)
        #expect(updated.enabled)
        #expect(updated.version == 4)
        #expect(updated.lastScanAt == updatedAt)
    }

    @Test
    func reviseAmountMapsSubmissionAndDetail() async throws {
        let api = FakePurchaseOrdersReviewExtrasAPI()
        api.detail = try decode(PurchaseOrderDetailResponse.self, Self.detailJSON)
        let service = PurchaseOrderReviewExtrasService(api: api, tokenStore: tokenStore)
        let submission = PurchaseOrderAmountRevisionSubmission(
            expectedVersion: 5,
            reason: "供应商涨价",
            depositDueAmount: "1000.00",
            lines: [
                PurchaseOrderAmountRevisionLineSubmission(lineID: "line-1", actualUnitPriceAmount: "1200.00"),
                PurchaseOrderAmountRevisionLineSubmission(lineID: "line-2", actualUnitPriceAmount: "800.00"),
            ]
        )
        let detail = try await service.reviseAmount(orderID: "po-1", submission: submission)
        #expect(api.lastRevise?.orderID == "po-1")
        #expect(api.lastRevise?.expectedVersion == 5)
        #expect(api.lastRevise?.depositDueAmount == "1000.00")
        #expect(api.lastRevise?.reason == "供应商涨价")
        #expect(api.lastRevise?.lines.map(\.lineID) == ["line-1", "line-2"])
        #expect(api.lastRevise?.lines.map(\.actualUnitPriceAmount) == ["1200.00", "800.00"])
        #expect(detail.id == "po-1")
        #expect(detail.orderStatus == .confirmed)
        #expect(detail.amounts.purchaseTotalAmount == "2000.00")
        #expect(detail.version == 4)
    }

    @Test
    func errorsAreNormalizedAndMissingTokenReported() async throws {
        let api = FakePurchaseOrdersReviewExtrasAPI()
        api.settingError = NetworkError.api(APIErrorResponse(
            statusCode: 403,
            code: "FORBIDDEN",
            message: "无权限",
            fieldErrors: [:],
            requestId: nil
        ))
        let service = PurchaseOrderReviewExtrasService(api: api, tokenStore: tokenStore)
        do {
            _ = try await service.autoReviewSetting()
            Issue.record("应抛出权限错误")
        }
        catch let error as PurchaseOrderError {
            #expect(error.apiError?.statusCode == 403)
            #expect(error.userMessage == "当前账号没有访问采购订单的权限")
        }
        catch {
            Issue.record("错误类型不符：\(error)")
        }

        api.settingError = NetworkError.api(APIErrorResponse(
            statusCode: 409,
            code: "PURCHASE_AUTO_REVIEW_STATE_CHANGED",
            message: "自动托管设置已变化，请刷新后重试",
            fieldErrors: [:],
            requestId: nil
        ))
        do {
            _ = try await service.updateAutoReviewSetting(enabled: true, expectedVersion: 1)
            Issue.record("应抛出冲突错误")
        }
        catch let error as PurchaseOrderError {
            #expect(error.isConflict)
            #expect(error.userMessage == "自动托管设置已变化，请刷新后重试")
        }
        catch {
            Issue.record("错误类型不符：\(error)")
        }

        let missingTokenService = PurchaseOrderReviewExtrasService(
            api: api,
            tokenStore: PurchaseOrderExtrasTestTokenStore(token: nil)
        )
        do {
            _ = try await missingTokenService.autoReviewSetting()
            Issue.record("应抛出缺少 token 错误")
        }
        catch let error as PurchaseOrderError {
            #expect(error == .missingToken)
        }
        catch {
            Issue.record("错误类型不符：\(error)")
        }
    }

    private static let detailJSON = """
    {
      "reviewSummary": null,
      "rejection": null,
      "paymentRecordSummary": {"totalCount":0,"count":0,"byType":[]},
      "documentSummary": {"count":0,"byType":[]},
      "changeSummary": {"statusCount":0,"amountCount":0,"latest":null},
      "id":"po-1","orderNo":"PO/20261229-0001","purchaseType":"SALES_LINKED","productMode":"CATALOG",
      "salesOrderNo":null,"customerName":null,
      "supplier":{"source":"DICTIONARY","value":"supplier-a","label":"供应商A","tone":"DEFAULT","known":true,"effectiveEnabled":true},
      "createdBy":{"id":"u1","displayName":"张三"},
      "lineSummary":{"lineCount":0,"totalQuantity":0,"previews":[]},
      "orderDate":"2026-12-29","currencyCode":"CNY",
      "purchaseTotalAmount":"2000.00","depositDueAmount":"500.00","balanceDueAmount":"1500.00","paidAmount":"0.00","outstandingAmount":"2000.00",
      "orderStatus":"CONFIRMED","fulfillmentStatus":"ORDERED","paymentStatus":"UNPAID",
      "shippingMarkText":null,"shippingMarks":[],
      "partCount":0,"shippedPartCount":0,"pendingPartCount":0,"warehouseReceivedPartCount":0,"pendingWarehousePartCount":0,
      "remark":null,"version":4,"createdAt":"2026-12-29T10:00:00Z","updatedAt":"2026-12-29T11:00:00Z",
      "amounts":{"lineSubtotalAmount":"2000.00","purchaseTotalAmount":"2000.00","depositDueAmount":"500.00","balanceDueAmount":"1500.00","paidAmount":"0.00","outstandingAmount":"2000.00"},
      "parts":[],"lines":[],"payments":[],"documents":[],"statusHistory":[],"amountRevisions":[]
    }
    """
}

private final class PurchaseOrderExtrasTestTokenStore: TokenStoring, @unchecked Sendable {
    let token: String?

    init(token: String?) {
        self.token = token
    }

    func read() throws -> String? { token }
    func save(_ token: String) throws {}
    func delete() throws {}
}

private final class FakePurchaseOrdersReviewExtrasAPI: PurchaseOrdersReviewExtrasAPI, @unchecked Sendable {
    var setting = PurchaseAutoReviewSettingResponse(
        enabled: false,
        version: 1,
        updatedAt: nil,
        updatedBy: nil,
        lastScanAt: nil,
        pendingJobCount: 0,
        failedJobCount: 0
    )
    var settingError: NetworkError?
    var detail: PurchaseOrderDetailResponse?
    var reviseError: NetworkError?

    private(set) var settingReadCount = 0
    private(set) var lastUpdateArgs: (enabled: Bool, expectedVersion: Int)?
    private(set) var lastRevise: (
        orderID: String,
        expectedVersion: Int,
        depositDueAmount: String,
        lines: [PurchaseOrderAmountRevisionLineRequest],
        reason: String
    )?

    func purchaseOrderAutoReviewSetting(token: String) async throws -> PurchaseAutoReviewSettingResponse {
        settingReadCount += 1
        if let settingError { throw settingError }
        return setting
    }

    func updatePurchaseOrderAutoReviewSetting(
        token: String,
        enabled: Bool,
        expectedVersion: Int
    ) async throws -> PurchaseAutoReviewSettingResponse {
        lastUpdateArgs = (enabled, expectedVersion)
        if let settingError { throw settingError }
        return setting
    }

    func revisePurchaseOrderAmount(
        token: String,
        orderID: String,
        expectedVersion: Int,
        depositDueAmount: String,
        lines: [PurchaseOrderAmountRevisionLineRequest],
        reason: String
    ) async throws -> PurchaseOrderDetailResponse {
        lastRevise = (orderID, expectedVersion, depositDueAmount, lines, reason)
        if let reviseError { throw reviseError }
        return try #require(detail)
    }
}
