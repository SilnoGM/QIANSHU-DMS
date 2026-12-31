import DesignSystem
import PersonalFinance
import SwiftUI

/// 申请提款抽屉：展示当前余额与金额输入，两个入口共用。
struct ApplyWithdrawalSheet: View {
    let onUnauthorized: @MainActor () -> Void
    let onSubmitted: @MainActor (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var model: ApplyWithdrawalModel

    init(
        service: (any PersonalFinanceServing)?,
        balance: String,
        currency: String,
        onUnauthorized: @escaping @MainActor () -> Void,
        onSubmitted: @escaping @MainActor (String) -> Void
    ) {
        self.onUnauthorized = onUnauthorized
        self.onSubmitted = onSubmitted
        _model = State(initialValue: ApplyWithdrawalModel(
            service: service,
            balance: balance,
            currency: currency,
            onUnauthorized: onUnauthorized
        ))
    }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "申请提款",
            isCloseDisabled: !model.canClose,
            maxContentHeight: 420,
            maxSheetHeight: 620,
            onClose: {
                if model.canClose {
                    dismiss()
                }
            }
        ) {
            content
        } footer: {
            footer
        }
        .onChange(of: model.completionMessage) { _, message in
            guard let message else { return }
            dismiss()
            onSubmitted(message)
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            balancePanel
            if let error = model.errorMessage {
                SalesOrderFormNotice(
                    style: model.isOutcomeUnknown ? .warning : .danger,
                    message: error
                )
            }
            amountField
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.sm)
        .padding(.bottom, AppSpacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var balancePanel: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return VStack(alignment: .leading, spacing: 6) {
            Text("当前余额")
                .font(AppTypography.captionSmall.weight(.medium))
                .foregroundStyle(AppColor.onBrand.opacity(0.82))
            Text(PersonalFinanceLogic.formatCNY(model.balance))
                .font(.system(size: 26, weight: .semibold).monospacedDigit())
                .foregroundStyle(AppColor.onBrand)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .accessibilityLabel("当前余额 \(PersonalFinanceLogic.formatCNY(model.balance))")
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.brand, in: shape)
    }

    private var amountField: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(spacing: 4) {
                Text("提款金额")
                    .font(AppTypography.fieldLabel)
                    .foregroundStyle(AppColor.ink)
                Text("*")
                    .font(AppTypography.fieldLabel)
                    .foregroundStyle(AppColor.destructive)
                    .accessibilityHidden(true)
            }
            HStack(spacing: AppSpacing.xs) {
                Text("CNY")
                    .font(AppTypography.caption.monospacedDigit())
                    .foregroundStyle(AppColor.titanium2Text)
                TextField("请输入提款金额", text: Binding(
                    get: { model.amount },
                    set: { model.setAmount($0) }
                ))
                .font(AppTypography.sectionTitle.monospacedDigit())
                .foregroundStyle(AppColor.ink)
                .keyboardType(.decimalPad)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .disabled(model.isFormLocked)
                .accessibilityLabel("提款金额")
            }
            .padding(.horizontal, AppSpacing.md)
            .frame(maxWidth: .infinity, minHeight: AppControlSize.inputHeight, alignment: .leading)
            .background(
                AppColor.tile,
                in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                    .strokeBorder(
                        model.fieldError != nil ? AppColor.destructive : AppColor.hair,
                        lineWidth: model.fieldError != nil ? 1.5 : 1
                    )
            }
            .opacity(model.isFormLocked ? 0.55 : 1)

            if let fieldError = model.fieldError {
                QsInlineError(fieldError == .required ? "请输入提款金额" : "提款金额必须大于 0，且最多两位小数")
            }
            Text("最多两位小数，金额必须大于 0")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var footer: some View {
        if model.isOutcomeUnknown {
            QsSheetFooterBar {
                HStack(spacing: AppSpacing.sm) {
                    QsPrimaryButton(
                        model.submitButtonTitle,
                        isLoading: model.isSubmitting,
                        isDisabled: model.isSubmitting
                    ) {
                        Task { await model.submit() }
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.md)
                .padding(.bottom, AppSpacing.sm)
            }
        }
        else {
            QsSheetFooter {
                QsSecondaryButton("取消", isDisabled: model.isSubmitting) {
                    dismiss()
                }
            } trailing: {
                QsPrimaryButton(
                    model.submitButtonTitle,
                    isLoading: model.isSubmitting,
                    isDisabled: model.isSubmitting
                ) {
                    Task { await model.submit() }
                }
            }
        }
    }
}
