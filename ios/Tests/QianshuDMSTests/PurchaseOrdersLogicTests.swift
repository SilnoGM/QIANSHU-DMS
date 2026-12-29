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

@Suite("PurchaseOrdersPhase2Logic")
struct PurchaseOrdersPhase2LogicTests {
    private func part(
        id: String,
        number: Int,
        status: PurchaseOrderPartStatus = .active,
        shippedAt: Date? = nil,
        receivedAt: Date? = nil
    ) -> PurchaseOrderPart {
        PurchaseOrderPart(
            id: id,
            shipmentNo: "PKG/\(number)",
            partNumber: number,
            status: status,
            shippingMarkText: "MK-\(number)",
            shippingMarkSuffix: nil,
            shippedAt: shippedAt,
            shippedBy: nil,
            shipmentRecordedAt: nil,
            shipmentRemark: nil,
            trackingNo: nil,
            destinationWarehouseValue: nil,
            warehouseReceivedAt: receivedAt,
            warehouseReceivedBy: nil,
            warehouseRecordedAt: nil,
            warehouseRemark: nil,
            items: [
                PurchaseOrderPartItem(purchaseOrderLineID: "line-1", lineNumber: 1, quantity: 1),
            ]
        )
    }

    private func detail(
        orderStatus: PurchaseOrderOrderStatus = .confirmed,
        fulfillmentStatus: PurchaseOrderFulfillmentStatus = .preparing,
        paidAmount: String = "0.00",
        version: Int = 4,
        parts: [PurchaseOrderPart]
    ) -> PurchaseOrderDetail {
        PurchaseOrderDetail(
            id: "po-1",
            orderNo: "PO/20261228-0001",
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
            lineSummary: PurchaseOrderLineSummary(lineCount: 1, totalQuantity: 1, previews: []),
            orderDate: "2026-12-27",
            currencyCode: "CNY",
            orderStatus: orderStatus,
            fulfillmentStatus: fulfillmentStatus,
            paymentStatus: paidAmount == "0.00" ? .unpaid : .partiallyPaid,
            shippingMarkText: nil,
            shippingMarks: [],
            partCount: parts.count,
            shippedPartCount: parts.filter { $0.shippedAt != nil }.count,
            pendingPartCount: parts.filter { $0.status == .active && $0.shippedAt == nil }.count,
            warehouseReceivedPartCount: parts.filter { $0.warehouseReceivedAt != nil }.count,
            pendingWarehousePartCount: parts.filter { $0.shippedAt != nil && $0.warehouseReceivedAt == nil }.count,
            remark: nil,
            version: version,
            createdAt: Date(timeIntervalSince1970: 1_800_000_000),
            updatedAt: Date(timeIntervalSince1970: 1_800_000_600),
            paymentRecordSummary: PurchaseOrderPaymentRecordSummary(totalCount: 0, count: 0),
            documentSummary: PurchaseOrderDocumentSummary(count: 0),
            changeSummary: PurchaseOrderChangeSummary(statusCount: 0, amountCount: 0),
            reviewSummary: nil,
            rejection: nil,
            paymentRecipientProfile: nil,
            parts: parts,
            sourceSalesOrder: nil,
            amounts: PurchaseOrderAmounts(
                lineSubtotalAmount: "1000.00",
                purchaseTotalAmount: "1000.00",
                depositDueAmount: "500.00",
                balanceDueAmount: "500.00",
                paidAmount: paidAmount,
                outstandingAmount: paidAmount == "0.00" ? "1000.00" : "500.00"
            ),
            lines: [],
            payments: [],
            documents: [],
            statusHistory: [],
            amountRevisions: []
        )
    }

