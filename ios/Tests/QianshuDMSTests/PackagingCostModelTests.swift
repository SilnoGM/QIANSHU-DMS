import Foundation
import Networking
import PurchaseShipments
import Testing
import UIKit
@testable import QianshuDMS

@Suite("PackagingCostModel")
@MainActor
struct PackagingCostModelTests {
    // MARK: - 上下文与历史

    @Test
    func loadContextShowsHistoryOnlyWhenRecordsExistAndConfirmGated() async {
        let service = FakePackagingCostsServing()
        let paid = makeSummary(id: "paid-1", status: .paid, version: 1, amount: "100.00")
        let pending = makeSummary(id: "pending-1", status: .pendingPayment, version: 2, amount: "200.00")
        service.contextHandler = { _ in
            makeContext(existing: [paid, pending], owner: PackagingPerson(id: "u1", name: "张三", avatarURL: ""))
        }
        let model = makeModel(service: service)
        await model.loadInitialIfNeeded()
        #expect(model.context != nil)
        #expect(model.showsHistoryStep)
        #expect(!model.showsFormStep)
        #expect(model.selectedRecordID == pending.id)
        #expect(model.canContinueCreate)
        #expect(model.unavailableHint == nil)
        #expect(model.historyHintText == "选中提报后可修改待付款金额，或继续新增提报。")

        model.selectRecord(paid.id)
        #expect(model.selectedRecordID == paid.id)
        #expect(model.historyHintText == "该提报已支付，金额不可修改。")
        #expect(!model.canStartEditingAmount)

        model.confirmContinueCreate()
        #expect(model.showsFormStep)
        #expect(!model.showsHistoryStep)

        let emptyService = FakePackagingCostsServing()
        emptyService.contextHandler = { _ in
            makeContext(existing: [], owner: PackagingPerson(id: "u1", name: "张三", avatarURL: ""))
        }
        let emptyModel = makeModel(service: emptyService)
        await emptyModel.loadInitialIfNeeded()
        #expect(emptyModel.showsFormStep)
        #expect(!emptyModel.showsHistoryStep)
        #expect(emptyModel.selectedRecord == nil)
    }

    @Test
    func unavailableContextBlocksContinueAndShowsHint() async {
        let service = FakePackagingCostsServing()
        service.contextHandler = { _ in
            makeContext(
                existing: [makeSummary(id: "req-1")],
                owner: nil,
                eligible: false,
                reason: .noSalesSource
            )
        }
        let model = makeModel(service: service)
        await model.loadInitialIfNeeded()
        #expect(!model.canContinueCreate)
        #expect(model.unavailableHint == "无销售来源")
        model.confirmContinueCreate()
        #expect(model.showsHistoryStep)
        #expect(!model.showsFormStep)
    }

    @Test
    func contextErrorAndUnauthorizedHandling() async {
        let service = FakePackagingCostsServing()
        service.contextHandler = { _ in
            throw ShipmentError.network(.api(APIErrorResponse(
                statusCode: 500,
                code: "INTERNAL_ERROR",
                message: "加载失败",
                fieldErrors: [:],
                requestId: nil
            )))
        }
        let model = makeModel(service: service)
        await model.loadInitialIfNeeded()
        #expect(model.contextErrorMessage == "加载失败")
        #expect(!model.showsHistoryStep)
        #expect(!model.showsFormStep)

        service.contextHandler = { _ in
            makeContext(existing: [], owner: PackagingPerson(id: "u1", name: "张三", avatarURL: ""))
        }
        await model.retryContext()
        #expect(model.contextErrorMessage == nil)
        #expect(model.showsFormStep)

        var expired = false
        let expiringService = FakePackagingCostsServing()
        expiringService.contextHandler = { _ in throw ShipmentError.missingToken }
        let expiring = PackagingCostModel(
            target: PackagingCostTarget(shipment: makeActionShipmentItem()),
            service: expiringService,
            webBaseURL: nil,
            onUnauthorized: { expired = true }
        )
        await expiring.loadInitialIfNeeded()
        #expect(expired)
    }

    // MARK: - 金额修改

