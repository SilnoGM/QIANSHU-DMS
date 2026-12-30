import Foundation
import InvoiceRequests
import Networking
import SalesOrders
import Testing
@testable import QianshuDMS

@Suite("InvoiceRequestFormModel")
@MainActor
struct InvoiceRequestFormModelTests {
    @Test
    func refillLoadsDetailRateAndRetryRecoversFromError() async {
        let service = FakeInvoiceRequestsServing()
        service.exchangeRateHandler = { "30.00" }
        let record = invoiceTestRecord(
            id: "ir-1",
            version: 4,
            status: .returned,
            latestReturnReason: "列表原因",
            salesOrderID: "so-1",
            salesOrderNo: "SO/1"
        )
        let detail = invoiceTestDetail(
            record: record,
            lines: [
                InvoiceRequestLine(lineNo: 1, productName: "设备", quantity: 2, unitPrice: "100", amount: "200"),
            ],
            history: [
                InvoiceRequestHistoryEntry(action: "RETURN", fromStatus: .pendingReview, toStatus: .returned, reason: "金额有误", actorUserID: "u-2", actorName: "财务", actorAvatarURL: nil, actingForUserID: nil, actingForName: nil, occurredAt: "2026-12-02T09:00:00.000Z"),
            ]
        )
        service.detailHandler = { id in
            #expect(id == "ir-1")
            return detail
        }
        let model = InvoiceRequestFormModel(
            service: service,
            currentUserID: "u-1",
            editingID: "ir-1",
            onUnauthorized: {}
        )
        await model.loadIfNeeded()
        #expect(service.detailIDs == ["ir-1"])
        #expect(service.exchangeRateCallCount == 1)
        #expect(model.editingVersion == 4)
        #expect(model.form.buyerName == "测试公司")
        #expect(model.form.buyerTaxID == "12345678")
        #expect(!model.form.buyerVerified)
        #expect(model.form.lines.map(\.quantity) == ["2"])
        #expect(model.form.lines.map(\.unitPrice) == ["100"])
        #expect(model.form.totalAmount == "210")
        #expect(model.form.salesOrderID == "so-1")
        #expect(model.selectedSalesOrder?.orderNo == "SO/1")
        #expect(model.selectedSalesOrder?.customerName == "客户甲")
        #expect(model.selectedSalesOrder?.orderStatusTitle == "已确认")
        #expect(model.ownerUserID == "u-1")
        #expect(model.returnedReason == "金额有误")
        #expect(model.totals.totalAmount == "210")
        #expect(model.totals.totalInvalid == false)
        #expect(model.estimatedCostCNY == "31")
        #expect(model.costHint == "按当前汇率 30.00 预估，实际以结算入账为准。")
        #expect(!model.hasUnsavedChanges)

        await model.loadIfNeeded()
        #expect(service.detailIDs.count == 1)
        #expect(service.exchangeRateCallCount == 1)

        let failing = FakeInvoiceRequestsServing()
        failing.exchangeRateHandler = { nil }
        failing.detailHandler = { _ in
            throw InvoiceRequestError.network(.api(APIErrorResponse(
                statusCode: 404,
                code: "INVOICE_REQUEST_NOT_FOUND",
                message: "开票申请不存在",
                fieldErrors: [:],
                requestId: nil
            )))
        }
        let failedModel = InvoiceRequestFormModel(
            service: failing,
            currentUserID: "u-1",
            editingID: "ir-1",
            onUnauthorized: {}
        )
        await failedModel.loadIfNeeded()
        #expect(failedModel.loadErrorMessage == "开票申请不存在")
        #expect(failedModel.isSubmitDisabled)
        #expect(failedModel.costHint == "汇率暂不可用，暂时无法预估。")
        failing.detailHandler = { _ in detail }
        await failedModel.retryLoadRefill()
        #expect(failedModel.loadErrorMessage == nil)
        #expect(failedModel.form.buyerName == "测试公司")
        #expect(failedModel.editingVersion == 4)
    }

