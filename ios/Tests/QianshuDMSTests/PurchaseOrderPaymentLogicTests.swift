import Foundation
import Testing
@testable import PurchaseOrders

@Suite("PurchaseOrderPaymentLogic")
struct PurchaseOrderPaymentLogicTests {
    private let detail = Self.makePaymentDetail()
    private let baseURL = URL(string: "https://dms-test.qianshu.ltd")!

    // MARK: - 入口与可选判定

    @Test
    func paymentActionRequiresPermissionConfirmedAndNotPaid() {
        let unpaid = makeListItem(id: "po-1", status: .confirmed, paymentStatus: .unpaid)
        let partial = makeListItem(id: "po-2", status: .confirmed, paymentStatus: .partiallyPaid)
        let paid = makeListItem(id: "po-3", status: .confirmed, paymentStatus: .paid)
        let pendingReview = makeListItem(id: "po-4", status: .pendingReview, paymentStatus: .unpaid)

        #expect(PurchaseOrderPaymentLogic.canShowPaymentAction(item: unpaid, permissions: ["purchase-orders:payment"]))
        #expect(PurchaseOrderPaymentLogic.canShowPaymentAction(item: partial, permissions: ["purchase-orders:payment"]))
        #expect(!PurchaseOrderPaymentLogic.canShowPaymentAction(item: paid, permissions: ["purchase-orders:payment"]))
        #expect(!PurchaseOrderPaymentLogic.canShowPaymentAction(item: pendingReview, permissions: ["purchase-orders:payment"]))
        #expect(!PurchaseOrderPaymentLogic.canShowPaymentAction(item: unpaid, permissions: ["purchase-orders:read"]))
    }

    @Test
    func payableSelectableOnlyWhenPendingAndNonZeroValidAmount() {
        let pending = PayableFixture.deposit(amount: "80.50")
        #expect(PurchaseOrderPaymentLogic.canPay(pending))
        #expect(PurchaseOrderPaymentLogic.normalizedRemainingAmount(pending) == "80.50")
        #expect(PurchaseOrderPaymentLogic.normalizedRemainingAmount(PayableFixture.deposit(amount: "80.5")) == "80.50")
        #expect(!PurchaseOrderPaymentLogic.canPay(PayableFixture.deposit(amount: "0.00")))
        #expect(!PurchaseOrderPaymentLogic.canPay(PayableFixture.deposit(amount: "0")))
        #expect(!PurchaseOrderPaymentLogic.canPay(PayableFixture.deposit(amount: "-1.00")))
        #expect(!PurchaseOrderPaymentLogic.canPay(PayableFixture.deposit(amount: "1.234")))
        #expect(!PurchaseOrderPaymentLogic.canPay(PayableFixture.deposit(amount: "abc")))
        #expect(!PurchaseOrderPaymentLogic.canPay(PayableFixture.make(status: .paid, amount: "80.50")))
        #expect(!PurchaseOrderPaymentLogic.canPay(PayableFixture.make(status: .noPayment, amount: "80.50")))
        #expect(!PurchaseOrderPaymentLogic.canPay(PayableFixture.make(status: .cancelled, amount: "80.50")))
    }

    @Test
    func payablesSortDepositBeforeBalance() {
        let balance = PayableFixture.make(id: "balance", type: .balance)
        let deposit = PayableFixture.make(id: "deposit", type: .deposit)
        #expect(PurchaseOrderPaymentLogic.orderedItems([balance, deposit]).map(\.id) == ["deposit", "balance"])
    }

    @Test
    func customerDisplayFallsBackByPurchaseType() {
        #expect(PurchaseOrderPaymentLogic.customerDisplay(detail) == "陈先生")
        var missing = detail
        missing = replacing(detail, customerName: "  ", sourceCustomer: nil, type: .salesLinked)
        #expect(PurchaseOrderPaymentLogic.customerDisplay(missing) == "未记录客户")
        let stock = replacing(detail, customerName: " ", sourceCustomer: nil, type: .stock)
        #expect(PurchaseOrderPaymentLogic.customerDisplay(stock) == "公司备货")
        let source = replacing(detail, customerName: nil, sourceCustomer: "来源客户", type: .salesLinked)
        #expect(PurchaseOrderPaymentLogic.customerDisplay(source) == "来源客户")
    }

    // MARK: - 链接与文案

