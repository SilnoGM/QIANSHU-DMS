import Foundation
import Testing
@testable import PurchaseOrders

@Suite("PurchaseOrderPhase3BLogic")
struct PurchaseOrderPhase3BLogicTests {
    // MARK: - 金额规范化

    @Test
    func moneyInputNormalizationMatchesStrictRules() throws {
        #expect(try PurchaseOrderAmountRevisionLogic.normalizeMoneyInput("1234.5") == "1234.50")
        #expect(try PurchaseOrderAmountRevisionLogic.normalizeMoneyInput(" 0 ") == "0.00")
        #expect(try PurchaseOrderAmountRevisionLogic.normalizeMoneyInput("30500") == "30500.00")
        #expect(PurchaseOrderAmountRevisionLogic.formatPlainMoneyString("1200.5678") == "1200.57")
        #expect(PurchaseOrderAmountRevisionLogic.formatPlainMoneyString("bad") == nil)

        let invalidInputs: [(String, String)] = [
            ("", "请输入正确的金额"),
            ("abc", "请输入正确的金额"),
            ("01", "请输入正确的金额"),
            ("1.", "请输入正确的金额"),
            ("-1", "金额不能为负数"),
            ("1.234", "金额最多支持 2 位小数"),
        ]
        for (input, expectedPrefix) in invalidInputs {
            do {
                _ = try PurchaseOrderAmountRevisionLogic.normalizeMoneyInput(input)
                Issue.record("输入 \(input) 应校验失败")
            }
            catch let error as PurchaseOrderValidationError {
                #expect(error.message.hasPrefix(expectedPrefix))
            }
            catch {
                Issue.record("错误类型不符：\(error)")
            }
        }
    }

    // MARK: - 金额修订预览与提交

