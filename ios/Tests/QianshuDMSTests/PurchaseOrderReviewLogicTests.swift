import Foundation
import Testing
@testable import PurchaseOrders

@Suite("PurchaseOrderReviewLogic")
struct PurchaseOrderReviewLogicTests {
    private let permissions = ["purchase-orders:review"]

    // MARK: - 原因校验

    @Test
    func reasonNormalizationAndValidation() {
        #expect(PurchaseOrderReviewLogic.normalizedReason("  ＡＢＣ　说明  ") == "ABC 说明")
        #expect(PurchaseOrderReviewLogic.validateReviewReason("") == nil)
        let maxReason = String(repeating: "审", count: 500)
        #expect(PurchaseOrderReviewLogic.validateReviewReason(maxReason) == nil)
        #expect(PurchaseOrderReviewLogic.validateReviewReason(maxReason + "核") != nil)

        #expect(PurchaseOrderReviewLogic.validateRejectReason("   ") != nil)
        #expect(PurchaseOrderReviewLogic.validateRejectReason("价格有误") == nil)
        #expect(PurchaseOrderReviewLogic.validateRejectReason(String(repeating: "驳", count: 501)) != nil)
    }

    // MARK: - 审核资格

    @Test
    func imageGenerationRequiresReviewPermissionPendingStatusAndAvailableContext() {
        let detail = makeDetail(status: .pendingReview, version: 4)
        let available = PurchaseOrderReviewContext(available: true, message: nil)
        let blocked = PurchaseOrderReviewContext(available: false, message: "采购单存在未处理事项")

        #expect(PurchaseOrderReviewLogic.canReview(permissions: permissions))
        #expect(!PurchaseOrderReviewLogic.canReview(permissions: ["purchase-orders:update"]))
        #expect(PurchaseOrderReviewLogic.canGenerateImage(detail: detail, context: available, permissions: permissions))
        #expect(!PurchaseOrderReviewLogic.canGenerateImage(detail: detail, context: nil, permissions: permissions))
        #expect(!PurchaseOrderReviewLogic.canGenerateImage(detail: detail, context: blocked, permissions: permissions))
        #expect(!PurchaseOrderReviewLogic.canGenerateImage(detail: detail, context: available, permissions: []))
        #expect(!PurchaseOrderReviewLogic.canGenerateImage(detail: makeDetail(status: .confirmed, version: 4), context: available, permissions: permissions))
        #expect(blocked.blockedMessage == "采购单存在未处理事项")
        #expect(PurchaseOrderReviewContext(available: false, message: " ").blockedMessage.contains("不满足审核条件"))
    }