    @Test
    func paymentLinkMatchesWebHashDeepLink() {
        #expect(PurchaseOrderPaymentLogic.buildPaymentLink(
            webBaseURL: baseURL,
            payableID: "payable-deposit"
        ) == "https://dms-test.qianshu.ltd/#/qs-finance/realtime-payments/purchase-payments/payable-deposit")

        let subpath = URL(string: "https://dms.example/dms/?keyword=x#old")!
        #expect(PurchaseOrderPaymentLogic.buildPaymentLink(
            webBaseURL: subpath,
            payableID: "payable-balance"
        ) == "https://dms.example/dms/#/qs-finance/realtime-payments/purchase-payments/payable-balance")

        let local = URL(string: "http://127.0.0.1:9000")!
        #expect(PurchaseOrderPaymentLogic.buildPaymentLink(
            webBaseURL: local,
            payableID: "payable-1"
        ) == "http://127.0.0.1:9000/#/qs-finance/realtime-payments/purchase-payments/payable-1")

        #expect(PurchaseOrderPaymentLogic.buildPaymentLink(webBaseURL: nil, payableID: "id") == nil)
        #expect(PurchaseOrderPaymentLogic.buildPaymentLink(
            webBaseURL: URL(string: "ftp://dms.example"),
            payableID: "id"
        ) == nil)
        #expect(PurchaseOrderPaymentLogic.buildPaymentLink(
            webBaseURL: baseURL,
            payableID: ""
        ) == nil)
    }

    @Test
    func copyTextMatchesWebTemplateForDepositAndBalance() throws {
        let deposit = PayableFixture.deposit(amount: "80.50")
        let depositText = try PurchaseOrderPaymentLogic.buildCopyText(
            detail: detail,
            payable: deposit,
            webBaseURL: baseURL
        )
        #expect(depositText == """
        【采购付款申请】

        采购订单：PO/20261229-0001
        供应商：供应商A
        本次申请支付 [定金]：80.50 元。

        付款链接：
        https://dms-test.qianshu.ltd/#/qs-finance/realtime-payments/purchase-payments/payable-deposit
        """)

        let balance = PayableFixture.make(
            id: "payable-balance",
            type: .balance,
            amount: "0.5"
        )
        let balanceText = try PurchaseOrderPaymentLogic.buildCopyText(
            detail: detail,
            payable: balance,
            webBaseURL: baseURL
        )
        #expect(balanceText.contains("本次申请支付 [尾款]：0.50 元。"))
        #expect(balanceText.hasSuffix("/payable-balance"))
    }

    @Test
    func copyTextRejectsUnavailablePayableAndMissingWebBase() {
        let paid = PayableFixture.make(status: .paid, amount: "80.50")
        do {
            _ = try PurchaseOrderPaymentLogic.buildCopyText(
                detail: detail,
                payable: paid,
                webBaseURL: baseURL
            )
            Issue.record("已付款项应校验失败")
        }
        catch let error as PurchaseOrderValidationError {
            #expect(error.message == "该款项当前不可复制付款信息")
        }
        catch {
            Issue.record("错误类型不符：\(error)")
        }

        do {
            _ = try PurchaseOrderPaymentLogic.buildCopyText(
                detail: detail,
                payable: PayableFixture.deposit(amount: "80.50"),
                webBaseURL: nil
            )
            Issue.record("缺少 Web 地址应校验失败")
        }
        catch let error as PurchaseOrderValidationError {
            #expect(error.message == "当前环境未配置 Web 地址，无法生成付款链接")
        }
        catch {
            Issue.record("错误类型不符：\(error)")
        }
    }

    // MARK: - 夹具

    private func replacing(
        _ detail: PurchaseOrderDetail,
        customerName: String?,
        sourceCustomer: String?,
        type: PurchaseOrderType
    ) -> PurchaseOrderDetail {
        PurchaseOrderDetail(
            id: detail.id,
            orderNo: detail.orderNo,
            purchaseType: type,
            productMode: detail.productMode,
            salesOrderNo: detail.salesOrderNo,
            customerName: customerName,
            supplier: detail.supplier,
            createdBy: detail.createdBy,
            lineSummary: detail.lineSummary,
            orderDate: detail.orderDate,
            currencyCode: detail.currencyCode,
            orderStatus: detail.orderStatus,
            fulfillmentStatus: detail.fulfillmentStatus,
            paymentStatus: detail.paymentStatus,
            shippingMarkText: detail.shippingMarkText,
            shippingMarks: detail.shippingMarks,
            partCount: detail.partCount,
            shippedPartCount: detail.shippedPartCount,
            pendingPartCount: detail.pendingPartCount,
            warehouseReceivedPartCount: detail.warehouseReceivedPartCount,
            pendingWarehousePartCount: detail.pendingWarehousePartCount,
            remark: detail.remark,
            version: detail.version,
            createdAt: detail.createdAt,
            updatedAt: detail.updatedAt,
            paymentRecordSummary: detail.paymentRecordSummary,
            documentSummary: detail.documentSummary,
            changeSummary: detail.changeSummary,
            reviewSummary: detail.reviewSummary,
            rejection: detail.rejection,
            paymentRecipientProfile: detail.paymentRecipientProfile,
            parts: detail.parts,
            sourceSalesOrder: sourceCustomer.map {
                PurchaseOrderSourceSalesOrder(
                    id: "so-1",
                    orderNo: "SO/1",
                    customerName: $0,
                    issuerPrefix: "谢"
                )
            },
            amounts: detail.amounts,
            lines: detail.lines,
            payments: detail.payments,
            documents: detail.documents,
            statusHistory: detail.statusHistory,
            amountRevisions: detail.amountRevisions
        )
    }

    private static func makePaymentDetail() -> PurchaseOrderDetail {
        let actor = PurchaseOrderActor(id: "u1", name: "张三", avatarURL: "")
        return PurchaseOrderDetail(
            id: "po-1",
            orderNo: "PO/20261229-0001",
            purchaseType: .salesLinked,
            productMode: .catalog,
            salesOrderNo: "SO/1",
            customerName: "陈先生",
            supplier: PurchaseOrderSupplier(
                source: .dictionary,
                value: "supplier-a",
                label: "供应商A",
                effectiveEnabled: true
            ),
            createdBy: actor,
            lineSummary: PurchaseOrderLineSummary(lineCount: 0, totalQuantity: 0, previews: []),
            orderDate: "2026-12-29",
            currencyCode: "CNY",
            orderStatus: .confirmed,
            fulfillmentStatus: .ordered,
            paymentStatus: .unpaid,
            shippingMarkText: nil,
            shippingMarks: [],
            partCount: 0,
            shippedPartCount: 0,
            pendingPartCount: 0,
            warehouseReceivedPartCount: 0,
            pendingWarehousePartCount: 0,
            remark: nil,
            version: 1,
            createdAt: Date(timeIntervalSince1970: 1_800_000_000),
            updatedAt: Date(timeIntervalSince1970: 1_800_000_000),
            paymentRecordSummary: PurchaseOrderPaymentRecordSummary(totalCount: 0, count: 0),
            documentSummary: PurchaseOrderDocumentSummary(count: 0),
            changeSummary: PurchaseOrderChangeSummary(statusCount: 0, amountCount: 0),
            reviewSummary: nil,
            rejection: nil,
            paymentRecipientProfile: nil,
            parts: [],
            sourceSalesOrder: nil,
            amounts: PurchaseOrderAmounts(
                lineSubtotalAmount: "100.00",
                purchaseTotalAmount: "100.00",
                depositDueAmount: "30.00",
                balanceDueAmount: "70.00",
                paidAmount: "0.00",
                outstandingAmount: "100.00"
            ),
            lines: [],
            payments: [],
            documents: [],
            statusHistory: [],
            amountRevisions: []
        )
    }

    private func makeListItem(
        id: String,
        status: PurchaseOrderOrderStatus,
        paymentStatus: PurchaseOrderPaymentStatus
    ) -> PurchaseOrderListItem {
        PurchaseOrderListItem(
            id: id,
            orderNo: "PO/1",
            purchaseType: .salesLinked,
            productMode: .catalog,
            salesOrderNo: "SO/1",
            customerName: "陈先生",
            supplier: PurchaseOrderSupplier(
                source: .dictionary,
                value: "supplier-a",
                label: "供应商A",
                effectiveEnabled: true
            ),
            createdBy: PurchaseOrderActor(id: "u1", name: "张三", avatarURL: ""),
            lineSummary: PurchaseOrderLineSummary(lineCount: 0, totalQuantity: 0, previews: []),
            orderDate: "2026-12-29",
            currencyCode: "CNY",
            purchaseTotalAmount: "100.00",
            depositDueAmount: "30.00",
            balanceDueAmount: "70.00",
            paidAmount: "0.00",
            outstandingAmount: "100.00",
            orderStatus: status,
            fulfillmentStatus: .ordered,
            paymentStatus: paymentStatus,
            shippingMarkText: nil,
            shippingMarks: [],
            partCount: 0,
            shippedPartCount: 0,
            pendingPartCount: 0,
            warehouseReceivedPartCount: 0,
            pendingWarehousePartCount: 0,
            remark: nil,
            version: 1,
            createdAt: Date(timeIntervalSince1970: 1_800_000_000),
            updatedAt: Date(timeIntervalSince1970: 1_800_000_000),
            paymentRecordSummary: PurchaseOrderPaymentRecordSummary(totalCount: 0, count: 0),
            documentSummary: PurchaseOrderDocumentSummary(count: 0),
            changeSummary: PurchaseOrderChangeSummary(statusCount: 0, amountCount: 0),
            reviewSummary: nil,
            rejection: nil
        )
    }
}

enum PayableFixture {
    static func deposit(amount: String) -> PurchaseOrderPayable {
        make(id: "payable-deposit", type: .deposit, amount: amount)
    }

    static func make(
        id: String = "payable-deposit",
        type: PurchaseOrderPayableType = .deposit,
        status: PurchaseOrderPayableStatus = .pendingPayment,
        amount: String = "30.00"
    ) -> PurchaseOrderPayable {
        PurchaseOrderPayable(
            id: id,
            paymentType: type,
            dueAmount: amount,
            remainingAmount: amount,
            status: status
        )
    }
}