    @Test
    func previewDerivesTotalsFromPricesAndDeposit() throws {
        let detail = makeRevisionDetail(
            version: 5,
            lines: [
                makeLine(id: "line-1", number: 1, quantity: 2, actualPrice: "100.00", lineTotal: "200.00"),
                makeLine(id: "line-2", number: 2, quantity: 3, actualPrice: "50.00", lineTotal: "150.00"),
            ],
            total: "350.00",
            deposit: "100.00",
            balance: "250.00"
        )
        let preview = try PurchaseOrderAmountRevisionLogic.preview(
            detail: detail,
            linePrices: ["line-1": "120.50", "line-2": "50.00"],
            deposit: "100.00"
        )
        #expect(preview.lineTotals["line-1"] == "241.00")
        #expect(preview.lineTotals["line-2"] == "150.00")
        #expect(preview.lineSubtotalAmount == "391.00")
        #expect(preview.purchaseTotalAmount == "391.00")
        #expect(preview.depositDueAmount == "100.00")
        #expect(preview.balanceDueAmount == "291.00")
        #expect(preview.changedLineCount == 1)
        #expect(preview.changed)

        let submission = try PurchaseOrderAmountRevisionLogic.buildSubmission(
            detail: detail,
            linePrices: ["line-1": "120.5", "line-2": "50"],
            deposit: "100",
            reason: "  供应商涨价  "
        )
        #expect(submission.expectedVersion == 5)
        #expect(submission.reason == "供应商涨价")
        #expect(submission.depositDueAmount == "100.00")
        #expect(submission.lines == [
            PurchaseOrderAmountRevisionLineSubmission(lineID: "line-1", actualUnitPriceAmount: "120.50"),
            PurchaseOrderAmountRevisionLineSubmission(lineID: "line-2", actualUnitPriceAmount: "50.00"),
        ])

        do {
            _ = try PurchaseOrderAmountRevisionLogic.buildSubmission(
                detail: detail,
                linePrices: ["line-1": "100.00", "line-2": "50.00"],
                deposit: "100.00",
                reason: "无变化"
            )
            Issue.record("无变化应校验失败")
        }
        catch let error as PurchaseOrderValidationError {
            #expect(error.message == "采购金额没有变化，无需提交")
        }
        catch {
            Issue.record("错误类型不符：\(error)")
        }

        do {
            _ = try PurchaseOrderAmountRevisionLogic.buildSubmission(
                detail: detail,
                linePrices: ["line-1": "120.50", "line-2": "50.00"],
                deposit: "100.00",
                reason: "   "
            )
            Issue.record("空原因应校验失败")
        }
        catch let error as PurchaseOrderValidationError {
            #expect(error.message == "请填写金额修订原因")
        }
        catch {
            Issue.record("错误类型不符：\(error)")
        }
    }

    @Test
    func depositValidationPaymentsLockAndEligibility() throws {
        let base = makeRevisionDetail(
            version: 2,
            lines: [
                makeLine(id: "line-1", number: 1, quantity: 1, actualPrice: "100.00", lineTotal: "100.00"),
            ],
            total: "100.00",
            deposit: "40.00",
            balance: "60.00"
        )
        do {
            _ = try PurchaseOrderAmountRevisionLogic.preview(
                detail: base,
                linePrices: ["line-1": "100.00"],
                deposit: "120.00"
            )
            Issue.record("定金超过总价应校验失败")
        }
        catch let error as PurchaseOrderValidationError {
            #expect(error.message == "定金不能超过采购总价")
        }
        catch {
            Issue.record("错误类型不符：\(error)")
        }

        let depositPaid = makeRevisionDetail(
            version: 2,
            lines: base.lines,
            total: "100.00",
            deposit: "40.00",
            balance: "60.00",
            payments: [makePayment(id: "p1", type: .deposit, amount: "40.00")]
        )
        #expect(PurchaseOrderAmountRevisionLogic.isDepositLocked(depositPaid))
        #expect(PurchaseOrderAmountRevisionLogic.paidDepositAmount(depositPaid) == "40.00")
        let lockedPreview = try PurchaseOrderAmountRevisionLogic.preview(
            detail: depositPaid,
            linePrices: ["line-1": "80.00"],
            deposit: "999.00"
        )
        #expect(lockedPreview.depositDueAmount == "40.00")
        #expect(lockedPreview.purchaseTotalAmount == "80.00")
        #expect(lockedPreview.balanceDueAmount == "40.00")

        do {
            _ = try PurchaseOrderAmountRevisionLogic.preview(
                detail: depositPaid,
                linePrices: ["line-1": "30.00"],
                deposit: "40.00"
            )
            Issue.record("总价低于已付定金应校验失败")
        }
        catch let error as PurchaseOrderValidationError {
            #expect(error.message.contains("新采购总价不能低于已付定金"))
        }
        catch {
            Issue.record("错误类型不符：\(error)")
        }

        let blocking = makeRevisionDetail(
            version: 2,
            lines: base.lines,
            total: "100.00",
            deposit: "40.00",
            balance: "60.00",
            payments: [
                makePayment(id: "p1", type: .deposit, amount: "40.00"),
                makePayment(id: "p2", type: .balance, amount: "60.00"),
            ]
        )
        #expect(PurchaseOrderAmountRevisionLogic.blockingPayments(blocking).count == 1)
        #expect(PurchaseOrderAmountRevisionLogic.submitHint(
            detail: blocking,
            linePrices: ["line-1": "120.00"],
            deposit: "40.00",
            reason: "调价",
            previewError: nil
        ) == "请先作废已支付的尾款或其他付款")

        let voided = makePayment(id: "p3", type: .balance, amount: "60.00", voidedAt: Date())
        let afterVoid = makeRevisionDetail(
            version: 2,
            lines: base.lines,
            total: "100.00",
            deposit: "40.00",
            balance: "60.00",
            payments: [voided]
        )
        #expect(PurchaseOrderAmountRevisionLogic.blockingPayments(afterVoid).isEmpty)

        #expect(PurchaseOrderAmountRevisionLogic.canReviseAmount(detail: base, permissions: ["purchase-orders:price-revision"]))
        #expect(!PurchaseOrderAmountRevisionLogic.canReviseAmount(detail: base, permissions: []))
        let pending = makeRevisionDetail(
            version: 2,
            status: .pendingReview,
            lines: base.lines,
            total: "100.00",
            deposit: "40.00",
            balance: "60.00"
        )
        #expect(!PurchaseOrderAmountRevisionLogic.canReviseAmount(detail: pending, permissions: ["purchase-orders:price-revision"]))
    }

    // MARK: - 复制文本

    @Test
    func copyTextBuildsExpectedContentAndFlattensRemarks() {
        let detail = makeCopyDetail()
        let text = PurchaseOrderCopyTextBuilder.build(detail: detail)
        #expect(text.contains("【PO/20261229-0001】\n供应商：供应商A\n采购日期：2026-12-29"))
        #expect(text.contains("[采购产品明细]\n产品名：破碎机*2\n金额小计：12000.00*2=24000.00\n备注：第一行；第二行"))
        #expect(text.contains("总价：24000.00\n订金：8000.00\n尾款：16000.00"))
        #expect(text.contains("货件-01：破碎机+配件\n唛头：【MK-1】A"))
        #expect(text.contains("货件-02：配件\n唛头：待派发"))
        #expect(!text.contains("已取消货件"))
        #expect(text.contains("采购备注：请将上述货件唛头贴到对应的包装箱 / 货物上；自定义备注一；自定义备注二"))
    }

    // MARK: - 批量审核纯逻辑

    @Test
    func batchSelectionRespectsLimitAndPendingOnly() {
        let pending = makeListItem(id: "p1", orderNo: "PO/1", status: .pendingReview)
        let confirmed = makeListItem(id: "p2", orderNo: "PO/2", status: .confirmed)
        #expect(!PurchaseOrderBatchLogic.isSelectionDisabled(selectedIDs: [], orderID: "p1", orderStatus: .pendingReview))
        #expect(PurchaseOrderBatchLogic.isSelectionDisabled(selectedIDs: [], orderID: "p2", orderStatus: .confirmed))
        #expect(!PurchaseOrderBatchLogic.isSelectionDisabled(selectedIDs: ["p1"], orderID: "p1", orderStatus: .pendingReview, limit: 1))
        #expect(PurchaseOrderBatchLogic.isSelectionDisabled(selectedIDs: ["x"], orderID: "p1", orderStatus: .pendingReview, limit: 1))
        let page = (1...5).map { makeListItem(id: "id-\($0)", orderNo: "PO/\($0)", status: $0 == 4 ? .confirmed : .pendingReview) }
        #expect(PurchaseOrderBatchLogic.pageSelectableIDs(orders: page, selectedIDs: [], limit: 2) == ["id-1", "id-2"])
        #expect(PurchaseOrderBatchLogic.pageSelectableIDs(orders: page, selectedIDs: ["id-1"], limit: 3) == ["id-2", "id-3"])
        #expect(PurchaseOrderBatchLogic.pageSelectableIDs(orders: page, selectedIDs: ["a", "b"], limit: 2).isEmpty)
    }

    @Test
    func batchSummaryAndActionsFollowWebStateMachine() {
        let idle = PurchaseOrderBatchLogic.summarize(items: [
            PurchaseOrderBatchItemSnapshot(status: .idle, previewLoaded: false),
            PurchaseOrderBatchItemSnapshot(status: .idle, previewLoaded: false),
        ])
        #expect(idle.active == 2)
        #expect(idle.idle == 2)
        #expect(idle.canGenerate)
        #expect(!idle.canConfirm)
        #expect(PurchaseOrderBatchLogic.resolveActions(summary: idle, busy: false).primary == .generate)
        #expect(!PurchaseOrderBatchLogic.resolveActions(summary: idle, busy: false).confirmEnabled)

        let ready = PurchaseOrderBatchLogic.summarize(items: [
            PurchaseOrderBatchItemSnapshot(status: .ready, previewLoaded: true),
            PurchaseOrderBatchItemSnapshot(status: .ready, previewLoaded: false),
            PurchaseOrderBatchItemSnapshot(status: .blocked, previewLoaded: false),
        ])
        #expect(ready.active == 2)
        #expect(ready.blocked == 1)
        #expect(ready.reviewable == 2)
        #expect(ready.remainingPreview == 1)
        #expect(!ready.canConfirm)
        #expect(PurchaseOrderBatchLogic.resolveActions(summary: ready, busy: false).primary == .regenerate)
        #expect(PurchaseOrderBatchLogic.resolveActions(summary: ready, busy: false).remainingPreview == 1)

        let generated = PurchaseOrderBatchLogic.summarize(items: [
            PurchaseOrderBatchItemSnapshot(status: .ready, previewLoaded: true),
            PurchaseOrderBatchItemSnapshot(status: .ready, previewLoaded: true),
        ])
        #expect(generated.canConfirm)
        let actions = PurchaseOrderBatchLogic.resolveActions(summary: generated, busy: false)
        #expect(actions.confirmEnabled)
        #expect(actions.confirmCount == 2)
        #expect(actions.confirmLabel == .all)
        #expect(actions.primary == .regenerate)
        #expect(!PurchaseOrderBatchLogic.resolveActions(summary: generated, busy: true).confirmEnabled)

        let retry = PurchaseOrderBatchLogic.summarize(items: [
            PurchaseOrderBatchItemSnapshot(status: .generateFailed, previewLoaded: false),
            PurchaseOrderBatchItemSnapshot(status: .ready, previewLoaded: true),
        ])
        #expect(retry.canRetry)
        #expect(retry.failed == 1)
        #expect(PurchaseOrderBatchLogic.resolveActions(summary: retry, busy: false).primary == .retry)
        #expect(!retry.canConfirm)

        let partialApproval = PurchaseOrderBatchLogic.summarize(items: [
            PurchaseOrderBatchItemSnapshot(status: .approved, previewLoaded: true),
            PurchaseOrderBatchItemSnapshot(status: .reviewFailed, previewLoaded: true),
        ])
        #expect(partialApproval.canConfirm)
        let partialActions = PurchaseOrderBatchLogic.resolveActions(summary: partialApproval, busy: false)
        #expect(partialActions.confirmLabel == .remaining)
        #expect(partialActions.confirmCount == 1)
        #expect(PurchaseOrderBatchLogic.resolveActions(summary: partialApproval, busy: false).primary == .regenerate)

        #expect(PurchaseOrderBatchLogic.isAuthError("FORBIDDEN"))
        #expect(PurchaseOrderBatchLogic.isAuthError("UNAUTHORIZED"))
        #expect(!PurchaseOrderBatchLogic.isAuthError("PURCHASE_ORDER_STATE_CHANGED"))
        #expect(PurchaseOrderBatchLogic.isRetryableError(nil))
        #expect(PurchaseOrderBatchLogic.isRetryableError("PURCHASE_ORDER_IMAGE_STALE"))
        #expect(!PurchaseOrderBatchLogic.isRetryableError("PURCHASE_ORDER_AMOUNT_INVALID"))
        #expect(PurchaseOrderBatchLogic.isImageStaleError("PURCHASE_ORDER_IMAGE_REQUIRED"))
    }

    @Test
    func autoReviewSettingStalenessRules() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let fresh = PurchaseAutoReviewSetting(
            enabled: true,
            version: 1,
            updatedAt: nil,
            updatedBy: nil,
            lastScanAt: now.addingTimeInterval(-120),
            pendingJobCount: 0,
            failedJobCount: 0
        )
        #expect(!fresh.isScanStale(now: now))
        #expect(fresh.replacing(enabled: false, version: 2).isScanStale(now: now) == false)
        let stale = PurchaseAutoReviewSetting(
            enabled: true,
            version: 1,
            updatedAt: nil,
            updatedBy: nil,
            lastScanAt: now.addingTimeInterval(-301),
            pendingJobCount: 0,
            failedJobCount: 0
        )
        #expect(stale.isScanStale(now: now))
        let neverScanned = PurchaseAutoReviewSetting(
            enabled: true,
            version: 1,
            updatedAt: nil,
            updatedBy: nil,
            lastScanAt: nil,
            pendingJobCount: 0,
            failedJobCount: 0
        )
        #expect(neverScanned.isScanStale(now: now))
    }

    // MARK: - 夹具

    private func makeRevisionDetail(
        version: Int,
        status: PurchaseOrderOrderStatus = .confirmed,
        lines: [PurchaseOrderLineItem],
        total: String,
        deposit: String,
        balance: String,
        payments: [PurchaseOrderPayment] = []
    ) -> PurchaseOrderDetail {
        makeDetail(
            status: status,
            version: version,
            lines: lines,
            payments: payments,
            total: total,
            deposit: deposit,
            balance: balance
        )
    }

    private func makeLine(
        id: String,
        number: Int,
        quantity: Int,
        actualPrice: String,
        lineTotal: String
    ) -> PurchaseOrderLineItem {
        PurchaseOrderLineItem(
            id: id,
            lineNumber: number,
            lineType: .catalog,
            productID: "product-\(number)",
            sourceSalesOrderLineID: nil,
            productNo: "P\(number)",
            productName: "产品\(number)",
            attributes: [],
            description: nil,
            referencePurchaseUnitPriceAmount: actualPrice,
            actualPurchaseUnitPriceAmount: actualPrice,
            quantity: quantity,
            lineTotalAmount: lineTotal
        )
    }

    private func makePayment(
        id: String,
        type: PurchaseOrderPaymentType,
        amount: String,
        voidedAt: Date? = nil
    ) -> PurchaseOrderPayment {
        PurchaseOrderPayment(
            id: id,
            paymentType: type,
            amount: amount,
            paidAt: Date(timeIntervalSince1970: 1_800_000_000),
            paymentMethod: "BANK_TRANSFER",
            remark: nil,
            createdBy: PurchaseOrderActor(id: "u1", name: "张三", avatarURL: ""),
            createdAt: Date(timeIntervalSince1970: 1_800_000_000),
            voidedAt: voidedAt,
            voidedBy: nil,
            voidReason: nil
        )
    }

    private func makeCopyDetail() -> PurchaseOrderDetail {
        let actor = PurchaseOrderActor(id: "u1", name: "张三", avatarURL: "")
        let line = PurchaseOrderLineItem(
            id: "line-1",
            lineNumber: 1,
            lineType: .catalog,
            productID: "product-1",
            sourceSalesOrderLineID: nil,
            productNo: "P001",
            productName: "破碎机",
            attributes: [],
            description: "第一行\n  第二行  ",
            referencePurchaseUnitPriceAmount: "10000.00",
            actualPurchaseUnitPriceAmount: "12000.00",
            quantity: 2,
            lineTotalAmount: "24000.00"
        )
        let activePart = PurchaseOrderPart(
            id: "part-1",
            shipmentNo: "PKG/1",
            partNumber: 1,
            status: .active,
            shippingMarkText: "MK-1",
            shippingMarkSuffix: "A",
            shippedAt: nil,
            shippedBy: nil,
            shipmentRecordedAt: nil,
            shipmentRemark: nil,
            trackingNo: nil,
            destinationWarehouseValue: nil,
            warehouseReceivedAt: nil,
            warehouseReceivedBy: nil,
            warehouseRecordedAt: nil,
            warehouseRemark: nil,
            items: [
                PurchaseOrderPartItem(purchaseOrderLineID: "line-1", lineNumber: 1, quantity: 1),
                PurchaseOrderPartItem(purchaseOrderLineID: "line-2", lineNumber: 2, quantity: 1),
            ]
        )
        let pendingPart = PurchaseOrderPart(
            id: "part-2",
            shipmentNo: "PKG/2",
            partNumber: 2,
            status: .active,
            shippingMarkText: nil,
            shippingMarkSuffix: nil,
            shippedAt: nil,
            shippedBy: nil,
            shipmentRecordedAt: nil,
            shipmentRemark: nil,
            trackingNo: nil,
            destinationWarehouseValue: nil,
            warehouseReceivedAt: nil,
            warehouseReceivedBy: nil,
            warehouseRecordedAt: nil,
            warehouseRemark: nil,
            items: [PurchaseOrderPartItem(purchaseOrderLineID: "line-2", lineNumber: 2, quantity: 1)]
        )
        let cancelledPart = PurchaseOrderPart(
            id: "part-3",
            shipmentNo: "PKG/3",
            partNumber: 3,
            status: .cancelled,
            shippingMarkText: "OLD",
            shippingMarkSuffix: nil,
            shippedAt: nil,
            shippedBy: nil,
            shipmentRecordedAt: nil,
            shipmentRemark: nil,
            trackingNo: nil,
            destinationWarehouseValue: nil,
            warehouseReceivedAt: nil,
            warehouseReceivedBy: nil,
            warehouseRecordedAt: nil,
            warehouseRemark: nil,
            items: []
        )
        let line2 = PurchaseOrderLineItem(
            id: "line-2",
            lineNumber: 2,
            lineType: .custom,
            productID: nil,
            sourceSalesOrderLineID: nil,
            productNo: nil,
            productName: "配件",
            attributes: [],
            description: nil,
            referencePurchaseUnitPriceAmount: "0.00",
            actualPurchaseUnitPriceAmount: "0.00",
            quantity: 1,
            lineTotalAmount: "0.00"
        )
        return PurchaseOrderDetail(
            id: "po-1",
            orderNo: "PO/20261229-0001",
            purchaseType: .salesLinked,
            productMode: .mixed,
            salesOrderNo: "SO/1",
            customerName: "陈先生",
            supplier: PurchaseOrderSupplier(
                source: .dictionary,
                value: "supplier-a",
                label: "供应商A",
                effectiveEnabled: true
            ),
            createdBy: actor,
            lineSummary: PurchaseOrderLineSummary(lineCount: 2, totalQuantity: 3, previews: []),
            orderDate: "2026-12-29",
            currencyCode: "CNY",
            orderStatus: .confirmed,
            fulfillmentStatus: .ordered,
            paymentStatus: .partiallyPaid,
            shippingMarkText: nil,
            shippingMarks: [],
            partCount: 3,
            shippedPartCount: 0,
            pendingPartCount: 0,
            warehouseReceivedPartCount: 0,
            pendingWarehousePartCount: 0,
            remark: "自定义备注一\n\n 自定义备注二 ",
            version: 3,
            createdAt: Date(timeIntervalSince1970: 1_800_000_000),
            updatedAt: Date(timeIntervalSince1970: 1_800_000_000),
            paymentRecordSummary: PurchaseOrderPaymentRecordSummary(totalCount: 0, count: 0),
            documentSummary: PurchaseOrderDocumentSummary(count: 0),
            changeSummary: PurchaseOrderChangeSummary(statusCount: 0, amountCount: 0),
            reviewSummary: nil,
            rejection: nil,
            paymentRecipientProfile: nil,
            parts: [activePart, pendingPart, cancelledPart],
            sourceSalesOrder: nil,
            amounts: PurchaseOrderAmounts(
                lineSubtotalAmount: "24000.00",
                purchaseTotalAmount: "24000.00",
                depositDueAmount: "8000.00",
                balanceDueAmount: "16000.00",
                paidAmount: "8000.00",
                outstandingAmount: "16000.00"
            ),
            lines: [line2, line],
            payments: [],
            documents: [],
            statusHistory: [],
            amountRevisions: []
        )
    }

    private func makeListItem(
        id: String,
        orderNo: String,
        status: PurchaseOrderOrderStatus
    ) -> PurchaseOrderListItem {
        PurchaseOrderListItem(
            id: id,
            orderNo: orderNo,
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
            depositDueAmount: "0.00",
            balanceDueAmount: "100.00",
            paidAmount: "0.00",
            outstandingAmount: "100.00",
            orderStatus: status,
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
            rejection: nil
        )
    }

    private func makeDetail(
        status: PurchaseOrderOrderStatus,
        version: Int,
        lines: [PurchaseOrderLineItem],
        payments: [PurchaseOrderPayment],
        total: String,
        deposit: String,
        balance: String
    ) -> PurchaseOrderDetail {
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
            lineSummary: PurchaseOrderLineSummary(lineCount: lines.count, totalQuantity: 0, previews: []),
            orderDate: "2026-12-29",
            currencyCode: "CNY",
            orderStatus: status,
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
            version: version,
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
                lineSubtotalAmount: total,
                purchaseTotalAmount: total,
                depositDueAmount: deposit,
                balanceDueAmount: balance,
                paidAmount: deposit,
                outstandingAmount: balance
            ),
            lines: lines,
            payments: payments,
            documents: [],
            statusHistory: [],
            amountRevisions: []
        )
    }
}