    @Test
    func approveRequiresCurrentMatchingDraftAndLoadedPreview() {
        let detail = makeDetail(status: .pendingReview, version: 4)
        let context = PurchaseOrderReviewContext(available: true, message: nil)
        let validDraft = makeDraft(orderID: detail.id, orderVersion: 4, isCurrent: true)

        #expect(PurchaseOrderReviewLogic.isImageDraftUsable(validDraft, for: detail))
        #expect(!PurchaseOrderReviewLogic.isImageDraftUsable(makeDraft(orderID: detail.id, orderVersion: 3, isCurrent: true), for: detail))
        #expect(!PurchaseOrderReviewLogic.isImageDraftUsable(makeDraft(orderID: detail.id, orderVersion: 4, isCurrent: false), for: detail))
        #expect(!PurchaseOrderReviewLogic.isImageDraftUsable(makeDraft(orderID: "other", orderVersion: 4, isCurrent: true), for: detail))
        #expect(!PurchaseOrderReviewLogic.isImageDraftUsable(nil, for: detail))

        #expect(PurchaseOrderReviewLogic.canApprove(
            detail: detail,
            context: context,
            draft: validDraft,
            hasPreviewImage: true,
            permissions: permissions
        ))
        #expect(!PurchaseOrderReviewLogic.canApprove(
            detail: detail,
            context: context,
            draft: validDraft,
            hasPreviewImage: false,
            permissions: permissions
        ))
        #expect(!PurchaseOrderReviewLogic.canApprove(
            detail: detail,
            context: PurchaseOrderReviewContext(available: false, message: nil),
            draft: validDraft,
            hasPreviewImage: true,
            permissions: permissions
        ))
        #expect(!PurchaseOrderReviewLogic.canApprove(
            detail: detail,
            context: context,
            draft: makeDraft(orderID: detail.id, orderVersion: 3, isCurrent: true),
            hasPreviewImage: true,
            permissions: permissions
        ))
    }

    @Test
    func rejectAndTerminalNoticeRules() {
        let pending = makeDetail(status: .pendingReview, version: 4)
        #expect(PurchaseOrderReviewLogic.canReject(detail: pending, permissions: permissions))
        #expect(!PurchaseOrderReviewLogic.canReject(detail: pending, permissions: []))
        #expect(!PurchaseOrderReviewLogic.canReject(detail: makeDetail(status: .confirmed, version: 4), permissions: permissions))
        #expect(PurchaseOrderReviewLogic.terminalNotice(for: pending) == nil)

        #expect(PurchaseOrderReviewLogic.terminalNotice(for: makeDetail(status: .confirmed, version: 4))?.contains("已审核通过") == true)
        #expect(PurchaseOrderReviewLogic.terminalNotice(for: makeDetail(status: .completed, version: 4))?.contains("已审核通过") == true)
        #expect(PurchaseOrderReviewLogic.terminalNotice(for: makeDetail(status: .cancelled, version: 4, isRejected: false))?.contains("已取消") == true)
        #expect(PurchaseOrderReviewLogic.terminalNotice(for: makeDetail(status: .cancelled, version: 4, isRejected: true))?.contains("已被驳回") == true)
    }

    // MARK: - 夹具

    private func makeDraft(
        orderID: String,
        orderVersion: Int,
        isCurrent: Bool
    ) -> PurchaseOrderImageDraft {
        PurchaseOrderImageDraft(
            id: "draft-1",
            purchaseOrderID: orderID,
            orderVersion: orderVersion,
            templateVersion: "v1",
            generatedAt: Date(timeIntervalSince1970: 1_800_000_000),
            generatedBy: PurchaseOrderActor(id: "u1", name: "张三", avatarURL: ""),
            contentURL: "/api/content",
            isCurrent: isCurrent
        )
    }

    private func makeDetail(
        status: PurchaseOrderOrderStatus,
        version: Int,
        isRejected: Bool = false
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
            lineSummary: PurchaseOrderLineSummary(lineCount: 0, totalQuantity: 0, previews: []),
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
            updatedAt: Date(timeIntervalSince1970: 1_800_000_100),
            paymentRecordSummary: PurchaseOrderPaymentRecordSummary(totalCount: 0, count: 0),
            documentSummary: PurchaseOrderDocumentSummary(count: 0),
            changeSummary: PurchaseOrderChangeSummary(statusCount: 0, amountCount: 0),
            reviewSummary: nil,
            rejection: isRejected
                ? PurchaseOrderRejection(
                    rejectedAt: Date(timeIntervalSince1970: 1_800_000_200),
                    rejectedBy: actor,
                    reason: "价格有误"
                )
                : nil,
            paymentRecipientProfile: nil,
            parts: [],
            sourceSalesOrder: nil,
            amounts: PurchaseOrderAmounts(
                lineSubtotalAmount: "0.00",
                purchaseTotalAmount: "0.00",
                depositDueAmount: "0.00",
                balanceDueAmount: "0.00",
                paidAmount: "0.00",
                outstandingAmount: "0.00"
            ),
            lines: [],
            payments: [],
            documents: [],
            statusHistory: [],
            amountRevisions: []
        )
    }
}
