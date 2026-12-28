import Auth
import DesignSystem
import SalesOrders
import SwiftUI

/// 编辑销售订单页：订单信息与产品两个页签独立加载与保存。
///
/// 订单信息任何状态可改；产品页签仅在已确认且海运前四状态可用，产品保存前展示金额预览与定金减少确认。
struct SalesOrderEditView: View {
    let orderID: String
    let session: AppSession
    let context: AuthContext
    let onOrderChanged: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var model: SalesOrderEditModel
    @State private var isDatePickerPresented = false
    @State private var isRegionPickerPresented = false
    @State private var isProductPickerPresented = false
    @State private var duplicateProductLineID: String?
    @State private var duplicateProductName = ""
    @State private var isDiscardAlertPresented = false

    init(
        orderID: String,
        session: AppSession,
        context: AuthContext,
        onOrderChanged: @escaping () -> Void
    ) {
        self.orderID = orderID
        self.session = session
        self.context = context
        self.onOrderChanged = onOrderChanged
        _model = State(initialValue: SalesOrderEditModel(
            orderID: orderID,
            service: session.salesOrders,
            onUnauthorized: { @MainActor in
                session.handleSessionExpiry()
            },
            onOrderChanged: onOrderChanged
        ))
    }

    private var isBusy: Bool {
        model.isSavingInfo || model.isSavingProducts
    }

