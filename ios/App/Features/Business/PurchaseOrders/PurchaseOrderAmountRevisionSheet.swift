import DesignSystem
import PurchaseOrders
import SwiftUI

/// 采购单金额修订抽屉：重读最新详情，编辑各行实际采购单价与定金并实时预览总价/尾款。
///
/// 已存在有效非定金付款时禁止提交；已付定金时锁定定金仅调整单价；提交以 `expectedVersion`
/// 乐观锁保护，409 冲突或结果未知时锁定表单并刷新父详情，要求关闭后重新打开核对。
struct PurchaseOrderAmountRevisionSheet: View {
    let initialDetail: PurchaseOrderDetail
    let loader: (any PurchaseOrdersServing)?
    let service: (any PurchaseOrdersReviewExtrasServing)?
    let onUnauthorized: @MainActor () -> Void
    let onRefreshRequested: @MainActor () async -> Void
    let onUpdated: (PurchaseOrderDetail, String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var detail: PurchaseOrderDetail
    @State private var linePrices: [String: String]
    @State private var deposit: String
    @State private var reason = ""
    @State private var isLoading = true
    @State private var loadErrorMessage: String?
    @State private var errorMessage: String?
    @State private var isSubmitting = false
    @State private var isLockedAfterFailure = false

    private static let cardCornerRadius: CGFloat = 16

    init(
        initialDetail: PurchaseOrderDetail,
        loader: (any PurchaseOrdersServing)?,
        service: (any PurchaseOrdersReviewExtrasServing)?,
        onUnauthorized: @escaping @MainActor () -> Void,
        onRefreshRequested: @escaping @MainActor () async -> Void,
        onUpdated: @escaping (PurchaseOrderDetail, String) -> Void
    ) {
        self.initialDetail = initialDetail
        self.loader = loader
        self.service = service
        self.onUnauthorized = onUnauthorized
        self.onRefreshRequested = onRefreshRequested
        self.onUpdated = onUpdated
        var prices: [String: String] = [:]
        for line in initialDetail.lines {
            prices[line.id] = PurchaseOrderAmountRevisionLogic.existingMoney2(
                line.actualPurchaseUnitPriceAmount
            ) ?? line.actualPurchaseUnitPriceAmount
        }
        _detail = State(initialValue: initialDetail)
        _linePrices = State(initialValue: prices)
        _deposit = State(
            initialValue: PurchaseOrderAmountRevisionLogic.existingMoney2(
                initialDetail.amounts.depositDueAmount
            ) ?? initialDetail.amounts.depositDueAmount
        )
    }

    private var blockingPayments: [PurchaseOrderPayment] {
        PurchaseOrderAmountRevisionLogic.blockingPayments(detail)
    }

    private var depositLocked: Bool {
        PurchaseOrderAmountRevisionLogic.isDepositLocked(detail)
    }

    private var isShipped: Bool {
        detail.fulfillmentStatus == .shipped || detail.fulfillmentStatus == .signed
    }

    private var previewState: (preview: PurchaseOrderAmountRevisionPreview?, error: String?) {
        do {
            let value = try PurchaseOrderAmountRevisionLogic.preview(
                detail: detail,
                linePrices: linePrices.mapValues { Optional($0) },
                deposit: deposit
            )
            return (value, nil)
        }
        catch let error as PurchaseOrderValidationError {
            return (nil, error.message)
        }
        catch {
            return (nil, "采购金额信息无效，请检查后重试")
        }
    }

    private var preview: PurchaseOrderAmountRevisionPreview? {
        previewState.preview
    }

    private var previewError: String? {
        previewState.error
    }

    private var isInputsDisabled: Bool {
        isSubmitting || !blockingPayments.isEmpty || isLockedAfterFailure
    }

    private var isLineOnlyChange: Bool {
        guard let preview, preview.changed else { return false }
        let currentTotal = PurchaseOrderAmountRevisionLogic.existingMoney2(detail.amounts.purchaseTotalAmount)
        let currentDeposit = PurchaseOrderAmountRevisionLogic.existingMoney2(detail.amounts.depositDueAmount)
        return preview.purchaseTotalAmount == currentTotal && preview.depositDueAmount == currentDeposit
    }

    private var canSubmit: Bool {
        guard !isLoading, !isSubmitting, !isLockedAfterFailure, blockingPayments.isEmpty else {
            return false
        }
        guard let preview, preview.changed, previewError == nil else { return false }
        return PurchaseOrderAmountRevisionLogic.validateReason(reason) == nil
    }

    private var submitHintText: String? {
        guard !isLoading, !isLockedAfterFailure, loadErrorMessage == nil else { return nil }
        if !blockingPayments.isEmpty {
            return "请先作废已支付的尾款或其他付款"
        }
        if let previewError {
            return previewError
        }
        if let preview, !preview.changed {
            return "金额没有变化，无需提交"
        }
        if let reasonError = PurchaseOrderAmountRevisionLogic.validateReason(reason),
           !PurchaseOrderAmountRevisionLogic.normalizeReason(reason).isEmpty
        {
            return reasonError
        }
        if PurchaseOrderAmountRevisionLogic.normalizeReason(reason).isEmpty {
            return "填写修订原因后可提交"
        }
        return nil
    }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "修改金额",
            subtitle: "\(detail.orderNo) · \(detail.supplier.label)",
            isCloseDisabled: isSubmitting,
            maxContentHeight: 640,
            maxSheetHeight: 850
        ) {
            if !isSubmitting { dismiss() }
        } content: {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                if let errorMessage {
                    QsErrorBanner(errorMessage)
                }
                if isLoading {
                    QsLoadingView("正在加载采购订单详情…")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, AppSpacing.xl)
                }
                else if let loadErrorMessage {
                    QsErrorBanner(loadErrorMessage, onRetry: {
                        Task { await loadDetail(resetForm: true) }
                    })
                }
                else {
                    content
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
            .padding(.bottom, AppSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
        } footer: {
            QsSheetFooter {
                QsSecondaryButton(isLockedAfterFailure ? "关闭" : "取消", isDisabled: isSubmitting) {
                    dismiss()
                }
            } trailing: {
                QsPrimaryButton(
                    "确认修改",
                    isLoading: isSubmitting,
                    isDisabled: !canSubmit
                ) {
                    Task { await submit() }
                }
            }
        }
        .task {
            await loadDetail(resetForm: true)
        }
    }