    @Test
    func eligibilityAndDefaultSelections() {
        let shippedAt = Date(timeIntervalSince1970: 1_800_000_000)
        let single = detail(parts: [part(id: "p1", number: 1)])
        #expect(PurchaseOrdersLogic.eligibleFactoryShipmentParts(single).map(\.id) == ["p1"])
        #expect(PurchaseOrdersLogic.defaultFactoryShipmentSelection(detail: single) == ["p1"])
        #expect(PurchaseOrdersLogic.eligibleWarehouseReceiptParts(single).isEmpty)
        #expect(PurchaseOrdersLogic.canFactoryShipment(detail: single, permissions: ["purchase-orders:update"]))
        #expect(!PurchaseOrdersLogic.canFactoryShipment(detail: single, permissions: []))
        #expect(!PurchaseOrdersLogic.canWarehouseReceipt(detail: single, permissions: ["purchase-orders:update"]))

        let mixed = detail(parts: [
            part(id: "p1", number: 1),
            part(id: "p2", number: 2),
            part(id: "p3", number: 3, shippedAt: shippedAt),
            part(id: "p4", number: 4, shippedAt: shippedAt, receivedAt: shippedAt.addingTimeInterval(60)),
            part(id: "p5", number: 5, status: .cancelled),
        ])
        #expect(PurchaseOrdersLogic.eligibleFactoryShipmentParts(mixed).map(\.id) == ["p1", "p2"])
        #expect(PurchaseOrdersLogic.defaultFactoryShipmentSelection(detail: mixed).isEmpty)
        #expect(PurchaseOrdersLogic.eligibleWarehouseReceiptParts(mixed).map(\.id) == ["p3"])
        #expect(PurchaseOrdersLogic.defaultWarehouseReceiptSelection(detail: mixed) == ["p3"])

        let shippedOrder = detail(fulfillmentStatus: .shipped, parts: [part(id: "p1", number: 1)])
        #expect(PurchaseOrdersLogic.eligibleFactoryShipmentParts(shippedOrder).isEmpty)

        let pendingReview = detail(orderStatus: .pendingReview, parts: [
            part(id: "p1", number: 1),
            part(id: "p2", number: 2, shippedAt: shippedAt),
        ])
        #expect(PurchaseOrdersLogic.eligibleFactoryShipmentParts(pendingReview).isEmpty)
        #expect(PurchaseOrdersLogic.eligibleWarehouseReceiptParts(pendingReview).isEmpty)

        let item = purchaseOrderTestItem(
            orderStatus: .confirmed,
            fulfillmentStatus: .preparing,
            partCount: 2,
            shippedPartCount: 1,
            warehouseReceivedPartCount: 0
        )
        #expect(PurchaseOrdersLogic.canFactoryShipment(item: item, permissions: ["purchase-orders:update"]))
        #expect(PurchaseOrdersLogic.canWarehouseReceipt(item: item, permissions: ["purchase-orders:update"]))
        #expect(!PurchaseOrdersLogic.canWarehouseReceipt(item: item, permissions: []))
    }

