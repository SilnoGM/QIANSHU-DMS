import Foundation
import InvoiceRequests
import Testing

@Suite("InvoiceRequestLogic")
struct InvoiceRequestLogicTests {
    @Test
    func statusesTabsAndQueryNormalization() {
        #expect(InvoiceRequestStatus.pendingReview.title == "开票审核中")
        #expect(InvoiceRequestStatus.returned.title == "已退回")
        #expect(InvoiceRequestStatus.notified.title == "已通知开票")
        #expect(InvoiceRequestStatus.issued.title == "已开出邮寄")
        #expect(InvoiceRequestStatus.settled.title == "已结算入账")
        #expect(InvoiceRequestStatus.cancelled.title == "已取消")
        #expect(InvoiceRequestStatus.pendingReview.tone == .warning)
        #expect(InvoiceRequestStatus.notified.tone == .warning)
        #expect(InvoiceRequestStatus.issued.tone == .success)
        #expect(InvoiceRequestStatus.settled.tone == .success)
        #expect(InvoiceRequestStatus.returned.tone == .danger)
        #expect(InvoiceRequestStatus.cancelled.tone == .neutral)
        #expect(InvoiceRequestLogic.statusTabs == [
            .all, .pendingReview, .returned, .notified, .issued, .settled, .cancelled,
        ])

        let query = InvoiceRequestLogic.makeQuery(page: 0, keyword: "  INV/1  ", tab: .returned)
        #expect(query.page == 1)
        #expect(query.pageSize == 20)
        #expect(query.keyword == "INV/1")
        #expect(query.status == .returned)

        let allQuery = InvoiceRequestLogic.makeQuery(page: 2, keyword: "   ", tab: .all)
        #expect(allQuery.status == nil)
        #expect(allQuery.keyword == nil)

        let long = String(repeating: "字", count: 140)
        let truncated = InvoiceRequestLogic.normalizedKeyword(long) ?? ""
        #expect(truncated.unicodeScalars.count == 128)
        #expect(InvoiceRequestLogic.historyActionTitle("SUBMIT") == "提交申请")
        #expect(InvoiceRequestLogic.historyActionTitle("UPLOAD_DOCUMENT") == "上传发票照片")
        #expect(InvoiceRequestLogic.historyActionTitle("OTHER") == "OTHER")
        #expect(InvoiceRequestLogic.salesOrderStatusTitle("COMPLETED") == "已完成")
        #expect(InvoiceRequestLogic.salesOrderStatusTitle(nil) == nil)
    }

    @Test
    func totalsAutoTaxOverrideToleranceAndEstimatedCost() {
        // 30 × 1 自动营业税额 = round(1.5) = 2，总计 32。
        let auto = InvoiceRequestLogic.calculateTotals(
            lines: [InvoiceRequestFormLineDraft(productName: "设备", quantity: "1", unitPrice: "30")],
            totalOverride: ""
        )
        #expect(auto.salesAmount == "30")
        #expect(auto.taxAmount == "2")
        #expect(auto.totalAmount == "32")
        #expect(auto.computedTotalAmount == "32")
        #expect(auto.taxAdjusted == false)
        #expect(auto.totalInvalid == false)
        #expect(auto.lineAmounts == ["30"])

        // 票面总计 31 在 ±0.5 元容差内，税额按 31 - 30 = 1 倒推。
        let adjusted = InvoiceRequestLogic.calculateTotals(
            lines: [InvoiceRequestFormLineDraft(productName: "设备", quantity: "1", unitPrice: "30")],
            totalOverride: "31"
        )
        #expect(adjusted.salesAmount == "30")
        #expect(adjusted.taxAmount == "1")
        #expect(adjusted.totalAmount == "31")
        #expect(adjusted.taxAdjusted == true)
        #expect(adjusted.totalInvalid == false)

        // 偏差 1 元 > 0.5 元，回退自动口径并标记非法。
        let invalid = InvoiceRequestLogic.calculateTotals(
            lines: [InvoiceRequestFormLineDraft(productName: "设备", quantity: "1", unitPrice: "30")],
            totalOverride: "34"
        )
        #expect(invalid.totalAmount == "32")
        #expect(invalid.totalInvalid == true)

        let partial = InvoiceRequestLogic.calculateTotals(
            lines: [
                InvoiceRequestFormLineDraft(productName: "设备", quantity: "2", unitPrice: "100"),
                InvoiceRequestFormLineDraft(productName: "配件", quantity: "", unitPrice: "10"),
            ],
            totalOverride: ""
        )
        #expect(partial.salesAmount == nil)
        #expect(partial.totalAmount == nil)
        #expect(partial.lineAmounts == ["200", nil])

        #expect(InvoiceRequestLogic.stepQuantity("", delta: 1) == "1")
        #expect(InvoiceRequestLogic.stepQuantity("1", delta: -1) == "1")
        #expect(InvoiceRequestLogic.stepQuantity("1000000", delta: 1) == "1000000")
        #expect(InvoiceRequestLogic.canAddLine(count: 4))
        #expect(!InvoiceRequestLogic.canAddLine(count: 5))
        #expect(InvoiceRequestLogic.canRemoveLine(count: 2))
        #expect(!InvoiceRequestLogic.canRemoveLine(count: 1))

        #expect(InvoiceRequestLogic.estimatedCostCNY(totalAmount: "1000", exchangeRate: "30") == "32")
        #expect(InvoiceRequestLogic.estimatedCostCNY(totalAmount: "1050", exchangeRate: "30") == "33")
        #expect(InvoiceRequestLogic.estimatedCostCNY(totalAmount: "1000", exchangeRate: nil) == nil)
        #expect(InvoiceRequestLogic.estimatedCostCNY(totalAmount: "1000", exchangeRate: "0") == nil)
    }

    @Test
    func formatsCurrencyDateTimeAndCompanyLookup() {
        #expect(InvoiceRequestLogic.formatTWD("1234") == "TWD 1,234")
        #expect(InvoiceRequestLogic.formatTWD(nil) == "—")
        #expect(InvoiceRequestLogic.formatCNY("123.4") == "CNY 123.40")
        #expect(InvoiceRequestLogic.formatExchangeRate("30") == "30.00")
        #expect(InvoiceRequestLogic.formatExchangeRate("30.126") == "30.13")
        #expect(InvoiceRequestLogic.formatExchangeRate(nil) == nil)
        #expect(InvoiceRequestLogic.formatDateTime("2026-12-01T08:00:00.000Z") == "2026-12-01 16:00")
        #expect(InvoiceRequestLogic.formatDateTime(nil) == "—")

        #expect(InvoiceRequestLogic.isCompanyLookupTaxID("12345678"))
        #expect(!InvoiceRequestLogic.isCompanyLookupTaxID("00000000"))
        #expect(!InvoiceRequestLogic.isCompanyLookupTaxID("1234567"))
        #expect(InvoiceRequestLogic.companyLookupURL(taxID: "12345678")?.absoluteString == "https://company.g0v.ronny.tw/id/12345678")
        #expect(InvoiceRequestLogic.companyLookupURL(taxID: "00000000") == nil)
    }

    @Test
    func buildSubmissionValidationOrderAndOptionalFields() {
        var state = InvoiceRequestFormState(
            buyerName: " 测试公司 ",
            buyerTaxID: "12345678",
            buyerVerified: true,
            invoiceRemark: "  发票备注  ",
            internalRemark: "   ",
            salesOrderID: "  ",
            recipientName: " 陈先生 ",
            recipientPhone: " 0912345678 ",
            recipientAddress: " 地址 ",
            lines: [InvoiceRequestFormLineDraft(productName: " 设备 ", quantity: "2", unitPrice: "100")],
            totalAmount: ""
        )
        guard case .success(let submission) = InvoiceRequestLogic.buildSubmission(state: state) else {
            Issue.record("expected success")
            return
        }
        #expect(submission.buyerName == "测试公司")
        #expect(submission.invoiceRemark == "发票备注")
        #expect(submission.internalRemark == nil)
        #expect(submission.salesOrderID == nil)
        #expect(submission.recipientName == "陈先生")
        #expect(submission.lines == [InvoiceRequestLineSubmission(productName: "设备", quantity: 2, unitPrice: "100")])
        #expect(submission.totalAmount == nil)
        #expect(submission.duplicateAcknowledged == false)

        guard case .success(let acknowledged) = InvoiceRequestLogic.buildSubmission(state: state, duplicateAcknowledged: true) else {
            Issue.record("expected success")
            return
        }
        #expect(acknowledged.duplicateAcknowledged == true)

        state.buyerTaxID = "00000000"
        state.buyerVerified = false
        guard case .success = InvoiceRequestLogic.buildSubmission(state: state) else {
            Issue.record("个人抬头不应要求核验")
            return
        }

        state.buyerTaxID = "12345678"
        #expect(InvoiceRequestLogic.buildSubmission(state: state) == .invalid(.buyerVerified))

        state.buyerName = " "
        #expect(InvoiceRequestLogic.buildSubmission(state: state) == .invalid(.buyerName))

        state.buyerName = "公司"
        state.buyerTaxID = "1234567"
        #expect(InvoiceRequestLogic.buildSubmission(state: state) == .invalid(.buyerTaxID))

        state.buyerTaxID = "00000000"
        state.recipientName = " "
        #expect(InvoiceRequestLogic.buildSubmission(state: state) == .invalid(.recipientName))
        state.recipientName = "陈"
        state.recipientPhone = " "
        #expect(InvoiceRequestLogic.buildSubmission(state: state) == .invalid(.recipientPhone))
        state.recipientPhone = "09"
        state.recipientAddress = " "
        #expect(InvoiceRequestLogic.buildSubmission(state: state) == .invalid(.recipientAddress))
        state.recipientAddress = "址"

        state.lines = []
        #expect(InvoiceRequestLogic.buildSubmission(state: state) == .invalid(.lines))
        state.lines = Array(repeating: InvoiceRequestFormLineDraft(productName: "品", quantity: "1", unitPrice: "1"), count: 6)
        #expect(InvoiceRequestLogic.buildSubmission(state: state) == .invalid(.lines))
        state.lines = [InvoiceRequestFormLineDraft(productName: " ", quantity: "1", unitPrice: "1")]
        #expect(InvoiceRequestLogic.buildSubmission(state: state) == .invalid(.lineProductName(0)))
        state.lines = [InvoiceRequestFormLineDraft(productName: "品", quantity: "0", unitPrice: "1")]
        #expect(InvoiceRequestLogic.buildSubmission(state: state) == .invalid(.lineQuantity(0)))
        state.lines = [InvoiceRequestFormLineDraft(productName: "品", quantity: "1", unitPrice: "0")]
        #expect(InvoiceRequestLogic.buildSubmission(state: state) == .invalid(.lineUnitPrice(0)))
        state.lines = [InvoiceRequestFormLineDraft(productName: "品", quantity: "1", unitPrice: "30")]
        state.totalAmount = "34"
        #expect(InvoiceRequestLogic.buildSubmission(state: state) == .invalid(.totalAmount))
        state.totalAmount = "31"
        guard case .success(let adjusted) = InvoiceRequestLogic.buildSubmission(state: state) else {
            Issue.record("expected success")
            return
        }
        #expect(adjusted.totalAmount == "31")
    }

    @Test
    func refillStateLatestReturnReasonAndDuplicateParsing() {
        let record = makeRecord(id: "ir-1", status: .returned, latestReturnReason: "列表原因")
        let detail = InvoiceRequestDetail(
            record: record,
            lines: [
                InvoiceRequestLine(lineNo: 1, productName: "设备", quantity: 2, unitPrice: "100", amount: "200"),
            ],
            history: [
                InvoiceRequestHistoryEntry(action: "SUBMIT", fromStatus: nil, toStatus: .pendingReview, reason: nil, actorUserID: "u1", actorName: "张三", actorAvatarURL: nil, actingForUserID: nil, actingForName: nil, occurredAt: "2026-12-01T08:00:00.000Z"),
                InvoiceRequestHistoryEntry(action: "RETURN", fromStatus: .pendingReview, toStatus: .returned, reason: "金额有误", actorUserID: "u2", actorName: "财务", actorAvatarURL: nil, actingForUserID: nil, actingForName: nil, occurredAt: "2026-12-01T09:00:00.000Z"),
            ],
            document: nil,
            duplicateSuspected: false,
            duplicateSuspects: [],
            foreignUnitsPerCNYSnapshot: nil,
            exchangeRateVersionSnapshot: nil,
            rateCapturedAt: nil,
            fundPostingBatchID: nil
        )
        let state = InvoiceRequestLogic.formState(from: detail)
        #expect(state.buyerName == record.buyerName)
        #expect(state.buyerTaxID == record.buyerTaxID)
        #expect(state.buyerVerified == false)
        #expect(state.lines.count == 1)
        #expect(state.lines[0].quantity == "2")
        #expect(state.lines[0].unitPrice == "100")
        #expect(state.totalAmount == record.totalAmount)
        #expect(state.salesOrderID == record.salesOrderID)
        #expect(InvoiceRequestLogic.latestReturnReason(for: detail) == "金额有误")

        let items = InvoiceRequestLogic.parseDuplicateSuspects(fieldErrors: [
            "duplicateSuspects": [
                "INV/20261201-0001 ｜ RETURNED ｜ 2026-12-01",
                "bad-format",
            ],
        ])
        #expect(items.count == 1)
        #expect(items[0].invoiceNo == "INV/20261201-0001")
        #expect(items[0].statusRaw == "RETURNED")
        #expect(items[0].date == "2026-12-01")
        #expect(items[0].statusTitle == "已退回")
    }
}