    @ViewBuilder
    private var content: some View {
        if !blockingPayments.isEmpty {
            SalesOrderFormNotice(
                style: .danger,
                message: "该采购单有 \(blockingPayments.count) 笔非定金有效付款，请先由财务在「采购付款」中作废后再修改金额。"
            )
        }
        if depositLocked {
            SalesOrderFormNotice(
                style: .info,
                message: "已付定金 \(PurchaseOrderAmountRevisionLogic.paidDepositAmount(detail)) CNY 已锁定；尾款将按新采购总价自动调整。"
            )
        }
        if isShipped {
            SalesOrderFormNotice(
                style: .warning,
                message: "修改金额只更新当前订单与应付，不回写货件、归档采购单图片和历史对账单。"
            )
        }

        SalesOrderFormSection(
            title: "采购产品单价",
            subtitle: "数量保持不变；行小计与采购总价按新单价实时计算。"
        ) {
            ForEach(detail.lines.sorted { $0.lineNumber < $1.lineNumber }) { line in
                SalesOrderPhase4Tile {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .top, spacing: AppSpacing.sm) {
                            PurchaseOrderMicroTag(title: "第\(line.lineNumber)行", style: .neutral)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(line.productName.isEmpty ? "临时产品" : line.productName)
                                    .font(AppTypography.secondary.weight(.medium))
                                    .foregroundStyle(AppColor.ink)
                                    .fixedSize(horizontal: false, vertical: true)
                                if let productNo = trimmed(line.productNo) {
                                    Text("产品编号 \(productNo) · 数量 \(line.quantity)")
                                        .font(AppTypography.caption.monospacedDigit())
                                        .foregroundStyle(AppColor.titanium)
                                }
                                else {
                                    Text("数量 \(line.quantity)")
                                        .font(AppTypography.caption)
                                        .foregroundStyle(AppColor.titanium)
                                }
                            }
                            Spacer(minLength: 0)
                        }

                        Text("当前单价 \(detail.currencyCode) \(PurchaseOrdersFormatting.formatReferenceAmount(line.actualPurchaseUnitPriceAmount))")
                            .font(AppTypography.caption.monospacedDigit())
                            .foregroundStyle(AppColor.titanium)

                        SalesOrderCompactInput(
                            label: "新单价（\(detail.currencyCode)）",
                            text: priceBinding(for: line.id),
                            placeholder: "0.00",
                            keyboardType: .decimalPad,
                            isDisabled: isInputsDisabled
                        )

                        HStack {
                            Text("行小计")
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.titanium)
                            Spacer(minLength: 0)
                            Text("\(detail.currencyCode) \(preview?.lineTotals[line.id] ?? "—")")
                                .font(AppTypography.caption.weight(.semibold).monospacedDigit())
                                .foregroundStyle(AppColor.ink)
                        }
                    }
                }
            }
        }

        SalesOrderFormSection(
            title: "采购金额",
            subtitle: "尾款 = 采购总价 − 定金；定金不能超过采购总价。"
        ) {
            QsContentCard(padding: AppSpacing.cardPaddingCompact, cornerRadius: Self.cardCornerRadius) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .top, spacing: AppSpacing.sm) {
                        amountMetric(
                            title: "采购总价",
                            value: preview?.purchaseTotalAmount ?? "—",
                            emphasized: true
                        )
                        amountMetric(
                            title: "尾款",
                            value: preview?.balanceDueAmount ?? "—",
                            emphasized: false
                        )
                    }
                    if depositLocked {
                        amountMetric(
                            title: "定金（已锁定）",
                            value: preview?.depositDueAmount ?? "—",
                            emphasized: false
                        )
                    }
                    else {
                        SalesOrderCompactInput(
                            label: "定金（\(detail.currencyCode)）",
                            text: depositBinding,
                            placeholder: "0.00",
                            keyboardType: .decimalPad,
                            isDisabled: isInputsDisabled
                        )
                    }
                }
            }

            if let previewError {
                SalesOrderFormNotice(style: .danger, message: previewError)
            }
            else if isLineOnlyChange {
                SalesOrderFormNotice(
                    style: .info,
                    message: "订单总额、定金和尾款都未变化，将只记录行单价变更历史。"
                )
            }
        }

        SalesOrderFormSection(title: "修订原因（必填）") {
            SalesOrderActionFieldHeader(
                title: "修订原因",
                count: reason.unicodeScalars.count,
                maxLength: PurchaseOrderAmountRevisionLogic.maxReasonLength,
                isRequired: true
            )
            SalesOrderActionTextArea(
                placeholder: "请填写明确、可审计的金额修订原因",
                text: $reason,
                maxLength: PurchaseOrderAmountRevisionLogic.maxReasonLength,
                minHeight: 80,
                isDisabled: isInputsDisabled
            )
        }

        Text("保存后订单与应付同步更新；提交结果不明确时请重新加载详情核对。")
            .font(AppTypography.captionSmall)
            .foregroundStyle(AppColor.titanium2Text)

        if let submitHintText {
            Text(submitHintText)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
        }
    }

    // MARK: - 输入与加载

    private var depositBinding: Binding<String> {
        Binding(
            get: { deposit },
            set: {
                deposit = $0
                errorMessage = nil
            }
        )
    }

    private func priceBinding(for lineID: String) -> Binding<String> {
        Binding(
            get: { linePrices[lineID] ?? "" },
            set: {
                linePrices[lineID] = $0
                errorMessage = nil
            }
        )
    }

    private func amountMetric(
        title: String,
        value: String,
        emphasized: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
            Text("\(detail.currencyCode) \(value)")
                .font(
                    (emphasized ? AppTypography.sectionTitle.weight(.bold) : AppTypography.secondary.weight(.semibold))
                        .monospacedDigit()
                )
                .foregroundStyle(AppColor.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title) \(detail.currencyCode) \(value)")
    }

    private func trimmed(_ value: String?) -> String? {
        let text = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return text.isEmpty ? nil : text
    }

    private func resetForm(from detail: PurchaseOrderDetail) {
        var prices: [String: String] = [:]
        for line in detail.lines {
            prices[line.id] = PurchaseOrderAmountRevisionLogic.existingMoney2(
                line.actualPurchaseUnitPriceAmount
            ) ?? line.actualPurchaseUnitPriceAmount
        }
        linePrices = prices
        deposit = PurchaseOrderAmountRevisionLogic.existingMoney2(
            detail.amounts.depositDueAmount
        ) ?? detail.amounts.depositDueAmount
        reason = ""
        errorMessage = nil
        isLockedAfterFailure = false
    }

    private func loadDetail(resetForm: Bool) async {
        guard let loader else {
            isLoading = false
            if resetForm {
                self.resetForm(from: detail)
            }
            return
        }
        isLoading = true
        loadErrorMessage = nil
        do {
            let loaded = try await loader.detail(id: initialDetail.id)
            detail = loaded
            isLoading = false
            if resetForm {
                self.resetForm(from: loaded)
            }
        }
        catch is CancellationError {
            isLoading = false
        }
        catch {
            isLoading = false
            if (error as? PurchaseOrderError)?.isUnauthorized == true {
                onUnauthorized()
                return
            }
            loadErrorMessage = (error as? PurchaseOrderError)?.userMessage ?? "采购订单加载失败"
        }
    }

    private func submit() async {
        guard !isSubmitting, canSubmit, let service else { return }
        let submission: PurchaseOrderAmountRevisionSubmission
        do {
            submission = try PurchaseOrderAmountRevisionLogic.buildSubmission(
                detail: detail,
                linePrices: linePrices.mapValues { Optional($0) },
                deposit: deposit,
                reason: reason
            )
        }
        catch let validation as PurchaseOrderValidationError {
            errorMessage = validation.message
            return
        }
        catch {
            errorMessage = "采购金额信息无效，请检查后重试"
            return
        }
        errorMessage = nil
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            let updated = try await service.reviseAmount(orderID: detail.id, submission: submission)
            onUpdated(updated, "采购金额已修订")
            dismiss()
        }
        catch is CancellationError {
            return
        }
        catch let validation as PurchaseOrderValidationError {
            errorMessage = validation.message
        }
        catch {
            if let purchaseError = error as? PurchaseOrderError {
                if purchaseError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                if purchaseError.isConflict {
                    errorMessage = "\(purchaseError.userMessage)（已重新加载采购订单，请关闭后重新打开修改）"
                    isLockedAfterFailure = true
                    await onRefreshRequested()
                    return
                }
                if purchaseError.isOutcomeUnknown {
                    errorMessage = "修改结果未知，请关闭后刷新采购订单详情核对，不要重复提交。"
                    isLockedAfterFailure = true
                    await onRefreshRequested()
                    return
                }
                errorMessage = purchaseError.userMessage
            }
            else {
                errorMessage = "金额修订失败，请重试"
            }
        }
    }
}
