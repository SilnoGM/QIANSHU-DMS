import DesignSystem
import PurchaseOrders
import SwiftUI

/// 批量审核抽屉：最多 20 单顺序生成图片（含预览）并确认审核。
///
/// 底部按状态机提供批量生成/失败重试/重新生成、停止与确认审核；运行期间禁止关闭，
/// 停止后当前订单完成即停；关闭后由父列表清空选择并刷新列表与计数。
struct PurchaseOrderBatchReviewSheet: View {
    let orders: [PurchaseOrderListItem]
    let service: (any PurchaseOrdersReviewServing)?
    let onUnauthorized: @MainActor () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var model: PurchaseOrderBatchReviewModel

    init(
        orders: [PurchaseOrderListItem],
        service: (any PurchaseOrdersReviewServing)?,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.orders = orders
        self.service = service
        self.onUnauthorized = onUnauthorized
        _model = State(initialValue: PurchaseOrderBatchReviewModel(
            orders: orders,
            service: service,
            onUnauthorized: onUnauthorized
        ))
    }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "批量审核采购单",
            subtitle: "已选 \(model.items.count) 单（单次最多 \(PurchaseOrderBatchLogic.limit) 单）",
            isCloseDisabled: model.isCloseDisabled,
            maxContentHeight: 620,
            maxSheetHeight: 860
        ) {
            if !model.isCloseDisabled {
                dismiss()
            }
        } content: {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                SalesOrderFormNotice(
                    style: .warning,
                    message: "生成采购单图片会派发基础唛头；即使未确认审核，唛头也会保留。确认审核后会生成应付并推进销售单，审核后不能回到待审核。"
                )

                if let actionErrorMessage = model.actionErrorMessage {
                    QsErrorBanner(actionErrorMessage)
                }

                summaryRow

                SalesOrderFormSection(title: "审核说明") {
                    SalesOrderActionFieldHeader(
                        title: "审核说明",
                        count: model.reason.unicodeScalars.count,
                        maxLength: PurchaseOrderReviewLogic.maxReasonLength
                    )
                    SalesOrderActionTextArea(
                        placeholder: "将写入每一单的审核历史（最多 500 字）",
                        text: Binding(
                            get: { model.reason },
                            set: { model.reason = $0 }
                        ),
                        maxLength: PurchaseOrderReviewLogic.maxReasonLength,
                        minHeight: 68,
                        isDisabled: model.isBusy
                    )
                }

                if model.items.isEmpty {
                    QsEmptyState(
                        title: "没有可审核的采购订单",
                        message: "请返回列表重新选择待审核采购单",
                        systemImage: "checkmark.seal"
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, AppSpacing.lg)
                }
                else {
                    LazyVStack(spacing: AppSpacing.sm) {
                        ForEach(model.items) { item in
                            batchItemCard(item)
                        }
                    }
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
            .padding(.bottom, AppSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
        } footer: {
            footerContent
        }
        .task {
            await model.initializeIfNeeded()
        }
    }

    // MARK: - 汇总

    private var summaryRow: some View {
        let summary = model.summary
        let actions = model.actions
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                Text("已生成 \(summary.generated)/\(summary.active) · 失败 \(summary.failed) · 已加载 \(summary.loaded)/\(summary.active) · 已审核 \(summary.approved)")
                    .font(AppTypography.caption.monospacedDigit())
                    .foregroundStyle(AppColor.titanium)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            HStack(spacing: AppSpacing.sm) {
                if actions.confirmCount > 0 {
                    Text("待审核合计")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                    Text("CNY \(model.reviewAmountText)")
                        .font(AppTypography.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(AppColor.ink)
                }
                Spacer(minLength: 0)
                if summary.blocked > 0 {
                    Text("有 \(summary.blocked) 单状态已变化，已从可审核范围排除。")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.warning)
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if actions.remainingPreview > 0 {
                Text("还有 \(actions.remainingPreview) 张图片未加载，请确认图片加载完成后再确认。")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
            }
        }
    }

    // MARK: - 单条卡片

    private func batchItemCard(_ item: PurchaseOrderBatchReviewItem) -> some View {
        SalesOrderPhase4Tile {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: AppSpacing.sm) {
                    Text(item.order.orderNo)
                        .font(AppTypography.captionData)
                        .foregroundStyle(AppColor.ink)
                        .lineLimit(1)
                    PurchaseOrderMicroTag(
                        title: item.status.title,
                        style: statusStyle(item.status)
                    )
                    Spacer(minLength: 0)
                    Text("\(item.order.currencyCode) \(PurchaseOrdersFormatting.formatAmount(item.order.purchaseTotalAmount))")
                        .font(AppTypography.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(AppColor.ink)
                        .lineLimit(1)
                }
                HStack(spacing: AppSpacing.xs) {
                    Text(item.order.customerDisplayName)
                        .font(AppTypography.caption.weight(.medium))
                        .foregroundStyle(AppColor.ink)
                        .lineLimit(1)
                    Text("·")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                        .accessibilityHidden(true)
                    Text(item.order.supplier.label)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }

                if let image = item.previewImage {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity)
                        .frame(maxHeight: 150)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(AppColor.hair, lineWidth: 0.75)
                        }
                        .accessibilityLabel("采购订单 \(item.order.orderNo) 的采购单图片")
                }
                else if let previewError = item.previewError {
                    HStack(spacing: AppSpacing.sm) {
                        Text(previewError)
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.destructive)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Button("重新加载图片") {
                            Task { await model.retryPreview(itemID: item.id) }
                        }
                        .font(AppTypography.caption.weight(.semibold))
                        .foregroundStyle(AppColor.brand)
                        .disabled(model.isBusy)
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 4)
                }
                else if item.draft != nil,
                        item.status == .ready || item.status == .reviewing || item.status == .reviewFailed
                {
                    Text("采购单图片加载中…")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                }

                if let note = item.note, !note.isEmpty {
                    Text(note)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let error = item.error {
                    Text(error.message)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.destructive)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func statusStyle(_ status: PurchaseOrderBatchStatus) -> PurchaseOrderTagStyle {
        switch status {
        case .idle, .blocked: .neutral
        case .generating, .reviewing: .info
        case .ready, .approved: .brand
        case .generateFailed, .reviewFailed: .danger
        }
    }

    // MARK: - 底部操作栏

    private var footerContent: some View {
        let summary = model.summary
        let actions = model.actions
        let showPrimary = model.canStop || actions.primary != nil || model.running == .preload
        return QsSheetFooterBar {
            VStack(spacing: AppSpacing.sm) {
                if showPrimary {
                    HStack(spacing: AppSpacing.sm) {
                        if model.canStop {
                            QsSecondaryButton(
                                model.stopRequested ? "停止中…" : "停止",
                                isDisabled: model.stopRequested
                            ) {
                                model.stop()
                            }
                            .frame(maxWidth: .infinity)
                        }
                        if let primaryTitle = primaryButtonTitle(summary: summary, actions: actions) {
                            QsSecondaryButton(
                                primaryTitle,
                                isDisabled: model.isBusy || actions.primary == nil
                            ) {
                                Task { await model.runPrimary() }
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                }

                HStack(spacing: AppSpacing.sm) {
                    QsSecondaryButton("关闭", isDisabled: model.isCloseDisabled) {
                        if !model.isCloseDisabled {
                            dismiss()
                        }
                    }
                    .frame(maxWidth: .infinity)

                    QsPrimaryButton(
                        confirmButtonTitle(summary: summary, actions: actions),
                        isLoading: model.running == .review,
                        isDisabled: !actions.confirmEnabled
                    ) {
                        Task { await model.confirmAll() }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
            .padding(.bottom, AppSpacing.sm)
        }
    }

    private func primaryButtonTitle(
        summary: PurchaseOrderBatchSummary,
        actions: PurchaseOrderBatchActions
    ) -> String? {
        if model.running == .preload {
            return "检查已有图片…"
        }
        if model.running == .generate {
            return "批量生成采购单（\(summary.processed)/\(summary.active)）"
        }
        guard let primary = actions.primary else { return nil }
        switch primary {
        case .generate:
            return "批量生成采购单（\(actions.primaryCompleted)/\(actions.total)）"
        case .retry:
            return "失败重试（\(actions.primaryFailed)/\(actions.total)）"
        case .regenerate:
            return "重新生成（\(actions.total)/\(actions.total)）"
        }
    }

    private func confirmButtonTitle(
        summary: PurchaseOrderBatchSummary,
        actions: PurchaseOrderBatchActions
    ) -> String {
        if model.running == .review {
            return "审核中（\(summary.approved)/\(summary.reviewable)）"
        }
        if summary.reviewFailed > 0 {
            return "审核失败重试（\(summary.reviewFailed)/\(summary.reviewable)）"
        }
        if actions.confirmLabel == .remaining {
            return "确认剩余审核（\(actions.confirmCount)）"
        }
        return "确认全部审核（\(actions.confirmCount)）"
    }
}
