import DesignSystem
import NetworkAds
import PhotosUI
import SwiftUI

/// 新增广告充值申请抽屉：粘贴识别、账户类型/金额/币种、个人户收款码上传、备注与幂等提交。
struct AdvertisingRechargeCreateSheet: View {
    let onUnauthorized: @MainActor () -> Void
    let onSubmitted: @MainActor (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var model: AdvertisingRechargeCreateModel
    @State private var photoPickerItem: PhotosPickerItem?
    @State private var isPreparingPhoto = false
    @State private var pickerError: String?

    init(
        service: (any NetworkAdsServing)?,
        initialPasteText: String?,
        onUnauthorized: @escaping @MainActor () -> Void,
        onSubmitted: @escaping @MainActor (String) -> Void
    ) {
        self.onUnauthorized = onUnauthorized
        self.onSubmitted = onSubmitted
        _model = State(initialValue: AdvertisingRechargeCreateModel(
            service: service,
            initialPasteText: initialPasteText,
            onUnauthorized: onUnauthorized
        ))
    }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "新增广告充值申请",
            isCloseDisabled: !model.canClose,
            maxContentHeight: 650,
            maxSheetHeight: 880,
            onClose: {
                if model.canClose { dismiss() }
            }
        ) {
            content
        } footer: {
            footer
        }
        .task(id: photoPickerItem) {
            await handlePhotoSelection()
        }
        .onChange(of: model.completionMessage) { _, message in
            guard let message else { return }
            dismiss()
            onSubmitted(message)
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            if let message = model.footerMessage {
                SalesOrderFormNotice(
                    style: model.isOutcomeUnknown ? .warning : .danger,
                    message: message
                )
            }
            pasteSection
            accountTypeSection
            amountSection
            accountFields
            if model.accountType == .personal {
                qrSection
            }
            remarkSection
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.sm)
        .padding(.bottom, AppSpacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 粘贴识别

    private var pasteSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            HStack(alignment: .center, spacing: AppSpacing.xs) {
                Text("粘贴识别（可选）")
                    .font(AppTypography.fieldLabel)
                    .foregroundStyle(AppColor.ink)
                Spacer(minLength: 0)
                Button("识别") {
                    model.applyPastedText()
                }
                .font(AppTypography.caption.weight(.semibold))
                .foregroundStyle(model.pasteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || model.isFormLocked ? AppColor.titanium2Text : AppColor.brand)
                .disabled(model.pasteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || model.isFormLocked)
                if !model.pasteText.isEmpty {
                    Button("清空") {
                        model.clearPastedText()
                    }
                    .font(AppTypography.caption.weight(.medium))
                    .foregroundStyle(AppColor.titanium)
                    .disabled(model.isFormLocked)
                }
            }

            TextField(
                "粘贴广告账户信息，如：YN-QS-02 + 廣告帳號編號：2709967836064258",
                text: Binding(
                    get: { model.pasteText },
                    set: { model.setPasteText($0) }
                ),
                axis: .vertical
            )
            .font(AppTypography.secondary)
            .foregroundStyle(AppColor.ink)
            .lineLimit(2...4)
            .padding(AppSpacing.sm)
            .background(AppColor.tile, in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                    .strokeBorder(AppColor.hair, lineWidth: 1)
            }
            .disabled(model.isFormLocked)
            .opacity(model.isFormLocked ? 0.55 : 1)
            .accessibilityLabel("粘贴识别文本")

            Text(model.pasteMessage)
                .font(AppTypography.caption)
                .foregroundStyle(pasteMessageColor)
                .fixedSize(horizontal: false, vertical: true)

            if model.pasteConflict {
                Text("检测到两个不同编号，名称按首行、编号按标签行填入，请核对")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var pasteMessageColor: Color {
        switch model.pasteStatus {
        case .failed: AppColor.destructive
        case .idle: AppColor.titanium2Text
        default: AppColor.brand
        }
    }

    // MARK: - 表单字段

    private var accountTypeSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            requiredLabel("账户类型")
            QsSegmentedTabs(
                options: AdvertisingAccountType.allCases.map { type in
                    QsSegmentedTabOption(title: type.title, value: type)
                },
                selection: Binding(
                    get: { model.accountType },
                    set: { model.setAccountType($0) }
                ),
                layout: .equalWidth,
                style: .brand
            )
            .opacity(model.isFormLocked ? 0.55 : 1)
            .allowsHitTesting(!model.isFormLocked)
        }
    }

