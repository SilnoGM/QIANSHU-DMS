import Auth
import Foundation
import Networking
import Testing
@testable import PurchaseShipments

@Suite("PackagingCostService")
struct PackagingCostServiceTests {
    private let tokenStore = ShipmentActionTestTokenStore(token: "token-1")

    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        let decoder = JSONDecoder()
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let raw = try container.decode(String.self)
            if let date = fractional.date(from: raw) {
                return date
            }
            let plain = ISO8601DateFormatter()
            if let date = plain.date(from: raw) {
                return date
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "invalid date")
        }
        return try decoder.decode(type, from: Data(json.utf8))
    }

    @Test
    func shipmentContextMapsHistoryOwnerAndEligibility() async throws {
        let api = FakePurchaseShipmentActionsAPI()
        api.contextResult = try decode(
            PackagingCostShipmentContextResponse.self,
            PurchaseShipmentActionAPIClientTests.contextJSON
        )
        let service = PackagingCostService(api: api, tokenStore: tokenStore)
        let context = try await service.shipmentContext(shipmentID: "part-1")
        #expect(api.lastContext?.token == "token-1")
        #expect(api.lastContext?.shipmentID == "part-1")
        #expect(context.shipmentID == "part-1")
        #expect(context.shipmentNo == "SH/1")
        #expect(context.shippingMarkText == "MK-1")
        #expect(context.purchaseOrderNo == "PO/1")
        #expect(context.salesOrderNo == "SO/1")
        #expect(context.owner?.name == "张三")
        #expect(context.owner?.avatarURL == "/avatar")
        #expect(context.eligible)
        #expect(context.unavailableReason == nil)
        let record = try #require(context.existingRequests.first)
        #expect(record.id == "req-1")
        #expect(record.version == 1)
        #expect(record.packagingTypeName == "打木架")
        #expect(record.packagingVendor == .chengxin)
        #expect(record.amount == "3680.00")
        #expect(record.currencyCode == "CNY")
        #expect(record.status == .pendingPayment)
        #expect(record.submittedBy.name == "张三")
        #expect(record.submittedBy.avatarURL == "")
        #expect(record.paidBy == nil)
        #expect(record.paidAt == nil)
        #expect(record.remark == "备注")
    }

    @Test
    func shipmentContextMapsUnavailableReason() async throws {
        let api = FakePurchaseShipmentActionsAPI()
        api.contextResult = try decode(
            PackagingCostShipmentContextResponse.self,
            """
            {
              "shipmentId":"part-1","shipmentNo":null,"shippingMarkText":null,
              "purchaseOrderNo":"PO/1","salesOrderNo":null,"owner":null,
              "existingRequests":[],"eligible":false,"unavailableReason":"noSalesSource"
            }
            """
        )
        let context = try await PackagingCostService(api: api, tokenStore: tokenStore)
            .shipmentContext(shipmentID: "part-1")
        #expect(!context.eligible)
        #expect(context.owner == nil)
        #expect(context.unavailableReason == .noSalesSource)
        #expect(context.existingRequests.isEmpty)
    }

    @Test
    func packagingTypesAndVendorProfileMap() async throws {
        let api = FakePurchaseShipmentActionsAPI()
        api.catalogResult = try decode(
            DictionaryCatalogResponse.self,
            PurchaseShipmentActionAPIClientTests.dictionaryJSON
        )
        api.profileResult = try decode(
            PackagingPaymentProfileResponse.self,
            PurchaseShipmentActionAPIClientTests.profileJSON
        )
        let service = PackagingCostService(api: api, tokenStore: tokenStore)
        let options = try await service.packagingTypeOptions()
        #expect(api.lastCatalog?.code == "warehouse.packaging_type")
        #expect(options.map(\.label) == ["打木架", "打木箱（已停用）"])
        #expect(options[0].isEnabled)
        #expect(!options[1].isEnabled)

        let profile = try await service.vendorProfile()
        #expect(api.lastProfileToken == "token-1")
        #expect(profile.vendor == "CHENGXIN")
        #expect(profile.vendorName == "沙井·诚信木箱")
        #expect(profile.version == 2)
        let account = try #require(profile.accounts.first)
        #expect(account.id == "a1")
        #expect(account.paymentMethod == .alipay)
        #expect(account.recipientName == "张三")
        #expect(account.qrMediaAssetID == "media-1")
        #expect(account.qrContentURL == "/api/payment-recipient-images/media-1/content")
    }

    @Test
    func uploadsMapResponseTypes() async throws {
        let api = FakePurchaseShipmentActionsAPI()
        api.uploadPackagingResult = try decode(
            PackagingCostUploadImageResponse.self,
            """
            {"mediaAssetId":"media-1","mimeType":"image/png","originalFilename":"a.png","mediaType":"IMAGE","sizeBytes":"123"}
            """
        )
        api.uploadRecipientResult = try decode(
            PaymentRecipientImageUploadResponse.self,
            """
            {"mediaAssetId":"qr-1","mediaType":"IMAGE","mimeType":"image/jpeg","sizeBytes":"45","originalFilename":"qr.jpg"}
            """
        )
        let service = PackagingCostService(api: api, tokenStore: tokenStore)
        let packaging = try await service.uploadPackagingImage(
            data: Data([1, 2, 3]),
            fileName: "a.png",
            mimeType: "image/png"
        )
        #expect(api.lastUploadPackaging?.token == "token-1")
        #expect(api.lastUploadPackaging?.fileName == "a.png")
        #expect(api.lastUploadPackaging?.mimeType == "image/png")
        #expect(packaging.mediaAssetID == "media-1")
        #expect(packaging.mimeType == "image/png")
        #expect(packaging.originalFilename == "a.png")

        let recipient = try await service.uploadRecipientImage(
            data: Data([4, 5]),
            fileName: "qr.jpg",
            mimeType: "image/jpeg"
        )
        #expect(api.lastUploadRecipient?.fileName == "qr.jpg")
        #expect(recipient.mediaAssetID == "qr-1")
        #expect(recipient.mimeType == "image/jpeg")
        #expect(recipient.originalFilename == "qr.jpg")
    }

    @Test
    func createRequestMapsSubmissionAndValidates() async throws {
        let api = FakePurchaseShipmentActionsAPI()
        api.createResult = try decode(
            PackagingCostCreateResponse.self,
            Self.createdRequestJSON
        )
        let service = PackagingCostService(api: api, tokenStore: tokenStore)
        let key = "00000000-0000-4000-8000-000000000001"
        let submission = PackagingCostSubmission(
            shipmentID: "part-1",
            packagingType: "WOODEN_FRAME",
            packagingVendor: .other,
            amount: "3680.00",
            packagingImageMediaAssetID: "media-1",
            quotationImageMediaAssetID: "media-2",
            remark: "说明",
            paymentRecipients: [
                PackagingRecipientSubmission(
                    paymentMethod: .wechat,
                    recipientName: "李四",
                    qrMediaAssetID: "qr-2"
                ),
            ]
        )
        let created = try await service.createRequest(idempotencyKey: key, submission: submission)
        #expect(api.lastCreate?.token == "token-1")
        #expect(api.lastCreate?.idempotencyKey == key)
        #expect(api.lastCreate?.input.shipmentID == "part-1")
        #expect(api.lastCreate?.input.packagingVendor == .other)
        #expect(api.lastCreate?.input.remark == "说明")
        let recipient = try #require(api.lastCreate?.input.paymentRecipients?.first)
        #expect(recipient.paymentMethod == "WECHAT")
        #expect(recipient.recipientName == "李四")
        #expect(recipient.qrMediaAssetID == "qr-2")
        #expect(created.id == "req-1")
        #expect(created.shipmentNo == "SH/1")
        #expect(created.shippingMarkText == "MK-1")
        #expect(created.packagingTypeName == "打木架")
        #expect(created.packagingVendor == .chengxin)
        #expect(created.amount == "3680.00")
        #expect(created.status == .pendingPayment)
        #expect(created.version == 1)

        let chengxinSubmission = PackagingCostSubmission(
            shipmentID: "part-1",
            packagingType: "WOODEN_FRAME",
            packagingVendor: .chengxin,
            amount: "10.00",
            packagingImageMediaAssetID: "media-1",
            quotationImageMediaAssetID: "media-2",
            remark: nil,
            paymentRecipients: [
                PackagingRecipientSubmission(
                    paymentMethod: .alipay,
                    recipientName: "不应发送",
                    qrMediaAssetID: "qr-1"
                ),
            ]
        )
        _ = try await service.createRequest(
            idempotencyKey: "00000000-0000-4000-8000-000000000002",
            submission: chengxinSubmission
        )
        #expect(api.lastCreate?.input.packagingVendor == .chengxin)
        #expect(api.lastCreate?.input.paymentRecipients == nil)

        do {
            _ = try await service.createRequest(idempotencyKey: "BAD", submission: submission)
            Issue.record("应拒绝非法幂等键")
        }
        catch let error as ShipmentActionValidationError {
            #expect(error.message == "幂等键无效，请重新打开表单")
        }

        let emptyRecipientSubmission = PackagingCostSubmission(
            shipmentID: "part-1",
            packagingType: "WOODEN_FRAME",
            packagingVendor: .other,
            amount: "10.00",
            packagingImageMediaAssetID: "media-1",
            quotationImageMediaAssetID: "media-2",
            remark: nil,
            paymentRecipients: []
        )
        do {
            _ = try await service.createRequest(
                idempotencyKey: "00000000-0000-4000-8000-000000000003",
                submission: emptyRecipientSubmission
            )
            Issue.record("OTHER 厂商缺少收款方式应失败")
        }
        catch let error as ShipmentActionValidationError {
            #expect(error.message == "请填写收款人并上传至少一种收款码")
        }
    }

    @Test
    func updateAmountAndRecipientImageMap() async throws {
        let api = FakePurchaseShipmentActionsAPI()
        api.updateResult = try decode(
            PackagingCostUpdateAmountResponse.self,
            """
            {
              "version": 2,
              "id": "req-1",
              "packagingTypeName": "打木架",
              "packagingVendor": "CHENGXIN",
              "amount": "100.50",
              "currencyCode": "CNY",
              "status": "PENDING_PAYMENT",
              "submittedBy": {"id":"u1","name":"张三","avatarUrl":null},
              "submittedAt": "2026-12-29T02:00:00.000Z",
              "paidBy": null,
              "paidAt": null,
              "remark": null
            }
            """
        )
        api.recipientImageResult = Data([1, 2, 3])
        let service = PackagingCostService(api: api, tokenStore: tokenStore)
        let summary = try await service.updateAmount(
            requestID: "req-1",
            amount: "100.50",
            expectedVersion: 1
        )
        #expect(api.lastUpdate?.token == "token-1")
        #expect(api.lastUpdate?.requestID == "req-1")
        #expect(api.lastUpdate?.input.amount == "100.50")
        #expect(api.lastUpdate?.input.expectedVersion == 1)
        #expect(summary.version == 2)
        #expect(summary.amount == "100.50")

        let data = try await service.recipientImageData(mediaAssetID: "media-1")
        #expect(api.lastRecipientImage?.token == "token-1")
        #expect(api.lastRecipientImage?.mediaAssetID == "media-1")
        #expect(data == Data([1, 2, 3]))
    }

    @Test
    func errorsNormalizeAndReportOutcomeUnknown() async throws {
        let api = FakePurchaseShipmentActionsAPI()
        api.contextError = .transport
        let service = PackagingCostService(api: api, tokenStore: tokenStore)
        do {
            _ = try await service.shipmentContext(shipmentID: "part-1")
            Issue.record("应抛出网络错误")
        }
        catch let error as ShipmentError {
            #expect(error.isOutcomeUnknown)
        }

        api.createError = .api(APIErrorResponse(
            statusCode: 409,
            code: "PACKAGING_COST_STATE_CHANGED",
            message: "状态已变化",
            fieldErrors: [:],
            requestId: nil
        ))
        do {
            _ = try await service.createRequest(
                idempotencyKey: "00000000-0000-4000-8000-000000000001",
                submission: PackagingCostSubmission(
                    shipmentID: "part-1",
                    packagingType: "WOODEN_FRAME",
                    packagingVendor: .chengxin,
                    amount: "1.00",
                    packagingImageMediaAssetID: "m1",
                    quotationImageMediaAssetID: "m2",
                    remark: nil,
                    paymentRecipients: nil
                )
            )
            Issue.record("应抛出 409")
        }
        catch let error as ShipmentError {
            #expect(!error.isOutcomeUnknown)
            #expect(error.userMessage == "状态已变化")
        }

        api.createError = .api(APIErrorResponse(
            statusCode: 503,
            code: "MEDIA_STORAGE_UNAVAILABLE",
            message: "存储暂不可用",
            fieldErrors: [:],
            requestId: nil
        ))
        do {
            _ = try await service.createRequest(
                idempotencyKey: "00000000-0000-4000-8000-000000000001",
                submission: PackagingCostSubmission(
                    shipmentID: "part-1",
                    packagingType: "WOODEN_FRAME",
                    packagingVendor: .chengxin,
                    amount: "1.00",
                    packagingImageMediaAssetID: "m1",
                    quotationImageMediaAssetID: "m2",
                    remark: nil,
                    paymentRecipients: nil
                )
            )
            Issue.record("应抛出 503")
        }
        catch let error as ShipmentError {
            #expect(error.isOutcomeUnknown)
            #expect(error.userMessage == "存储暂不可用")
        }

        let missing = PackagingCostService(
            api: api,
            tokenStore: ShipmentActionTestTokenStore(token: nil)
        )
        do {
            _ = try await missing.shipmentContext(shipmentID: "part-1")
            Issue.record("应抛出缺少 token")
        }
        catch let error as ShipmentError {
            #expect(error == .missingToken)
        }
    }

    static let createdRequestJSON = """
    {
      "paymentRecipientProfile": null,
      "paymentReceipt": null,
      "id": "req-1",
      "shipmentId": "part-1",
      "shipmentNo": "SH/1",
      "shippingMarkText": "MK-1",
      "purchaseOrderId": "po-1",
      "purchaseOrderNo": "PO/1",
      "salesOrderId": "so-1",
      "salesOrderNo": "SO/1",
      "owner": {"id":"u1","name":"张三","avatarUrl":null},
      "packagingType": "WOODEN_FRAME",
      "packagingTypeName": "打木架",
      "packagingVendor": "CHENGXIN",
      "amount": "3680.00",
      "currencyCode": "CNY",
      "remark": null,
      "status": "PENDING_PAYMENT",
      "submittedBy": {"id":"u1","name":"张三","avatarUrl":null},
      "submittedAt": "2026-12-29T02:00:00.000Z",
      "paidBy": null,
      "paidAt": null,
      "version": 1,
      "packagingImage": {"mediaAssetId":"media-1","mimeType":"image/png","originalFilename":"a.png"},
      "quotationImage": {"mediaAssetId":"media-2","mimeType":"image/png","originalFilename":"b.png"}
    }
    """
}
