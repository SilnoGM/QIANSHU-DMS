import Foundation
import Testing
@testable import PurchaseOrders

@Suite("PurchaseOrdersLogic")
struct PurchaseOrdersLogicTests {
    @Test
    func statusOptionsAndDefaultsMatchTwoEntries() {
        #expect(PurchaseOrderStatusSelection.options(for: .pending) == [
            .awaitingReview,
            .awaitingShipment,
            .awaitingWarehouse,
            .awaitingPayment,
        ])
        #expect(PurchaseOrderStatusSelection.defaultSelection(for: .pending) == .awaitingShipment)
        #expect(PurchaseOrderStatusSelection.options(for: .all) == [
            .all,
            .pendingReview,
            .confirmed,
            .completed,
            .cancelled,
        ])
        #expect(PurchaseOrderStatusSelection.defaultSelection(for: .all) == .all)
        #expect(!PurchaseOrderStatusSelection.all.isValid(for: .pending))
        #expect(!PurchaseOrderStatusSelection.awaitingPayment.isValid(for: .all))
        #expect(PurchaseOrderStatusSelection.awaitingShipment.title(in: .pending) == "待发货")
        #expect(PurchaseOrderStatusSelection.pendingReview.title(in: .all) == "采购审核中")
        #expect(PurchaseOrderStatusSelection.all.title(in: .all) == "全部采购")
    }

    @Test
    func filterNormalizationAndQueryMapping() {
        let filter = PurchaseOrderFilter(
            viewMode: .pending,
            keyword: "  PO/123  ",
            statusSelection: .confirmed,
            supplier: PurchaseOrderSupplierOption(value: "supplier-a", label: "供应商A", isEnabled: true),
            purchaseType: .stock,
            fulfillmentStatus: .signed,
            paymentStatus: .partiallyPaid,
            orderDateFrom: "2026-12-31",
            orderDateTo: "2026-12-01"
        )
        let normalized = PurchaseOrdersLogic.normalizedFilter(filter, for: .pending)
        #expect(normalized.statusSelection == .awaitingShipment)
        #expect(normalized.orderDateFrom == nil)
        #expect(normalized.orderDateTo == nil)
        #expect(normalized.supplier?.value == "supplier-a")
        #expect(normalized.purchaseType == .stock)
        #expect(normalized.fulfillmentStatus == .signed)
        #expect(normalized.paymentStatus == .partiallyPaid)
        #expect(PurchaseOrdersLogic.normalizedKeyword("  abc  ") == "abc")
        #expect(PurchaseOrdersLogic.normalizedKeyword(String(repeating: "x", count: 200)).count == 128)

        let query = PurchaseOrderListQuery(
            viewMode: .pending,
            filter: normalized,
            page: 2,
            pageSize: 500
        )
        #expect(query.statusSelection == .awaitingShipment)
        #expect(query.keyword == "PO/123")
        #expect(query.supplierValue == "supplier-a")
        #expect(query.purchaseType == .stock)
        #expect(query.fulfillmentStatus == .signed)
        #expect(query.paymentStatus == .partiallyPaid)
        #expect(query.orderDateFrom == nil)
        #expect(query.orderDateTo == nil)
        #expect(query.page == 2)
        #expect(query.pageSize == 100)

        let validDates = PurchaseOrderFilter(
            viewMode: .all,
            orderDateFrom: "2026-12-01",
            orderDateTo: "2026-12-31"
        )
        let countsQuery = PurchaseOrderCountsQuery(viewMode: .all, filter: validDates)
        #expect(countsQuery.orderDateFrom == "2026-12-01")
        #expect(countsQuery.orderDateTo == "2026-12-31")
        #expect(countsQuery.keyword == nil)
    }

    @Test
    func filterCountsAndChipsSupportAllDimensions() {
        var filter = PurchaseOrderFilter(viewMode: .all)
        #expect(filter.activeFilterCount(for: .all) == 0)
        #expect(!filter.hasAnyFilter(for: .all))
        filter.statusSelection = .confirmed
        filter.supplier = PurchaseOrderSupplierOption(value: "s1", label: "供应商", isEnabled: true)
        filter.purchaseType = .salesLinked
        filter.fulfillmentStatus = .preparing
        filter.paymentStatus = .unpaid
        filter.orderDateFrom = "2026-12-01"
        #expect(filter.activeFilterCount(for: .all) == 6)
        #expect(filter.hasAnyFilter(for: .all))
        #expect(filter.isDateRangeValid)
    }

    @Test
    func formattingSupportsFourDecimalReferenceAndProgress() {
        #expect(PurchaseOrdersFormatting.formatAmount("1234.5") == "1,234.50")
        #expect(PurchaseOrdersFormatting.formatAmount("0") == "0.00")
        #expect(PurchaseOrdersFormatting.formatAmount("bad") == "bad")
        #expect(PurchaseOrdersFormatting.formatReferenceAmount("1234.5678") == "1,234.5678")
        #expect(PurchaseOrdersFormatting.formatReferenceAmount("1234.5") == "1,234.50")
        #expect(PurchaseOrdersFormatting.formatReferenceAmount("1234.5600") == "1,234.56")
        #expect(PurchaseOrdersFormatting.progressFraction(paid: "500.00", total: "2000.00") == 0.25)
        #expect(PurchaseOrdersFormatting.progressFraction(paid: "3000.00", total: "2000.00") == 1)
        #expect(PurchaseOrdersFormatting.progressFraction(paid: "1.00", total: "0.00") == 0)
        #expect(PurchaseOrdersFormatting.progressFraction(paid: "bad", total: "2000.00") == 0)
        #expect(PurchaseOrdersFormatting.formatOrderDate("2026-12-27") == "2026年12月27日")
        #expect(PurchaseOrdersFormatting.formatShortOrderDate("2026-12-27") == "12月27日")
        #expect(PurchaseOrdersFormatting.dateString(from: PurchaseOrdersFormatting.parseDateOnly("2026-12-27")!) == "2026-12-27")
        #expect(PurchaseOrdersFormatting.formatFileSize("2048") == "2.0 KB")
    }

    @Test
    func historyTransitionsUsePurchaseLabels() {
        #expect(PurchaseOrdersLogic.historyTransition(
            from: "PENDING_REVIEW",
            to: "CONFIRMED",
            dimension: .order
        ) == "采购审核中 → 已确认")
        #expect(PurchaseOrdersLogic.historyTransition(
            from: "ORDERED",
            to: "SIGNED",
            dimension: .fulfillment
        ) == "已下单 → 已入仓")
        #expect(PurchaseOrdersLogic.historyTransition(
            from: "UNPAID",
            to: "PARTIALLY_PAID",
            dimension: .payment
        ) == "未付款 → 部分付款")
        #expect(PurchaseOrdersLogic.historyTransition(
            from: "",
            to: "CONFIRMED",
            dimension: .order
        ) == "已确认")
        #expect(PurchaseOrdersLogic.historyStatusText("UNKNOWN", dimension: .order) == "UNKNOWN")
    }

    @Test
    func presentationHandlesRejectedAndTones() {
        let rejected = PurchaseOrdersPresentation.orderStatus(.cancelled, isRejected: true)
        #expect(rejected.title == "已驳回")
        #expect(rejected.tone == .danger)
        let cancelled = PurchaseOrdersPresentation.orderStatus(.cancelled, isRejected: false)
        #expect(cancelled.title == "已取消")
        #expect(cancelled.tone == .neutral)
        #expect(PurchaseOrdersPresentation.fulfillmentStatus(.preparing).tone == .warning)
        #expect(PurchaseOrdersPresentation.fulfillmentStatus(.signed).title == "已入仓")
        #expect(PurchaseOrdersPresentation.paymentStatus(.partiallyPaid).title == "部分付款")
        #expect(PurchaseOrdersPresentation.paymentStatus(.unpaid).tone == .danger)
    }

    @Test
    func itemDerivedTextAndSupplierFallbacks() {
        let item = purchaseOrderTestItem()
        #expect(item.sourceSalesOrderText == "SO/1")
        #expect(item.customerDisplayName == "陈先生")
        #expect(item.shipmentProgressText == "已发 1/2 件 · 已入 0/2 件")
        #expect(item.shippingMarksDisplay == ["MK1", "MK2"])
        #expect(!item.isRejected)
        let emptyMarks = purchaseOrderTestItem(shippingMarkText: nil, shippingMarks: [])
        #expect(emptyMarks.shippingMarksDisplay.isEmpty)
        let stock = purchaseOrderTestItem(
            purchaseType: .stock,
            salesOrderNo: nil,
            customerName: nil,
            shippingMarkText: "MK",
            shippingMarks: []
        )
        #expect(stock.sourceSalesOrderText == "独立备货")
        #expect(stock.customerDisplayName == "不关联销售客户")
        #expect(stock.shippingMarksDisplay == ["MK"])
    }
}

