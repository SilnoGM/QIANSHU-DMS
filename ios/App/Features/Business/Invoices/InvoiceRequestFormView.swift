import Auth
import DesignSystem
import InvoiceRequests
import SalesOrders
import SwiftUI

/// 开票申请表单页：新建与退回补开共用；支持明细金额计算、主体核验、销售单关联、
/// 疑似重复确认与未知结果冻结重试。
struct InvoiceRequestFormView: View {
    let session: AppSession
    let context: AuthContext
    let editingID: String?
    let onCompleted: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var model: InvoiceRequestFormModel
    @State private var isSalesOrderPickerPresented = false
    @State private var isConfirmPresented = false
    @State private var isDuplicatePresented = false
    @State private var duplicateItems: [InvoiceRequestDuplicateSuspectItem] = []
    @State private var isDiscardPresented = false
    @State private var isVerifyPresented = false
    @State private var verifyLinkOpened = false

    init(
        editingID: String?,
        session: AppSession,
        context: AuthContext,
        onCompleted: @escaping (String) -> Void
    ) {
        self.session = session
        self.context = context
        self.editingID = editingID
        self.onCompleted = onCompleted
        _model = State(initialValue: InvoiceRequestFormModel(
            service: session.invoiceRequests,
            currentUserID: context.user.id,
            editingID: editingID,
            onUnauthorized: { @MainActor in
                session.handleSessionExpiry()
            }
        ))
    }