    private var amountSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            requiredLabel("充值金额")
            HStack(spacing: AppSpacing.sm) {
                Menu {
                    ForEach(AdvertisingCurrency.allCases, id: \.rawValue) { currency in
                        Button(currency.title) {
                            model.setCurrency(currency)
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(model.rechargeCurrency.title)
                            .font(AppTypography.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(AppColor.ink)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(AppColor.titanium)
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 36)
                    .background(AppColor.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(AppColor.hair, lineWidth: 0.75)
                    }
                }
                .disabled(model.isFormLocked)
                .accessibilityLabel("充值币种 \(model.rechargeCurrency.title)")

                TextField("请输入充值金额", text: Binding(
                    get: { model.rechargeAmount },
                    set: { model.setAmount($0) }
                ))
                .font(AppTypography.sectionTitle.monospacedDigit())
                .foregroundStyle(AppColor.ink)
                .keyboardType(.decimalPad)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .disabled(model.isFormLocked)
                .accessibilityLabel("充值金额")
            }
            .padding(.horizontal, AppSpacing.sm)
            .frame(maxWidth: .infinity, minHeight: AppControlSize.inputHeight, alignment: .leading)
            .background(AppColor.tile, in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                    .strokeBorder(
                        isAmountInvalid ? AppColor.destructive : (isMissing(.rechargeAmount) ? AppColor.destructive : AppColor.hair),
                        lineWidth: isAmountInvalid || isMissing(.rechargeAmount) ? 1.5 : 1
                    )
            }
            .opacity(model.isFormLocked ? 0.55 : 1)

            if isMissing(.rechargeAmount) {
                QsInlineError("请填写该项")
            }
            else if let amountError = model.amountFormatError {
                QsInlineError(amountError)
            }
            Text(model.rechargeCurrency == .cny ? "默认人民币，可切换美元" : "默认美元，可切换人民币")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
        }
    }