    @Test
    func amountEditValidatesSavesAndReloadsContext() async {
        let service = FakePackagingCostsServing()
        let initial = makeSummary(id: "req-1", status: .pendingPayment, version: 1, amount: "100.00")
        let updated = makeSummary(id: "req-1", status: .pendingPayment, version: 2, amount: "150.50")
        var contextCalls = 0
        service.contextHandler = { _ in
            contextCalls += 1
            return makeContext(
                existing: [contextCalls == 1 ? initial : updated],
                owner: PackagingPerson(id: "u1", name: "张三", avatarURL: "")
            )
        }
        service.updateHandler = { requestID, amount, version in
            #expect(requestID == "req-1")
            #expect(amount == "150.50")
            #expect(version == 1)
            return updated
        }
        let model = makeModel(service: service)
        await model.loadInitialIfNeeded()
        #expect(model.canStartEditingAmount)

        model.startEditingAmount()
        #expect(model.isEditingAmount)
        #expect(model.historyAmountInput == "100.00")
        model.updateHistoryAmountInput("abc")
        await model.saveAmount()
        #expect(model.historyAmountError == "请输入大于 0 且最多两位小数的金额")
        #expect(service.updateCalls.isEmpty)

        model.updateHistoryAmountInput("150.5")
        #expect(model.historyAmountError == nil)
        await model.saveAmount()
        #expect(service.updateCalls.count == 1)
        #expect(contextCalls == 2)
        #expect(model.isEditingAmount == false)
        #expect(model.historyNeedsReload == false)
        #expect(model.historySuccessMessage == "提报金额已修改")
        #expect(model.selectedRecord?.amount == "150.50")
        #expect(model.selectedRecord?.version == 2)
        #expect(model.showsHistoryStep)
    }

    @Test
    func amountEditConflictRequiresReloadBeforeNextEdit() async {
        let service = FakePackagingCostsServing()
        service.contextHandler = { _ in
            makeContext(
                existing: [makeSummary(id: "req-1", status: .pendingPayment, version: 1, amount: "100.00")],
                owner: PackagingPerson(id: "u1", name: "张三", avatarURL: "")
            )
        }
        service.updateHandler = { _, _, _ in
            throw ShipmentError.network(.api(APIErrorResponse(
                statusCode: 409,
                code: "PACKAGING_COST_STATE_CHANGED",
                message: "提报已付款，请刷新",
                fieldErrors: [:],
                requestId: nil
            )))
        }
        let model = makeModel(service: service)
        await model.loadInitialIfNeeded()
        model.startEditingAmount()
        model.updateHistoryAmountInput("120")
        await model.saveAmount()
        #expect(model.historyErrorMessage == "提报已付款，请刷新")
        #expect(model.historyNeedsReload)
        #expect(model.isEditingAmount)
        #expect(!model.canStartEditingAmount)
        model.updateHistoryAmountInput("130")
        #expect(model.historyAmountInput == "120")

        await model.reloadHistory()
        #expect(model.historyNeedsReload == false)
        #expect(model.historyErrorMessage == nil)
        #expect(model.isEditingAmount == false)
        #expect(model.canStartEditingAmount)
    }

    @Test
    func paidRecordCannotStartAmountEdit() async {
        let service = FakePackagingCostsServing()
        service.contextHandler = { _ in
            makeContext(
                existing: [makeSummary(id: "paid-1", status: .paid, version: 1)],
                owner: PackagingPerson(id: "u1", name: "张三", avatarURL: "")
            )
        }
        let model = makeModel(service: service)
        await model.loadInitialIfNeeded()
        #expect(model.selectedRecordID == "paid-1")
        #expect(!model.canStartEditingAmount)
        model.startEditingAmount()
        #expect(!model.isEditingAmount)
    }

    // MARK: - 表单校验与收款资料