    @Test
    func cancelBlockedReasonMatchesWebPolicy() {
        func reason(
            status: PurchaseOrderOrderStatus = .confirmed,
            fulfillment: PurchaseOrderFulfillmentStatus = .preparing,
            paid: String = "0.00",
            permissions: [String] = ["purchase-orders:update"],
            mode: PurchaseOrderViewMode = .all
        ) -> String? {
            PurchaseOrdersLogic.cancelBlockedReason(
                orderStatus: status,
                fulfillmentStatus: fulfillment,
                paidAmount: paid,
                permissions: permissions,
                entryMode: mode
            )
        }
        #expect(reason() == nil)
        #expect(reason(status: .pendingReview) == nil)
        #expect(reason(permissions: ["purchase-orders:review"]) == nil)
        #expect(reason(permissions: []) == "当前账号无权取消采购单")
        #expect(reason(mode: .pending) == "待办视图不提供取消采购单入口")
        #expect(reason(status: .cancelled) == "只有审核中或已确认的采购单可以取消")
        #expect(reason(fulfillment: .partiallyShipped) == "采购单已有货件发出，不能整单取消")
        #expect(reason(fulfillment: .shipped) == "采购单已有货件发出，不能整单取消")
        #expect(reason(paid: "0.01") == "采购单已有有效付款，请先作废付款后再取消")
        #expect(reason(paid: "bad") == "付款金额不可用，请刷新后重试")

        let item = purchaseOrderTestItem(
            paidAmount: "0.00",
            fulfillmentStatus: .preparing
        )
        #expect(PurchaseOrdersLogic.canCancelOrder(item: item, permissions: ["purchase-orders:update"], entryMode: .all))
        #expect(!PurchaseOrdersLogic.canCancelOrder(item: item, permissions: ["purchase-orders:update"], entryMode: .pending))
        let detail = detail(parts: [])
        #expect(PurchaseOrdersLogic.cancelBlockedMessage(
            detail: detail,
            permissions: ["purchase-orders:update"],
            entryMode: .all
        ) == nil)
        #expect(PurchaseOrdersLogic.validateCancelReason("  ") != nil)
        #expect(PurchaseOrdersLogic.validateCancelReason("误建") == nil)
    }

    @Test
    func factoryShipmentSubmissionValidation() throws {
        let detail = detail(parts: [
            part(id: "p1", number: 1),
            part(id: "p2", number: 2),
        ])
        let submission = try PurchaseOrdersLogic.makeFactoryShipmentSubmission(
            detail: detail,
            selectedPartIDs: ["p1", "p2"],
            destinations: ["p1": " WH-1 ", "p2": "WH-2"],
            trackingNumbers: ["p1": "  SF123  ", "p2": "   "],
            reason: " 工厂直发 "
        )
        #expect(submission.expectedVersion == 4)
        #expect(submission.parts.map(\.partID) == ["p1", "p2"])
        #expect(submission.parts.first?.destinationWarehouseValue == "WH-1")
        #expect(submission.parts.first?.trackingNo == "SF123")
        #expect(submission.parts.last?.trackingNo == nil)
        #expect(submission.reason == "工厂直发")

        let partial = try PurchaseOrdersLogic.makeFactoryShipmentSubmission(
            detail: detail,
            selectedPartIDs: ["p2"],
            destinations: ["p2": "WH-2"],
            trackingNumbers: [:],
            reason: ""
        )
        #expect(partial.parts.map(\.partID) == ["p2"])
        #expect(partial.reason == nil)

        func expectFailure(
            detail: PurchaseOrderDetail = detail,
            selected: Set<String> = ["p1"],
            destinations: [String: String] = ["p1": "WH-1"],
            tracking: [String: String] = [:],
            reason: String = ""
        ) {
            #expect(throws: PurchaseOrderValidationError.self) {
                _ = try PurchaseOrdersLogic.makeFactoryShipmentSubmission(
                    detail: detail,
                    selectedPartIDs: selected,
                    destinations: destinations,
                    trackingNumbers: tracking,
                    reason: reason
                )
            }
        }
        expectFailure(selected: [])
        expectFailure(selected: ["unknown"])
        expectFailure(destinations: [:])
        expectFailure(tracking: ["p1": "SF\n1"])
        expectFailure(tracking: ["p1": String(repeating: "A", count: 101)])
        expectFailure(reason: String(repeating: "a", count: 501))
        expectFailure(detail: self.detail(fulfillmentStatus: .shipped, parts: [part(id: "p1", number: 1)]))
    }

    @Test
    func warehouseReceiptSubmissionValidation() throws {
        let shippedAt = Date(timeIntervalSince1970: 1_800_000_000)
        let detail = detail(parts: [
            part(id: "p1", number: 1, shippedAt: shippedAt),
            part(id: "p2", number: 2, shippedAt: shippedAt.addingTimeInterval(60)),
        ])
        let now = shippedAt.addingTimeInterval(300)
        let submission = try PurchaseOrdersLogic.makeWarehouseReceiptSubmission(
            detail: detail,
            selectedPartIDs: ["p1", "p2"],
            receivedAt: now,
            remark: " 已到仓 ",
            now: now
        )
        #expect(submission.expectedVersion == 4)
        #expect(submission.partIDs == ["p1", "p2"])
        #expect(submission.receivedAt == now)
        #expect(submission.remark == "已到仓")

        let omitted = try PurchaseOrdersLogic.makeWarehouseReceiptSubmission(
            detail: detail,
            selectedPartIDs: ["p2"],
            receivedAt: nil,
            remark: "",
            now: now
        )
        #expect(omitted.partIDs == ["p2"])
        #expect(omitted.receivedAt == nil)
        #expect(omitted.remark == nil)

        #expect(throws: PurchaseOrderValidationError.self) {
            _ = try PurchaseOrdersLogic.makeWarehouseReceiptSubmission(
                detail: detail,
                selectedPartIDs: ["p1"],
                receivedAt: now.addingTimeInterval(10),
                remark: "",
                now: now
            )
        }
        #expect(throws: PurchaseOrderValidationError.self) {
            _ = try PurchaseOrdersLogic.makeWarehouseReceiptSubmission(
                detail: detail,
                selectedPartIDs: ["p2"],
                receivedAt: shippedAt.addingTimeInterval(30),
                remark: "",
                now: now
            )
        }
        #expect(throws: PurchaseOrderValidationError.self) {
            _ = try PurchaseOrdersLogic.makeWarehouseReceiptSubmission(
                detail: detail,
                selectedPartIDs: [],
                receivedAt: nil,
                remark: "",
                now: now
            )
        }
        #expect(throws: PurchaseOrderValidationError.self) {
            _ = try PurchaseOrdersLogic.makeWarehouseReceiptSubmission(
                detail: detail,
                selectedPartIDs: ["p1"],
                receivedAt: nil,
                remark: String(repeating: "a", count: 501),
                now: now
            )
        }
    }

    @Test
    func successMessagesCoverLinkedAndStandaloneShipments() {
        let linkedAdvanced = PurchaseOrderFactoryShipmentResult(
            changedPurchaseOrderCount: 1,
            alreadySatisfiedCount: 0,
            remainingPendingShipmentCount: 0,
            salesOrderAdvanced: true
        )
        #expect(linkedAdvanced.successMessage == "所选货件已发货，关联销售订单已进入陆运中")
        let linkedPending = PurchaseOrderFactoryShipmentResult(
            changedPurchaseOrderCount: 1,
            alreadySatisfiedCount: 0,
            remainingPendingShipmentCount: 2,
            salesOrderAdvanced: false
        )
        #expect(linkedPending.successMessage == "所选货件已发货，关联销售订单仍有 2 张采购单待发货")
        let standalone = PurchaseOrderFactoryShipmentResult(
            changedPurchaseOrderCount: 1,
            alreadySatisfiedCount: 0,
            remainingPendingShipmentCount: 0,
            salesOrderAdvanced: nil
        )
        #expect(standalone.successMessage == "所选货件已发货")
        let replay = PurchaseOrderFactoryShipmentResult(
            changedPurchaseOrderCount: 0,
            alreadySatisfiedCount: 1,
            remainingPendingShipmentCount: 0,
            salesOrderAdvanced: nil
        )
        #expect(replay.successMessage == "所选货件已发货，无需重复提交")

        let receiptDetail = detail(parts: [
            part(id: "p1", number: 1, shippedAt: Date(), receivedAt: Date()),
            part(id: "p2", number: 2, shippedAt: Date()),
        ])
        #expect(PurchaseOrdersLogic.warehouseReceiptSuccessMessage(receiptDetail) == "货物入仓已提交，仍有 1 个货件待入仓")
        let allReceived = detail(parts: [
            part(id: "p1", number: 1, shippedAt: Date(), receivedAt: Date()),
        ])
        #expect(PurchaseOrdersLogic.warehouseReceiptSuccessMessage(allReceived) == "货物入仓已提交，全部货物已入仓")
    }
}
