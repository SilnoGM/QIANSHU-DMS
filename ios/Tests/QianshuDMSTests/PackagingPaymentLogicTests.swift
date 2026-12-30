import Foundation
import PurchaseShipments
import Testing

@Suite("PackagingPaymentLogic")
struct PackagingPaymentLogicTests {
    @Test
    func statusFilterMetadataAndCounts() {
        #expect(PackagingPaymentStatusFilter.allCases.map(\.title) == ["全部", "待付款", "已付款", "已取消"])
        #expect(PackagingPaymentStatusFilter.all.status == nil)
        #expect(PackagingPaymentStatusFilter.pendingPayment.status == .pendingPayment)
        #expect(PackagingPaymentStatusFilter.paid.status == .paid)
        #expect(PackagingPaymentStatusFilter.cancelled.status == .cancelled)
        #expect(PackagingPaymentStatusFilter.all.emptyDescription.contains("本人提报"))
        #expect(PackagingPaymentStatusFilter.pendingPayment.emptyDescription.contains("等待确认付款"))
        #expect(PackagingPaymentStatusFilter.paid.emptyDescription.contains("确认付款后"))
        #expect(PackagingPaymentStatusFilter.cancelled.emptyDescription.contains("纠正流程"))

        #expect(PackagingRequestStatus.pendingPayment.title == "已提报 · 待付款")
        #expect(PackagingRequestStatus.pendingPayment.paymentTitle == "待付款")
        #expect(PackagingRequestStatus.paid.title == "已支付")
        #expect(PackagingRequestStatus.paid.paymentTitle == "已付款")
        #expect(PackagingRequestStatus.cancelled.title == "已取消")
        #expect(PackagingRequestStatus.cancelled.paymentTitle == "已取消")

        let counts = PackagingPaymentStatusCounts(pendingPayment: 2, paid: 3, cancelled: 1)
        #expect(counts.allCount == 6)
        #expect(counts.count(for: .all) == 6)
        #expect(counts.count(for: .pendingPayment) == 2)
        #expect(counts.count(for: .paid) == 3)
        #expect(counts.count(for: .cancelled) == 1)
        #expect(PackagingPaymentLogic.tabTitle(for: .all, counts: counts) == "全部 6")
        #expect(PackagingPaymentLogic.tabTitle(for: .pendingPayment, counts: counts) == "待付款 2")
        #expect(PackagingPaymentLogic.tabTitle(for: .paid, counts: nil) == "已付款")
    }

    @Test
    func changeAmountRequiresPermissionAndPendingStatus() {
        let pending = makePackagingPaymentRecord(status: .pendingPayment)
        let paid = makePackagingPaymentRecord(status: .paid)
        let cancelled = makePackagingPaymentRecord(status: .cancelled)
        #expect(PackagingPaymentLogic.canChangeAmount(record: pending, permissions: ["packaging-costs:read", "packaging-costs:create"]))
        #expect(!PackagingPaymentLogic.canChangeAmount(record: pending, permissions: ["packaging-costs:read"]))
        #expect(!PackagingPaymentLogic.canChangeAmount(record: paid, permissions: ["packaging-costs:create"]))
        #expect(!PackagingPaymentLogic.canChangeAmount(record: cancelled, permissions: ["packaging-costs:create"]))
    }

    @Test
    func proofKindsIncludePaymentOnlyWhenPaidWithVoucher() {
        let voucher = PackagingProofImage(mediaAssetID: "voucher-1", mimeType: "image/png", originalFilename: "pay.png")
        let pending = makePackagingPaymentRecord(status: .pendingPayment)
        #expect(PackagingPaymentLogic.availableProofKinds(for: pending) == [.packaging, .quotation])

        let paidNoReceipt = makePackagingPaymentRecord(status: .paid)
        #expect(PackagingPaymentLogic.availableProofKinds(for: paidNoReceipt) == [.packaging, .quotation])

        let paidNoVoucher = makePackagingPaymentRecord(
            status: .paid,
            paymentReceipt: PackagingPaymentReceipt(voucher: nil, remark: "备注")
        )
        #expect(PackagingPaymentLogic.availableProofKinds(for: paidNoVoucher) == [.packaging, .quotation])

        let paidWithVoucher = makePackagingPaymentRecord(
            status: .paid,
            paymentReceipt: PackagingPaymentReceipt(voucher: voucher, remark: "备注")
        )
        #expect(PackagingPaymentLogic.availableProofKinds(for: paidWithVoucher) == [.packaging, .quotation, .payment])

        let cancelledWithVoucher = makePackagingPaymentRecord(
            status: .cancelled,
            paymentReceipt: PackagingPaymentReceipt(voucher: voucher, remark: nil)
        )
        #expect(PackagingPaymentLogic.availableProofKinds(for: cancelledWithVoucher) == [.packaging, .quotation])
        #expect(PackagingProofKind.packaging.title == "包装完成截图")
        #expect(PackagingProofKind.quotation.shortTitle == "报价")
        #expect(PackagingProofKind.payment.shortTitle == "付款")
    }

    @Test
    func amountDisplayKeywordsAndCopyTextMatchWeb() throws {
        let record = makePackagingPaymentRecord(
            id: "req-1",
            shippingMarkText: "MK-1",
            packagingTypeName: "打木架",
            packagingVendor: .chengxin,
            amount: "45"
        )
        #expect(PackagingPaymentLogic.displayAmount(record) == "CNY 45.00")
        #expect(PackagingPaymentLogic.normalizedKeyword("  SH/1  ") == "SH/1")
        #expect(PackagingPaymentLogic.normalizedKeyword("   ") == "")

        let base = URL(string: "https://dms-test.qianshu.ltd")!
        let text = try #require(PackagingPaymentLogic.copyText(for: record, webBaseURL: base))
        #expect(text == """
        【打木架/木箱付款申请】
        货件唛头：MK-1
        包装厂商：沙井·诚信木箱
        本次申请支付 [打木架]费用：45.00 元。
        付款链接： https://dms-test.qianshu.ltd/#/qs-finance/realtime-payments/packaging-payments/req-1/payment
        """)

        let other = makePackagingPaymentRecord(
            packagingTypeName: "打木箱",
            packagingVendor: .other,
            amount: "100.5"
        )
        let otherText = try #require(PackagingPaymentLogic.copyText(for: other, webBaseURL: base))
        #expect(otherText.contains("包装厂商：其他"))
        #expect(otherText.contains("本次申请支付 [打木箱]费用：100.50 元。"))
        #expect(PackagingPaymentLogic.copyText(for: record, webBaseURL: nil) == nil)
    }
}
