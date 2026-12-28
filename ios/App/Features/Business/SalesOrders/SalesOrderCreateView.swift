import Auth
import DesignSystem
import PhotosUI
import SalesOrders
import SwiftUI

/// 新增销售订单页：四步表单（基础信息 / 客户地址 / 产品与销售 / 出单凭证）+ 最终核对 + 幂等提交。
struct SalesOrderCreateView: View {
    let session: AppSession
    let context: AuthContext
    let onCreated: (SalesOrderDetail) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var model: SalesOrderCreateModel
    @State private var isDatePickerPresented = false
    @State private var isRegionPickerPresented = false
    @State private var isProductPickerPresented = false
    @State private var duplicateProductLineID: String?
    @State private var duplicateProductName = ""
    @State private var isDiscardAlertPresented = false
    @State private var isAbandonUnknownAlertPresented = false
    @FocusState private var focusedField: String?

    init(
        currency: SalesOrderCurrency,
        session: AppSession,
        context: AuthContext,
        onCreated: @escaping (SalesOrderDetail) -> Void
    ) {
        self.session = session
        self.context = context
        self.onCreated = onCreated
        _model = State(initialValue: SalesOrderCreateModel(
            currency: currency,
            userDisplayName: context.user.displayName.isEmpty
                ? context.user.username
                : context.user.displayName,
            service: session.salesOrders,
            onUnauthorized: { @MainActor in
                session.handleSessionExpiry()
            },
            onCreated: onCreated
        ))
    }

    var body: some View {
        ZStack {
            AirBackground()

            if let createdOrder = model.createdOrder {
                successView(createdOrder)
            }
            else if model.isReviewing {
                reviewView
            }
            else {
                formView
            }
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
            await model.loadMetadataIfNeeded()
        }
        .sheet(isPresented: $isDatePickerPresented) {
            SalesOrderDatePickerSheet(
                title: "出单日期",
                dateString: Binding(
                    get: { model.draft.orderDate },
                    set: { value in
                        model.draft.orderDate = value
                        model.clearError(.orderDate)
                    }
                )
            )
        }
        .sheet(isPresented: $isRegionPickerPresented) {
            SalesOrderRegionPickerSheet(
                initial: model.draft.region,
                service: session.salesOrders,
                onUnauthorized: {
                    session.handleSessionExpiry()
                },
                onSelect: { selection in
                    model.draft.region = selection
                    model.clearError([.region, .addressDetail])
                }
            )
        }
        .sheet(isPresented: $isProductPickerPresented) {
            SalesOrderProductPickerSheet(
                context: .create(currency: model.draft.currency),
                service: session.salesOrders,
                imageStore: session.salesOrderImages,
                onUnauthorized: {
                    session.handleSessionExpiry()
                },
                onSelect: { option in
                    if model.existingCatalogLineID(for: option.id) != nil {
                        duplicateProductLineID = model.existingCatalogLineID(for: option.id)
                        duplicateProductName = option.name
                    }
                    else {
                        _ = model.addCatalogProduct(option)
                    }
                }
            )
        }
        .alert("产品已存在", isPresented: duplicateAlertBinding) {
            Button("取消", role: .cancel) {
                duplicateProductLineID = nil
            }
            Button("增加数量") {
                if let lineID = duplicateProductLineID {
                    model.incrementLineQuantity(id: lineID)
                }
                duplicateProductLineID = nil
            }
        } message: {
            Text("「\(duplicateProductName)」已在产品明细中，是否增加 1 件？")
        }
        .alert("确认货到付款", isPresented: Binding(
            get: { model.isCashOnDeliveryPromptPresented },
            set: { model.isCashOnDeliveryPromptPresented = $0 }
        )) {
            Button("不是货到付款", role: .cancel) {
                model.rejectCashOnDelivery()
            }
            Button("确认货到付款") {
                model.confirmCashOnDelivery()
            }
        } message: {
            Text("定金为 0，该笔订单是货到付款？")
        }
        .alert("确认提交销售订单", isPresented: Binding(
            get: { model.isSubmitConfirmationPresented },
            set: { model.isSubmitConfirmationPresented = $0 }
        )) {
            Button("取消", role: .cancel) {}
            Button("确认提交") {
                Task { await model.confirmSubmit() }
            }
        } message: {
            Text(submitConfirmationMessage)
        }
        .alert("放弃未保存的销售订单？", isPresented: $isDiscardAlertPresented) {
            Button("继续填写", role: .cancel) {}
            Button("放弃", role: .destructive) {
                dismiss()
            }
        } message: {
            Text("返回后当前填写内容不会保留。")
        }
        .alert("放弃本次未知结果？", isPresented: $isAbandonUnknownAlertPresented) {
            Button("继续确认", role: .cancel) {}
            Button("放弃本次确认", role: .destructive) {
                Task { await model.abandonUnknownSubmission() }
            }
        } message: {
            Text("放弃后将清除幂等请求并重置表单，无法再确认本次订单是否已经保存。")
        }
        .tint(AppColor.ink)
    }