    @Test
    func formValidationReportsErrorsAndClearsOnEdit() async {
        let service = FakePackagingCostsServing()
        service.contextHandler = { _ in makeContext() }
        let model = makeModel(service: service)
        await model.loadInitialIfNeeded()
        await model.submit()
        #expect(model.error(for: .packagingType) == "请选择包装类型")
        #expect(model.error(for: .vendor) == "请选择厂商")
        #expect(model.error(for: .amount) == "请输入费用金额")
        #expect(model.error(for: .packagingImage) == "请至少添加一张截图")
        #expect(model.error(for: .quotationImage) == "请至少添加一张截图")
        #expect(service.uploadPackagingCalls.isEmpty)
        #expect(service.createCalls.isEmpty)

        model.selectPackagingType("WOODEN_FRAME")
        #expect(model.error(for: .packagingType) == nil)
        model.updateAmountInput("abc")
        await model.submit()
        #expect(model.error(for: .amount) == "请输入大于 0 的有效金额，最多保留两位小数")
        model.updateAmountInput("0")
        await model.submit()
        #expect(model.error(for: .amount) == "请输入大于 0 的有效金额，最多保留两位小数")
        model.updateAmountInput("12.5")
        #expect(model.error(for: .amount) == nil)
        model.updateRemark(String(repeating: "字", count: 501))
        await model.submit()
        #expect(model.error(for: .remark) == "备注不能超过 500 字")
        model.updateRemark("")
        #expect(model.error(for: .remark) == nil)
    }

    @Test
    func imageSelectionValidatesAndRemoves() async {
        let service = FakePackagingCostsServing()
        service.contextHandler = { _ in makeContext() }
        let model = makeModel(service: service)
        await model.loadInitialIfNeeded()

        model.selectImage(slot: .packaging, data: Data())
        #expect(model.imageError(for: .packaging) == "图片预览失败，请重新选择图片")
        model.selectImage(slot: .packaging, data: Data([1, 2, 3]))
        #expect(model.imageError(for: .packaging) == "仅支持 JPEG、PNG、WebP 图片")

        let png = makePNGData()
        model.selectImage(slot: .packaging, data: png)
        #expect(model.imageError(for: .packaging) == nil)
        #expect(model.imageDraft(for: .packaging)?.prepared.mimeType == "image/png")
        model.removeImage(slot: .packaging)
        #expect(model.imageDraft(for: .packaging) == nil)
    }

    @Test
    func chengxinProfileLoadingAndUnconfiguredState() async {
        let service = FakePackagingCostsServing()
        service.contextHandler = { _ in makeContext() }
        service.profileHandler = {
            PackagingPaymentProfile(
                vendor: "CHENGXIN",
                vendorName: "沙井·诚信木箱",
                version: 1,
                accounts: [
                    PackagingRecipientAccount(
                        id: "a1",
                        paymentMethod: .alipay,
                        recipientName: "张三",
                        qrMediaAssetID: "qr-1",
                        qrContentURL: nil
                    ),
                ]
            )
        }
        let model = makeModel(service: service)
        await model.loadInitialIfNeeded()
        #expect(model.canSubmitForm)
        await model.selectVendor(.chengxin)
        #expect(service.profileCallCount == 1)
        #expect(model.isVendorProfileReady)
        #expect(model.canSubmitForm)

        service.profileHandler = {
            PackagingPaymentProfile(
                vendor: "CHENGXIN",
                vendorName: "沙井·诚信木箱",
                version: 1,
                accounts: []
            )
        }
        await model.retryVendorProfile()
        #expect(service.profileCallCount == 2)
        #expect(!model.isVendorProfileReady)
        #expect(!model.canSubmitForm)
        model.selectPackagingType("WOODEN_FRAME")
        model.updateAmountInput("10")
        model.selectImage(slot: .packaging, data: makePNGData())
        model.selectImage(slot: .quotation, data: makePNGData())
        await model.submit()
        #expect(model.submitError == "诚信木箱尚未配置收款方式，请管理员在收款资料配置中补充。")

        service.profileHandler = { throw ShipmentError.network(.api(APIErrorResponse(
            statusCode: 500,
            code: "INTERNAL_ERROR",
            message: "收款资料失败",
            fieldErrors: [:],
            requestId: nil
        ))) }
        await model.retryVendorProfile()
        #expect(model.vendorProfileErrorMessage == "收款资料失败")
        #expect(!model.isVendorProfileReady)
    }

