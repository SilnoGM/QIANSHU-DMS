import Foundation
import PersonalFinance
import Testing

@Suite("PersonalFinanceLogic")
struct PersonalFinanceLogicTests {
    @Test
    func formatsAmountsAndDates() {
        #expect(PersonalFinanceLogic.formatCNY("70604.65") == "CNY 70,604.65")
        #expect(PersonalFinanceLogic.formatCNY("-2701.17") == "CNY -2,701.17")
        #expect(PersonalFinanceLogic.formatCNY(nil) == "—")
        #expect(PersonalFinanceLogic.maskedCNY() == "CNY ******")
        #expect(PersonalFinanceLogic.formatLedgerAmount(direction: .credit, amount: "100.00") == "+CNY 100.00")
        #expect(PersonalFinanceLogic.formatLedgerAmount(direction: .debit, amount: "100.00") == "-CNY 100.00")
        #expect(PersonalFinanceLogic.isNegativeAmount("-0.01"))
        #expect(!PersonalFinanceLogic.isNegativeAmount("-0.00"))
        #expect(!PersonalFinanceLogic.isNegativeAmount("0.00"))
        #expect(!PersonalFinanceLogic.isNegativeAmount("abc"))
        #expect(PersonalFinanceLogic.formatDate(fundTestDate("2026-12-30T16:30:00.000Z")) == "2026-12-31")
        #expect(PersonalFinanceLogic.formatTime(fundTestDate("2026-12-30T16:30:00.000Z")) == "00:30")
        #expect(PersonalFinanceLogic.formatDateTime(fundTestDate("2026-12-30T16:30:00.000Z")) == "2026-12-31 00:30")
        #expect(PersonalFinanceLogic.formatDateTime("2026-12-30T16:30:00.000Z") == "2026-12-31 00:30")
        #expect(PersonalFinanceLogic.formatDateTime(nil) == "—")
        #expect(PersonalFinanceLogic.formatDateTime("bad") == "bad")
    }

    @Test
    func openedDaysUsesShanghaiNaturalDaysAndClampsFuture() {
        let created = fundTestDate("2026-12-30T15:30:00.000Z") // 上海 12-30 23:30
        let sameDay = fundTestDate("2026-12-30T15:59:00.000Z") // 上海 12-30 23:59
        let nextDay = fundTestDate("2026-12-30T16:01:00.000Z") // 上海 12-31 00:01
        #expect(PersonalFinanceLogic.resolveOpenedDays(createdAt: created, now: sameDay) == 1)
        #expect(PersonalFinanceLogic.resolveOpenedDays(createdAt: created, now: nextDay) == 2)
        #expect(PersonalFinanceLogic.resolveOpenedDays(createdAt: nextDay, now: sameDay) == 1)
        let later = fundTestDate("2027-01-30T00:00:00.000Z")
        #expect(PersonalFinanceLogic.resolveOpenedDays(createdAt: created, now: later) == 32)
    }

    @Test
    func validatesAndNormalizesWithdrawalAmounts() {
        #expect(PersonalFinanceLogic.validateWithdrawalAmount(nil) == .invalid(.required))
        #expect(PersonalFinanceLogic.validateWithdrawalAmount("   ") == .invalid(.required))
        #expect(PersonalFinanceLogic.validateWithdrawalAmount("0") == .invalid(.invalid))
        #expect(PersonalFinanceLogic.validateWithdrawalAmount("0.00") == .invalid(.invalid))
        #expect(PersonalFinanceLogic.validateWithdrawalAmount("0.001") == .invalid(.invalid))
        #expect(PersonalFinanceLogic.validateWithdrawalAmount("01") == .invalid(.invalid))
        #expect(PersonalFinanceLogic.validateWithdrawalAmount("-1") == .invalid(.invalid))
        #expect(PersonalFinanceLogic.validateWithdrawalAmount("1.234") == .invalid(.invalid))
        #expect(PersonalFinanceLogic.validateWithdrawalAmount("abc") == .invalid(.invalid))
        #expect(PersonalFinanceLogic.validateWithdrawalAmount("100") == .valid("100.00"))
        #expect(PersonalFinanceLogic.validateWithdrawalAmount(" 100.5 ") == .valid("100.50"))
        #expect(PersonalFinanceLogic.validateWithdrawalAmount("0.1") == .valid("0.10"))
        #expect(PersonalFinanceLogic.validateWithdrawalAmount("0.01") == .valid("0.01"))
        #expect(PersonalFinanceLogic.validateWithdrawalAmount("9999999999999999999999999999") == .valid("9999999999999999999999999999.00"))
    }