    var body: some View {
        ZStack {
            AirBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    switch model.tab {
                    case .info:
                        infoContent
                    case .products:
                        productsContent
                    }
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.sm)
                .padding(.bottom, AppSpacing.xl)
            }
            .scrollIndicators(.hidden)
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
        .sheet(isPresented: $isDatePickerPresented) {
            SalesOrderDatePickerSheet(
                title: "出单日期",
                dateString: Binding(
                    get: { model.infoDraft?.orderDate ?? "" },
                    set: { value in
                        guard model.canEditInfo, var draft = model.infoDraft else { return }
                        draft.orderDate = value
                        model.infoDraft = draft
                        model.clearInfoErrors([.orderDate])
                    }
                )
            )
        }
        .sheet(isPresented: $isRegionPickerPresented) {
            SalesOrderRegionPickerSheet(
                initial: model.infoDraft?.region ?? SalesOrderRegionSelection(),
                service: session.salesOrders,
                onUnauthorized: {
                    session.handleSessionExpiry()
                },
                onSelect: { selection in
                    guard model.canEditInfo, var draft = model.infoDraft else { return }
                    draft.region = selection
                    model.infoDraft = draft
                    model.clearInfoErrors([.region, .addressDetail])
                }
            )
        }
        .sheet(isPresented: $isProductPickerPresented) {
            if let productContext = model.productContext {
                SalesOrderProductPickerSheet(
                    context: .edit(orderID: orderID, currency: productContext.order.currency),
                    service: session.salesOrders,
                    imageStore: session.salesOrderImages,
                    onUnauthorized: {
                        session.handleSessionExpiry()
                    },
                    onSelect: { option in
                        if let lineID = model.existingCatalogLineID(for: option.id) {
                            duplicateProductLineID = lineID
                            duplicateProductName = option.name
                        }
                        else {
                            _ = model.addCatalogProduct(option)
                        }
                    }
                )
            }
        }
        .alert("产品已存在", isPresented: duplicateAlertBinding) {
            Button("取消", role: .cancel) {
                duplicateProductLineID = nil
            }
            Button("增加数量") {
                if let lineID = duplicateProductLineID {
                    model.incrementProductQuantity(id: lineID)
                }
                duplicateProductLineID = nil
            }
        } message: {
            Text("「\(duplicateProductName)」已在产品明细中，是否增加 1 件？")
        }
        .alert(
            "确认保存产品修改",
            isPresented: Binding(
                get: { model.productSavePrompt != nil },
                set: { _ in }
            )
        ) {
            Button("返回修改", role: .cancel) {
                model.cancelProductSavePrompt()
            }
            Button(model.productSavePrompt?.confirmTitle ?? "确认保存") {
                Task { await model.confirmProductSave() }
            }
        } message: {
            Text(model.productSavePrompt?.message ?? "")
        }
        .alert("放弃未保存的修改？", isPresented: $isDiscardAlertPresented) {
            Button("继续编辑", role: .cancel) {}
            Button("放弃", role: .destructive) {
                dismiss()
            }
        } message: {
            Text("返回后当前未保存的修改不会保留。")
        }
        .tint(AppColor.ink)
    }

    // MARK: - 顶栏与页签

    private var topBar: some View {
        VStack(spacing: AppSpacing.sm) {
            ZStack {
                VStack(spacing: 2) {
                    Text("编辑订单")
                        .font(AppTypography.sectionTitle.weight(.medium))
                        .foregroundStyle(AppColor.ink)
                        .accessibilityAddTraits(.isHeader)
                    if let orderNo = model.context?.orderNo ?? model.productContext?.order.orderNo {
                        Text(orderNo)
                            .font(AppTypography.caption.monospaced())
                            .foregroundStyle(AppColor.titanium)
                    }
                }

                HStack {
                    QsGlassIconButton(
                        systemImage: "chevron.left",
                        accessibilityLabel: "返回"
                    ) {
                        handleBack()
                    }
                    .opacity(isBusy ? 0.4 : 1)
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.sm)

            QsSegmentedTabs(
                options: [
                    QsSegmentedTabOption(title: SalesOrderEditTab.info.title, value: SalesOrderEditTab.info),
                    QsSegmentedTabOption(title: SalesOrderEditTab.products.title, value: SalesOrderEditTab.products),
                ],
                selection: Binding(
                    get: { model.tab },
                    set: { newTab in
                        guard model.tab != newTab, !isBusy else { return }
                        Task { await model.selectTab(newTab) }
                    }
                ),
                layout: .equalWidth,
                style: .light,
                isDisabled: model.context == nil || isBusy
            )
            .padding(.horizontal, AppSpacing.pageHorizontal)
        }
        .padding(.bottom, AppSpacing.sm)
    }

    private func handleBack() {
        guard !isBusy else { return }
        if model.productSavePrompt != nil {
            model.cancelProductSavePrompt()
        }
        if model.hasUnsavedChanges {
            isDiscardAlertPresented = true
        }
        else {
            dismiss()
        }
    }

    @ViewBuilder
    private var footer: some View {
        switch model.tab {
        case .info:
            if model.context != nil, model.infoDraft != nil {
                QsSheetFooterBar {
                    QsPrimaryButton(
                        "保存订单信息",
                        isLoading: model.isSavingInfo,
                        isDisabled: !model.canSaveInfo
                    ) {
                        Task { await model.saveInfo() }
                    }
                    .padding(.horizontal, AppSpacing.pageHorizontal)
                    .padding(.top, AppSpacing.md)
                    .padding(.bottom, AppSpacing.sm)
                }
            }
        case .products:
            if model.productContext != nil, model.productUnavailableReason == nil {
                QsSheetFooterBar {
                    QsPrimaryButton(
                        "检查并确认修改",
                        isLoading: model.isSavingProducts,
                        isDisabled: !model.canEditProductFields
                    ) {
                        model.requestProductSave()
                    }
                    .padding(.horizontal, AppSpacing.pageHorizontal)
                    .padding(.top, AppSpacing.md)
                    .padding(.bottom, AppSpacing.sm)
                }
            }
        }
    }

    // MARK: - 订单信息页签

    @ViewBuilder
    private var infoContent: some View {
        if model.isLoadingContext, model.context == nil {
            QsLoadingView("正在加载订单资料…")
                .frame(maxWidth: .infinity)
                .padding(.top, AppSpacing.xxl)
        }
        else if model.context == nil {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                QsErrorBanner(
                    model.infoErrorMessage ?? "订单编辑资料加载失败",
                    onRetry: {
                        Task { await model.loadEditContext() }
                    }
                )
            }
        }
        else if let editContext = model.context, let draft = model.infoDraft {
            if let riskMessage = riskNotice(for: editContext) {
                SalesOrderFormNotice(style: .info, message: riskMessage)
            }
            if let success = model.infoSuccessMessage {
                SalesOrderFormNotice(style: .success, message: success)
            }
            if let conflict = model.infoConflictMessage {
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    SalesOrderFormNotice(style: .warning, message: conflict)
                    QsSecondaryButton("重新加载最新数据") {
                        Task { await model.loadEditContext() }
                    }
                }
            }
            if let error = model.infoErrorMessage {
                QsErrorBanner(error, onDismiss: {
                    model.dismissInfoMessages()
                })
            }

            SalesOrderFormSection(title: "客户信息") {
                QsTextField(
                    "客户姓名（最多 24 字）",
                    text: infoBinding(\.name, clearing: .name),
                    placeholder: "请输入客户姓名",
                    errorMessage: model.infoError(.name),
                    isDisabled: !model.canEditInfo
                )
                QsTextField(
                    "客户电话",
                    text: infoBinding(\.phone, clearing: .phone),
                    placeholder: "请输入联系电话",
                    errorMessage: model.infoError(.phone),
                    isDisabled: !model.canEditInfo,
                    keyboardType: .phonePad
                )
                QsTextField(
                    "客户FB名称（选填）",
                    text: infoBinding(\.fbName, clearing: .fbName),
                    placeholder: "请输入 Facebook 名称",
                    errorMessage: model.infoError(.fbName),
                    isDisabled: !model.canEditInfo
                )
                QsTextField(
                    "客户LINE名称（选填）",
                    text: infoBinding(\.lineName, clearing: .lineName),
                    placeholder: "请输入 LINE 名称",
                    errorMessage: model.infoError(.lineName),
                    isDisabled: !model.canEditInfo
                )
            }

            SalesOrderFormSection(title: "地址信息") {
                SalesOrderFormSelectField(
                    title: "三级地区",
                    value: draft.region.displayText,
                    placeholder: "请选择国家/地区/省/市",
                    errorMessage: model.infoError(.region),
                    isDisabled: !model.canEditInfo,
                    isRequired: true
                ) {
                    isRegionPickerPresented = true
                }

                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    SalesOrderActionFieldHeader(
                        title: "详细地址",
                        count: draft.addressDetail.unicodeScalars.count,
                        maxLength: SalesOrderEditingSupport.maxAddressLength,
                        isRequired: true
                    )
                    Text("保存时会移除全部空白；请勿重复填写已选地区，重复时服务端会拒绝保存。")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .fixedSize(horizontal: false, vertical: true)
                    SalesOrderActionTextArea(
                        placeholder: "请输入详细地址",
                        text: infoBinding(\.addressDetail, clearing: [.addressDetail, .region]),
                        maxLength: SalesOrderEditingSupport.maxAddressLength,
                        minHeight: 96,
                        isDisabled: !model.canEditInfo
                    )
                    if let error = model.infoError(.addressDetail) {
                        QsInlineError(error)
                    }
                }
            }

            SalesOrderFormSection(title: "出单信息") {
                SalesOrderFormSelectField(
                    title: "出单日期",
                    value: draft.orderDate,
                    placeholder: "请选择出单日期",
                    errorMessage: model.infoError(.orderDate),
                    isDisabled: !model.canEditInfo,
                    isRequired: true
                ) {
                    isDatePickerPresented = true
                }

                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    SalesOrderActionFieldHeader(
                        title: "订单备注（留空即清空）",
                        count: draft.remark.unicodeScalars.count,
                        maxLength: SalesOrderEditingSupport.maxRemarkLength
                    )
                    SalesOrderActionTextArea(
                        placeholder: "请输入订单备注",
                        text: infoBinding(\.remark, clearing: .remark),
                        maxLength: SalesOrderEditingSupport.maxRemarkLength,
                        minHeight: 90,
                        isDisabled: !model.canEditInfo
                    )
                    if let error = model.infoError(.remark) {
                        QsInlineError(error)
                    }
                }

                Text("修改出单日期只影响列表的日期筛选与展示，不会改变已生成的凭证、对账与通知；定金与尾款拆分暂未提供页面入口，产品总额下降时系统会自动下调定金并要求确认。")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                    .fixedSize(horizontal: false, vertical: true)
            }

            SalesOrderFormSection(
                title: "修改原因",
                subtitle: "必填，进入变更记录与审计"
            ) {
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    SalesOrderActionFieldHeader(
                        title: "修改原因",
                        count: draft.reason.unicodeScalars.count,
                        maxLength: SalesOrderEditingSupport.maxReasonLength,
                        isRequired: true
                    )
                    SalesOrderActionTextArea(
                        placeholder: "请填写本次修改原因",
                        text: infoBinding(\.reason, clearing: .reason),
                        maxLength: SalesOrderEditingSupport.maxReasonLength,
                        minHeight: 84,
                        isDisabled: !model.canEditInfo
                    )
                    if let error = model.infoError(.reason) {
                        QsInlineError(error)
                    }
                }
            }
        }
    }

    private func riskNotice(for context: SalesOrderEditContext) -> String? {
        switch context.orderStatus {
        case .cancelled:
            return "该订单已取消：修改客户或出单信息只改变系统内的展示与检索，不会改变已生成的凭证、对账与通知。"
        case .terminated:
            return "该订单已终止：修改客户或出单信息只改变系统内的展示与检索，不会改变已生成的凭证、对账与通知。"
        case .completed:
            return "该订单已完成：修改客户或出单信息不会改变已发生的物流、装柜与对账事实。"
        default:
            if context.fulfillmentStatus == .signed {
                return "该订单已签收：修改客户或出单信息不会改变已发生的物流、装柜与对账事实。"
            }
            return nil
        }
    }

    private func infoBinding(
        _ keyPath: WritableKeyPath<SalesOrderInfoEditDraft, String>,
        clearing fields: SalesOrderInfoEditField...
    ) -> Binding<String> {
        infoBinding(keyPath, clearing: fields)
    }

    private func infoBinding(
        _ keyPath: WritableKeyPath<SalesOrderInfoEditDraft, String>,
        clearing fields: [SalesOrderInfoEditField]
    ) -> Binding<String> {
        Binding(
            get: { model.infoDraft?[keyPath: keyPath] ?? "" },
            set: { value in
                guard model.canEditInfo, var draft = model.infoDraft else { return }
                draft[keyPath: keyPath] = value
                model.infoDraft = draft
                model.clearInfoErrors(fields)
            }
        )
    }

    // MARK: - 产品页签

    @ViewBuilder
    private var productsContent: some View {
        if let unavailableReason = model.productUnavailableReason {
            QsEmptyState(
                title: "不能修改产品",
                message: unavailableReason,
                systemImage: "lock"
            )
            .padding(.top, AppSpacing.xxl)
        }
        else if model.isLoadingProductContext, model.productContext == nil {
            QsLoadingView("正在加载产品编辑数据…")
                .frame(maxWidth: .infinity)
                .padding(.top, AppSpacing.xxl)
        }
        else if model.productContext == nil {
            QsErrorBanner(
                model.productErrorMessage ?? "产品编辑资料加载失败",
                onRetry: {
                    Task { await model.reloadProductContext() }
                }
            )
        }
        else if let productContext = model.productContext {
            if let success = model.productSuccessMessage {
                SalesOrderFormNotice(style: .success, message: success)
            }
            if let conflict = model.productConflictMessage {
                QsErrorBanner(conflict, retryTitle: "重新加载产品数据", onRetry: {
                    Task { await model.reloadProductContext() }
                })
            }
            if let error = model.productErrorMessage {
                QsErrorBanner(
                    error,
                    retryTitle: "重新加载产品数据",
                    onRetry: {
                        Task { await model.reloadProductContext() }
                    },
                    onDismiss: {
                        model.dismissProductMessages()
                    }
                )
            }

            SalesOrderFormSection(title: "当前订单金额") {
                keyValueRow("销售总价", SalesOrderFormFormatting.amount(
                    productContext.amounts.agreedTotalAmount,
                    currency: productContext.order.currency
                ))
                keyValueRow("已收款", SalesOrderFormFormatting.amount(
                    productContext.amounts.paidAmount,
                    currency: productContext.order.currency
                ))
                keyValueRow("未结金额", SalesOrderFormFormatting.amount(
                    productContext.amounts.outstandingAmount,
                    currency: productContext.order.currency
                ))
                keyValueRow("定金 / 尾款", depositBalanceText(productContext))
            }

            SalesOrderFormSection(
                title: "产品明细",
                subtitle: "共 \(model.productDraft.lines.count) 行 · 最多 100 行；存在有效采购的产品不可删除且数量不能低于已采购数量。"
            ) {
                if model.productDraft.lines.isEmpty {
                    Text("当前没有产品明细，请添加产品")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, AppSpacing.lg)
                        .qsInnerTile(cornerRadius: 12)
                }
                else {
                    VStack(alignment: .leading, spacing: AppSpacing.md) {
                        ForEach(model.productDraft.lines) { line in
                            SalesOrderDraftLineCard(
                                line: line,
                                currency: productContext.order.currency,
                                isNameEditable: line.existingLineID != nil || line.lineType == .custom,
                                isRemovalAllowed: line.existingLineID == nil || line.activePurchasedQuantity <= 0,
                                isEditable: model.canEditProductFields,
                                quantityMinimum: line.existingLineID != nil ? line.activePurchasedQuantity : nil,
                                errors: productLineErrors(for: line),
                                onNameChange: { value in
                                    model.updateProductLine(id: line.id, field: .name, value: value)
                                },
                                onDescriptionChange: { value in
                                    model.updateProductLine(id: line.id, field: .description, value: value)
                                },
                                onPriceChange: { value in
                                    model.updateProductLine(id: line.id, field: .actualUnitPriceAmount, value: value)
                                },
                                onQuantityChange: { value in
                                    model.updateProductLine(id: line.id, field: .quantity, value: value)
                                },
                                onIncrement: {
                                    model.incrementProductQuantity(id: line.id)
                                },
                                onDecrement: {
                                    model.decrementProductQuantity(id: line.id)
                                },
                                onRemove: {
                                    model.removeProductLine(id: line.id)
                                }
                            )
                        }
                    }
                }

                if let linesError = model.productFieldErrors[.lines] {
                    QsInlineError(linesError)
                }

                HStack(spacing: AppSpacing.sm) {
                    QsSecondaryButton(
                        "从产品库添加",
                        systemImage: "shippingbox",
                        isDisabled: !model.canEditProductFields
                    ) {
                        isProductPickerPresented = true
                    }
                    .frame(maxWidth: .infinity)

                    QsSecondaryButton(
                        "自定义产品",
                        systemImage: "plus",
                        isDisabled: !model.canEditProductFields
                    ) {
                        model.addCustomLine()
                    }
                    .frame(maxWidth: .infinity)
                }
            }

            previewSection(productContext: productContext)

            SalesOrderFormSection(
                title: "修改原因",
                subtitle: "必填，进入变更记录与审计"
            ) {
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    SalesOrderActionFieldHeader(
                        title: "修改原因",
                        count: model.productDraft.reason.unicodeScalars.count,
                        maxLength: SalesOrderEditingSupport.maxReasonLength,
                        isRequired: true
                    )
                    SalesOrderActionTextArea(
                        placeholder: "请填写本次产品修改原因",
                        text: productReasonBinding,
                        maxLength: SalesOrderEditingSupport.maxReasonLength,
                        minHeight: 84,
                        isDisabled: !model.canEditProductFields
                    )
                    if let reasonError = model.productFieldErrors[.reason] {
                        QsInlineError(reasonError)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func previewSection(productContext: SalesOrderProductEditContext) -> some View {
        SalesOrderFormSection(title: "调整预览") {
            if let preview = model.productPreview {
                let currency = productContext.order.currency
                HStack(alignment: .firstTextBaseline) {
                    Text("新销售总价")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                    Spacer(minLength: 0)
                    Text(SalesOrderFormFormatting.amount(preview.agreedTotalAmount, currency: currency))
                        .font(AppTypography.sectionTitle.weight(.semibold).monospacedDigit())
                        .foregroundStyle(AppColor.ink)
                }
                keyValueRow("明细汇总", SalesOrderFormFormatting.amount(
                    preview.lineSubtotalAmount,
                    currency: currency
                ))
                keyValueRow("金额变化", signedAmountText(preview.amountDelta, currency: currency))
                keyValueRow("新定金", SalesOrderFormFormatting.amount(
                    preview.depositDueAmount,
                    currency: currency
                ))
                keyValueRow("新尾款", SalesOrderFormFormatting.amount(
                    preview.balanceDueAmount,
                    currency: currency
                ))
                keyValueRow("新未结金额", SalesOrderFormFormatting.amount(
                    preview.outstandingAmount,
                    currency: currency
                ))
                let changeParts = [
                    preview.addedLineCount > 0 ? "新增 \(preview.addedLineCount) 行" : nil,
                    preview.changedLineCount > 0 ? "修改 \(preview.changedLineCount) 行" : nil,
                    preview.removedLineCount > 0 ? "移除 \(preview.removedLineCount) 行" : nil,
                ].compactMap { $0 }
                keyValueRow("明细变化", changeParts.isEmpty ? "无变化" : changeParts.joined(separator: "、"))
                if preview.requiresDepositReduction {
                    SalesOrderFormNotice(
                        style: .warning,
                        message: depositReductionNotice(preview, currency: currency)
                    )
                }
            }
            else {
                Text("完善产品明细与修改原因后显示调整预览")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
            }
        }
    }

    private var productReasonBinding: Binding<String> {
        Binding(
            get: { model.productDraft.reason },
            set: { value in
                guard model.canEditProductFields else { return }
                model.productDraft.reason = value
                model.clearProductErrors([.reason])
            }
        )
    }

    private func productLineErrors(for line: SalesOrderLineDraft) -> [SalesOrderLineField: String] {
        var result: [SalesOrderLineField: String] = [:]
        for field in [SalesOrderLineField.name, .description, .actualUnitPriceAmount, .quantity, .productID] {
            if let message = model.productLineError(lineID: line.id, field: field) {
                result[field] = message
            }
        }
        return result
    }

    private func keyValueRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: AppSpacing.md) {
            Text(title)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
            Spacer(minLength: 0)
            Text(value)
                .font(AppTypography.secondary.weight(.medium))
                .foregroundStyle(AppColor.ink)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func depositBalanceText(_ context: SalesOrderProductEditContext) -> String {
        let currency = context.order.currency
        let deposit = SalesOrderFormFormatting.amount(
            context.amounts.depositDueAmount,
            currency: currency
        )
        let balance = SalesOrderFormFormatting.amount(
            context.amounts.balanceDueAmount,
            currency: currency
        )
        return "\(deposit) / \(balance)"
    }

    private func depositReductionNotice(
        _ preview: SalesOrderProductEditPreview,
        currency: SalesOrderCurrency
    ) -> String {
        let reduction = SalesOrderFormFormatting.amount(
            preview.depositReductionAmount,
            currency: currency
        )
        return "销售总价下降导致定金减少 \(reduction)，保存前需要确认。"
    }

    private func signedAmountText(_ canonical: String, currency: SalesOrderCurrency) -> String {
        if canonical.hasPrefix("-") {
            let magnitude = String(canonical.dropFirst())
            return "-\(SalesOrderFormFormatting.amount(magnitude, currency: currency))"
        }
        return "+\(SalesOrderFormFormatting.amount(canonical, currency: currency))"
    }

    private var duplicateAlertBinding: Binding<Bool> {
        Binding(
            get: { duplicateProductLineID != nil },
            set: { _ in }
        )
    }
}