    @Test
    func otherRecipientEditingUploadFailureAndValidation() async {
        let service = FakePackagingCostsServing()
        service.contextHandler = { _ in makeContext() }
        service.profileHandler = { fatalError("OTHER 不应加载固定收款资料") }
        var uploadResults: [Result<PackagingUploadedImage, Error>] = [
            .success(PackagingUploadedImage(mediaAssetID: "qr-1", mimeType: "image/png", originalFilename: "a.png")),
            .failure(ShipmentError.network(.transport)),
        ]
        service.uploadRecipientHandler = { _, _, _ in
            let next = uploadResults.removeFirst()
            return try next.get()
        }
        let model = makeModel(service: service)
        await model.loadInitialIfNeeded()
        await model.selectVendor(.other)
        #expect(service.profileCallCount == 0)
        #expect(model.canSubmitForm)

        model.selectPackagingType("WOODEN_FRAME")
        model.updateAmountInput("10")
        model.selectImage(slot: .packaging, data: makePNGData())
        model.selectImage(slot: .quotation, data: makePNGData())
        await model.submit()
        #expect(model.error(for: .recipients) == "请至少配置一种收款方式。")

        model.setRecipientEnabled(.alipay, enabled: true)
        #expect(model.recipientDraft(for: .alipay)?.isEnabled == true)
        await model.submit()
        #expect(model.recipientDraft(for: .alipay)?.nameError == "请填写收款人或开户名称，最多 128 个字符。")
        #expect(model.error(for: .recipients) == "请填写收款人或开户名称，最多 128 个字符。")

        model.updateRecipientName(.alipay, value: "张三")
        await model.submit()
        #expect(model.recipientDraft(for: .alipay)?.qrRequiredError == "请为所选的支付宝或微信收款上传收款码。")

        let png = makePNGData()
        await model.uploadRecipientQR(method: .alipay, data: png)
        #expect(model.recipientDraft(for: .alipay)?.qrMediaAssetID == "qr-1")
        #expect(model.recipientDraft(for: .alipay)?.qrPreviewData == png)
        #expect(model.error(for: .recipients) == nil)

        // 再次上传失败时保留旧收款码并提示错误。
        await model.uploadRecipientQR(method: .alipay, data: png)
        #expect(model.recipientDraft(for: .alipay)?.qrMediaAssetID == "qr-1")
        #expect(model.recipientDraft(for: .alipay)?.qrError != nil)

        model.reportRecipientQRPickFailure(.wechat)
        #expect(model.recipientDraft(for: .wechat)?.qrError == "无法读取所选图片，请重试")

        model.removeRecipientQR(method: .alipay)
        #expect(model.recipientDraft(for: .alipay)?.qrMediaAssetID == nil)
        #expect(model.recipientDraft(for: .alipay)?.qrPreviewData == nil)

        model.setRecipientEnabled(.alipay, enabled: false)
        #expect(model.recipientDraft(for: .alipay)?.recipientName == "")
        #expect(model.recipientDraft(for: .alipay)?.qrMediaAssetID == nil)
    }

    @Test
    func packagingTypesLoadOnceAndRetryAfterFailure() async {
        let service = FakePackagingCostsServing()
        service.contextHandler = { _ in makeContext() }
        service.typesHandler = {
            [
                PackagingTypeOption(value: "WOODEN_FRAME", label: "打木架", isEnabled: true),
                PackagingTypeOption(value: "WOODEN_BOX", label: "打木箱", isEnabled: false),
            ]
        }
        let model = makeModel(service: service)
        await model.loadInitialIfNeeded()
        await model.loadPackagingTypesIfNeeded()
        #expect(service.typeCallCount == 1)
        #expect(model.packagingTypes.map(\.label) == ["打木架", "打木箱"])
        await model.loadPackagingTypesIfNeeded()
        #expect(service.typeCallCount == 1)

        let failingService = FakePackagingCostsServing()
        failingService.contextHandler = { _ in makeContext() }
        failingService.typesError = ShipmentError.network(.api(APIErrorResponse(
            statusCode: 500,
            code: "INTERNAL_ERROR",
            message: "字典失败",
            fieldErrors: [:],
            requestId: nil
        )))
        let failingModel = makeModel(service: failingService)
        await failingModel.loadInitialIfNeeded()
        await failingModel.loadPackagingTypesIfNeeded()
        #expect(failingModel.packagingTypesErrorMessage == "字典失败")
        failingService.typesError = nil
        failingService.typesHandler = { [PackagingTypeOption(value: "W", label: "打木架", isEnabled: true)] }
        await failingModel.reloadPackagingTypes()
        #expect(failingModel.packagingTypesErrorMessage == nil)
        #expect(failingModel.packagingTypes.count == 1)
    }

    // MARK: - 提交与幂等