    @Test
    func transactionPresentationAndQueryNormalization() {
        let transaction = fundTestTransaction(
            direction: .debit,
            amount: "50.00",
            batchKind: .reversal,
            reversalStatus: .partial,
            source: fundTestSource(headline: "采购付款 PO/1", documentNo: nil, resolved: false),
            summary: "回退摘要",
            businessNo: "BIZ/9"
        )
        #expect(PersonalFinanceLogic.transactionHeadline(transaction) == "采购付款 PO/1")
        #expect(PersonalFinanceLogic.transactionDocumentNo(transaction) == "BIZ/9")
        #expect(PersonalFinanceLogic.sourceDetailsText(transaction.source?.details ?? []) == "收款方式：银行转账")
        let noSource = fundTestTransaction(source: nil, summary: "仅摘要", businessNo: nil)
        #expect(PersonalFinanceLogic.transactionHeadline(noSource) == "仅摘要")
        #expect(PersonalFinanceLogic.transactionDocumentNo(noSource) == nil)

        #expect(PersonalFinanceLogic.normalizedKeyword("  SO/1  ") == "SO/1")
        #expect(PersonalFinanceLogic.normalizedKeyword("   ") == nil)
        let long = String(repeating: "字", count: 140)
        #expect((PersonalFinanceLogic.normalizedKeyword(long) ?? "").unicodeScalars.count == 128)
        let query = PersonalFinanceLogic.makeTransactionQuery(page: 0, keyword: " SO/1 ")
        #expect(query == FundTransactionQuery(page: 1, pageSize: 20, keyword: "SO/1"))
        let withdrawalQuery = PersonalFinanceLogic.makeWithdrawalQuery(page: 0, statusFilter: .pending)
        #expect(withdrawalQuery == FundWithdrawalQuery(page: 1, pageSize: 20, statusFilter: .pending))
    }

    @Test
    func statusBatchReversalAndToneLabels() {
        #expect(FundTransactionDirection.credit.title == "入账")
        #expect(FundTransactionDirection.debit.title == "出账")
        #expect(FundTransactionDirection.credit.tone == .success)
        #expect(FundTransactionDirection.debit.tone == .danger)
        #expect(FundBusinessCategory.revenue.title == "营收类")
        #expect(FundBusinessCategory.cost.title == "成本类")
        #expect(FundBusinessCategory.adjustment.title == "调账类")
        #expect(FundBusinessCategory.neutral.title == "中性类")
        #expect(FundPostingBatchKind.business.title == nil)
        #expect(FundPostingBatchKind.manualAdjustment.title == "手动调账")
        #expect(FundPostingBatchKind.reversal.title == "冲账批次")
        #expect(FundTransactionReversalStatus.none.title == nil)
        #expect(FundTransactionReversalStatus.notApplicable.title == nil)
        #expect(FundTransactionReversalStatus.partial.title == "已部分冲账")
        #expect(FundTransactionReversalStatus.full.title == "已全额冲账")
        #expect(FundWithdrawalStatus.pending.title == "审核中")
        #expect(FundWithdrawalStatus.approved.title == "已通过")
        #expect(FundWithdrawalStatus.rejected.title == "已拒绝")
        #expect(FundWithdrawalStatus.pending.tone == .warning)
        #expect(FundWithdrawalStatus.approved.tone == .success)
        #expect(FundWithdrawalStatus.rejected.tone == .danger)
        #expect(FundWithdrawalStatusFilter.all.status == nil)
        #expect(FundWithdrawalStatusFilter.pending.status == .pending)
        #expect(PersonalFinanceLogic.withdrawalStatusFilters == [.all, .pending, .approved, .rejected])
        #expect(PersonalFinanceLogic.displayText(nil) == "—")
        #expect(PersonalFinanceLogic.displayText("  ") == "—")
        #expect(PersonalFinanceLogic.displayText("WD/1") == "WD/1")
    }

    @Test
    func statusCountsSumsAllAndHandlesMissingStatuses() {
        let counts = FundWithdrawalStatusCounts(counts: [.pending: 1, .approved: 9])
        #expect(counts.count(for: .all) == 10)
        #expect(counts.count(for: .pending) == 1)
        #expect(counts.count(for: .approved) == 9)
        #expect(counts.count(for: .rejected) == 0)
    }
}
