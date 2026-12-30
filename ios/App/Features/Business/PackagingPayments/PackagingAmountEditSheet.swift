import DesignSystem
import PurchaseShipments
import SwiftUI

/// 木架付款列表「修改提报金额」抽屉：仅待付款可改；失败/结果未知时锁定为重新加载。
struct PackagingAmountEditSheet: View {
    let model: PackagingPaymentsListModel

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "修改提报金额",
            subtitle: "仅待付款可修改；保存后财务需要按新金额付款。",
            isCloseDisabled: model.isSavingAmount,
            maxContentHeight: 460,
            maxSheetHeight: 660
        ) {
            if !model.isSavingAmount {
                model.closeAmountEdit()
                dismiss()
            }
        } content: {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                if let record = model.amountEditTarget {
                    summaryCard(record)
                    SalesOrderFormSection(title: "修改金额") {
                        SalesOrderCompactInput(
                            label: "新金额（CNY）",
                            text: Binding(
                                get: { model.amountInput },
                                set: { model.updateAmountInput($0) }
                            ),
                            placeholder: "0.00",
                            keyboardType: .decimalPad,
                            errorMessage: model.amountInputError,
                            isDisabled: model.isSavingAmount || model.amountNeedsReload
                        )
                        if let reloadError = model.amountReloadErrorMessage {
                            SalesOrderFormNotice(style: .danger, message: "重新加载失败：\(reloadError)")
                        }
                    }
                    if model.amountNeedsReload {
                        SalesOrderFormNotice(
                            style: .danger,
                            message: "\(model.amountSaveError ?? "保存结果未确认")\n\(PackagingPaymentLogic.reloadBeforeEditMessage)"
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
                QsSecondaryButton("取消", isDisabled: model.isSavingAmount) {
                    model.closeAmountEdit()
                    dismiss()
                }
            } trailing: {
                if model.amountNeedsReload {
                    QsSecondaryButton(
                        "重新加载",
                        systemImage: "arrow.clockwise",
                        isLoading: model.isReloadingAmount,
                        isDisabled: model.isSavingAmount || model.isReloadingAmount
                    ) {
                        Task { await model.reloadAfterAmountFailure() }
                    }
                }
                else {
                    QsPrimaryButton(
                        "保存金额",
                        isLoading: model.isSavingAmount,
                        isDisabled: !model.canSaveAmount
                    ) {
                        Task { await model.saveAmount() }
                    }
                }
            }
        }
    }

    private func summaryCard(_ record: PackagingPaymentRecord) -> some View {
        QsContentCard(padding: AppSpacing.md, cornerRadius: 16) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                summaryField(title: "货件编号", value: valueText(record.shipmentNo))
                summaryField(title: "货件唛头", value: valueText(record.shippingMarkText))
                summaryField(title: "包装信息", value: record.packagingTypeName)
                VStack(alignment: .leading, spacing: 3) {
                    Text("原提报金额")
                        .font(AppTypography.captionSmall)
                        .foregroundStyle(AppColor.titanium2Text)
                    Text("\(record.currencyCode) \(PackagingCostLogic.formatAmount(record.amount))")
                        .font(AppTypography.secondary.weight(.semibold).monospacedDigit())
                        .foregroundStyle(AppColor.ink)
                }
            }
        }
    }

    private func summaryField(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
            Text(value)
                .font(AppTypography.secondary.weight(.medium))
                .foregroundStyle(AppColor.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func valueText(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "—" : trimmed
    }
}