    @Test
    func chengxinSubmitUploadsImagesFreezesKeyAndCopiesPaymentText() async throws {
        let service = FakePackagingCostsServing()
        service.contextHandler = { _ in makeContext() }
        service.profileHandler = { makeReadyProfile() }
        service.uploadPackagingHandler = { _, _, _ in
            let index = service.uploadPackagingCalls.count
            return PackagingUploadedImage(
                mediaAssetID: index == 1 ? "media-1" : "media-2",
                mimeType: "image/png",
                originalFilename: "a.png"
            )
        }
        service.createHandler = { _, _ in
            PackagingCreatedRequest(
                id: "req-1",
                shipmentID: "part-1",
                shipmentNo: "SH/20261229-0001",
                shippingMarkText: "MK-1",
                purchaseOrderNo: "PO/20261229-0001",
                salesOrderNo: "SO/1",
                packagingTypeName: "打木架",
                packagingVendor: .chengxin,
                amount: "3680.00",
                currencyCode: "CNY",
                status: .pendingPayment,
                version: 1
            )
        }
        let webBaseURL = URL(string: "https://dms-test.qianshu.ltd")
        let model = makeModel(service: service, webBaseURL: webBaseURL)
        await model.loadInitialIfNeeded()
        model.selectPackagingType("WOODEN_FRAME")
        await model.selectVendor(.chengxin)
        model.updateAmountInput("3680")
        model.updateRemark("  说明内容  ")
        let png = makePNGData()
        model.selectImage(slot: .packaging, data: png)
        model.selectImage(slot: .quotation, data: png)
        await model.submit()

        #expect(service.uploadPackagingCalls.count == 2)
        #expect(service.uploadPackagingCalls[0].fileName.hasSuffix(".png"))
        #expect(service.createCalls.count == 1)
        let call = try #require(service.createCalls.first)
        #expect(call.idempotencyKey.range(
            of: "^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$",
            options: .regularExpression
        ) != nil)
        #expect(call.submission.packagingType == "WOODEN_FRAME")
        #expect(call.submission.packagingVendor == .chengxin)
        #expect(call.submission.amount == "3680.00")
        #expect(call.submission.remark == "说明内容")
        #expect(call.submission.packagingImageMediaAssetID == "media-1")
        #expect(call.submission.quotationImageMediaAssetID == "media-2")
        #expect(call.submission.paymentRecipients == nil)
        #expect(model.completionMessage == "费用提报成功，付款申请已复制到剪贴板")
        #expect(model.isOutcomeUnknown == false)
        #expect(model.submitError == nil)
        let expected = """
        【打木架/木箱付款申请】
        货件唛头：MK-1
        包装厂商：沙井·诚信木箱
        本次申请支付 [打木架]费用：3680.00 元。
        付款链接： https://dms-test.qianshu.ltd/#/qs-finance/realtime-payments/packaging-payments/req-1/payment
        """
        #expect(UIPasteboard.general.string == expected)
    }

    @Test
    func otherSubmitIncludesNormalizedRecipients() async throws {
        let service = FakePackagingCostsServing()
        service.contextHandler = { _ in makeContext() }
        service.uploadPackagingHandler = { _, _, _ in
            PackagingUploadedImage(
                mediaAssetID: "media-\(service.uploadPackagingCalls.count)",
                mimeType: "image/png",
                originalFilename: "a.png"
            )
        }
        service.uploadRecipientHandler = { _, _, _ in
            PackagingUploadedImage(mediaAssetID: "qr-9", mimeType: "image/png", originalFilename: "qr.png")
        }
        service.createHandler = { _, _ in
            PackagingCreatedRequest(
                id: "req-2",
                shipmentID: "part-1",
                shipmentNo: "SH/1",
                shippingMarkText: "MK-1",
                purchaseOrderNo: "PO/1",
                salesOrderNo: "SO/1",
                packagingTypeName: "打木箱",
                packagingVendor: .other,
                amount: "100.00",
                currencyCode: "CNY",
                status: .pendingPayment,
                version: 1
            )
        }
        let model = makeModel(service: service)
        await model.loadInitialIfNeeded()
        model.selectPackagingType("WOODEN_BOX")
        await model.selectVendor(.other)
        model.updateAmountInput("100")
        model.updateRemark("   ")
        model.selectImage(slot: .packaging, data: makePNGData())
        model.selectImage(slot: .quotation, data: makePNGData())
        model.setRecipientEnabled(.wechat, enabled: true)
        model.updateRecipientName(.wechat, value: " 李四 ")
        await model.uploadRecipientQR(method: .wechat, data: makePNGData())
        await model.submit()

        let call = try #require(service.createCalls.first)
        #expect(call.submission.packagingVendor == .other)
        #expect(call.submission.remark == nil)
        #expect(call.submission.paymentRecipients == [
            PackagingRecipientSubmission(
                paymentMethod: .wechat,
                recipientName: "李四",
                qrMediaAssetID: "qr-9"
            ),
        ])
        #expect(model.completionMessage == "费用提报成功，当前环境未配置 Web 地址，无法复制付款申请")
    }

    @Test
    func uploadFailureCachesFirstImageAndRetryReusesIt() async throws {
        let service = FakePackagingCostsServing()
        service.contextHandler = { _ in makeContext() }
        service.profileHandler = { makeReadyProfile() }
        var uploadCount = 0
        service.uploadPackagingHandler = { _, _, _ in
            uploadCount += 1
            if uploadCount == 2 {
                throw ShipmentError.network(.transport)
            }
            return PackagingUploadedImage(
                mediaAssetID: "media-\(uploadCount)",
                mimeType: "image/png",
                originalFilename: "a.png"
            )
        }
        service.createHandler = { _, _ in Self.createdChengxinRequest() }
        let model = makeModel(service: service)
        await model.loadInitialIfNeeded()
        model.selectPackagingType("WOODEN_FRAME")
        await model.selectVendor(.chengxin)
        model.updateAmountInput("10")
        model.selectImage(slot: .packaging, data: makePNGData())
        model.selectImage(slot: .quotation, data: makePNGData())
        await model.submit()

        #expect(service.createCalls.isEmpty)
        #expect(model.isOutcomeUnknown == false)
        #expect(model.submitError != nil)
        #expect(service.uploadPackagingCalls.count == 2)

        await model.submit()
        #expect(service.uploadPackagingCalls.count == 3)
        #expect(service.createCalls.count == 1)
        #expect(service.createCalls.first?.submission.packagingImageMediaAssetID == "media-1")
        #expect(service.createCalls.first?.submission.quotationImageMediaAssetID == "media-3")
        #expect(model.completionMessage != nil)
    }

    @Test
    func unknownCreateOutcomeLocksFormAndRetriesWithSameKeyAndPayload() async throws {
        let service = FakePackagingCostsServing()
        service.contextHandler = { _ in makeContext() }
        service.profileHandler = { makeReadyProfile() }
        service.uploadPackagingHandler = { _, _, _ in
            PackagingUploadedImage(
                mediaAssetID: "media-\(service.uploadPackagingCalls.count)",
                mimeType: "image/png",
                originalFilename: "a.png"
            )
        }
        var attempts = 0
        service.createHandler = { _, _ in
            attempts += 1
            if attempts == 1 {
                throw ShipmentError.network(.transport)
            }
            return Self.createdChengxinRequest()
        }
        let model = makeModel(service: service)
        await model.loadInitialIfNeeded()
        model.selectPackagingType("WOODEN_FRAME")
        await model.selectVendor(.chengxin)
        model.updateAmountInput("10")
        model.selectImage(slot: .packaging, data: makePNGData())
        model.selectImage(slot: .quotation, data: makePNGData())
        await model.submit()

        #expect(service.createCalls.count == 1)
        #expect(model.isOutcomeUnknown)
        #expect(model.isDismissDisabled)
        #expect(model.submitButtonTitle == "重试确认")
        #expect(model.canSubmitForm)
        let firstKey = service.createCalls[0].idempotencyKey
        let firstSubmission = service.createCalls[0].submission

        // 结果未知期间表单必须锁定，不能改金额、删图或重选类型。
        model.updateAmountInput("20")
        model.removeImage(slot: .packaging)
        model.selectPackagingType("WOODEN_BOX")
        #expect(model.amountInput == "10")
        #expect(model.imageDraft(for: .packaging) != nil)
        #expect(model.selectedPackagingType == "WOODEN_FRAME")

        await model.submit()
        #expect(service.createCalls.count == 2)
        #expect(service.createCalls[1].idempotencyKey == firstKey)
        #expect(service.createCalls[1].submission == firstSubmission)
        #expect(service.uploadPackagingCalls.count == 2)
        #expect(!model.isOutcomeUnknown)
        #expect(model.submitError == nil)
        #expect(model.completionMessage != nil)
    }

    @Test
    func definiteCreateErrorReleasesFrozenPayloadAndAllowsNewKey() async throws {
        let service = FakePackagingCostsServing()
        service.contextHandler = { _ in makeContext() }
        service.profileHandler = { makeReadyProfile() }
        service.uploadPackagingHandler = { _, _, _ in
            PackagingUploadedImage(
                mediaAssetID: "media-\(service.uploadPackagingCalls.count)",
                mimeType: "image/png",
                originalFilename: "a.png"
            )
        }
        var attempts = 0
        service.createHandler = { _, _ in
            attempts += 1
            if attempts == 1 {
                throw ShipmentError.network(.api(APIErrorResponse(
                    statusCode: 422,
                    code: "VALIDATION_FAILED",
                    message: "金额必须大于零",
                    fieldErrors: [:],
                    requestId: nil
                )))
            }
            return Self.createdChengxinRequest(amount: "20.00")
        }
        let model = makeModel(service: service)
        await model.loadInitialIfNeeded()
        model.selectPackagingType("WOODEN_FRAME")
        await model.selectVendor(.chengxin)
        model.updateAmountInput("10")
        model.selectImage(slot: .packaging, data: makePNGData())
        model.selectImage(slot: .quotation, data: makePNGData())
        await model.submit()

        #expect(!model.isOutcomeUnknown)
        #expect(!model.isDismissDisabled)
        #expect(model.submitError == "金额必须大于零")
        let firstKey = service.createCalls[0].idempotencyKey

        model.updateAmountInput("20")
        await model.submit()
        #expect(service.createCalls.count == 2)
        #expect(service.createCalls[1].idempotencyKey != firstKey)
        #expect(service.createCalls[1].submission.amount == "20.00")
        #expect(service.uploadPackagingCalls.count == 2)
        #expect(model.completionMessage != nil)
    }

    // MARK: - 夹具与替身

    private func makeModel(
        service: FakePackagingCostsServing,
        webBaseURL: URL? = nil
    ) -> PackagingCostModel {
        PackagingCostModel(
            target: PackagingCostTarget(shipment: makeActionShipmentItem()),
            service: service,
            webBaseURL: webBaseURL,
            onUnauthorized: {}
        )
    }

    static func createdChengxinRequest(amount: String = "10.00") -> PackagingCreatedRequest {
        PackagingCreatedRequest(
            id: "req-1",
            shipmentID: "part-1",
            shipmentNo: "SH/1",
            shippingMarkText: "MK-1",
            purchaseOrderNo: "PO/1",
            salesOrderNo: "SO/1",
            packagingTypeName: "打木架",
            packagingVendor: .chengxin,
            amount: amount,
            currencyCode: "CNY",
            status: .pendingPayment,
            version: 1
        )
    }
}