/// 构造采购订单列表条目测试夹具。
func purchaseOrderTestItem(
    id: String = "po-1",
    orderNo: String = "PO/20261228-0001",
    purchaseType: PurchaseOrderType = .salesLinked,
    productMode: PurchaseOrderProductMode = .catalog,
    salesOrderNo: String? = "SO/1",
    customerName: String? = "陈先生",
    purchaseTotalAmount: String = "2000.00",
    paidAmount: String = "500.00",
    outstandingAmount: String = "1500.00",
    orderStatus: PurchaseOrderOrderStatus = .confirmed,
    fulfillmentStatus: PurchaseOrderFulfillmentStatus = .preparing,
    paymentStatus: PurchaseOrderPaymentStatus = .partiallyPaid,
    shippingMarkText: String? = "MK1",
    shippingMarks: [String] = ["MK1", "MK2"],
    partCount: Int = 2,
    shippedPartCount: Int = 1,
    warehouseReceivedPartCount: Int = 0,
    rejection: PurchaseOrderRejection? = nil
) -> PurchaseOrderListItem {
    PurchaseOrderListItem(
        id: id,
        orderNo: orderNo,
        purchaseType: purchaseType,
        productMode: productMode,
        salesOrderNo: salesOrderNo,
        customerName: customerName,
        supplier: PurchaseOrderSupplier(
            source: .dictionary,
            value: "supplier-a",
            label: "供应商A",
            effectiveEnabled: true
        ),
        createdBy: PurchaseOrderActor(id: "u1", name: "张三", avatarURL: ""),
        lineSummary: PurchaseOrderLineSummary(lineCount: 1, totalQuantity: 2, previews: []),
        orderDate: "2026-12-27",
        currencyCode: "CNY",
        purchaseTotalAmount: purchaseTotalAmount,
        depositDueAmount: "500.00",
        balanceDueAmount: "1500.00",
        paidAmount: paidAmount,
        outstandingAmount: outstandingAmount,
        orderStatus: orderStatus,
        fulfillmentStatus: fulfillmentStatus,
        paymentStatus: paymentStatus,
        shippingMarkText: shippingMarkText,
        shippingMarks: shippingMarks,
        partCount: partCount,
        shippedPartCount: shippedPartCount,
        pendingPartCount: max(partCount - shippedPartCount, 0),
        warehouseReceivedPartCount: warehouseReceivedPartCount,
        pendingWarehousePartCount: max(shippedPartCount - warehouseReceivedPartCount, 0),
        remark: "尽快安排",
        version: 3,
        createdAt: Date(timeIntervalSince1970: 1_800_000_000),
        updatedAt: Date(timeIntervalSince1970: 1_800_000_600),
        paymentRecordSummary: PurchaseOrderPaymentRecordSummary(totalCount: 1, count: 1),
        documentSummary: PurchaseOrderDocumentSummary(count: 1),
        changeSummary: PurchaseOrderChangeSummary(statusCount: 1, amountCount: 0),
        reviewSummary: nil,
        rejection: rejection
    )
}