    @Test
    func editingTracksAutoTotalManualOverrideLinesVerificationAndSalesOrder() async {
        let service = FakeInvoiceRequestsServing()
        service.exchangeRateHandler = { "30.00" }
        let model = InvoiceRequestFormModel(
            service: service,
            currentUserID: "u-1",
            editingID: nil,
            onUnauthorized: {}
        )
        await model.loadIfNeeded()
        #expect(model.pageTitle == "开票申请")
        #expect(model.submitButtonTitle == "提交申请")

        model.updateLineProductName(index: 0, value: "设备")
        model.updateLineUnitPrice(index: 0, value: "30")
        #expect(model.form.totalAmount == "32")
        #expect(model.totals.salesAmount == "30")
        #expect(model.totals.taxAmount == "2")
        #expect(model.estimatedCostCNY == "31")
        model.updateLineQuantity(index: 0, value: "2")
        #expect(model.form.totalAmount == "63")
        model.stepLineQuantity(index: 0, delta: -1)
        #expect(model.form.lines[0].quantity == "1")
        #expect(model.form.totalAmount == "32")
        model.updateLineUnitPrice(index: 0, value: "abc30")
        #expect(model.form.lines[0].unitPrice == "30")

        model.setTotalAmount("31")
        #expect(model.totals.totalAmount == "31")
        #expect(model.totals.taxAmount == "1")
        #expect(model.totals.taxAdjusted == true)
        model.updateLineUnitPrice(index: 0, value: "100")
        #expect(model.form.totalAmount == "31")
        #expect(model.totals.totalInvalid == true)

        while InvoiceRequestLogic.canAddLine(count: model.form.lines.count) {
            model.addLine()
        }
        #expect(model.form.lines.count == 5)
        model.addLine()
        #expect(model.form.lines.count == 5)
        model.removeLine(index: 4)
        #expect(model.form.lines.count == 4)
        model.removeLine(index: 3)
        model.removeLine(index: 2)
        model.removeLine(index: 1)
        #expect(model.form.lines.count == 1)
        model.removeLine(index: 0)
        #expect(model.form.lines.count == 1)

        model.setBuyerName("测试公司")
        model.setBuyerTaxID("12345678")
        #expect(model.isBuyerVerificationRequired)
        #expect(model.canVerifyBuyer)
        model.setBuyerVerified(true)
        #expect(model.form.buyerVerified)
        model.setBuyerName("新公司")
        #expect(!model.form.buyerVerified)
        model.setBuyerVerified(true)
        model.setBuyerTaxID("00000000")
        #expect(!model.form.buyerVerified)
        #expect(model.showsPersonalBuyerHint)
        #expect(!model.isBuyerVerificationRequired)
        model.clearBuyerInfo()
        #expect(model.form.buyerName.isEmpty)
        #expect(model.form.buyerTaxID.isEmpty)

        let order = salesOrderTestItem(id: "so-2", orderNo: "SO/2")
        model.selectSalesOrder(order)
        #expect(model.form.salesOrderID == "so-2")
        #expect(model.selectedSalesOrder?.orderNo == "SO/2")
        #expect(model.selectedSalesOrder?.orderStatusTitle == "已确认")
        #expect(model.hasUnsavedChanges)
        model.clearSalesOrder()
        #expect(model.form.salesOrderID == nil)
        #expect(model.selectedSalesOrder == nil)
    }

    @Test
    func validationShortCircuitsBeforeNetworkSubmit() async {
        let service = FakeInvoiceRequestsServing()
        let model = InvoiceRequestFormModel(
            service: service,
            currentUserID: "u-1",
            editingID: nil,
            onUnauthorized: {}
        )
        #expect(!model.validateForSubmit())
        #expect(model.fieldError == .buyerName)
        let outcome = await model.submit(duplicateAcknowledged: false)
        #expect(outcome == .failed)
        #expect(service.createCalls.isEmpty)
    }

    @Test
    func createSubmitHandlesDuplicateConfirmationAndUnknownRetryWithFrozenKey() async throws {
        let service = FakeInvoiceRequestsServing()
        let model = makeValidCreateModel(service: service)
        let duplicateError = InvoiceRequestError.network(.api(APIErrorResponse(
            statusCode: 409,
            code: "INVOICE_REQUEST_DUPLICATE_SUSPECTED",
            message: "存在疑似重复申请",
            fieldErrors: ["duplicateSuspects": ["INV/1 ｜ RETURNED ｜ 2026-12-01"]],
            requestId: nil
        )))
        service.createHandler = { input, _ in
            if !input.duplicateAcknowledged {
                throw duplicateError
            }
            return InvoiceRequestMutationResult(id: "ir-new", invoiceNo: "INV/NEW", status: .pendingReview, version: 1)
        }
        #expect(model.validateForSubmit())
        let duplicateOutcome = await model.submit(duplicateAcknowledged: false)
        guard case .duplicate(let items) = duplicateOutcome else {
            Issue.record("expected duplicate outcome")
            return
        }
        #expect(items.map(\.invoiceNo) == ["INV/1"])
        #expect(model.errorMessage == nil)
        #expect(service.createCalls.count == 1)
        #expect(service.createCalls[0].submission.duplicateAcknowledged == false)
        let firstKey = service.createCalls[0].requestKey

        let successOutcome = await model.submit(duplicateAcknowledged: true)
        #expect(successOutcome == .success)
        #expect(service.createCalls.count == 2)
        #expect(service.createCalls[1].submission.duplicateAcknowledged == true)
        #expect(service.createCalls[1].requestKey != firstKey)
        #expect(model.completionMessage == "开票申请已提交")
        #expect(!model.hasUnsavedChanges)
        #expect(!model.isOutcomeUnknown)

        // 结果未知：冻结请求与请求键，重试必须发送完全相同载荷与同一个键。
        let unknownService = FakeInvoiceRequestsServing()
        let unknownModel = makeValidCreateModel(service: unknownService)
        var callCount = 0
        unknownService.createHandler = { _, _ in
            callCount += 1
            if callCount == 1 {
                throw InvoiceRequestError.network(.transport)
            }
            return InvoiceRequestMutationResult(id: "ir-new", invoiceNo: "INV/NEW", status: .pendingReview, version: 1)
        }
        let failed = await unknownModel.submit(duplicateAcknowledged: false)
        #expect(failed == .failed)
        #expect(unknownModel.isOutcomeUnknown)
        #expect(unknownModel.isFormLocked)
        #expect(!unknownModel.canClose)
        #expect(unknownModel.submitButtonTitle == "重试确认")
        #expect(unknownModel.errorMessage == "暂时无法确认开票申请是否已提交，请再次点击“重试确认”核对结果。系统会重试同一次申请。")
        #expect(unknownService.createCalls.count == 1)
        let frozenKey = unknownService.createCalls[0].requestKey
        let frozenInput = unknownService.createCalls[0].submission

        let retried = await unknownModel.submit(duplicateAcknowledged: false)
        #expect(retried == .success)
        #expect(unknownService.createCalls.count == 2)
        #expect(unknownService.createCalls[1].requestKey == frozenKey)
        #expect(unknownService.createCalls[1].submission == frozenInput)
        #expect(!unknownModel.isOutcomeUnknown)
        #expect(unknownModel.submitButtonTitle == "提交申请")
        #expect(unknownModel.completionMessage == "开票申请已提交")
    }