private func makeSummary(
    id: String = "req-1",
    status: PackagingRequestStatus = .pendingPayment,
    version: Int = 1,
    amount: String = "100.00"
) -> PackagingRequestSummary {
    PackagingRequestSummary(
        id: id,
        version: version,
        packagingTypeName: "打木架",
        packagingVendor: .chengxin,
        amount: amount,
        currencyCode: "CNY",
        status: status,
        submittedBy: PackagingPerson(id: "u1", name: "张三", avatarURL: ""),
        submittedAt: Date(timeIntervalSince1970: 1_800_000_000),
        paidBy: nil,
        paidAt: nil,
        remark: nil
    )
}

private func makeContext(
    existing: [PackagingRequestSummary] = [],
    owner: PackagingPerson? = PackagingPerson(id: "u1", name: "张三", avatarURL: ""),
    eligible: Bool = true,
    reason: PackagingUnavailableReason? = nil
) -> PackagingCostShipmentContext {
    PackagingCostShipmentContext(
        shipmentID: "part-1",
        shipmentNo: "SH/20261229-0001",
        shippingMarkText: "MK-1",
        purchaseOrderNo: "PO/20261229-0001",
        salesOrderNo: "SO/1",
        owner: owner,
        existingRequests: existing,
        eligible: eligible,
        unavailableReason: reason
    )
}

