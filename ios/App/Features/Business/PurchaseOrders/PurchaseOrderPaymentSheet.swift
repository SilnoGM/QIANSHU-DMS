import DesignSystem
import PurchaseOrders
import SwiftUI
import UIKit

/// 待办采购付款抽屉：读取最新订单与应付明细，显式选择定金/尾款后复制 Web 同款文案与链接。
///
/// 只写系统剪贴板并返回列表提示，不发起付款请求、不打开财务工作台。
struct PurchaseOrderPaymentSheet: View {
    let onCopied: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var model: PurchaseOrderPaymentModel

    init(
        orderID: String,
        detailService: (any PurchaseOrdersServing)?,
        paymentService: (any PurchaseOrderPaymentsServing)?,
        webBaseURL: URL?,
        onUnauthorized: @escaping @MainActor () -> Void,
        onRefreshRequested: @escaping @MainActor () async -> Void,
        onCopied: @escaping (String) -> Void
    ) {
        self.onCopied = onCopied
        _model = State(initialValue: PurchaseOrderPaymentModel(
            orderID: orderID,
            detailService: detailService,
            paymentService: paymentService,
            webBaseURL: webBaseURL,
            onUnauthorized: onUnauthorized,
            onRefreshRequested: onRefreshRequested
        ))
    }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "复制采购付款信息",
            subtitle: "选择本次付款款项，复制金额和对应的付款链接。",
            maxContentHeight: 520,
            maxSheetHeight: 760
        ) {
            dismiss()
        } content: {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                if let errorMessage = model.errorMessage {
                    QsErrorBanner(errorMessage, onRetry: {
                        Task { await model.load() }
                    })
                }

                if model.isLoading {
                    QsLoadingView("正在读取付款信息…")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, AppSpacing.xl)
                }
                else if let detail = model.detail, model.payableOrder != nil {
                    infoCard(detail)
                    selectionSection
                    if !model.isWebBaseURLValid {
                        SalesOrderFormNotice(
                            style: .danger,
                            message: "当前环境未配置 Web 地址，无法生成付款链接"
                        )
                    }
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
            .padding(.bottom, AppSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
        } footer: {
            QsSheetFooter {
                QsSecondaryButton("取消") {
                    dismiss()
                }
            } trailing: {
                QsPrimaryButton(
                    "复制付款信息",
                    systemImage: "doc.on.doc",
                    isDisabled: !model.canCopy
                ) {
                    copyAndClose()
                }
            }
        }
        .task {
            await model.load()
        }
    }

    // MARK: - 客户与订单信息

    private func infoCard(_ detail: PurchaseOrderDetail) -> some View {
        QsContentCard(padding: 12, cornerRadius: 14) {
            VStack(alignment: .leading, spacing: 8) {
                infoRow("客户", PurchaseOrderPaymentLogic.customerDisplay(detail))
                infoRow("采购订单", detail.orderNo, monospaced: true)
            }
        }
    }

    private func infoRow(_ label: String, _ value: String, monospaced: Bool = false) -> some View {
        HStack(alignment: .top, spacing: AppSpacing.sm) {
            Text(label)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .frame(width: 64, alignment: .leading)
            Text(value)
                .font(monospaced ? AppTypography.caption.monospacedDigit() : AppTypography.caption.weight(.medium))
                .foregroundStyle(AppColor.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - 款项选择

    private var selectionSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text("选择付款款项")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(AppColor.titanium)

            HStack(alignment: .top, spacing: AppSpacing.sm) {
                ForEach(model.orderedItems) { payable in
                    payableCard(payable)
                }
            }

            Text(model.selectionHint)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func payableCard(_ payable: PurchaseOrderPayable) -> some View {
        let selectable = PurchaseOrderPaymentLogic.canPay(payable)
        let isSelected = model.selectedPayableID == payable.id
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let amount = selectable ? payable.remainingAmount : payable.dueAmount
        return Button {
            model.select(payable)
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: AppSpacing.xs) {
                    Text(payable.paymentType.title)
                        .font(AppTypography.secondary.weight(.semibold))
                        .foregroundStyle(AppColor.ink)
                    Spacer(minLength: 0)
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(isSelected ? AppColor.brand : AppColor.titanium2Text)
                        .accessibilityHidden(true)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(selectable ? "待付金额" : "应付金额")
                        .font(AppTypography.captionSmall)
                        .foregroundStyle(AppColor.titanium2Text)
                    Text("CNY \(PurchaseOrdersFormatting.formatAmount(amount))")
                        .font(AppTypography.secondary.weight(.semibold).monospacedDigit())
                        .foregroundStyle(AppColor.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                }

                Text(payable.status.title)
                    .font(AppTypography.caption.weight(.medium))
                    .foregroundStyle(statusColor(payable.status))
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected ? AppColor.brandWash : AppColor.surface, in: shape)
            .overlay {
                shape.strokeBorder(
                    isSelected ? AppColor.brand : AppColor.hair,
                    lineWidth: isSelected ? 1.5 : 0.75
                )
            }
            .opacity(selectable ? 1 : 0.55)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .disabled(!selectable || model.isLoading)
        .accessibilityLabel("\(payable.paymentType.title)，\(payable.status.title)，CNY \(PurchaseOrdersFormatting.formatAmount(amount))")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func statusColor(_ status: PurchaseOrderPayableStatus) -> Color {
        switch status {
        case .pendingPayment: AppColor.warning
        case .paid: AppColor.brand
        case .noPayment, .cancelled: AppColor.titanium
        }
    }

    // MARK: - 复制

    private func copyAndClose() {
        do {
            let text = try model.makeCopyText()
            UIPasteboard.general.string = text
            UIAccessibility.post(notification: .announcement, argument: "复制成功")
            onCopied("复制成功")
            dismiss()
        }
        catch let validation as PurchaseOrderValidationError {
            model.reportError(validation.message)
        }
        catch {
            model.reportError("复制失败，请重试")
        }
    }
}
