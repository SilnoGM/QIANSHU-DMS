import DesignSystem
import SalesOrders
import SwiftUI

/// 误建采购纠正 Sheet：展示退回待采购将撤销的采购、付款、包装费与装柜影响。
///
/// 只有上下文 `canApply` 为 true 时才允许输入订单编号确认；提交时冻结幂等键，
/// 结果未知时禁止原表单直接重试，先刷新详情核对。
struct SalesOrderPurchaseCorrectionSheet: View {
    let detail: SalesOrderDetail
    let service: (any SalesOrdersPhase4Serving)?
    let onUnauthorized: @MainActor () -> Void
    let onCompleted: (String) -> Void
    let onRefreshRequested: @MainActor () async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var context: SalesOrderCorrectionContext?
    @State private var isLoading = true
    @State private var loadErrorMessage: String?
    @State private var confirmOrderNo = ""
    @State private var confirmError: String?
    @State private var reason = ""
    @State private var reasonError: String?
    @State private var errorMessage: String?
    @State private var idempotencyKey: String?
    @State private var isSubmitting = false
    @State private var isOutcomeUnknown = false

    private var isLocked: Bool { isSubmitting || isOutcomeUnknown }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "退回待采购",
            subtitle: "\(detail.orderNo) · \(detail.customer.name)",
            isCloseDisabled: isSubmitting,
            maxContentHeight: 640,
            maxSheetHeight: 820
        ) {
            if !isSubmitting { dismiss() }
        } content: {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                if let errorMessage {
                    QsErrorBanner(errorMessage)
                }
                if isLoading {
                    QsLoadingView("正在加载纠正影响范围…")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, AppSpacing.xl)
                }
                else if let loadErrorMessage {
                    QsErrorBanner(loadErrorMessage, onRetry: {
                        Task { await loadContext() }
                    })
                }
                else if let context {
                    contextContent(context)
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
            .padding(.bottom, AppSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onChange(of: reason) { _, _ in
                reasonError = nil
                errorMessage = nil
            }
            .onChange(of: confirmOrderNo) { _, _ in
                confirmError = nil
                errorMessage = nil
            }
        } footer: {
            QsSheetFooter {
                QsSecondaryButton(isOutcomeUnknown ? "关闭" : "返回", isDisabled: isSubmitting) {
                    dismiss()
                }
            } trailing: {
                QsDestructiveButton(
                    "确认退回待采购",
                    isLoading: isSubmitting,
                    isDisabled: isSubmitting || isLoading || isOutcomeUnknown || context?.canApply != true
                ) {
                    Task { await submit() }
                }
            }
        }
        .task {
            await loadContext()
        }
    }

    @ViewBuilder
    private func contextContent(_ context: SalesOrderCorrectionContext) -> some View {
        SalesOrderFormNotice(
            style: .danger,
            message: "纠正将作废本单全部关联采购单与采购付款，并解除签收单、包装费与装柜占用；该操作不可撤销。"
        )

        if !context.blockers.isEmpty {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                ForEach(context.blockers) { blocker in
                    SalesOrderFormNotice(style: .warning, message: blocker.message)
                }
            }
        }
        else if !context.canApply {
            SalesOrderFormNotice(style: .warning, message: "当前订单不满足退回待采购条件")
        }

        SalesOrderFormSection(title: "订单快照") {
            SalesOrderInfoRow(title: "订单编号", value: context.salesOrderNo)
            SalesOrderInfoRow(title: "订单状态", value: context.orderStatus, monospaced: false)
            SalesOrderInfoRow(title: "履约状态", value: context.fulfillmentStatus, monospaced: false)
            SalesOrderInfoRow(title: "版本", value: "\(context.version)")
            SalesOrderInfoRow(title: "是否已签收", value: context.signed ? "是" : "否", monospaced: false)
            SalesOrderInfoRow(title: "签收单", value: "\(context.deliveryReceipts.count) 份", monospaced: false)
            SalesOrderInfoRow(title: "销售收款记录", value: "\(context.salesPaymentCount) 笔", monospaced: false)
            SalesOrderInfoRow(
                title: "销售已收金额",
                value: "CNY \(SalesOrdersFormatting.formatAmount(context.salesPaidAmount))"
            )
            SalesOrderInfoRow(title: "结算记录", value: "\(context.settlementCount) 条", monospaced: false)
        }

        SalesOrderFormSection(
            title: "关联采购单（\(context.purchaseOrders.count)）",
            subtitle: "提交时将校验每张采购单版本并全部取消"
        ) {
            if context.purchaseOrders.isEmpty {
                Text("暂无关联采购单")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
            }
            ForEach(context.purchaseOrders) { po in
                SalesOrderPhase4Tile {
                    HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                        Text(po.orderNo)
                            .font(AppTypography.secondary.weight(.semibold).monospacedDigit())
                            .foregroundStyle(AppColor.ink)
                        Spacer(minLength: 0)
                        Text("v\(po.version)")
                            .font(AppTypography.caption.monospacedDigit())
                            .foregroundStyle(AppColor.titanium)
                    }
                    Text("\(po.orderStatus) · \(po.fulfillmentStatus) · \(po.paymentStatus)")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }

        SalesOrderFormSection(
            title: "采购付款与包装费",
            subtitle: "采购付款合计 CNY \(SalesOrdersFormatting.formatAmount(context.totalPaymentAmount))"
        ) {
            if context.payments.isEmpty && context.packagingCosts.isEmpty {
                Text("无采购付款与包装费")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
            }
            ForEach(context.payments) { payment in
                SalesOrderPhase4Tile {
                    HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                        Text("\(payment.purchaseOrderNo) · \(payment.paymentType)")
                            .font(AppTypography.secondary.weight(.medium))
                            .foregroundStyle(AppColor.ink)
                        Spacer(minLength: 0)
                        Text("CNY \(SalesOrdersFormatting.formatAmount(payment.amount))")
                            .font(AppTypography.secondary.weight(.medium).monospacedDigit())
                            .foregroundStyle(AppColor.ink)
                    }
                    Text("付款时间 \(SalesOrdersFormatting.formatDateTime(payment.paidAt))")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                }
            }
            ForEach(context.packagingCosts) { cost in
                SalesOrderPhase4Tile {
                    HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                        Text("包装费 · \(cost.shipmentNo)")
                            .font(AppTypography.secondary.weight(.medium).monospacedDigit())
                            .foregroundStyle(AppColor.ink)
                        Spacer(minLength: 0)
                        Text("CNY \(SalesOrdersFormatting.formatAmount(cost.amount))")
                            .font(AppTypography.secondary.weight(.medium).monospacedDigit())
                            .foregroundStyle(AppColor.ink)
                    }
                    Text(cost.status)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                }
            }
        }

        if !context.containerItems.isEmpty || !context.preservedReconciliations.isEmpty {
            SalesOrderFormSection(title: "装柜与对账影响") {
                ForEach(context.containerItems) { item in
                    SalesOrderPhase4Tile {
                        Text("装柜批次 \(item.containerBatchNo)\(item.shipmentNo.map { " · 货件 \($0)" } ?? "")")
                            .font(AppTypography.secondary.weight(.medium))
                            .foregroundStyle(AppColor.ink)
                        Text("\(item.action == "DELETE" ? "删除明细" : "解除装柜关联") · \(item.hasChanges ? "有变更" : "无变更")")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                    }
                }
                ForEach(context.preservedReconciliations) { reconciliation in
                    SalesOrderPhase4Tile {
                        Text("保留对账批次 \(reconciliation.batchNo)")
                            .font(AppTypography.secondary.weight(.medium))
                            .foregroundStyle(AppColor.ink)
                        if let completedAt = reconciliation.completedAt {
                            Text("完成时间 \(SalesOrdersFormatting.formatDateTime(completedAt))")
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.titanium)
                        }
                    }
                }
            }
        }

        if context.canApply {
            SalesOrderFormSection(title: "确认信息") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("请输入订单编号 \(context.salesOrderNo) 以确认退回")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .fixedSize(horizontal: false, vertical: true)
                    SalesOrderCompactInput(
                        label: "确认订单编号",
                        text: $confirmOrderNo,
                        placeholder: context.salesOrderNo,
                        errorMessage: confirmError,
                        isDisabled: isLocked
                    )
                }
                SalesOrderActionFieldHeader(
                    title: "纠正原因",
                    count: reason.unicodeScalars.count,
                    maxLength: SalesOrderPhase4Logic.reasonMaxLength,
                    isRequired: true
                )
                SalesOrderActionTextArea(
                    placeholder: "请填写退回待采购原因（最多 500 字）",
                    text: $reason,
                    maxLength: SalesOrderPhase4Logic.reasonMaxLength,
                    minHeight: 96,
                    isDisabled: isLocked
                )
                if let reasonError {
                    QsInlineError(reasonError)
                }
            }
        }
    }

    private func loadContext() async {
        guard let service else {
            isLoading = false
            loadErrorMessage = SalesOrderError.notConfigured.userMessage
            return
        }
        if context == nil { isLoading = true }
        loadErrorMessage = nil
        do {
            context = try await service.correctionContext(orderID: detail.id)
            isLoading = false
        }
        catch is CancellationError {
            return
        }
        catch {
            isLoading = false
            if SalesOrderPhase4ErrorMapper.isUnauthorized(error) {
                onUnauthorized()
                return
            }
            loadErrorMessage = SalesOrderPhase4ErrorMapper.message(for: error, fallback: "纠正影响范围加载失败，请重试")
        }
    }

    private func submit() async {
        guard !isSubmitting, !isOutcomeUnknown else { return }
        guard let service, let context else {
            errorMessage = SalesOrderError.notConfigured.userMessage
            return
        }
        guard SalesOrderPhase4Logic.normalizedReason(reason) != nil else {
            reasonError = "请填写纠正原因（1–500 字）"
            return
        }
        guard SalesOrderPhase4Logic.normalizeText(confirmOrderNo) == context.salesOrderNo else {
            confirmError = "确认订单编号不匹配，请精确输入 \(context.salesOrderNo)"
            return
        }
        reasonError = nil
        confirmError = nil
        errorMessage = nil
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            let submission = try SalesOrderPhase4Logic.makePurchaseCorrectionSubmission(
                context: context,
                confirmOrderNo: confirmOrderNo,
                reason: reason
            )
            let key = idempotencyKey ?? SalesOrderActionLogic.newIdempotencyKey()
            idempotencyKey = key
            let result = try await service.applyPurchaseCorrection(
                idempotencyKey: key,
                submission: submission
            )
            onCompleted(result.successMessage)
            dismiss()
        }
        catch is CancellationError {
            return
        }
        catch {
            if SalesOrderPhase4ErrorMapper.isUnauthorized(error) {
                onUnauthorized()
                return
            }
            if SalesOrderPhase4ErrorMapper.isOutcomeUnknown(error) {
                isOutcomeUnknown = true
                errorMessage = "纠正结果未知，请关闭后刷新订单确认状态，不要重复提交。"
                await onRefreshRequested()
            }
            else {
                // 明确失败说明未执行纠正；释放幂等键，允许刷新上下文后以新快照重新确认。
                idempotencyKey = nil
                errorMessage = SalesOrderPhase4ErrorMapper.message(for: error, fallback: "退回待采购失败，请稍后重试")
                if SalesOrderPhase4ErrorMapper.isConflict(error) {
                    await loadContext()
                }
            }
        }
    }
}
