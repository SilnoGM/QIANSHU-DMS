import Foundation
import Testing
@testable import SalesOrders

@Suite("销售订单纯逻辑")
struct SalesOrdersLogicTests {
    /// 两个视图的状态分桶顺序、默认值与标题；待办默认全部待办，全部默认全部订单。
    @Test
    func selectionOptionsAndDefaults() {
        #expect(SalesOrderStatusSelection.options(for: .pending) == [
            .all,
            .pending,
            .awaitingPurchaseReview,
            .preparing,
            .landTransit,
            .warehouseArrived,
            .seaTransit,
            .waitingPayment,
        ])
        #expect(SalesOrderStatusSelection.options(for: .all) == [
            .all,
            .confirmed,
            .pendingReconciliation,
            .cancelled,
            .completed,
            .terminated,
        ])
        #expect(SalesOrderStatusSelection.defaultSelection(for: .pending) == .all)
        #expect(SalesOrderStatusSelection.defaultSelection(for: .all) == .all)
        #expect(SalesOrderStatusSelection.all.title(in: .pending) == "全部待办")
        #expect(SalesOrderStatusSelection.all.title(in: .all) == "全部订单")
        #expect(SalesOrderStatusSelection.pending.title(in: .pending) == "待采购")
        #expect(SalesOrderStatusSelection.waitingPayment.title(in: .pending) == "待收款")
        #expect(!SalesOrderStatusSelection.pending.isValid(for: .all))
        #expect(!SalesOrderStatusSelection.confirmed.isValid(for: .pending))
        #expect(SalesOrderStatusSelection.awaitingPurchaseReview.isValid(for: .pending))

        #expect(SalesOrderViewMode.pending.title == "待办订单")
        #expect(SalesOrderViewMode.all.title == "全部订单")
    }

    /// 筛选角标按视图模式计入状态/币种/出单人/付款/日期；关键字不计入角标。
    @Test
    func filterActiveCountAndQueryMapping() {
        let issuer = SalesOrderIssuerOption(id: "u-1", displayName: "张三", isDisabled: true)
        #expect(issuer.title == "张三（已停用）")

        let pendingDefault = SalesOrderFilter.defaults(for: .pending)
        #expect(pendingDefault.activeFilterCount(for: .pending) == 0)
        #expect(!pendingDefault.hasAnyFilter(for: .pending))

        let pending = SalesOrderFilter(
            viewMode: .pending,
            keyword: "  SO/001  ",
            statusSelection: .awaitingPurchaseReview,
            currency: .twd,
            issuer: issuer,
            paymentStatus: .unpaid,
            dateFrom: "2026-12-01",
            dateTo: "2026-12-31"
        )
        // 待办视图不接受付款状态筛选，需在归一化时清除。
        #expect(pending.activeFilterCount(for: .pending) == 4)
        let normalizedPending = SalesOrdersLogic.normalizedFilter(pending, for: .pending)
        #expect(normalizedPending.paymentStatus == nil)
        let pendingQuery = SalesOrderListQuery(viewMode: .pending, filter: pending, page: 2)
        #expect(pendingQuery.viewMode == .pending)
        #expect(pendingQuery.statusSelection == .awaitingPurchaseReview)
        #expect(pendingQuery.keyword == "SO/001")
        #expect(pendingQuery.currency == .twd)
        #expect(pendingQuery.issuerUserID == "u-1")
        #expect(pendingQuery.paymentStatus == nil)
        #expect(pendingQuery.orderDateFrom == "2026-12-01")
        #expect(pendingQuery.orderDateTo == "2026-12-31")
        #expect(pendingQuery.page == 2)
        #expect(pendingQuery.pageSize == 20)

        let pendingCountsQuery = SalesOrderCountsQuery(viewMode: .pending, filter: pending)
        #expect(pendingCountsQuery.paymentStatus == nil)
        #expect(pendingCountsQuery.issuerUserID == "u-1")

        let allFilter = SalesOrderFilter(
            viewMode: .all,
            statusSelection: .confirmed,
            currency: .myr,
            paymentStatus: .partiallyPaid,
            dateFrom: "2026-12-01",
            dateTo: "2026-12-31"
        )
        #expect(allFilter.activeFilterCount(for: .all) == 4)
        let allQuery = SalesOrderListQuery(viewMode: .all, filter: allFilter, page: 1)
        #expect(allQuery.paymentStatus == .partiallyPaid)
        #expect(allQuery.currency == .myr)

        // 非法状态（待办专用分桶用于全部视图）回退到当前视图默认值。
        let invalid = SalesOrderFilter(viewMode: .all, statusSelection: .waitingPayment)
        let invalidQuery = SalesOrderListQuery(viewMode: .all, filter: invalid, page: 1)
        #expect(invalidQuery.statusSelection == .all)
        #expect(SalesOrdersLogic.normalizedFilter(invalid, for: .all).statusSelection == .all)

        // 起止倒置的日期范围在查询与归一化中丢弃。
        let badDates = SalesOrderFilter(viewMode: .all, dateFrom: "2026-12-31", dateTo: "2026-12-01")
        #expect(!badDates.isDateRangeValid)
        let badDatesQuery = SalesOrderListQuery(viewMode: .all, filter: badDates, page: 1)
        #expect(badDatesQuery.orderDateFrom == nil)
        #expect(badDatesQuery.orderDateTo == nil)
        #expect(SalesOrdersLogic.filterDraft(from: badDates).dateFrom == nil)

        // 关键字按服务端上限截断。
        let longKeyword = String(repeating: "订", count: 140)
        #expect(SalesOrdersLogic.normalizedKeyword("  \(longKeyword)  ").count == 128)
    }

    /// 列表主状态：待办页显示当前卡点，全部页显示订单状态；挂起与在途收款文案正确。
    @Test
    func primaryStatusesAndHolds() {
        let base = makeItem(
            orderStatus: .confirmed,
            fulfillmentStatus: .pending,
            paymentStatus: .unpaid
        )
        let allPrimary = SalesOrdersPresentation.primaryStatus(for: base, viewMode: .all)
        #expect(allPrimary.title == "已确认")
        #expect(allPrimary.tone == .success)
        let pendingPrimary = SalesOrdersPresentation.primaryStatus(for: base, viewMode: .pending)
        #expect(pendingPrimary.title == "待采购")
        #expect(pendingPrimary.tone == .warning)

        let holding = makeItem(
            orderStatus: .confirmed,
            fulfillmentStatus: .pending,
            paymentStatus: .unpaid,
            purchaseHold: SalesOrderPurchaseHold(reason: .awaitingPurchaseReview, pendingReviewOrderCount: 2)
        )
        #expect(SalesOrdersPresentation.primaryStatus(for: holding, viewMode: .pending).title == "采购审核中")
        #expect(holding.holdMessages == ["采购审核中 · 2 张采购单"])
        #expect(holding.pendingReceiptText == "在途收款 2 笔")

        let preparing = makeItem(orderStatus: .confirmed, fulfillmentStatus: .preparing, paymentStatus: .unpaid)
        let preparingPrimary = SalesOrdersPresentation.primaryStatus(for: preparing, viewMode: .pending)
        #expect(preparingPrimary.title == "待发货")
        #expect(preparingPrimary.tone == .info)

        let signedUnpaid = makeItem(orderStatus: .confirmed, fulfillmentStatus: .signed, paymentStatus: .partiallyPaid)
        let signedUnpaidPrimary = SalesOrdersPresentation.primaryStatus(for: signedUnpaid, viewMode: .pending)
        #expect(signedUnpaidPrimary.title == "待收款")
        #expect(signedUnpaidPrimary.tone == .warning)

        let signedPaid = makeItem(orderStatus: .confirmed, fulfillmentStatus: .signed, paymentStatus: .paid)
        #expect(SalesOrdersPresentation.primaryStatus(for: signedPaid, viewMode: .pending).title == "已签收")

        let cancelled = makeItem(orderStatus: .cancelled, fulfillmentStatus: .pending, paymentStatus: .unpaid)
        let cancelledPrimary = SalesOrdersPresentation.primaryStatus(for: cancelled, viewMode: .pending)
        #expect(cancelledPrimary.title == "已取消")
        #expect(cancelledPrimary.tone == .neutral)

        let reconciliation = makeItem(
            orderStatus: .pendingReconciliation,
            fulfillmentStatus: .signed,
            paymentStatus: .paid,
            completionHold: SalesOrderCompletionHold(reason: .reconciliationInProgress)
        )
        let reconciliationPresentation = SalesOrdersPresentation.orderStatus(.pendingReconciliation)
        #expect(reconciliationPresentation.title == "待对账")
        #expect(reconciliationPresentation.tone == .warning)
        #expect(reconciliation.holdMessages == ["对账中，尚有未核对入账明细"])
        #expect(reconciliation.regionText == "广东省 · 深圳市")
        #expect(reconciliation.lineSummary.summaryText == "共 2 项 · 共 3 件")
    }

    /// 金额解析/格式化、收款进度与订单日期/时间字段格式化。
    @Test
    func moneyAndDateFormatting() {
        #expect(SalesOrdersFormatting.parseDecimal(" 12345.67 ") == Decimal(string: "12345.67"))
        #expect(SalesOrdersFormatting.parseDecimal("") == nil)
        #expect(SalesOrdersFormatting.parseDecimal("abc") == nil)
        #expect(SalesOrdersFormatting.formatAmount("1234567.8") == "1,234,567.80")
        #expect(SalesOrdersFormatting.formatAmount("abc") == "abc")
        #expect(SalesOrdersFormatting.formatAmount("", currency: .twd) == "TWD —")
        #expect(SalesOrdersFormatting.progressFraction(received: "500", agreed: "2000") == 0.25)
        #expect(SalesOrdersFormatting.progressFraction(received: "3000", agreed: "2000") == 1)
        #expect(SalesOrdersFormatting.progressFraction(received: "100", agreed: "0") == 0)
        let segments = SalesOrdersFormatting.progressSegments(
            received: "3400",
            pending: "3400",
            agreed: "6800"
        )
        #expect(segments.received == 0.5)
        #expect(segments.pending == 0.5)
        let cappedSegments = SalesOrdersFormatting.progressSegments(
            received: "6800",
            pending: "3000",
            agreed: "6800"
        )
        #expect(cappedSegments.received == 1)
        #expect(cappedSegments.pending == 0)
        let partialCappedSegments = SalesOrdersFormatting.progressSegments(
            received: "3400",
            pending: "4000",
            agreed: "6800"
        )
        #expect(partialCappedSegments.received == 0.5)
        #expect(partialCappedSegments.pending == 0.5)
        let noPending = SalesOrdersFormatting.progressSegments(
            received: "1700",
            pending: nil,
            agreed: "6800"
        )
        #expect(noPending.received == 0.25)
        #expect(noPending.pending == 0)
        let invalidSegments = SalesOrdersFormatting.progressSegments(
            received: "bad",
            pending: "bad",
            agreed: "0"
        )
        #expect(invalidSegments.received == 0)
        #expect(invalidSegments.pending == 0)

        #expect(SalesOrdersFormatting.formatOrderDate("2026-12-25") == "2026年12月25日")
        #expect(SalesOrdersFormatting.formatShortOrderDate("2026-12-25") == "12月25日")
        #expect(SalesOrdersFormatting.formatOrderDate("invalid") == "invalid")
        let parsed = SalesOrdersFormatting.date(fromDateString: "2026-12-25")
        #expect(parsed != nil)
        if let parsed {
            #expect(SalesOrdersFormatting.dateString(from: parsed) == "2026-12-25")
        }

        // 1970-01-01T00:00:00Z 在上海为 08:00。
        let epoch = Date(timeIntervalSince1970: 0)
        #expect(SalesOrdersFormatting.formatDateTime(epoch) == "1970-01-01 08:00")
        #expect(SalesOrdersFormatting.formatShortDateTime(epoch) == "01-01 08:00")
        #expect(SalesOrdersFormatting.formatFileSize("1024") == "1.0 KB")
        #expect(SalesOrdersFormatting.formatFileSize("1572864") == "1.5 MB")
        #expect(SalesOrdersFormatting.formatFileSize("bad") == "bad")
    }

    /// 电话空格格式化与地址省市前缀去重（覆盖截图中台湾/臺中市重复前缀场景）。
    @Test
    func phoneAndAddressFormatting() {
        #expect(SalesOrdersFormatting.formatPhone("0912345678") == "0912 345 678")
        #expect(SalesOrdersFormatting.formatPhone("0985-001-562") == "0985 001 562")
        #expect(SalesOrdersFormatting.formatPhone("+886912345678") == "+886 912 345 678")
        #expect(SalesOrdersFormatting.formatPhone("02-12345678") == "02 1234 5678")
        #expect(SalesOrdersFormatting.formatPhone("912345678") == "912 345 678")
        #expect(SalesOrdersFormatting.formatPhone("12345") == "12345")
        #expect(SalesOrdersFormatting.formatPhone("  ") == "")

        #expect(
            SalesOrdersFormatting.formatAddressLine(
                province: "台湾",
                city: "臺中市",
                fullAddress: "中国台湾台湾臺中市烏日區公園三街100號旁"
            ) == "台湾 · 臺中市 · 烏日區公園三街100號旁"
        )
        #expect(
            SalesOrdersFormatting.formatAddressLine(
                province: "广东省",
                city: "深圳市",
                fullAddress: "广东省深圳市南山区测试路 1 号"
            ) == "广东省 · 深圳市 · 南山区测试路 1 号"
        )
        #expect(
            SalesOrdersFormatting.formatAddressLine(
                province: "广东省",
                city: "深圳市",
                fullAddress: "深圳市南山区测试路 1 号"
            ) == "广东省 · 深圳市 · 南山区测试路 1 号"
        )
        #expect(
            SalesOrdersFormatting.formatAddressLine(
                province: "广东省",
                city: "深圳市",
                fullAddress: "测试路 1 号"
            ) == "广东省 · 深圳市 · 测试路 1 号"
        )
        #expect(
            SalesOrdersFormatting.formatAddressLine(
                province: "广东省",
                city: "深圳市",
                fullAddress: ""
            ) == "广东省 · 深圳市"
        )
        #expect(
            SalesOrdersFormatting.formatAddressLine(
                province: "",
                city: "",
                fullAddress: ""
            ) == "未填写地址"
        )
        #expect(
            SalesOrdersFormatting.formatAddressLine(
                province: "广东省",
                city: "深圳市",
                fullAddress: "广东省深圳市"
            ) == "广东省 · 深圳市"
        )
    }

    /// 收款申请语义色、状态历史文案、图片摘要上限与行价格差异判定。
    @Test
    func receiptAndLinePresentation() {
        #expect(SalesReceiptRequestStatus.pendingReview.title == "待发群")
        #expect(SalesReceiptRequestStatus.pendingReview.isInFlight)
        #expect(SalesReceiptRequestStatus.pendingConfirm.isInFlight)
        #expect(SalesReceiptRequestStatus.pendingPosting.isInFlight)
        #expect(!SalesReceiptRequestStatus.approved.isInFlight)
        #expect(SalesOrdersLogic.receiptStatusTone(.approved) == .success)
        #expect(SalesOrdersLogic.receiptStatusTone(.rejected) == .danger)
        #expect(SalesOrdersLogic.receiptStatusTone(.pendingReview) == .warning)
        #expect(SalesOrderDocumentType.orderIssuanceVoucher.title == "出单凭证")
        #expect(SalesOrderDocumentType.paymentVoucher.title == "收款凭证")
        #expect(SalesOrderDocumentType.deliveryReceipt.title == "签收单")

        #expect(SalesOrdersLogic.historyTransition(from: "PENDING", to: "PREPARING", dimension: .fulfillment) == "待采购 → 待发货")
        #expect(SalesOrdersLogic.historyTransition(from: "", to: "CONFIRMED", dimension: .order) == "已确认")
        #expect(SalesOrdersLogic.historyTransition(from: "CONFIRMED", to: "CONFIRMED", dimension: .order) == "已确认")
        #expect(SalesOrdersLogic.historyTransition(from: "旧客户", to: "新客户", dimension: .customer) == "旧客户 → 新客户")
        #expect(SalesOrdersLogic.historyTransition(from: "BEFORE", to: "AFTER", dimension: .customer) == "")
        #expect(SalesOrdersLogic.historyTransition(from: "BEFORE", to: "AFTER", dimension: .salesInfo) == "")
        #expect(SalesOrdersLogic.historyTransition(from: "BEFORE", to: "AFTER", dimension: .order) == "BEFORE → AFTER")

        let previews = (0..<5).map { index in
            SalesOrderLinePreview(
                lineID: "line-\(index)",
                productName: "产品 \(index)",
                mainImage: index == 1 ? nil : SalesOrderLineImage(mediaID: "m-\(index)", contentURL: "/img/\(index)")
            )
        }
        let summary = SalesOrderLineSummary(
            lineCount: 5,
            totalQuantity: 9,
            catalogCount: 4,
            customCount: 1,
            previews: previews
        )
        #expect(summary.visibleImages.count == 3)
        #expect(summary.hiddenImageCount == 1)
        #expect(summary.summaryText == "共 5 项 · 共 9 件")

        let line = SalesOrderLine(
            id: "line-1",
            lineNumber: 1,
            lineType: .catalog,
            productID: "p-1",
            productNo: "P-001",
            productName: "产品",
            attributes: [SalesOrderLineAttribute(title: "颜色", value: "黑色")],
            description: "",
            standardUnitPriceAmount: "100.00",
            actualUnitPriceAmount: "95.00",
            quantity: 2,
            lineTotalAmount: "190.00"
        )
        #expect(line.hasPriceDifference)
        #expect(line.lineType.title == "产品库产品")
        #expect(SalesOrderLineType.custom.title == "自定义产品")
    }

    /// 计数结构按模式取 ALL 与分桶默认值。
    @Test
    func countsLookup() {
        let pending = SalesOrderStatusCounts(
            viewMode: .pending,
            counts: [.all: 8, .pending: 2, .awaitingPurchaseReview: 1]
        )
        #expect(pending.count(for: .all) == 8)
        #expect(pending.count(for: .pending) == 2)
        #expect(pending.count(for: .waitingPayment) == 0)
        #expect(SalesOrdersLogic.allPendingCount(from: pending) == 8)
        #expect(SalesOrdersLogic.allPendingCount(from: SalesOrderStatusCounts(viewMode: .all, counts: [.all: 4])) == nil)
    }

    /// Phase 2 写操作资格矩阵与输入规范化（权限、状态、金额、原因、备注、可收额度）。
    @Test
    func phase2ActionAvailabilityAndValidation() {
        let documentOnly = ["sales-orders:document"]
        let paymentAndDocument = ["sales-orders:document", "sales-orders:payment"]
        let updateOnly = ["sales-orders:update"]

        let seaTransitUnpaid = salesOrderTestDetail(
            fulfillmentStatus: .seaTransit,
            paymentStatus: .unpaid
        )
        #expect(SalesOrderActionLogic.canSubmitDeliveryReceipt(detail: seaTransitUnpaid, permissions: documentOnly))
        #expect(!SalesOrderActionLogic.canSubmitDeliveryReceipt(detail: seaTransitUnpaid, permissions: []))
        #expect(
            !SalesOrderActionLogic.canSubmitDeliveryReceipt(
                detail: salesOrderTestDetail(fulfillmentStatus: .preparing),
                permissions: documentOnly
            )
        )

        let unpaid = salesOrderTestDetail(paymentStatus: .unpaid)
        #expect(SalesOrderActionLogic.canCreateReceiptRequest(detail: unpaid, permissions: paymentAndDocument))
        #expect(!SalesOrderActionLogic.canCreateReceiptRequest(detail: unpaid, permissions: documentOnly))
        #expect(
            !SalesOrderActionLogic.canCreateReceiptRequest(
                detail: salesOrderTestDetail(paymentStatus: .paid),
                permissions: paymentAndDocument
            )
        )
        #expect(
            SalesOrderActionLogic.canCreateReceiptRequest(
                detail: salesOrderTestDetail(orderStatus: .pendingReconciliation, paymentStatus: .unpaid),
                permissions: paymentAndDocument
            )
        )
        #expect(
            !SalesOrderActionLogic.canCreateReceiptRequest(
                detail: salesOrderTestDetail(orderStatus: .completed, paymentStatus: .unpaid),
                permissions: paymentAndDocument
            )
        )

        #expect(
            SalesOrderActionLogic.canCancelReceiptRequest(
                request: salesOrderTestReceiptRequest(status: .pendingReview),
                permissions: paymentAndDocument
            )
        )
        #expect(
            SalesOrderActionLogic.canCancelReceiptRequest(
                request: salesOrderTestReceiptRequest(status: .pendingConfirm),
                permissions: paymentAndDocument
            )
        )
        #expect(
            !SalesOrderActionLogic.canCancelReceiptRequest(
                request: salesOrderTestReceiptRequest(status: .pendingPosting),
                permissions: paymentAndDocument
            )
        )
        #expect(
            !SalesOrderActionLogic.canCancelReceiptRequest(
                request: salesOrderTestReceiptRequest(status: .pendingConfirm),
                permissions: documentOnly
            )
        )

        #expect(SalesOrderActionLogic.canCancelOrder(detail: unpaid, entryMode: .all, permissions: updateOnly))
        #expect(!SalesOrderActionLogic.canCancelOrder(detail: unpaid, entryMode: .pending, permissions: updateOnly))
        #expect(!SalesOrderActionLogic.canCancelOrder(detail: unpaid, entryMode: .all, permissions: []))
        #expect(
            !SalesOrderActionLogic.canCancelOrder(
                detail: salesOrderTestDetail(paymentStatus: .partiallyPaid),
                entryMode: .all,
                permissions: updateOnly
            )
        )
        #expect(
            !SalesOrderActionLogic.canCancelOrder(
                detail: salesOrderTestDetail(fulfillmentStatus: .signed, paymentStatus: .unpaid),
                entryMode: .all,
                permissions: updateOnly
            )
        )

        #expect(SalesOrderPaymentType.receiptRequestOptions == [.deposit, .progress, .invoiceTax, .balance, .other])
        #expect(SalesOrderActionLogic.normalizedPositiveAmount(" 3680.5 ") == "3680.50")
        #expect(SalesOrderActionLogic.normalizedPositiveAmount("0") == nil)
        #expect(SalesOrderActionLogic.normalizedPositiveAmount("01") == nil)
        #expect(SalesOrderActionLogic.normalizedPositiveAmount("1.234") == nil)
        #expect(SalesOrderActionLogic.normalizedPositiveAmount("100000000000000000000000000") == nil)
        #expect(SalesOrderActionLogic.normalizedRequiredReason("  取消原因  ") == "取消原因")
        #expect(SalesOrderActionLogic.normalizedRequiredReason("") == nil)
        #expect(SalesOrderActionLogic.normalizedRequiredReason(String(repeating: "a", count: 501)) == nil)
        #expect(SalesOrderActionLogic.normalizedRequiredReason(String(repeating: "a", count: 500)) != nil)
        #expect(SalesOrderActionLogic.isRemarkTooLong(String(repeating: "备", count: 501)))
        #expect(SalesOrderActionLogic.normalizedOptionalRemark("   ") == nil)
        #expect(SalesOrderActionLogic.normalizedOptionalRemark("  备注 ") == "备注")
        #expect(SalesOrderActionLogic.normalizedPaymentMethod(" 银行转账 ") == "银行转账")
        #expect(SalesOrderActionLogic.normalizedPaymentMethod(String(repeating: "a", count: 65)) == nil)
        #expect(SalesOrderActionLogic.normalizedPaymentMethod("   ") == nil)
        #expect(SalesOrderActionLogic.availableReceiptAmount(detail: salesOrderTestDetail(), pendingAmount: "300.00") == "1200.00")
        #expect(SalesOrderActionLogic.availableReceiptAmount(detail: salesOrderTestDetail(), pendingAmount: "5000.00") == "0.00")
        #expect(SalesOrderActionLogic.isValidReceivedAt(Date(timeIntervalSince1970: 1), now: Date(timeIntervalSince1970: 2)))
        #expect(!SalesOrderActionLogic.isValidReceivedAt(Date(timeIntervalSince1970: 3), now: Date(timeIntervalSince1970: 2)))
    }
}

