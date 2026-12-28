import DesignSystem
import PhotosUI
import SalesOrders
import SwiftUI

/// 表外收款申请 Sheet：收款类型、金额、时间、方式（字典）、备注与必传凭证图片。
struct SalesOrderReceiptRequestSheet: View {
    let detail: SalesOrderDetail
    let service: (any SalesOrdersServing)?
    let onUnauthorized: @MainActor () -> Void
    let onSubmitted: (SalesReceiptRequest) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var model: SalesOrderReceiptRequestFormModel

    init(
        detail: SalesOrderDetail,
        availableAmount: String?,
        service: (any SalesOrdersServing)?,
        onUnauthorized: @escaping @MainActor () -> Void,
        onSubmitted: @escaping (SalesReceiptRequest) -> Void
    ) {
        self.detail = detail
        self.service = service
        self.onUnauthorized = onUnauthorized
        self.onSubmitted = onSubmitted
        _model = State(initialValue: SalesOrderReceiptRequestFormModel(
            detail: detail,
            availableAmount: availableAmount,
            service: service,
            onUnauthorized: onUnauthorized
        ))
    }

    private var isLocked: Bool {
        model.isLockedForUnknownResult || model.isSubmitting
    }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "表外收款",
            subtitle: "\(detail.orderNo) · \(detail.customer.name)",
            isCloseDisabled: model.isSubmitting,
            maxContentHeight: 560,
            maxSheetHeight: 800
        ) {
            if !model.isSubmitting {
                dismiss()
            }
        } content: {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                if let errorMessage = model.errorMessage {
                    QsErrorBanner(errorMessage)
                }

                if model.isLockedForUnknownResult {
                    Text("上次提交结果未知，已保留原提交内容与幂等标识；请点击「重试原提交」完成确认。")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.warning)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(AppSpacing.md)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            AppColor.warningWash,
                            in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                        )
                }

                SalesOrderActionOrderSummary(detail: detail, amountTitle: "当前可收", amountRaw: model.availableAmount)

                paymentTypeField
                amountField
                receivedAtField
                paymentMethodField

                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    SalesOrderActionFieldHeader(
                        title: "备注",
                        count: model.remark.unicodeScalars.count,
                        maxLength: SalesOrderActionLogic.remarkMaxLength
                    )
                    SalesOrderActionTextArea(
                        placeholder: "填写收款说明（选填，最多 500 字）",
                        text: $model.remark,
                        maxLength: SalesOrderActionLogic.remarkMaxLength,
                        minHeight: 84,
                        isDisabled: isLocked
                    )
                    .onChange(of: model.remark) { _, _ in
                        model.clearError(.remark)
                    }
                    if let error = model.fieldErrors[.remark] {
                        QsInlineError(error)
                    }
                }

                SalesOrderImageField(
                    title: "收款凭证",
                    image: model.preparedImage,
                    isUploaded: model.uploadedVoucher != nil,
                    isUploading: model.isUploadingVoucher,
                    isDisabled: isLocked,
                    errorMessage: model.fieldErrors[.voucher],
                    onPick: { item in
                        if let data = try? await item.loadTransferable(type: Data.self) {
                            await model.uploadVoucher(data: data)
                        }
                        else if !Task.isCancelled {
                            model.setVoucherError("无法读取所选图片，请重试")
                        }
                    },
                    onRemove: {
                        model.removeVoucher()
                    }
                )
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
            .padding(.bottom, AppSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
            .task {
                await model.loadPaymentMethodsIfNeeded()
            }
        } footer: {
            QsSheetFooter {
                QsSecondaryButton("取消", isDisabled: model.isSubmitting) {
                    dismiss()
                }
            } trailing: {
                QsPrimaryButton(
                    model.submitTitle,
                    isLoading: model.isSubmitting,
                    isDisabled: !model.canSubmit
                ) {
                    Task {
                        if let request = await model.submit() {
                            onSubmitted(request)
                            dismiss()
                        }
                    }
                }
            }
        }
    }

    private var paymentTypeField: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            SalesOrderActionFieldHeader(title: "收款类型", count: nil, maxLength: nil, isRequired: true)
            Menu {
                ForEach(SalesOrderPaymentType.receiptRequestOptions, id: \.rawValue) { type in
                    Button {
                        model.paymentType = type
                        model.clearError(.paymentType)
                    } label: {
                        if model.paymentType == type {
                            Label(type.title, systemImage: "checkmark")
                        }
                        else {
                            Text(type.title)
                        }
                    }
                }
            } label: {
                SalesOrderActionFieldShell(title: model.paymentType?.title ?? "请选择收款类型", isPlaceholder: model.paymentType == nil)
            }
            .disabled(isLocked)
            .accessibilityLabel("收款类型")
            .accessibilityValue(model.paymentType?.title ?? "未选择")
            if let error = model.fieldErrors[.paymentType] {
                QsInlineError(error)
            }
        }
    }

    private var amountField: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            SalesOrderActionFieldHeader(title: "收款金额", count: nil, maxLength: nil, isRequired: true)
            HStack(spacing: AppSpacing.sm) {
                Text(detail.currency.rawValue)
                    .font(AppTypography.secondary.weight(.medium))
                    .foregroundStyle(AppColor.titanium2Text)
                TextField("0.00", text: $model.amount)
                    .font(AppTypography.body.weight(.medium).monospacedDigit())
                    .foregroundStyle(AppColor.ink)
                    .keyboardType(.decimalPad)
                    .disabled(isLocked)
                    .onChange(of: model.amount) { _, _ in
                        model.clearError(.amount)
                    }
            }
            .padding(.horizontal, AppSpacing.md)
            .frame(minHeight: AppControlSize.inputHeight)
            .background(
                AppColor.tile,
                in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                    .strokeBorder(AppColor.hair, lineWidth: 1)
            }
            .opacity(isLocked ? 0.55 : 1)
            if let availableAmount = model.availableAmount {
                Text("当前可收金额 \(detail.currency.rawValue) \(SalesOrdersFormatting.formatAmount(availableAmount))")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium2Text)
            }
            if let error = model.fieldErrors[.amount] {
                QsInlineError(error)
            }
        }
    }

    private var receivedAtField: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            SalesOrderActionFieldHeader(title: "收款时间", count: nil, maxLength: nil, isRequired: true)
            HStack(spacing: AppSpacing.sm) {
                Image(systemName: "calendar")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(AppColor.titanium)
                    .accessibilityHidden(true)
                DatePicker(
                    "收款时间",
                    selection: $model.receivedAt,
                    in: ...Date(),
                    displayedComponents: [.date, .hourAndMinute]
                )
                .labelsHidden()
                .datePickerStyle(.compact)
                .disabled(isLocked)
                .onChange(of: model.receivedAt) { _, _ in
                    model.clearError(.receivedAt)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, AppSpacing.md)
            .frame(minHeight: AppControlSize.inputHeight)
            .background(
                AppColor.tile,
                in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                    .strokeBorder(AppColor.hair, lineWidth: 1)
            }
            .opacity(isLocked ? 0.55 : 1)
            if let error = model.fieldErrors[.receivedAt] {
                QsInlineError(error)
            }
        }
    }

    private var paymentMethodField: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            SalesOrderActionFieldHeader(title: "收款方式", count: nil, maxLength: nil, isRequired: true)

            if model.isLoadingMethods {
                HStack(spacing: AppSpacing.xs) {
                    ProgressView()
                        .controlSize(.small)
                        .tint(AppColor.titanium)
                    Text("正在加载收款方式…")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                }
                .frame(minHeight: AppControlSize.inputHeight)
            }
            else if let methodsError = model.methodsErrorMessage {
                HStack(spacing: AppSpacing.sm) {
                    QsInlineError(methodsError)
                    Spacer(minLength: 0)
                    Button("重试") {
                        Task {
                            await model.loadPaymentMethodsIfNeeded(force: true)
                        }
                    }
                    .font(AppTypography.caption.weight(.medium))
                    .foregroundStyle(AppColor.brand)
                    .frame(minHeight: AppControlSize.minimumTouchTarget)
                    .buttonStyle(.plain)
                }
            }
            else {
                Menu {
                    ForEach(model.enabledPaymentMethods) { option in
                        Button {
                            model.paymentMethod = option.value
                            model.clearError(.paymentMethod)
                        } label: {
                            if model.paymentMethod == option.value {
                                Label(option.label, systemImage: "checkmark")
                            }
                            else {
                                Text(option.label)
                            }
                        }
                    }
                } label: {
                    SalesOrderActionFieldShell(
                        title: model.selectedPaymentMethodLabel ?? "请选择收款方式",
                        isPlaceholder: model.selectedPaymentMethodLabel == nil
                    )
                }
                .disabled(isLocked || model.enabledPaymentMethods.isEmpty)
                .accessibilityLabel("收款方式")
                .accessibilityValue(model.selectedPaymentMethodLabel ?? "未选择")

                if model.enabledPaymentMethods.isEmpty {
                    Text("暂无可用的收款方式，请联系管理员维护 payment.method 字典")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                }
            }

            if let error = model.fieldErrors[.paymentMethod] {
                QsInlineError(error)
            }
        }
    }
}