    // MARK: - 顶栏与底栏

    private var topTitle: String {
        if model.createdOrder != nil {
            return "订单已创建"
        }
        return model.isReviewing ? "核对订单" : "新增销售订单"
    }

    private var topBar: some View {
        ZStack {
            Text(topTitle)
                .font(AppTypography.sectionTitle.weight(.medium))
                .foregroundStyle(AppColor.ink)
                .accessibilityAddTraits(.isHeader)

            HStack {
                QsGlassIconButton(
                    systemImage: "chevron.left",
                    accessibilityLabel: "返回"
                ) {
                    handleBack()
                }
                .opacity(model.isSubmitting ? 0.4 : 1)
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.vertical, AppSpacing.sm)
        .frame(maxWidth: .infinity)
    }

    private func handleBack() {
        if model.createdOrder != nil {
            dismiss()
            return
        }
        guard !model.isSubmitting else { return }
        if model.isOutcomeUnknown {
            isAbandonUnknownAlertPresented = true
            return
        }
        if model.isReviewing || model.hasMeaningfulContent {
            isDiscardAlertPresented = true
        }
        else {
            dismiss()
        }
    }

    @ViewBuilder
    private var footer: some View {
        if model.createdOrder != nil {
            EmptyView()
        }
        else if model.isReviewing {
            if model.isOutcomeUnknown {
                QsSheetFooterBar {
                    HStack(spacing: AppSpacing.sm) {
                        QsSecondaryButton(
                            "放弃本次确认",
                            isDisabled: model.isSubmitting
                        ) {
                            isAbandonUnknownAlertPresented = true
                        }
                        .frame(maxWidth: .infinity)

                        QsPrimaryButton(
                            "重试原提交",
                            isLoading: model.isSubmitting,
                            isDisabled: model.isSubmitting
                        ) {
                            Task { await model.retryUnknownSubmission() }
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
                        QsSecondaryButton("返回修改", isDisabled: model.isSubmitting) {
                            model.returnToEdit()
                        }
                        .frame(maxWidth: .infinity)

                        QsPrimaryButton(
                            "提交订单",
                            isDisabled: model.isSubmitting || model.isUploadingVoucher
                        ) {
                            model.requestSubmitConfirmation()
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .padding(.horizontal, AppSpacing.pageHorizontal)
                    .padding(.top, AppSpacing.sm)
                    .padding(.bottom, AppSpacing.sm)
                }
            }
        }
        else {
            QsSheetFooterBar {
                HStack(spacing: AppSpacing.sm) {
                    if model.step != .base {
                        QsSecondaryButton("上一步", isDisabled: !model.canEdit) {
                            model.previousStep()
                        }
                        .frame(maxWidth: .infinity)
                    }

                    QsPrimaryButton(
                        model.step == .documents ? "核对订单" : "下一步",
                        isDisabled: !model.canEdit || (model.step == .documents && model.isUploadingVoucher)
                    ) {
                        model.next()
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.sm)
                .padding(.bottom, AppSpacing.sm)
            }
        }
    }

    // MARK: - 表单

    private var formView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Color.clear
                        .frame(height: 0)
                        .id("form-top")

                    stepHeader

                    if let errorMessage = model.errorMessage {
                        QsErrorBanner(errorMessage, onDismiss: {
                            model.dismissErrorBanner()
                        })
                    }
                    if let noticeMessage = model.noticeMessage {
                        SalesOrderFormNotice(style: .warning, message: noticeMessage)
                    }

                    switch model.step {
                    case .base:
                        baseStep
                    case .customer:
                        customerStep
                    case .productsSales:
                        productsStep
                    case .documents:
                        documentsStep
                    }
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.sm)
                .padding(.bottom, AppSpacing.xl)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: model.step) { _, _ in
                focusedField = nil
                withAnimation(.easeInOut(duration: 0.2)) {
                    proxy.scrollTo("form-top", anchor: .top)
                }
            }
        }
    }

    private var stepHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("第 \(model.step.rawValue + 1) 步，共 4 步")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                Spacer(minLength: 0)
                Text(model.step.title)
                    .font(AppTypography.secondary.weight(.semibold))
                    .foregroundStyle(AppColor.ink)
            }