    @Test
    func submitDefiniteFailureClearsFrozenAndUnauthorizedNotifies() async {
        let service = FakeInvoiceRequestsServing()
        let model = makeValidCreateModel(service: service)
        service.createHandler = { _, _ in
            throw InvoiceRequestError.network(.api(APIErrorResponse(
                statusCode: 422,
                code: "INVOICE_REQUEST_TOTAL_MISMATCH",
                message: "含税总计与明细不匹配",
                fieldErrors: [:],
                requestId: nil
            )))
        }
        let outcome = await model.submit(duplicateAcknowledged: false)
        #expect(outcome == .failed)
        #expect(model.errorMessage == "含税总计与明细不匹配")
        #expect(!model.isOutcomeUnknown)
        #expect(!model.isFormLocked)
        model.setRecipientName("新收件人")
        service.createHandler = nil
        #expect(await model.submit(duplicateAcknowledged: false) == .success)
        #expect(service.createCalls.count == 2)
        #expect(service.createCalls[0].requestKey != service.createCalls[1].requestKey)

        let unauthorizedService = FakeInvoiceRequestsServing()
        var unauthorizedCount = 0
        let unauthorizedModelWithCallback = InvoiceRequestFormModel(
            service: unauthorizedService,
            currentUserID: "u-1",
            editingID: nil,
            onUnauthorized: { unauthorizedCount += 1 }
        )
        fillValidCreateForm(unauthorizedModelWithCallback)
        unauthorizedService.createHandler = { _, _ in
            throw InvoiceRequestError.network(.api(APIErrorResponse(
                statusCode: 401,
                code: "UNAUTHORIZED",
                message: "请登录",
                fieldErrors: [:],
                requestId: nil
            )))
        }
        _ = await unauthorizedModelWithCallback.submit(duplicateAcknowledged: false)
        #expect(unauthorizedCount == 1)
    }

    @Test
    func resubmitUsesLoadedVersionAndUpdatesCompletionMessage() async {
        let service = FakeInvoiceRequestsServing()
        service.detailHandler = { _ in
            invoiceTestDetail(record: invoiceTestRecord(id: "ir-1", version: 4, status: .returned))
        }
        let model = InvoiceRequestFormModel(
            service: service,
            currentUserID: "u-1",
            editingID: "ir-1",
            onUnauthorized: {}
        )
        await model.loadIfNeeded()
        model.setBuyerVerified(true)
        #expect(model.pageTitle == "重新提交")
        #expect(model.validateForSubmit())
        let outcome = await model.submit(duplicateAcknowledged: false)
        #expect(outcome == .success)
        #expect(service.resubmitCalls.count == 1)
        #expect(service.resubmitCalls[0].id == "ir-1")
        #expect(service.resubmitCalls[0].expectedVersion == 4)
        #expect(service.resubmitCalls[0].submission.lines.count == 1)
        #expect(model.completionMessage == "开票申请已重新提交")
    }

    private func makeValidCreateModel(service: FakeInvoiceRequestsServing) -> InvoiceRequestFormModel {
        let model = InvoiceRequestFormModel(
            service: service,
            currentUserID: "u-1",
            editingID: nil,
            onUnauthorized: {}
        )
        fillValidCreateForm(model)
        return model
    }

    private func fillValidCreateForm(_ model: InvoiceRequestFormModel) {
        model.setBuyerName("测试公司")
        model.setBuyerTaxID("00000000")
        model.setRecipientName("陈先生")
        model.setRecipientPhone("0912345678")
        model.setRecipientAddress("测试地址")
        model.updateLineProductName(index: 0, value: "设备")
        model.updateLineUnitPrice(index: 0, value: "30")
    }
}