private func makeReadyProfile() -> PackagingPaymentProfile {
    PackagingPaymentProfile(
        vendor: "CHENGXIN",
        vendorName: "沙井·诚信木箱",
        version: 1,
        accounts: [
            PackagingRecipientAccount(
                id: "a1",
                paymentMethod: .alipay,
                recipientName: "张三",
                qrMediaAssetID: "qr-1",
                qrContentURL: nil
            ),
        ]
    )
}

private func makePNGData() -> Data {
    let renderer = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2))
    return renderer.pngData { context in
        UIColor.red.setFill()
        context.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
    }
}

private final class FakePackagingCostsServing: PackagingCostsServing, @unchecked Sendable {
    var contextHandler: (String) async throws -> PackagingCostShipmentContext = { _ in
        fatalError("contextHandler not configured")
    }
    var typesHandler: () async throws -> [PackagingTypeOption] = { [] }
    var profileHandler: () async throws -> PackagingPaymentProfile = { makeReadyProfile() }
    var uploadPackagingHandler: (Data, String, String) async throws -> PackagingUploadedImage = { _, _, _ in
        fatalError("uploadPackagingHandler not configured")
    }
    var uploadRecipientHandler: (Data, String, String) async throws -> PackagingUploadedImage = { _, _, _ in
        fatalError("uploadRecipientHandler not configured")
    }
    var createHandler: (String, PackagingCostSubmission) async throws -> PackagingCreatedRequest = { _, _ in
        fatalError("createHandler not configured")
    }
    var updateHandler: (String, String, Int) async throws -> PackagingRequestSummary = { _, _, _ in
        fatalError("updateHandler not configured")
    }
    var recipientImageHandler: (String) async throws -> Data = { _ in Data() }