private func makeItem(
    orderStatus: SalesOrderStatus,
    fulfillmentStatus: SalesOrderFulfillmentStatus,
    paymentStatus: SalesOrderPaymentStatus,
    purchaseHold: SalesOrderPurchaseHold? = nil,
    completionHold: SalesOrderCompletionHold? = nil
) -> SalesOrderListItem {
    let image = SalesOrderLineImage(mediaID: "media-1", contentURL: "/api/sales-orders/o-1/lines/l-1/main-image/media-1/content")
    return SalesOrderListItem(
        id: "order-1",
        orderNo: "SO/20261227-0001",
        orderDate: "2026-12-27",
        issuer: SalesOrderPerson(id: "u-1", name: "张三", avatarURL: ""),
        currency: .twd,
        customerName: "陈先生",
        customerPhone: "0912345678",
        customerProvinceStateName: "广东省",
        customerCityName: "深圳市",
        customerFullAddress: "南山区测试路 1 号",
        standardSubtotalAmount: "2000.00",
        lineSubtotalAmount: "1900.00",
        agreedTotalAmount: "2000.00",
        depositDueAmount: "500.00",
        balanceDueAmount: "1500.00",
        receivedAmount: "500.00",
        outstandingAmount: "1500.00",
        remark: "尽快发货",
        isReplacementParts: false,
        orderStatus: orderStatus,
        fulfillmentStatus: fulfillmentStatus,
        paymentStatus: paymentStatus,
        completionHold: completionHold,
        purchaseHold: purchaseHold,
        activePurchaseOrderCount: 1,
        paymentRecordCount: 1,
        validPaymentRecordCount: 1,
        pendingReceiptRequestCount: 2,
        statusChangeRecordCount: 3,
        amountChangeRecordCount: 1,
        version: 4,
        lineSummary: SalesOrderLineSummary(
            lineCount: 2,
            totalQuantity: 3,
            catalogCount: 1,
            customCount: 1,
            previews: [
                SalesOrderLinePreview(lineID: "l-1", productName: "产品 1", mainImage: image),
                SalesOrderLinePreview(lineID: "l-2", productName: "产品 2", mainImage: nil),
            ]
        ),
        documentSummary: SalesOrderDocumentSummary(count: 1, imageCount: 1, previews: []),
        createdAt: Date(timeIntervalSince1970: 0),
        updatedAt: Date(timeIntervalSince1970: 60)
    )
}