            HStack(spacing: 6) {
                ForEach(SalesOrderCreateStep.allCases) { step in
                    Capsule()
                        .fill(step.rawValue <= model.step.rawValue ? AppColor.brand : AppColor.hair)
                        .frame(height: 4)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("第 \(model.step.rawValue + 1) 步，共 4 步：\(model.step.title)")
        }
    }

    // MARK: - 第 1 步：基础信息

    private var baseStep: some View {
        SalesOrderFormSection(title: "基础信息") {
            if let message = model.metadataErrorMessage {
                QsErrorBanner(message, onRetry: {
                    Task { await model.retryMetadata() }
                })
            }
            else if model.isLoadingMetadata {
                HStack(spacing: AppSpacing.sm) {
                    ProgressView()
                        .controlSize(.small)
                    Text("正在校验币种资料…")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                }
            }

            if let currencyMessage = model.currencyAvailabilityMessage {
                SalesOrderFormNotice(style: .danger, message: currencyMessage)
            }

            SalesOrderFormSelectField(
                title: "出单日期",
                value: model.draft.orderDate,
                placeholder: "请选择出单日期",
                errorMessage: model.error(.orderDate),
                isDisabled: !model.canEdit,
                isRequired: true
            ) {
                focusedField = nil
                isDatePickerPresented = true
            }

            SalesOrderFormReadOnlyField(
                title: "出单人",
                value: model.issuerDisplayName
            )

            SalesOrderFormReadOnlyField(
                title: "订单币种",
                value: model.draft.currency.title,
                helperText: "币种由列表入口选择，创建后不可修改"
            )

            Divider()
                .overlay(AppColor.hair)

            Toggle(isOn: Binding(
                get: { model.draft.isReplacementParts },
                set: { value in
                    guard model.canEdit else { return }
                    model.draft.isReplacementParts = value
                    model.clearError(.isReplacementParts)
                }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("补发配件")
                        .font(AppTypography.body)
                        .foregroundStyle(AppColor.ink)
                    Text("补发配件是售后补寄：创建后不发送销售订单提交通知（站内与企微一致）。")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(AppColor.brand)
            .disabled(!model.canEdit)
        }
    }

    // MARK: - 第 2 步：客户与地址

    private var customerStep: some View {
        VStack(alignment: .leading, spacing: 20) {
            SalesOrderFormSection(title: "客户信息") {
                QsTextField(
                    "客户姓名",
                    text: textBinding(\.customerName, clearing: .customerName),
                    placeholder: "请输入客户姓名（最多 24 字）",
                    errorMessage: model.error(.customerName),
                    isDisabled: !model.canEdit
                )
                QsTextField(
                    "客户电话",
                    text: textBinding(\.customerPhone, clearing: .customerPhone),
                    placeholder: "请输入联系电话",
                    errorMessage: model.error(.customerPhone),
                    isDisabled: !model.canEdit,
                    keyboardType: .phonePad
                )
                QsTextField(
                    "客户FB名称（选填）",
                    text: textBinding(\.customerFbName, clearing: .customerFbName),
                    placeholder: "请输入 Facebook 名称",
                    errorMessage: model.error(.customerFbName),
                    isDisabled: !model.canEdit
                )
                QsTextField(
                    "客户LINE名称（选填）",
                    text: textBinding(\.customerLineName, clearing: .customerLineName),
                    placeholder: "请输入 LINE 名称",
                    errorMessage: model.error(.customerLineName),
                    isDisabled: !model.canEdit
                )
            }

            SalesOrderFormSection(title: "地址信息") {
                SalesOrderFormSelectField(
                    title: "三级地区",
                    value: model.draft.region.displayText,
                    placeholder: "请选择国家/地区/省/市",
                    errorMessage: model.error(.region),
                    isDisabled: !model.canEdit,
                    isRequired: true
                ) {
                    focusedField = nil
                    isRegionPickerPresented = true
                }

                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    SalesOrderActionFieldHeader(
                        title: "详细地址",
                        count: model.draft.addressDetail.unicodeScalars.count,
                        maxLength: SalesOrderEditingSupport.maxAddressLength,
                        isRequired: true
                    )
                    Text("保存时会移除全部空白；请勿重复填写已选国家/地区、省/州或城市。")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .fixedSize(horizontal: false, vertical: true)
                    SalesOrderActionTextArea(
                        placeholder: "例如：苓雅区中正一路100号3楼",
                        text: textBinding(\.addressDetail, clearing: [.addressDetail, .region]),
                        maxLength: SalesOrderEditingSupport.maxAddressLength,
                        minHeight: 96,
                        isDisabled: !model.canEdit
                    )
                    if let error = model.error(.addressDetail) {
                        QsInlineError(error)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("完整地址预览（无空格拼接）")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                    Text(fullAddressPreview.isEmpty ? "完成三级地区与详细地址后显示" : fullAddressPreview)
                        .font(AppTypography.secondary)
                        .foregroundStyle(fullAddressPreview.isEmpty ? AppColor.titanium2Text : AppColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(AppSpacing.md)
                        .qsInnerTile(cornerRadius: 10)
                }
            }
        }
    }

    // MARK: - 第 3 步：产品与销售

    private var productsStep: some View {
        VStack(alignment: .leading, spacing: 20) {
            SalesOrderFormSection(
                title: "产品明细",
                subtitle: "选择当前币种的目录产品或添加临时产品，最多 100 行。"
            ) {
                if model.draft.lines.isEmpty {
                    VStack(spacing: AppSpacing.sm) {
                        Image(systemName: "shippingbox")
                            .font(.system(size: 26, weight: .regular))
                            .foregroundStyle(AppColor.titanium2Text)
                        Text("尚未添加产品")
                            .font(AppTypography.secondary.weight(.medium))
                            .foregroundStyle(AppColor.ink)
                        Text("从产品库选择目录产品，或添加仅用于本订单的自定义产品")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, AppSpacing.lg)
                    .qsInnerTile(cornerRadius: 12)
                }
                else {
                    VStack(alignment: .leading, spacing: AppSpacing.md) {
                        ForEach(model.draft.lines) { line in
                            SalesOrderDraftLineCard(
                                line: line,
                                currency: model.draft.currency,
                                isNameEditable: line.lineType == .custom,
                                isRemovalAllowed: true,
                                isEditable: model.canEdit,
                                quantityMinimum: nil,
                                errors: lineErrors(for: line),
                                onNameChange: { value in
                                    model.updateLine(id: line.id, field: .name, value: value)
                                },
                                onDescriptionChange: { value in
                                    model.updateLine(id: line.id, field: .description, value: value)
                                },
                                onPriceChange: { value in
                                    model.updateLine(id: line.id, field: .actualUnitPriceAmount, value: value)
                                },
                                onQuantityChange: { value in
                                    model.updateLine(id: line.id, field: .quantity, value: value)
                                },
                                onIncrement: {
                                    model.incrementLineQuantity(id: line.id)
                                },
                                onDecrement: {
                                    model.decrementLineQuantity(id: line.id)
                                },
                                onRemove: {
                                    model.removeLine(id: line.id)
                                }
                            )
                        }
                    }
                }

                if let error = model.error(.lines) {
                    QsInlineError(error)
                }

                HStack(spacing: AppSpacing.sm) {
                    QsSecondaryButton("从产品库添加", systemImage: "shippingbox", isDisabled: !model.canEdit) {
                        focusedField = nil
                        isProductPickerPresented = true
                    }
                    .frame(maxWidth: .infinity)

                    QsSecondaryButton("自定义产品", systemImage: "plus", isDisabled: !model.canEdit) {
                        model.addCustomLine()
                    }
                    .frame(maxWidth: .infinity)
                }
            }

            SalesOrderFormSection(
                title: "销售与付款信息",
                subtitle: "销售总价 = 明细汇总；定金 + 尾款 = 销售总价。实际收款将在订单创建后单独记录。"
            ) {
                HStack(spacing: AppSpacing.sm) {
                    Text("明细汇总")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                    Spacer(minLength: 0)
                    Text(model.linesSubtotalText)
                        .font(AppTypography.secondary.weight(.semibold).monospacedDigit())
                        .foregroundStyle(AppColor.ink)
                }

                QsTextField(
                    "手填销售总价",
                    text: textBinding(\.agreedTotalAmount, clearing: [.agreedTotalAmount, .balanceDueAmount]),
                    placeholder: "请输入销售总价",
                    errorMessage: model.error(.agreedTotalAmount),
                    isDisabled: !model.canEdit,
                    keyboardType: .decimalPad,
                    submitLabel: .done
                )
                QsTextField(
                    "定金",
                    text: textBinding(\.depositDueAmount, clearing: [.depositDueAmount, .balanceDueAmount]),
                    placeholder: "请输入定金（可为 0）",
                    errorMessage: model.error(.depositDueAmount),
                    isDisabled: !model.canEdit,
                    keyboardType: .decimalPad,
                    submitLabel: .done
                )
                QsTextField(
                    "尾款",
                    text: textBinding(\.balanceDueAmount, clearing: .balanceDueAmount),
                    placeholder: "请输入尾款",
                    errorMessage: model.error(.balanceDueAmount),
                    isDisabled: !model.canEdit,
                    keyboardType: .decimalPad,
                    submitLabel: .done
                )
            }
        }
    }

    // MARK: - 第 4 步：出单凭证与备注

    private var documentsStep: some View {
        VStack(alignment: .leading, spacing: 20) {
            SalesOrderFormSection(
                title: "出单凭证",
                subtitle: "出单凭证必传且只能上传一份，仅支持 JPG/PNG/WebP 图片；上传不会派发订单编号，正式保存时才关联。"
            ) {
                SalesOrderImageField(
                    title: "出单凭证",
                    image: model.voucherPreviewImage,
                    isUploaded: model.draft.voucher != nil,
                    isUploading: model.isUploadingVoucher,
                    isDisabled: !model.canEdit,
                    errorMessage: model.error(.issuanceVoucher),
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

                if let voucher = model.draft.voucher {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("系统标题预览")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                        Text(model.voucherTitle)
                            .font(AppTypography.secondary.weight(.medium))
                            .foregroundStyle(AppColor.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("\(voucher.mimeType) · \(voucher.sizeBytes) bytes")
                            .font(AppTypography.caption.monospaced())
                            .foregroundStyle(AppColor.titanium)
                        Text("正式保存时服务端会按保存时刻重新生成标题")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(AppSpacing.md)
                    .qsInnerTile(cornerRadius: 10)
                }
            }

            SalesOrderFormSection(
                title: "订单备注",
                subtitle: "可记录本订单其他约定，不写入客户主数据。"
            ) {
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    SalesOrderActionFieldHeader(
                        title: "订单备注（选填）",
                        count: model.draft.remark.unicodeScalars.count,
                        maxLength: SalesOrderEditingSupport.maxRemarkLength
                    )
                    SalesOrderActionTextArea(
                        placeholder: "请输入订单备注（最多 1000 字）",
                        text: textBinding(\.remark, clearing: .remark),
                        maxLength: SalesOrderEditingSupport.maxRemarkLength,
                        minHeight: 110,
                        isDisabled: !model.canEdit
                    )
                    if let error = model.error(.remark) {
                        QsInlineError(error)
                    }
                }
            }
        }
    }

    // MARK: - 核对

    private var reviewView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if model.isOutcomeUnknown {
                    SalesOrderFormNotice(
                        style: .danger,
                        message: "订单保存结果暂时无法确认。表单与幂等请求已经冻结，请使用相同请求重新确认，避免产生重复订单。"
                    )
                }
                if let errorMessage = model.errorMessage {
                    QsErrorBanner(errorMessage, onDismiss: {
                        model.dismissErrorBanner()
                    })
                }
                if let noticeMessage = model.noticeMessage {
                    SalesOrderFormNotice(style: .warning, message: noticeMessage)
                }

                SalesOrderCreateReviewContent(
                    draft: model.draft,
                    issuerDisplayName: model.issuerDisplayName,
                    voucherTitle: model.voucherTitle
                )
                .disabled(model.isOutcomeUnknown)
                .opacity(model.isOutcomeUnknown ? 0.85 : 1)
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.sm)
            .padding(.bottom, AppSpacing.xl)
        }
        .scrollIndicators(.hidden)
    }

    // MARK: - 成功态

    private func successView(_ detail: SalesOrderDetail) -> some View {
        ScrollView {
            VStack(spacing: AppSpacing.lg) {
                ZStack {
                    Circle()
                        .fill(AppColor.brandWash)
                        .frame(width: 84, height: 84)
                    Image(systemName: "checkmark")
                        .font(.system(size: 32, weight: .semibold))
                        .foregroundStyle(AppColor.brand)
                }
                .padding(.top, AppSpacing.xxl)

                Text("销售订单创建成功")
                    .font(AppTypography.sectionTitle)
                    .foregroundStyle(AppColor.ink)

                Text(detail.orderNo)
                    .font(AppTypography.body.weight(.semibold).monospaced())
                    .foregroundStyle(AppColor.ink)
                    .padding(.horizontal, AppSpacing.md)
                    .padding(.vertical, AppSpacing.sm)
                    .background(AppColor.surface, in: Capsule())
                    .overlay {
                        Capsule()
                            .strokeBorder(AppColor.hair, lineWidth: 0.75)
                    }

                Text("订单已派发编号并进入已确认状态。")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                    .multilineTextAlignment(.center)

                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    summaryRow("客户", detail.customer.name)
                    summaryRow("订单币种", detail.currency.title)
                    summaryRow("销售总价", SalesOrderFormFormatting.amount(
                        detail.amounts.agreedTotalAmount,
                        currency: detail.currency
                    ))
                    summaryRow("定金", SalesOrderFormFormatting.amount(
                        detail.amounts.depositDueAmount,
                        currency: detail.currency
                    ))
                    summaryRow("尾款", SalesOrderFormFormatting.amount(
                        detail.amounts.balanceDueAmount,
                        currency: detail.currency
                    ))
                }
                .padding(AppSpacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .qsContentCard(cornerRadius: 16)

                QsPrimaryButton("返回订单列表") {
                    dismiss()
                }
                .padding(.top, AppSpacing.md)
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.bottom, AppSpacing.xxl)
        }
        .scrollIndicators(.hidden)
    }

    private func summaryRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
            Spacer(minLength: AppSpacing.md)
            Text(value)
                .font(AppTypography.secondary.weight(.medium))
                .foregroundStyle(AppColor.ink)
                .multilineTextAlignment(.trailing)
        }
    }

    // MARK: - 辅助

    private var fullAddressPreview: String {
        let region = [
            model.draft.region.countryName,
            model.draft.region.provinceName,
            model.draft.region.cityName,
        ].joined()
        let detail = SalesOrderAddressValidator.normalizedAddressDetail(model.draft.addressDetail)
        return region + detail
    }

    private var submitConfirmationMessage: String {
        let name = SalesOrderEditingSupport.normalizeText(model.draft.customerName)
        let agreed = SalesOrderEditingSupport.canonicalAmount(model.draft.agreedTotalAmount)
            .map { SalesOrderFormFormatting.amount($0, currency: model.draft.currency) } ?? "—"
        let deposit = SalesOrderEditingSupport.canonicalAmount(model.draft.depositDueAmount)
            .map { SalesOrderFormFormatting.amount($0, currency: model.draft.currency) } ?? "—"
        let balance = SalesOrderEditingSupport.canonicalAmount(model.draft.balanceDueAmount)
            .map { SalesOrderFormFormatting.amount($0, currency: model.draft.currency) } ?? "—"
        return """
        客户：\(name)
        币种：\(model.draft.currency.rawValue)
        明细：\(model.draft.lines.count) 行
        销售总价：\(agreed)
        定金：\(deposit)
        尾款：\(balance)
        """
    }

    private var duplicateAlertBinding: Binding<Bool> {
        Binding(
            get: { duplicateProductLineID != nil },
            set: { _ in }
        )
    }

    private func textBinding(
        _ keyPath: WritableKeyPath<SalesOrderCreateDraft, String>,
        clearing fields: SalesOrderCreateField...
    ) -> Binding<String> {
        textBinding(keyPath, clearing: fields)
    }

    private func textBinding(
        _ keyPath: WritableKeyPath<SalesOrderCreateDraft, String>,
        clearing fields: [SalesOrderCreateField]
    ) -> Binding<String> {
        Binding(
            get: { model.draft[keyPath: keyPath] },
            set: { value in
                guard model.canEdit else { return }
                model.draft[keyPath: keyPath] = value
                model.clearError(fields)
            }
        )
    }

    private func lineErrors(for line: SalesOrderLineDraft) -> [SalesOrderLineField: String] {
        var result: [SalesOrderLineField: String] = [:]
        for field in [SalesOrderLineField.name, .description, .actualUnitPriceAmount, .quantity, .productID] {
            if let message = model.lineError(lineID: line.id, field: field) {
                result[field] = message
            }
        }
        return result
    }
}