    var typesError: Error?

    private(set) var contextCalls: [String] = []
    private(set) var typeCallCount = 0
    private(set) var profileCallCount = 0
    private(set) var uploadPackagingCalls: [(data: Data, fileName: String, mimeType: String)] = []
    private(set) var uploadRecipientCalls: [(data: Data, fileName: String, mimeType: String)] = []
    private(set) var createCalls: [(idempotencyKey: String, submission: PackagingCostSubmission)] = []
    private(set) var updateCalls: [(requestID: String, amount: String, expectedVersion: Int)] = []
    private(set) var recipientImageIDs: [String] = []

    func shipmentContext(shipmentID: String) async throws -> PackagingCostShipmentContext {
        contextCalls.append(shipmentID)
        return try await contextHandler(shipmentID)
    }

    func packagingTypeOptions() async throws -> [PackagingTypeOption] {
        typeCallCount += 1
        if let typesError { throw typesError }
        return try await typesHandler()
    }

    func vendorProfile() async throws -> PackagingPaymentProfile {
        profileCallCount += 1
        return try await profileHandler()
    }

    func uploadPackagingImage(
        data: Data,
        fileName: String,
        mimeType: String
    ) async throws -> PackagingUploadedImage {
        uploadPackagingCalls.append((data, fileName, mimeType))
        return try await uploadPackagingHandler(data, fileName, mimeType)
    }

    func uploadRecipientImage(
        data: Data,
        fileName: String,
        mimeType: String
    ) async throws -> PackagingUploadedImage {
        uploadRecipientCalls.append((data, fileName, mimeType))
        return try await uploadRecipientHandler(data, fileName, mimeType)
    }

    func createRequest(
        idempotencyKey: String,
        submission: PackagingCostSubmission
    ) async throws -> PackagingCreatedRequest {
        createCalls.append((idempotencyKey, submission))
        return try await createHandler(idempotencyKey, submission)
    }

    func updateAmount(
        requestID: String,
        amount: String,
        expectedVersion: Int
    ) async throws -> PackagingRequestSummary {
        updateCalls.append((requestID, amount, expectedVersion))
        return try await updateHandler(requestID, amount, expectedVersion)
    }

    func recipientImageData(mediaAssetID: String) async throws -> Data {
        recipientImageIDs.append(mediaAssetID)
        return try await recipientImageHandler(mediaAssetID)
    }
}