    private var accountFields: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                requiredLabel("广告账户名称")
                TextField("如：YN-QS-02", text: Binding(
                    get: { model.adAccountName },
                    set: { model.setAdAccountName($0) }
                ))
                .font(AppTypography.body)
                .foregroundStyle(AppColor.ink)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .disabled(model.isFormLocked)
                .padding(.horizontal, AppSpacing.md)
                .frame(maxWidth: .infinity, minHeight: AppControlSize.inputHeight, alignment: .leading)
                .background(AppColor.tile, in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous))
                .overlay { inputBorder(isMissing(.adAccountName)) }
                .opacity(model.isFormLocked ? 0.55 : 1)
                if isMissing(.adAccountName) {
                    QsInlineError("请填写该项")
                }
            }
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                requiredLabel("广告账户编号")
                TextField("如：act_1234567890", text: Binding(
                    get: { model.adAccountNo },
                    set: { model.setAdAccountNo($0) }
                ))
                .font(AppTypography.body)
                .foregroundStyle(AppColor.ink)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .disabled(model.isFormLocked)
                .padding(.horizontal, AppSpacing.md)
                .frame(maxWidth: .infinity, minHeight: AppControlSize.inputHeight, alignment: .leading)
                .background(AppColor.tile, in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous))
                .overlay { inputBorder(isMissing(.adAccountNo)) }
                .opacity(model.isFormLocked ? 0.55 : 1)
                if isMissing(.adAccountNo) {
                    QsInlineError("请填写该项")
                }
            }
        }
    }

    private var qrSection: some View {
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous)
        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            requiredLabel("收款二维码")
            Text("财务将按此二维码付款")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.brand)
            if let preview = model.qrPreviewImage {
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    Image(uiImage: preview)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: 170)
                        .clipShape(RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                                .strokeBorder(AppColor.hair, lineWidth: 0.75)
                        }
                    HStack(spacing: AppSpacing.sm) {
                        PhotosPicker(selection: $photoPickerItem, matching: .images, photoLibrary: .shared()) {
                            Label("重新选择", systemImage: "photo")
                                .font(AppTypography.caption.weight(.medium))
                                .foregroundStyle(AppColor.brand)
                        }
                        .disabled(model.isFormLocked || isPreparingPhoto)
                        Button {
                            model.removeQR()
                        } label: {
                            Label("移除", systemImage: "trash")
                                .font(AppTypography.caption.weight(.medium))
                                .foregroundStyle(AppColor.destructive)
                        }
                        .buttonStyle(.plain)
                        .disabled(model.isFormLocked || isPreparingPhoto)
                    }
                }
            }
            else {
                PhotosPicker(selection: $photoPickerItem, matching: .images, photoLibrary: .shared()) {
                    HStack(spacing: AppSpacing.sm) {
                        if model.isUploadingQR || isPreparingPhoto {
                            ProgressView().controlSize(.small).tint(AppColor.titanium)
                        }
                        else {
                            Image(systemName: "photo.badge.plus")
                                .font(.system(size: 15, weight: .semibold))
                        }
                        Text(qrUploadTitle)
                            .font(AppTypography.secondary.weight(.medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .foregroundStyle(AppColor.brand)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(
                        AppColor.surface.opacity(0.6),
                        in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                            .strokeBorder(
                                isMissing(.paymentQr) || model.qrUploadError != nil ? AppColor.destructive : AppColor.brandBorder,
                                style: StrokeStyle(lineWidth: 1, dash: [5, 4])
                            )
                    }
                    .contentShape(Rectangle())
                }
                .disabled(model.isFormLocked || isPreparingPhoto || model.isUploadingQR)
                .accessibilityLabel(qrUploadTitle)
            }
            if isMissing(.paymentQr) {
                QsInlineError("请填写该项")
            }
            if let qrError = model.qrUploadError ?? pickerError {
                QsInlineError(qrError)
            }
            Text("仅支持 jpg、png、webp，单张不超过 10 MiB")
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
        }
        .padding(AppSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.brandWash.opacity(0.5), in: shape)
        .overlay { shape.strokeBorder(AppColor.brandBorder, lineWidth: 0.75) }
    }

    private var qrUploadTitle: String {
        if model.isUploadingQR || isPreparingPhoto { return "上传中…" }
        return "上传图片"
    }

    private var remarkSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text("备注")
                .font(AppTypography.fieldLabel)
                .foregroundStyle(AppColor.ink)
            TextField("选填，最多 500 字", text: Binding(
                get: { model.remark },
                set: { model.setRemark($0) }
            ), axis: .vertical)
            .font(AppTypography.body)
            .foregroundStyle(AppColor.ink)
            .lineLimit(3...6)
            .padding(AppSpacing.sm)
            .background(AppColor.tile, in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                    .strokeBorder(AppColor.hair, lineWidth: 1)
            }
            .disabled(model.isFormLocked)
            .opacity(model.isFormLocked ? 0.55 : 1)
            Text("\(model.remark.count)/\(NetworkAdsFormLogic.remarkMaxLength)")
                .font(AppTypography.captionSmall.monospacedDigit())
                .foregroundStyle(AppColor.titanium2Text)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    // MARK: - 控件辅助

    private func requiredLabel(_ title: String) -> some View {
        HStack(spacing: 4) {
            Text(title)
                .font(AppTypography.fieldLabel)
                .foregroundStyle(AppColor.ink)
            Text("*")
                .font(AppTypography.fieldLabel)
                .foregroundStyle(AppColor.destructive)
                .accessibilityHidden(true)
        }
    }

    private func isMissing(_ field: NetworkAdsFormLogic.RequiredField) -> Bool {
        model.attempted && model.missingFields.contains(field)
    }

    private var isAmountInvalid: Bool {
        model.amountFormatError != nil
    }

    private func inputBorder(_ invalid: Bool) -> some View {
        RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
            .strokeBorder(invalid ? AppColor.destructive : AppColor.hair, lineWidth: invalid ? 1.5 : 1)
    }

    // MARK: - 照片与提交

    @MainActor
    private func handlePhotoSelection() async {
        guard let item = photoPickerItem else { return }
        photoPickerItem = nil
        isPreparingPhoto = true
        pickerError = nil
        defer { isPreparingPhoto = false }
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                pickerError = "无法读取所选图片，请重试"
                return
            }
            await model.uploadQR(data: data)
        }
        catch is CancellationError {
            return
        }
        catch {
            pickerError = "无法读取所选图片，请重试"
        }
    }

    @ViewBuilder
    private var footer: some View {
        if model.isOutcomeUnknown {
            QsSheetFooterBar {
                QsPrimaryButton(
                    model.submitButtonTitle,
                    isLoading: model.isSubmitting,
                    isDisabled: model.isSubmitting
                ) {
                    Task { await model.submit() }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.md)
                .padding(.bottom, AppSpacing.sm)
            }
        }
        else {
            QsSheetFooter {
                QsSecondaryButton("取消", isDisabled: model.isFormLocked) {
                    dismiss()
                }
            } trailing: {
                QsPrimaryButton(
                    model.submitButtonTitle,
                    isLoading: model.isSubmitting,
                    isDisabled: model.isFormLocked || isPreparingPhoto
                ) {
                    Task { await model.submit() }
                }
            }
        }
    }
}
