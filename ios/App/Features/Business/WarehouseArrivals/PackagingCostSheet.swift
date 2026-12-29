import DesignSystem
import PhotosUI
import PurchaseShipments
import SwiftUI

/// 木架提报抽屉：历史提报检查/待付款金额修改 → 费用提报表单（含 CHENGXIN 固定收款资料、
/// OTHER 收款码编辑、截图凭证与结果未知幂等重试确认）。
struct PackagingCostSheet: View {
    let shipment: ShipmentListItem
    let avatarImageStore: CommunityImageStore
    let onUnauthorized: @MainActor () -> Void
    let onSubmitted: @MainActor (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var model: PackagingCostModel
    @State private var picker: SalesOrderPickerRequest?

    init(
        shipment: ShipmentListItem,
        service: (any PackagingCostsServing)?,
        webBaseURL: URL?,
        avatarImageStore: CommunityImageStore,
        onUnauthorized: @escaping @MainActor () -> Void,
        onSubmitted: @escaping @MainActor (String) -> Void
    ) {
        self.shipment = shipment
        self.avatarImageStore = avatarImageStore
        self.onUnauthorized = onUnauthorized
        self.onSubmitted = onSubmitted
        _model = State(initialValue: PackagingCostModel(
            shipment: shipment,
            service: service,
            webBaseURL: webBaseURL,
            onUnauthorized: onUnauthorized
        ))
    }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "打木架/木箱费用提报",
            subtitle: "\(ShipmentLogic.shipmentNoText(shipment.shipmentNo)) · \(shipment.purchaseOrder.orderNo)",
            isCloseDisabled: model.isDismissDisabled,
            maxContentHeight: 660,
            maxSheetHeight: 860
        ) {
            if !model.isDismissDisabled {
                dismiss()
            }
        } content: {
            content
        } footer: {
            footer
        }
        .task {
            await model.loadInitialIfNeeded()
        }
        .sheet(item: $picker) { request in
            SalesOrderOptionPickerSheet(request: request)
        }
        .onChange(of: model.completionMessage) { _, message in
            guard let message else { return }
            dismiss()
            onSubmitted(message)
        }
    }

    // MARK: - 内容

    @ViewBuilder
    private var content: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            if model.isLoadingContext {
                QsLoadingView("正在检查历史提报…")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, AppSpacing.xl)
            }
            else if let error = model.contextErrorMessage {
                contextErrorView(error)
            }
            else if model.showsHistoryStep {
                historyContent
            }
            else if model.showsFormStep {
                formContent
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.md)
        .padding(.bottom, AppSpacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func contextErrorView(_ message: String) -> some View {
        QsEmptyState(
            title: "历史提报检查失败",
            message: message,
            systemImage: "exclamationmark.triangle",
            actionTitle: "重试",
            action: {
                Task { await model.retryContext() }
            }
        )
        .padding(.top, AppSpacing.lg)
    }

    // MARK: - 历史提报

    @ViewBuilder
    private var historyContent: some View {
        if let context = model.context {
            if let success = model.historySuccessMessage {
                SalesOrderFormNotice(style: .success, message: success)
            }
            if let unavailable = model.unavailableHint {
                SalesOrderFormNotice(style: .danger, message: unavailable)
            }
            SalesOrderFormSection(title: "货件信息") {
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    infoBlock(title: "货件编号", value: trimmed(context.shipmentNo) ?? "未记录")
                    infoBlock(title: "货件唛头", value: trimmed(context.shippingMarkText) ?? "未记录")
                }
            }
            SalesOrderFormSection(
                title: "该货件已存在包装费用提报",
                subtitle: "已存在 \(model.existingRequests.count) 条提报记录，请核对后确认是否继续新增提报。"
            ) {
                ForEach(Array(model.existingRequests.enumerated()), id: \.element.id) { index, record in
                    PackagingHistoryRecordCard(
                        record: record,
                        index: index,
                        isSelected: model.selectedRecordID == record.id,
                        isDisabled: model.isSavingAmount || model.isEditingAmount,
                        avatarImageStore: avatarImageStore,
                        onSelect: {
                            model.selectRecord(record.id)
                        }
                    )
                }
            }
            if model.isEditingAmount {
                SalesOrderFormSection(
                    title: "修改提报金额",
                    subtitle: "仅待付款可修改；保存后财务需要按新金额付款。"
                ) {
                    SalesOrderCompactInput(
                        label: "修改后金额（CNY）",
                        text: Binding(
                            get: { model.historyAmountInput },
                            set: { model.updateHistoryAmountInput($0) }
                        ),
                        placeholder: "0.00",
                        keyboardType: .decimalPad,
                        errorMessage: model.historyAmountError,
                        isDisabled: model.isSavingAmount || model.historyNeedsReload
                    )
                }
            }
            if model.historyNeedsReload, let error = model.historyErrorMessage {
                SalesOrderFormNotice(
                    style: .danger,
                    message: "\(error)\n保存结果未知或提报已被付款，请先重新加载最新状态再修改。"
                )
            }
            else if !model.isEditingAmount, !model.existingRequests.isEmpty {
                Text(model.historyHintText)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - 提报表单

    @ViewBuilder
    private var formContent: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            if let unavailable = model.unavailableHint {
                SalesOrderFormNotice(style: .danger, message: unavailable)
            }
            shipmentSection
            if model.isOutcomeUnknown {
                SalesOrderFormNotice(
                    style: .danger,
                    message: "提交结果暂未确认。已保留原提报，请重试确认后再关闭弹窗，避免重复提报。"
                )
            }
            else if let error = model.submitError {
                SalesOrderFormNotice(style: .danger, message: "费用提报未完成：\(error)")
            }
            costSection
            recipientSection
            imagesSection
            remarkSection
        }
        .task {
            await model.loadPackagingTypesIfNeeded()
        }
    }

    @ViewBuilder
    private var shipmentSection: some View {
        if let context = model.context {
            SalesOrderFormSection(title: "货件信息") {
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    infoBlock(title: "货件编号", value: trimmed(context.shipmentNo) ?? "未记录")
                    infoBlock(title: "货件唛头", value: trimmed(context.shippingMarkText) ?? "未记录")
                    infoBlock(title: "采购订单编号", value: trimmed(context.purchaseOrderNo) ?? "未记录")
                    infoBlock(title: "销售来源编号", value: trimmed(context.salesOrderNo) ?? "无销售来源")
                    VStack(alignment: .leading, spacing: 3) {
                        Text("归属人")
                            .font(AppTypography.captionSmall)
                            .foregroundStyle(AppColor.titanium2Text)
                        if let owner = context.owner {
                            SalesOrderPersonLabel(
                                name: owner.displayName,
                                avatarURL: owner.avatarURL,
                                imageStore: avatarImageStore,
                                avatarSize: 18,
                                font: AppTypography.secondary.weight(.medium),
                                foregroundStyle: AppColor.ink
                            )
                        }
                        else {
                            Text("未记录")
                                .font(AppTypography.secondary)
                                .foregroundStyle(AppColor.titanium2Text)
                        }
                    }
                }
            }
        }
    }

    private var costSection: some View {
        let locked = model.isFormLocked
        return SalesOrderFormSection(title: "费用信息") {
            SalesOrderFormSelectField(
                title: "包装类型",
                value: model.selectedPackagingTypeLabel,
                placeholder: "请选择包装类型",
                errorMessage: model.error(for: .packagingType),
                isDisabled: locked,
                isRequired: true
            ) {
                picker = SalesOrderPickerRequest(
                    title: "选择包装类型",
                    options: model.packagingTypes.map {
                        SalesOrderPickerOption(
                            id: $0.value,
                            title: $0.label,
                            isDisabled: !$0.isEnabled
                        )
                    },
                    selectedID: model.selectedPackagingType
                ) { value in
                    model.selectPackagingType(value)
                }
            }
            if model.isLoadingPackagingTypes {
                HStack(spacing: AppSpacing.sm) {
                    ProgressView()
                        .controlSize(.small)
                        .tint(AppColor.titanium)
                    Text("正在加载包装类型…")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                }
            }
            else if let error = model.packagingTypesErrorMessage {
                QsErrorBanner(error, onRetry: {
                    Task { await model.reloadPackagingTypes() }
                })
            }
            SalesOrderFormSelectField(
                title: "包装厂商",
                value: model.selectedVendor?.title,
                placeholder: "请选择厂商",
                errorMessage: model.error(for: .vendor),
                isDisabled: locked,
                isRequired: true
            ) {
                picker = SalesOrderPickerRequest(
                    title: "选择包装厂商",
                    options: PackagingCostVendor.allCases.map {
                        SalesOrderPickerOption(id: $0.rawValue, title: $0.title)
                    },
                    selectedID: model.selectedVendor?.rawValue
                ) { value in
                    guard let vendor = PackagingCostVendor(rawValue: value) else { return }
                    Task { await model.selectVendor(vendor) }
                }
            }
            SalesOrderCompactInput(
                label: "费用金额（CNY）",
                text: Binding(
                    get: { model.amountInput },
                    set: { model.updateAmountInput($0) }
                ),
                placeholder: "0.00",
                keyboardType: .decimalPad,
                errorMessage: model.error(for: .amount),
                isDisabled: locked
            )
        }
    }

    @ViewBuilder
    private var recipientSection: some View {
        if let vendor = model.selectedVendor {
            SalesOrderFormSection(
                title: "收款资料",
                subtitle: vendor == .chengxin
                    ? "使用管理员配置的诚信木箱收款方式。"
                    : "每种方式上传一张收款码，仅用于本次提报。"
            ) {
                switch vendor {
                case .chengxin:
                    chengxinRecipientContent
                case .other:
                    otherRecipientContent
                }
            }
        }
    }

    @ViewBuilder
    private var chengxinRecipientContent: some View {
        if model.isLoadingVendorProfile {
            HStack(spacing: AppSpacing.sm) {
                ProgressView()
                    .controlSize(.small)
                    .tint(AppColor.titanium)
                Text("正在加载诚信木箱收款资料…")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
            }
        }
        else if let error = model.vendorProfileErrorMessage {
            QsErrorBanner("收款资料暂不可用：\(error)", retryTitle: "重新加载", onRetry: {
                Task { await model.retryVendorProfile() }
            })
        }
        else if !model.isVendorProfileReady {
            QsErrorBanner(
                "收款资料暂不可用：诚信木箱尚未配置收款方式，请管理员在收款资料配置中补充。",
                retryTitle: "重新加载",
                onRetry: {
                    Task { await model.retryVendorProfile() }
                }
            )
        }
        else if let profile = model.vendorProfile {
            VStack(spacing: AppSpacing.sm) {
                ForEach(profile.accounts) { account in
                    QsContentCard(padding: AppSpacing.md, cornerRadius: 12) {
                        HStack(alignment: .center, spacing: AppSpacing.md) {
                            if let assetID = account.qrMediaAssetID, !assetID.isEmpty {
                                PackagingRemoteQRImageView(
                                    mediaAssetID: assetID,
                                    loader: { try await model.loadRecipientImageData(mediaAssetID: $0) },
                                    onUnauthorized: onUnauthorized
                                )
                            }
                            else {
                                Image(systemName: "qrcode")
                                    .font(.system(size: 22, weight: .medium))
                                    .foregroundStyle(AppColor.titanium2)
                                    .frame(width: 72, height: 72)
                                    .background(
                                        AppColor.tile,
                                        in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                                    )
                                    .accessibilityHidden(true)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(account.paymentMethod.title)
                                    .font(AppTypography.caption.weight(.semibold))
                                    .foregroundStyle(AppColor.titanium)
                                Text(account.recipientName)
                                    .font(AppTypography.secondary.weight(.medium))
                                    .foregroundStyle(AppColor.ink)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
            }
        }
    }

    private var otherRecipientContent: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            ForEach(PackagingRecipientMethod.allCases) { method in
                if let draft = model.recipientDraft(for: method) {
                    PackagingRecipientMethodEditor(
                        method: method,
                        draft: draft,
                        isDisabled: model.isFormLocked,
                        onToggle: { enabled in
                            model.setRecipientEnabled(method, enabled: enabled)
                        },
                        onNameChange: { value in
                            model.updateRecipientName(method, value: value)
                        },
                        onPickQR: { item in
                            guard let data = try? await item.loadTransferable(type: Data.self) else {
                                if !Task.isCancelled {
                                    model.reportRecipientQRPickFailure(method)
                                }
                                return
                            }
                            await model.uploadRecipientQR(method: method, data: data)
                        },
                        onRemoveQR: {
                            model.removeRecipientQR(method: method)
                        }
                    )
                }
            }
            if let error = model.error(for: .recipients),
               !model.recipientDrafts.contains(where: { $0.isEnabled })
            {
                QsInlineError(error)
            }
        }
    }

    private var imagesSection: some View {
        SalesOrderFormSection(
            title: "截图凭证",
            subtitle: "每项限 1 张，支持 JPEG、PNG、WebP，单张不超过 10 MiB。"
        ) {
            PackagingImagePickerField(
                title: "包装完成截图",
                draft: model.imageDraft(for: .packaging),
                isUploading: model.uploadingImageSlot == .packaging,
                isDisabled: model.isFormLocked,
                errorMessage: model.imageError(for: .packaging),
                onPick: { item in
                    await handleImagePick(item, slot: .packaging)
                },
                onRemove: {
                    model.removeImage(slot: .packaging)
                }
            )
            PackagingImagePickerField(
                title: "报价截图",
                draft: model.imageDraft(for: .quotation),
                isUploading: model.uploadingImageSlot == .quotation,
                isDisabled: model.isFormLocked,
                errorMessage: model.imageError(for: .quotation),
                onPick: { item in
                    await handleImagePick(item, slot: .quotation)
                },
                onRemove: {
                    model.removeImage(slot: .quotation)
                }
            )
        }
    }

    private var remarkSection: some View {
        SalesOrderFormSection(title: "备注（选填）") {
            SalesOrderActionFieldHeader(
                title: "备注",
                count: model.remark.unicodeScalars.count,
                maxLength: PackagingCostLogic.remarkMaxLength
            )
            SalesOrderActionTextArea(
                placeholder: "补充包装或报价说明（选填）",
                text: Binding(
                    get: { model.remark },
                    set: { model.updateRemark($0) }
                ),
                maxLength: PackagingCostLogic.remarkMaxLength,
                minHeight: 76,
                isDisabled: model.isFormLocked
            )
            if let error = model.error(for: .remark) {
                QsInlineError(error)
            }
        }
    }

    // MARK: - 底部

    @ViewBuilder
    private var footer: some View {
        if model.isLoadingContext {
            QsSheetFooter {
                QsSecondaryButton("关闭", isDisabled: model.isSavingAmount) {
                    dismiss()
                }
            } trailing: {
                QsPrimaryButton("请稍候", isLoading: true, isDisabled: true) {}
            }
        }
        else if model.contextErrorMessage != nil {
            QsSheetFooter {
                QsSecondaryButton("关闭") {
                    dismiss()
                }
            } trailing: {
                QsSecondaryButton("重新加载") {
                    Task { await model.retryContext() }
                }
            }
        }
        else if model.showsHistoryStep {
            historyFooter
        }
        else {
            QsSheetFooter {
                QsSecondaryButton("取消", isDisabled: model.isDismissDisabled) {
                    dismiss()
                }
            } trailing: {
                QsPrimaryButton(
                    model.submitButtonTitle,
                    isLoading: model.isSubmitting,
                    isDisabled: !model.canSubmitForm
                ) {
                    Task { await model.submit() }
                }
            }
        }
    }

    private var historyFooter: some View {
        QsSheetFooterBar {
            VStack(spacing: AppSpacing.sm) {
                if !model.isEditingAmount && !model.historyNeedsReload {
                    QsSecondaryButton(
                        "修改金额",
                        systemImage: "pencil",
                        isDisabled: !model.canStartEditingAmount || model.isSavingAmount
                    ) {
                        model.startEditingAmount()
                    }
                }
                if model.historyNeedsReload {
                    HStack(spacing: AppSpacing.sm) {
                        QsSecondaryButton("关闭", isDisabled: model.isSavingAmount) {
                            dismiss()
                        }
                        QsPrimaryButton(
                            "重新加载",
                            isLoading: model.isLoadingContext,
                            isDisabled: model.isSavingAmount
                        ) {
                            Task { await model.reloadHistory() }
                        }
                    }
                }
                else if model.isEditingAmount {
                    HStack(spacing: AppSpacing.sm) {
                        QsSecondaryButton("取消修改", isDisabled: model.isSavingAmount) {
                            model.cancelEditingAmount()
                        }
                        QsPrimaryButton(
                            "保存金额",
                            isLoading: model.isSavingAmount,
                            isDisabled: model.isSavingAmount || model.historyNeedsReload
                        ) {
                            Task { await model.saveAmount() }
                        }
                    }
                }
                else {
                    HStack(spacing: AppSpacing.sm) {
                        QsSecondaryButton("关闭", isDisabled: model.isSavingAmount) {
                            dismiss()
                        }
                        QsPrimaryButton(
                            "确定继续提报",
                            isDisabled: !model.canContinueCreate || model.isSavingAmount
                        ) {
                            model.confirmContinueCreate()
                        }
                    }
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
            .padding(.bottom, AppSpacing.sm)
        }
    }

    // MARK: - 辅助

    private func handleImagePick(_ item: PhotosPickerItem, slot: PackagingImageSlot) async {
        guard let data = try? await item.loadTransferable(type: Data.self) else {
            if !Task.isCancelled {
                model.selectImage(slot: slot, data: Data())
            }
            return
        }
        model.selectImage(slot: slot, data: data)
    }

    private func infoBlock(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
            Text(value)
                .font(AppTypography.secondary.weight(.medium))
                .foregroundStyle(value == "未记录" || value == "无销售来源" ? AppColor.titanium2Text : AppColor.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func trimmed(_ value: String?) -> String? {
        let text = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return text.isEmpty ? nil : text
    }
}