    var body: some View {
        ZStack {
            AirBackground()

            ScrollView {
                content
                    .padding(.horizontal, AppSpacing.pageHorizontal)
                    .padding(.top, AppSpacing.sm)
                    .padding(.bottom, AppSpacing.xxl)
            }
            .scrollIndicators(.hidden)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .scrollDismissesKeyboard(.interactively)
        }
        .safeAreaBar(edge: .top, spacing: 0) {
            topBar
        }
        .safeAreaBar(edge: .bottom, spacing: 0) {
            footer
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .task {
            await model.loadIfNeeded()
        }
        .onChange(of: model.completionMessage) { _, message in
            guard let message else { return }
            dismiss()
            onCompleted(message)
        }
        .sheet(isPresented: $isSalesOrderPickerPresented) {
            InvoiceSalesOrderPickerSheet(
                service: session.salesOrders,
                ownerUserID: model.ownerUserID,
                selectedOrderID: model.selectedSalesOrder?.id,
                onUnauthorized: { @MainActor in
                    session.handleSessionExpiry()
                },
                onConfirm: { item in
                    model.selectSalesOrder(item)
                }
            )
        }
        .sheet(isPresented: $isVerifyPresented, onDismiss: {
            verifyLinkOpened = false
        }) {
            InvoiceBuyerVerificationSheet(
                buyerName: model.form.buyerName,
                buyerTaxID: model.form.buyerTaxID,
                linkURL: InvoiceRequestLogic.companyLookupURL(taxID: model.form.buyerTaxID),
                linkOpened: $verifyLinkOpened,
                onOpenLink: {
                    if let url = InvoiceRequestLogic.companyLookupURL(taxID: model.form.buyerTaxID) {
                        openURL(url)
                    }
                    verifyLinkOpened = true
                },
                onConfirm: {
                    model.setBuyerVerified(true)
                    isVerifyPresented = false
                    verifyLinkOpened = false
                },
                onRefill: {
                    model.clearBuyerInfo()
                    isVerifyPresented = false
                    verifyLinkOpened = false
                }
            )
        }
        .alert("确认提交开票申请？", isPresented: $isConfirmPresented) {
            Button("继续编辑", role: .cancel) {}
            Button("确认") {
                Task { await performSubmit(duplicateAcknowledged: false) }
            }
        } message: {
            Text(model.confirmationMessage)
        }
        .alert("存在信息完全一致的申请单", isPresented: $isDuplicatePresented) {
            Button("继续编辑", role: .cancel) {
                duplicateItems = []
            }
            Button("确认并提交") {
                Task { await performSubmit(duplicateAcknowledged: true) }
            }
        } message: {
            Text(
                "以下申请单的抬头、统编、营业税与总计与本次提交完全一致；确认后仍可提交。\n"
                    + duplicateItems.map { "\($0.invoiceNo) · \($0.statusTitle) · \($0.date)" }.joined(separator: "\n")
            )
        }
        .alert("放弃当前开票申请？", isPresented: $isDiscardPresented) {
            Button("继续编辑", role: .cancel) {}
            Button("确认放弃", role: .destructive) {
                dismiss()
            }
        } message: {
            Text("离开后已填写的开票信息不会保留。")
        }
        .tint(AppColor.ink)
    }

    // MARK: - 顶栏与底栏

    private var topBar: some View {
        ZStack {
            Text(model.pageTitle)
                .font(AppTypography.sectionTitle.weight(.medium))
                .foregroundStyle(AppColor.ink)
                .accessibilityAddTraits(.isHeader)

            HStack {
                QsGlassIconButton(
                    systemImage: "chevron.left",
                    accessibilityLabel: "返回",
                    isDisabled: !model.canClose
                ) {
                    handleBack()
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.vertical, AppSpacing.sm)
        .frame(maxWidth: .infinity)
    }

    private func handleBack() {
        guard model.canClose else { return }
        if model.hasUnsavedChanges {
            isDiscardPresented = true
        }
        else {
            dismiss()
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
                        isDisabled: model.isSubmitDisabled
                    ) {
                        handleSubmitTapped()
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.sm)
                .padding(.bottom, AppSpacing.sm)
            }
        }
        else {
            QsSheetFooterBar {
                HStack(spacing: AppSpacing.sm) {
                    QsSecondaryButton("取消", isDisabled: model.isSubmitting) {
                        handleBack()
                    }
                    .frame(maxWidth: .infinity)

                    QsPrimaryButton(
                        model.submitButtonTitle,
                        isLoading: model.isSubmitting,
                        isDisabled: model.isSubmitDisabled
                    ) {
                        handleSubmitTapped()
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.sm)
                .padding(.bottom, AppSpacing.sm)
            }
        }
    }

    // MARK: - 内容

    @ViewBuilder
    private var content: some View {
        if model.isLoadingRefill {
            QsLoadingView("正在加载开票申请…")
                .frame(maxWidth: .infinity)
                .padding(.top, AppSpacing.xxl)
        }
        else if let loadError = model.loadErrorMessage {
            QsErrorBanner(loadError, retryTitle: "重试", onRetry: {
                Task { await model.retryLoadRefill() }
            })
            .padding(.top, AppSpacing.xl)
        }
        else {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                if let reason = model.returnedReason, !reason.isEmpty {
                    SalesOrderFormNotice(
                        style: .danger,
                        message: "财务退回了这张申请单，请按原因修改后重新提交\n退回原因：\(reason)"
                    )
                }
                if let error = model.errorMessage {
                    SalesOrderFormNotice(style: model.isOutcomeUnknown ? .warning : .danger, message: error)
                }
                else if model.fieldError != nil {
                    SalesOrderFormNotice(style: .danger, message: "请检查标红字段后重试。")
                }
                buyerSection
                salesOrderSection
                linesSection
                remarksSection
                recipientSection
                costSection
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - 抬头信息

    private var buyerSection: some View {
        SalesOrderFormSection(title: "抬头信息") {
            SalesOrderCompactInput(
                label: "抬头名称",
                text: Binding(
                    get: { model.form.buyerName },
                    set: { model.setBuyerName($0) }
                ),
                placeholder: "必填",
                errorMessage: buyerNameError,
                isDisabled: model.isFormLocked
            )
            SalesOrderCompactInput(
                label: "统一编号",
                text: Binding(
                    get: { model.form.buyerTaxID },
                    set: { model.setBuyerTaxID($0) }
                ),
                placeholder: "8 位数字",
                keyboardType: .numberPad,
                errorMessage: buyerTaxIDError,
                isDisabled: model.isFormLocked
            )
            VStack(alignment: .leading, spacing: 6) {
                Toggle(isOn: Binding(
                    get: { model.form.buyerVerified },
                    set: { next in
                        if next {
                            guard model.canVerifyBuyer else { return }
                            verifyLinkOpened = false
                            isVerifyPresented = true
                        }
                        else {
                            model.setBuyerVerified(false)
                        }
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("开票主体信息核验")
                            .font(AppTypography.caption.weight(.medium))
                            .foregroundStyle(AppColor.ink)
                        Text("打开前先到工商登记查询页核对抬头与统一编号")
                            .font(AppTypography.captionSmall)
                            .foregroundStyle(AppColor.titanium2Text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .tint(AppColor.brand)
                .disabled(model.isFormLocked || !model.canVerifyBuyer)
                .opacity((model.isFormLocked || !model.canVerifyBuyer) ? 0.55 : 1)
                .frame(minHeight: AppControlSize.minimumTouchTarget)

                if model.form.buyerVerified {
                    Text("已核验")
                        .font(AppTypography.captionSmall.weight(.medium))
                        .foregroundStyle(AppColor.brand)
                }
                else if model.showsPersonalBuyerHint {
                    Text("个人抬头（00000000）无需核验")
                        .font(AppTypography.captionSmall)
                        .foregroundStyle(AppColor.titanium2Text)
                }
                if let error = buyerVerifiedError {
                    QsInlineError(error)
                }
            }
        }
    }

    private var buyerNameError: String? {
        model.fieldError == .buyerName ? "请填写抬头名称（最多 200 字）" : nil
    }

    private var buyerTaxIDError: String? {
        model.fieldError == .buyerTaxID ? "统一编号必须是 8 位数字" : nil
    }

    private var buyerVerifiedError: String? {
        model.fieldError == .buyerVerified ? "请先完成开票主体信息核验" : nil
    }

    // MARK: - 关联销售单

    private var salesOrderSection: some View {
        SalesOrderFormSection(
            title: "关联销售单",
            subtitle: "只能选择开票申请人本人出单的销售单；可先留空稍后关联，不校验金额。"
        ) {
            if let selected = model.selectedSalesOrder {
                selectedSalesOrderTile(selected)
            }
            else {
                HStack(alignment: .center, spacing: AppSpacing.sm) {
                    Text("暂未关联销售单")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                    Spacer(minLength: 0)
                    QsSecondaryButton(
                        "选择销售单",
                        systemImage: "link",
                        isDisabled: model.isFormLocked
                    ) {
                        isSalesOrderPickerPresented = true
                    }
                }
                .padding(AppSpacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    AppColor.tile,
                    in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                )
            }
        }
    }

    private func selectedSalesOrderTile(_ selected: InvoiceRequestSelectedSalesOrder) -> some View {
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(alignment: .top, spacing: AppSpacing.sm) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(selected.orderNo)
                        .font(AppTypography.captionData.weight(.semibold))
                        .foregroundStyle(AppColor.ink)
                        .lineLimit(1)
                    HStack(spacing: 4) {
                        Text(InvoiceRequestLogic.displayText(selected.customerName))
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                            .lineLimit(1)
                        if let status = selected.orderStatusTitle, !status.isEmpty {
                            Text("· \(status)")
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.titanium)
                                .lineLimit(1)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: AppSpacing.sm) {
                QsSecondaryButton("更换销售单", isDisabled: model.isFormLocked) {
                    isSalesOrderPickerPresented = true
                }
                QsSecondaryButton("清空关联", isDisabled: model.isFormLocked) {
                    model.clearSalesOrder()
                }
            }
        }
        .padding(AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.tile, in: shape)
        .overlay {
            shape.strokeBorder(AppColor.hair, lineWidth: 0.75)
        }
    }

    // MARK: - 明细

    private var linesSection: some View {
        SalesOrderFormSection(title: "明细", subtitle: "一单最多 5 个明细行") {
            if linesError {
                QsInlineError("明细需为 1–5 行")
            }
            ForEach(Array(model.form.lines.indices), id: \.self) { index in
                lineEditor(index)
            }
            QsSecondaryButton(
                "添加一行（\(model.form.lines.count)/\(InvoiceRequestLogic.lineLimit)）",
                systemImage: "list.bullet.badge.plus",
                isDisabled: model.isFormLocked || !InvoiceRequestLogic.canAddLine(count: model.form.lines.count)
            ) {
                model.addLine()
            }
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                HStack(alignment: .top, spacing: AppSpacing.sm) {
                    amountTile(
                        title: "销售额合计",
                        value: InvoiceRequestLogic.formatTWD(model.totals.salesAmount)
                    )
                    amountTile(
                        title: "营业税应税（× 5%）",
                        value: InvoiceRequestLogic.formatTWD(model.totals.taxAmount)
                    )
                }
                totalField
                Text("金额 = 数量 × 单价，系统自动计算；按 5% 校验，允许 ±0.5 元舍入差。")
                    .font(AppTypography.captionSmall)
                    .foregroundStyle(AppColor.titanium2Text)
                    .fixedSize(horizontal: false, vertical: true)
                if totalErrorVisible {
                    QsInlineError("总计与明细税额的偏差超过 0.5 元，请核对总计或调整单价")
                }
                else if model.totals.taxAdjusted {
                    Text("税额已按票面总计吸收舍入差")
                        .font(AppTypography.captionSmall)
                        .foregroundStyle(AppColor.titanium2Text)
                }
            }
        }
    }

    private var linesError: Bool {
        model.fieldError == .lines
    }

    private func lineEditor(_ index: Int) -> some View {
        let line = model.form.lines[index]
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        let lineAmount: String? = {
            guard model.totals.lineAmounts.indices.contains(index) else { return nil }
            return model.totals.lineAmounts[index]
        }()
        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                Text("第 \(index + 1) 行")
                    .font(AppTypography.caption.weight(.medium))
                    .foregroundStyle(AppColor.titanium)
                Spacer(minLength: 0)
                Button {
                    model.removeLine(index: index)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(
                            (model.isFormLocked || !InvoiceRequestLogic.canRemoveLine(count: model.form.lines.count))
                                ? AppColor.titanium2Text
                                : AppColor.destructive
                        )
                        .frame(width: AppControlSize.minimumTouchTarget, height: AppControlSize.minimumTouchTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(model.isFormLocked || !InvoiceRequestLogic.canRemoveLine(count: model.form.lines.count))
                .accessibilityLabel("删除第 \(index + 1) 行")
            }

            SalesOrderCompactInput(
                label: "品名",
                text: Binding(
                    get: { model.form.lines.indices.contains(index) ? model.form.lines[index].productName : "" },
                    set: { model.updateLineProductName(index: index, value: $0) }
                ),
                placeholder: "若无特殊要求，请填写：机械设备",
                errorMessage: lineProductNameError(index),
                isDisabled: model.isFormLocked
            )

            HStack(alignment: .top, spacing: AppSpacing.sm) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("数量")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                    HStack(spacing: AppSpacing.xs) {
                        quantityStepButton(systemImage: "minus", label: "减少数量", disabled: model.isFormLocked || (InvoiceRequestLogic.parsePositiveInteger(line.quantity) ?? 0) <= 1) {
                            model.stepLineQuantity(index: index, delta: -1)
                        }
                        TextField("1", text: Binding(
                            get: { model.form.lines.indices.contains(index) ? model.form.lines[index].quantity : "" },
                            set: { model.updateLineQuantity(index: index, value: $0) }
                        ))
                        .font(AppTypography.body.monospacedDigit())
                        .foregroundStyle(AppColor.ink)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.center)
                        .disabled(model.isFormLocked)
                        .frame(minWidth: 52, minHeight: AppControlSize.inputHeight)
                        .background(
                            AppColor.tile,
                            in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                                .strokeBorder(lineQuantityError(index) == nil ? AppColor.hair : AppColor.destructive, lineWidth: lineQuantityError(index) == nil ? 1 : 1.5)
                        }
                        .opacity(model.isFormLocked ? 0.55 : 1)
                        .accessibilityLabel("第 \(index + 1) 行数量")
                        quantityStepButton(systemImage: "plus", label: "增加数量", disabled: model.isFormLocked || (InvoiceRequestLogic.parsePositiveInteger(line.quantity) ?? 0) >= InvoiceRequestLogic.quantityMax) {
                            model.stepLineQuantity(index: index, delta: 1)
                        }
                    }
                    if let error = lineQuantityError(index) {
                        QsInlineError(error)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                SalesOrderCompactInput(
                    label: "单价（未税）",
                    text: Binding(
                        get: { model.form.lines.indices.contains(index) ? model.form.lines[index].unitPrice : "" },
                        set: { model.updateLineUnitPrice(index: index, value: $0) }
                    ),
                    placeholder: "0",
                    keyboardType: .numberPad,
                    errorMessage: lineUnitPriceError(index),
                    isDisabled: model.isFormLocked
                )
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                Text("金额")
                    .font(AppTypography.captionSmall)
                    .foregroundStyle(AppColor.titanium2Text)
                Spacer(minLength: 0)
                Text(InvoiceRequestLogic.formatTWD(lineAmount))
                    .font(AppTypography.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(AppColor.ink)
            }
        }
        .padding(AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.tile, in: shape)
        .overlay {
            shape.strokeBorder(AppColor.hair, lineWidth: 0.75)
        }
    }

    private func quantityStepButton(
        systemImage: String,
        label: String,
        disabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(disabled ? AppColor.titanium2Text : AppColor.ink)
                .frame(width: 36, height: AppControlSize.inputHeight)
                .background(
                    AppColor.surface,
                    in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                        .strokeBorder(AppColor.hair, lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.55 : 1)
        .accessibilityLabel(label)
    }

    private func amountTile(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
                .lineLimit(2)
            Text(value)
                .font(AppTypography.secondary.weight(.semibold).monospacedDigit())
                .foregroundStyle(AppColor.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            AppColor.tile,
            in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        )
    }

    private var totalErrorVisible: Bool {
        model.totals.totalInvalid || model.fieldError == .totalAmount
    }

    private var totalField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("总计（含税）")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
            HStack(spacing: AppSpacing.xs) {
                Text("TWD")
                    .font(AppTypography.caption.monospacedDigit())
                    .foregroundStyle(AppColor.titanium2Text)
                TextField("0", text: Binding(
                    get: { model.form.totalAmount },
                    set: { model.setTotalAmount($0) }
                ))
                .font(AppTypography.secondary.weight(.semibold).monospacedDigit())
                .foregroundStyle(AppColor.ink)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .disabled(model.isFormLocked)
            }
            .padding(.horizontal, AppSpacing.md)
            .frame(maxWidth: .infinity, minHeight: AppControlSize.inputHeight, alignment: .leading)
            .background(
                AppColor.tile,
                in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                    .strokeBorder(totalErrorVisible ? AppColor.destructive : AppColor.hair, lineWidth: totalErrorVisible ? 1.5 : 1)
            }
            .opacity(model.isFormLocked ? 0.55 : 1)
            .accessibilityLabel("总计（含税）")
            Text("含税总计，按票面填写；留空则按明细自动计算")
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func lineProductNameError(_ index: Int) -> String? {
        guard case .lineProductName(let target) = model.fieldError, target == index else { return nil }
        return "请填写品名"
    }

    private func lineQuantityError(_ index: Int) -> String? {
        guard case .lineQuantity(let target) = model.fieldError, target == index else { return nil }
        return "请输入 1–1000000 的正整数"
    }

    private func lineUnitPriceError(_ index: Int) -> String? {
        guard case .lineUnitPrice(let target) = model.fieldError, target == index else { return nil }
        return "请输入正整数单价"
    }

    // MARK: - 备注

    private var remarksSection: some View {
        SalesOrderFormSection(title: "备注") {
            VStack(alignment: .leading, spacing: 4) {
                SalesOrderCompactInput(
                    label: "发票备注",
                    text: Binding(
                        get: { model.form.invoiceRemark },
                        set: { model.setInvoiceRemark($0) }
                    ),
                    placeholder: "选填",
                    isDisabled: model.isFormLocked
                )
                Text("会随开票申请通知一并发送")
                    .font(AppTypography.captionSmall)
                    .foregroundStyle(AppColor.titanium2Text)
            }
            VStack(alignment: .leading, spacing: 4) {
                SalesOrderCompactInput(
                    label: "申请单备注",
                    text: Binding(
                        get: { model.form.internalRemark },
                        set: { model.setInternalRemark($0) }
                    ),
                    placeholder: "选填",
                    isDisabled: model.isFormLocked
                )
                Text("仅内部可见，不随通知发送")
                    .font(AppTypography.captionSmall)
                    .foregroundStyle(AppColor.titanium2Text)
            }
        }
    }

    // MARK: - 寄送信息

    private var recipientSection: some View {
        SalesOrderFormSection(title: "寄送信息") {
            SalesOrderCompactInput(
                label: "寄送姓名",
                text: Binding(
                    get: { model.form.recipientName },
                    set: { model.setRecipientName($0) }
                ),
                placeholder: "必填",
                errorMessage: recipientNameError,
                isDisabled: model.isFormLocked
            )
            VStack(alignment: .leading, spacing: 4) {
                SalesOrderCompactInput(
                    label: "寄送电话",
                    text: Binding(
                        get: { model.form.recipientPhone },
                        set: { model.setRecipientPhone($0) }
                    ),
                    placeholder: "必填",
                    keyboardType: .phonePad,
                    errorMessage: recipientPhoneError,
                    isDisabled: model.isFormLocked
                )
                Text("可填写多个号码，不做格式校验")
                    .font(AppTypography.captionSmall)
                    .foregroundStyle(AppColor.titanium2Text)
            }
            SalesOrderCompactInput(
                label: "寄送地址",
                text: Binding(
                    get: { model.form.recipientAddress },
                    set: { model.setRecipientAddress($0) }
                ),
                placeholder: "必填",
                errorMessage: recipientAddressError,
                isDisabled: model.isFormLocked
            )
        }
    }

    private var recipientNameError: String? {
        model.fieldError == .recipientName ? "请填写寄送姓名" : nil
    }

    private var recipientPhoneError: String? {
        model.fieldError == .recipientPhone ? "请填写寄送电话" : nil
    }

    private var recipientAddressError: String? {
        model.fieldError == .recipientAddress ? "请填写寄送地址" : nil
    }

    // MARK: - 预估成本

    private var costSection: some View {
        SalesOrderFormSection(title: "预估成本") {
            HStack(alignment: .top, spacing: AppSpacing.sm) {
                costTile(
                    title: "成本计费费率",
                    value: "\(InvoiceRequestLogic.serviceFeeRatePercent)%"
                )
                costTile(
                    title: "挂号信邮寄费",
                    value: InvoiceRequestLogic.formatCNY(String(InvoiceRequestLogic.mailingFeeCNY))
                )
                costTile(
                    title: "预估发票成本",
                    value: InvoiceRequestLogic.formatCNY(model.estimatedCostCNY),
                    highlighted: true
                )
            }
            if !model.costHint.isEmpty {
                Text(model.costHint)
                    .font(AppTypography.captionSmall)
                    .foregroundStyle(AppColor.titanium2Text)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func costTile(title: String, value: String, highlighted: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
                .lineLimit(2)
            Text(value)
                .font(AppTypography.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(highlighted ? AppColor.brand : AppColor.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(AppSpacing.sm)
        .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
        .background(
            highlighted ? AppColor.brandWash : AppColor.tile,
            in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                .strokeBorder(highlighted ? AppColor.brandBorder : AppColor.hair, lineWidth: 0.75)
        }
    }

    // MARK: - 提交动作

    private func handleSubmitTapped() {
        if model.isOutcomeUnknown {
            Task { await performSubmit(duplicateAcknowledged: false) }
            return
        }
        guard model.validateForSubmit() else { return }
        isConfirmPresented = true
    }

    private func performSubmit(duplicateAcknowledged: Bool) async {
        let outcome = await model.submit(duplicateAcknowledged: duplicateAcknowledged)
        switch outcome {
        case .success:
            break
        case .duplicate(let items):
            duplicateItems = items
            isDuplicatePresented = true
        case .failed:
            break
        }
    }
}
