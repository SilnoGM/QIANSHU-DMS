import DesignSystem
import PhotosUI
import SalesOrders
import SwiftUI

/// 新增采购 Sheet：移动端精简流程（产品模式/供应商 → 来源行与价格数量 → 定金与备注 → 创建）。
///
/// 产品库模式必须先选供应商，以加载对应来源行、参考采购价与唛头规则预检；
/// 自定义模式要求配置 1–3 个完整收款账户并上传收款码；移动端默认合并为单个货件。
struct SalesOrderNewPurchaseView: View {
    let detail: SalesOrderDetail
    let service: (any SalesOrdersPhase4Serving)?
    let onUnauthorized: @MainActor () -> Void
    let onCompleted: (String) -> Void
    let onRefreshRequested: @MainActor () async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var model: SalesOrderNewPurchaseModel?
    @State private var picker: SalesOrderPickerRequest?
    @State private var isDatePickerPresented = false

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "新增采购",
            subtitle: "\(detail.orderNo) · \(detail.customer.name)",
            isCloseDisabled: model?.isSubmitting == true,
            maxContentHeight: 640,
            maxSheetHeight: 820
        ) {
            if model?.isSubmitting != true { dismiss() }
        } content: {
            Group {
                if let model {
                    content(model)
                }
                else {
                    QsLoadingView("正在加载待采购数据…")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, AppSpacing.xl)
                }
            }
        } footer: {
            QsSheetFooter {
                QsSecondaryButton(
                    model?.isOutcomeUnknown == true ? "关闭" : "返回",
                    isDisabled: model?.isSubmitting == true
                ) {
                    dismiss()
                }
            } trailing: {
                QsPrimaryButton(
                    "确认创建采购单",
                    isLoading: model?.isSubmitting == true,
                    isDisabled: submitDisabled
                ) {
                    Task { await model?.submit() }
                }
            }
        }
        .task {
            if model == nil {
                model = SalesOrderNewPurchaseModel(
                    detail: detail,
                    service: service,
                    onUnauthorized: onUnauthorized,
                    onCompleted: onCompleted,
                    onRefreshRequested: onRefreshRequested
                )
            }
            await model?.loadInitialIfNeeded()
        }
        .sheet(item: $picker) { request in
            SalesOrderOptionPickerSheet(request: request)
        }
        .sheet(isPresented: $isDatePickerPresented) {
            if let model {
                SalesOrderDatePickerSheet(
                    title: "采购日期",
                    dateString: Binding(
                        get: { model.orderDate },
                        set: { model.orderDate = $0 }
                    )
                )
            }
        }
        .onChange(of: model?.completedOrderNo) { _, newValue in
            if newValue != nil {
                dismiss()
            }
        }
    }

    private var submitDisabled: Bool {
        guard let model else { return true }
        return model.isSubmitting
            || model.isOutcomeUnknown
            || model.isLoadingLines
            || model.isLoadingInitial
            || model.initialErrorMessage != nil
            || model.lines.isEmpty
    }

    @ViewBuilder
    private func content(_ model: SalesOrderNewPurchaseModel) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            if let error = model.errorMessage {
                QsErrorBanner(error)
            }

            if model.isLoadingInitial {
                QsLoadingView("正在加载待采购产品…")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, AppSpacing.xl)
            }
            else if let error = model.initialErrorMessage {
                QsErrorBanner(error, onRetry: {
                    Task { await model.loadInitial() }
                })
            }
            else {
                pendingProductsSection(model)
                settingsSection(model)
                if model.productMode == .custom {
                    accountsSection(model)
                }
                linesSection(model)
                paymentTermsSection(model)
                remarkSection(model)
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.md)
        .padding(.bottom, AppSpacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func pendingProductsSection(_ model: SalesOrderNewPurchaseModel) -> some View {
        SalesOrderFormSection(
            title: "待采购产品（\(model.pendingProducts.count)）",
            subtitle: "以下为销售订单尚未采购覆盖的产品行"
        ) {
            if model.pendingProducts.isEmpty {
                Text("当前订单没有待采购产品")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
            }
            ForEach(model.pendingProducts) { product in
                HStack(alignment: .center, spacing: AppSpacing.sm) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(product.productName)
                            .font(AppTypography.secondary.weight(.medium))
                            .foregroundStyle(AppColor.ink)
                            .lineLimit(2)
                        Text(product.lineType.title)
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                    }
                    Spacer(minLength: 0)
                    Text("待采购 \(product.remainingQuantity)")
                        .font(AppTypography.secondary.weight(.semibold).monospacedDigit())
                        .foregroundStyle(AppColor.ink)
                }
            }
        }
    }

    @ViewBuilder
    private func settingsSection(_ model: SalesOrderNewPurchaseModel) -> some View {
        let locked = model.isSubmitting || model.isOutcomeUnknown
        SalesOrderFormSection(title: "采购设置") {
            SalesOrderPhase4Segmented(
                options: [
                    (.catalog, SalesOrderPurchaseProductMode.catalog.title),
                    (.custom, SalesOrderPurchaseProductMode.custom.title),
                ],
                selection: model.productMode,
                isDisabled: locked
            ) { mode in
                Task { await model.selectProductMode(mode) }
            }

            switch model.productMode {
            case .catalog:
                SalesOrderFormSelectField(
                    title: "供应商",
                    value: model.selectedSupplierLabel,
                    placeholder: "请选择供应商",
                    isDisabled: locked,
                    isRequired: true
                ) {
                    picker = SalesOrderPickerRequest(
                        title: "选择供应商",
                        options: model.suppliers.map {
                            SalesOrderPickerOption(
                                id: $0.value,
                                title: $0.label,
                                subtitle: $0.value,
                                isDisabled: !$0.isEnabled
                            )
                        },
                        selectedID: model.supplierValue
                    ) { value in
                        Task { await model.selectSupplier(value) }
                    }
                }
            case .custom:
                SalesOrderCompactInput(
                    label: "自定义供应商名称",
                    text: Binding(
                        get: { model.customSupplierName },
                        set: { model.customSupplierName = $0 }
                    ),
                    placeholder: "最多 128 字",
                    isDisabled: locked
                )
            }

            SalesOrderFormSelectField(
                title: "采购日期",
                value: model.orderDate,
                placeholder: "请选择采购日期",
                isDisabled: locked,
                isRequired: true
            ) {
                isDatePickerPresented = true
            }

            shippingMarkStatus(model)
        }
    }

    @ViewBuilder
    private func shippingMarkStatus(_ model: SalesOrderNewPurchaseModel) -> some View {
        if model.productMode == .catalog && model.supplierValue == nil {
            Text("选择供应商后自动校验采购唛头规则")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
        }
        else if model.isLoadingLines {
            HStack(spacing: AppSpacing.xs) {
                ProgressView()
                    .controlSize(.mini)
                    .tint(AppColor.titanium)
                Text("正在校验唛头规则…")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
            }
        }
        else if let resolution = model.resolution {
            SalesOrderFormNotice(
                style: resolution.isAvailable ? .success : .warning,
                message: resolution.isAvailable ? "采购唛头规则已就绪" : resolution.message
            )
        }
    }

    @ViewBuilder
    private func accountsSection(_ model: SalesOrderNewPurchaseModel) -> some View {
        let locked = model.isSubmitting || model.isOutcomeUnknown
        SalesOrderFormSection(
            title: "收款账户（\(model.accounts.count)/3）",
            subtitle: "自定义采购至少配置 1 个完整收款账户；每种方式最多一个"
        ) {
            ForEach(model.accounts) { account in
                SalesOrderPaymentAccountEditor(
                    draft: account,
                    isDisabled: locked,
                    canRemove: model.accounts.count > 1,
                    onMethodChange: { method in
                        model.changeAccountMethod(id: account.id, method: method)
                    },
                    onRecipientChange: { value in
                        model.updateAccount(id: account.id) { $0.recipientName = value }
                    },
                    onBankNameChange: { value in
                        model.updateAccount(id: account.id) { $0.bankName = value }
                    },
                    onBankAccountChange: { value in
                        model.updateAccount(id: account.id) { $0.bankAccount = value }
                    },
                    onBankBranchChange: { value in
                        model.updateAccount(id: account.id) { $0.bankBranch = value }
                    },
                    onUpload: { data in
                        await model.uploadQR(accountID: account.id, data: data)
                    },
                    onRemove: {
                        model.removeAccount(id: account.id)
                    }
                )
            }
            if model.canAddAccount {
                QsSecondaryButton("添加收款账户", systemImage: "plus") {
                    model.addAccount()
                }
            }
        }
    }

    @ViewBuilder
    private func linesSection(_ model: SalesOrderNewPurchaseModel) -> some View {
        let locked = model.isSubmitting || model.isOutcomeUnknown
        SalesOrderFormSection(
            title: "采购明细",
            subtitle: model.totalString.map { "采购总价 CNY \(SalesOrdersFormatting.formatAmount($0))" }
        ) {
            if model.isLoadingLines {
                HStack(spacing: AppSpacing.xs) {
                    ProgressView()
                        .controlSize(.small)
                        .tint(AppColor.titanium)
                    Text("正在加载待采购明细…")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                }
            }
            else if let lineError = model.lineErrorMessage {
                QsErrorBanner(lineError, onRetry: {
                    Task { await model.reloadLines(preserveDrafts: true) }
                })
            }
            else if model.productMode == .catalog && model.supplierValue == nil {
                Text("请先选择供应商以加载待采购明细")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
            }
            else if model.lines.isEmpty {
                Text("暂无可采购明细")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
            }
            ForEach(model.lines) { line in
                SalesOrderPhase4Tile {
                    HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                        Text(line.sourceLine.productName)
                            .font(AppTypography.secondary.weight(.semibold))
                            .foregroundStyle(AppColor.ink)
                        Spacer(minLength: 0)
                        SalesOrderFormBadge(
                            title: line.sourceLine.lineType.title,
                            style: phase4NeutralTagStyle
                        )
                    }
                    if let productNo = line.sourceLine.productNo?.nonEmpty {
                        Text("产品编号 \(productNo)")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                    }
                    Text("订单数量 \(line.sourceLine.quantity) · 已采购 \(line.sourceLine.purchasedQuantity) · 待采购 \(line.sourceLine.remainingQuantity)")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .fixedSize(horizontal: false, vertical: true)

                    if model.productMode == .custom {
                        SalesOrderCompactInput(
                            label: "采购名称",
                            text: lineBinding(model, id: line.id, keyPath: \.name),
                            placeholder: "最多 128 字",
                            isDisabled: locked
                        )
                    }

                    HStack(alignment: .top, spacing: AppSpacing.sm) {
                        SalesOrderCompactInput(
                            label: "数量",
                            text: lineBinding(model, id: line.id, keyPath: \.quantity),
                            placeholder: "必须为正整数",
                            keyboardType: .numberPad,
                            isDisabled: locked
                        )
                        SalesOrderCompactInput(
                            label: "采购单价 CNY",
                            text: lineBinding(model, id: line.id, keyPath: \.price),
                            placeholder: "最多两位小数",
                            keyboardType: .decimalPad,
                            isDisabled: locked
                        )
                    }
                    SalesOrderCompactInput(
                        label: "行备注（选填）",
                        text: lineBinding(model, id: line.id, keyPath: \.description),
                        placeholder: "最多 1000 字",
                        isDisabled: locked
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func paymentTermsSection(_ model: SalesOrderNewPurchaseModel) -> some View {
        let locked = model.isSubmitting || model.isOutcomeUnknown
        if !model.lines.isEmpty {
            SalesOrderFormSection(
                title: "付款约定",
                subtitle: "总价由明细自动求和；尾款自动等于总价减定金"
            ) {
                SalesOrderInfoRow(
                    title: "采购总价",
                    value: model.totalString.map { "CNY \(SalesOrdersFormatting.formatAmount($0))" }
                        ?? "待补充有效单价与数量"
                )
                SalesOrderCompactInput(
                    label: "定金金额 CNY",
                    text: Binding(
                        get: { model.depositDueInput },
                        set: { model.depositDueInput = $0 }
                    ),
                    placeholder: "默认 0.00",
                    keyboardType: .decimalPad,
                    isDisabled: locked
                )
                if let total = model.totalString {
                    Button("设为全额定金") {
                        model.depositDueInput = total
                    }
                    .font(AppTypography.caption.weight(.medium))
                    .foregroundStyle(AppColor.brand)
                    .disabled(locked)
                }
                SalesOrderInfoRow(
                    title: "尾款（自动）",
                    value: model.balanceString.map { "CNY \(SalesOrdersFormatting.formatAmount($0))" }
                        ?? "定金金额无效或超过总价"
                )
            }
        }
    }

    @ViewBuilder
    private func remarkSection(_ model: SalesOrderNewPurchaseModel) -> some View {
        let locked = model.isSubmitting || model.isOutcomeUnknown
        SalesOrderFormSection(title: "备注（选填）") {
            SalesOrderActionFieldHeader(
                title: "备注",
                count: model.remark.unicodeScalars.count,
                maxLength: SalesOrderPhase4Logic.remarkMaxLength
            )
            SalesOrderActionTextArea(
                placeholder: "填写采购备注（选填，最多 1000 字）",
                text: Binding(
                    get: { model.remark },
                    set: { model.remark = $0 }
                ),
                maxLength: SalesOrderPhase4Logic.remarkMaxLength,
                minHeight: 76,
                isDisabled: locked
            )
        }
    }

    private func lineBinding(
        _ model: SalesOrderNewPurchaseModel,
        id: String,
        keyPath: WritableKeyPath<SalesOrderPurchaseLineDraft, String>
    ) -> Binding<String> {
        Binding(
            get: {
                model.lines.first(where: { $0.id == id })?[keyPath: keyPath] ?? ""
            },
            set: { newValue in
                model.updateLine(id: id) { draft in
                    draft[keyPath: keyPath] = newValue
                }
            }
        )
    }
}

/// 自定义采购收款账户编辑器：支付宝/微信用收款码上传，银行转账填写开户信息。
private struct SalesOrderPaymentAccountEditor: View {
    let draft: SalesOrderPaymentAccountDraft
    let isDisabled: Bool
    let canRemove: Bool
    let onMethodChange: (SalesOrderPaymentRecipientMethod) -> Void
    let onRecipientChange: (String) -> Void
    let onBankNameChange: (String) -> Void
    let onBankAccountChange: (String) -> Void
    let onBankBranchChange: (String) -> Void
    let onUpload: (Data) async -> Void
    let onRemove: () -> Void

    @State private var pickerItem: PhotosPickerItem?

    var body: some View {
        SalesOrderPhase4Tile {
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                Text(draft.method.title)
                    .font(AppTypography.body.weight(.semibold))
                    .foregroundStyle(AppColor.ink)
                Spacer(minLength: 0)
                if canRemove {
                    Button("移除", role: .destructive, action: onRemove)
                        .font(AppTypography.caption.weight(.medium))
                        .foregroundStyle(AppColor.destructive)
                        .disabled(isDisabled)
                        .frame(minHeight: 32)
                }
            }

            SalesOrderPhase4Segmented(
                options: [
                    (.alipay, SalesOrderPaymentRecipientMethod.alipay.title),
                    (.wechat, SalesOrderPaymentRecipientMethod.wechat.title),
                    (.bankTransfer, SalesOrderPaymentRecipientMethod.bankTransfer.title),
                ],
                selection: draft.method,
                isDisabled: isDisabled
            ) { method in
                onMethodChange(method)
            }

            SalesOrderCompactInput(
                label: "收款人姓名",
                text: Binding(get: { draft.recipientName }, set: onRecipientChange),
                placeholder: "最多 128 字",
                isDisabled: isDisabled
            )

            switch draft.method {
            case .alipay, .wechat:
                qrCodeField
            case .bankTransfer:
                SalesOrderCompactInput(
                    label: "银行名称",
                    text: Binding(get: { draft.bankName }, set: onBankNameChange),
                    placeholder: "最多 128 字",
                    isDisabled: isDisabled
                )
                SalesOrderCompactInput(
                    label: "银行账号",
                    text: Binding(get: { draft.bankAccount }, set: onBankAccountChange),
                    placeholder: "最多 128 字",
                    keyboardType: .numberPad,
                    isDisabled: isDisabled
                )
                SalesOrderCompactInput(
                    label: "开户支行（选填）",
                    text: Binding(get: { draft.bankBranch }, set: onBankBranchChange),
                    placeholder: "最多 128 字",
                    isDisabled: isDisabled
                )
            }
        }
        .task(id: pickerItem) {
            guard let pickerItem else { return }
            if let data = try? await pickerItem.loadTransferable(type: Data.self) {
                await onUpload(data)
            }
            else if !Task.isCancelled {
                await onUpload(Data())
            }
            self.pickerItem = nil
        }
    }

    @ViewBuilder
    private var qrCodeField: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            SalesOrderActionFieldHeader(title: "收款码", count: nil, maxLength: nil, isRequired: true)
            if let previewData = draft.qrPreviewData, let image = UIImage(data: previewData) {
                HStack(alignment: .center, spacing: AppSpacing.md) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 56, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                                .strokeBorder(AppColor.hair, lineWidth: 0.75)
                        }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("收款码已上传")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.brand)
                        PhotosPicker(selection: $pickerItem, matching: .images, photoLibrary: .shared()) {
                            Text("更换收款码")
                                .font(AppTypography.caption.weight(.medium))
                                .foregroundStyle(AppColor.brand)
                        }
                        .disabled(isDisabled || draft.isUploadingQR)
                    }
                    Spacer(minLength: 0)
                }
            }
            else {
                PhotosPicker(selection: $pickerItem, matching: .images, photoLibrary: .shared()) {
                    HStack(spacing: AppSpacing.sm) {
                        if draft.isUploadingQR {
                            ProgressView()
                                .controlSize(.small)
                                .tint(AppColor.titanium)
                        }
                        else {
                            Image(systemName: "qrcode")
                                .font(.system(size: 15, weight: .semibold))
                        }
                        Text(draft.isUploadingQR ? "正在上传收款码…" : "选择并上传收款码")
                            .font(AppTypography.secondary.weight(.medium))
                    }
                    .foregroundStyle(isDisabled ? AppColor.titanium2 : AppColor.brand)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(
                        AppColor.surface.opacity(0.6),
                        in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                            .strokeBorder(AppColor.brandBorder, style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                    }
                }
                .disabled(isDisabled || draft.isUploadingQR)
            }
            if let error = draft.qrError {
                QsInlineError(error)
            }
        }
    }
}

private extension String {
    var nonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