/// 写操作 Sheet 顶部订单摘要块。
struct SalesOrderActionOrderSummary: View {
    let detail: SalesOrderDetail
    var amountTitle: String = "约定合计"
    var amountRaw: String?

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            summaryRow("订单编号", detail.orderNo, monospaced: true)
            summaryRow("客户", detail.customer.name)
            summaryRow(
                amountTitle,
                "\(detail.currency.rawValue) \(SalesOrdersFormatting.formatAmount(amountRaw ?? detail.amounts.agreedTotalAmount))",
                monospaced: true
            )
        }
        .padding(AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            AppColor.tile,
            in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
        )
    }

    private func summaryRow(_ title: String, _ value: String, monospaced: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.md) {
            Text(title)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
            Spacer(minLength: 0)
            Text(value)
                .font(monospaced ? AppTypography.secondary.weight(.medium).monospacedDigit() : AppTypography.secondary.weight(.medium))
                .foregroundStyle(AppColor.ink)
                .multilineTextAlignment(.trailing)
                .lineLimit(2)
        }
    }
}

/// Menu 选择字段的统一外观。
struct SalesOrderActionFieldShell: View {
    let title: String
    let isPlaceholder: Bool

    var body: some View {
        HStack(spacing: AppSpacing.sm) {
            Text(title)
                .font(AppTypography.body)
                .foregroundStyle(isPlaceholder ? AppColor.titanium2Text : AppColor.ink)
                .lineLimit(1)
            Spacer(minLength: 0)
            Image(systemName: "chevron.down")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(AppColor.titanium)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, AppSpacing.md)
        .frame(maxWidth: .infinity, minHeight: AppControlSize.inputHeight, alignment: .leading)
        .background(
            AppColor.tile,
            in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                .strokeBorder(AppColor.hair, lineWidth: 1)
        }
        .contentShape(Rectangle())
    }
}