private func makeRecord(
    id: String,
    status: InvoiceRequestStatus,
    latestReturnReason: String? = nil
) -> InvoiceRequestRecord {
    InvoiceRequestRecord(
        id: id,
        version: 1,
        invoiceNo: "INV/20261201-0001",
        status: status,
        buyerName: "测试公司",
        buyerTaxID: "12345678",
        salesOrderID: "so-1",
        salesOrderNo: "SO/1",
        salesOrderCustomerName: "客户甲",
        salesOrderStatus: "CONFIRMED",
        salesAmount: "200",
        taxAmount: "10",
        totalAmount: "210",
        lineCount: 1,
        lineSummary: "设备",
        invoiceRemark: "发票备注",
        internalRemark: "内部备注",
        creatorUserID: "u1",
        creatorName: "张三",
        creatorAvatarURL: nil,
        submittedOnBehalfByUserID: nil,
        submittedOnBehalfByName: nil,
        submittedAt: "2026-12-01T08:00:00.000Z",
        lastSubmittedAt: "2026-12-01T08:00:00.000Z",
        notifiedAt: nil,
        returnedAt: "2026-12-01T09:00:00.000Z",
        latestReturnReason: latestReturnReason,
        documentUploadedAt: nil,
        settleableAt: nil,
        settledAt: nil,
        settleAmountCNY: nil,
        cancelledAt: nil,
        cancelReason: nil,
        documentMediaAssetID: nil,
        recipientName: "陈先生",
        recipientPhone: "0912345678",
        recipientAddress: "地址"
    )
}
