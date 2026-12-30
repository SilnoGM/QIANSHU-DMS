import DesignSystem
import SalesOrders
import ShipmentStorage
import SwiftUI

/// 申请调货抽屉：选择本人待采购销售订单、预演认领映射、填写装柜收件人/代收，
/// 跨产品时人工确认原因后提交；未知结果保留原幂等请求重试。
struct GoodsStorageClaimSheet: View {
    let onUnauthorized: @MainActor () -> Void
    let onSubmitted: @MainActor (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var model: GoodsStorageClaimModel
    @State private var picker: SalesOrderPickerRequest?

    init(
        detail: ShipmentStorageDetail,
        storageService: (any ShipmentStorageServing)?,
        salesOrderService: (any SalesOrdersServing)?,
        currentUserID: String,
        onUnauthorized: @escaping @MainActor () -> Void,
        onSubmitted: @escaping @MainActor (String) -> Void
    ) {
        self.onUnauthorized = onUnauthorized
        self.onSubmitted = onSubmitted
        _model = State(initialValue: GoodsStorageClaimModel(
            detail: detail,
            storageService: storageService,
            salesOrderService: salesOrderService,
            currentUserID: currentUserID,
            onUnauthorized: onUnauthorized
        ))
    }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "申请调货",
            subtitle: model.detail.record.shipmentNo,
            isCloseDisabled: !model.canClose,
            maxContentHeight: 680,
            maxSheetHeight: 880,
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
        .task {
            await model.loadOrdersIfNeeded()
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
            if let error = model.errorMessage {
                SalesOrderFormNotice(style: .danger, message: error)
            }
            summaryRow
            targetOrderSection
            if model.selectedOrder != nil {
                mappingSection
                if model.hasContainerItems {
                    containerSection
                }
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.sm)
        .padding(.bottom, AppSpacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var summaryRow: some View {
        HStack(alignment: .top, spacing: AppSpacing.sm) {
            summaryTile(
                title: "寄仓货件",
                value: "\(ShipmentStorageLogic.displayText(model.detail.record.shipmentNo)) · \(ShipmentStorageLogic.displayText(model.detail.record.shippingMarkText))"
            )
            summaryTile(
                title: "成本合计",
                value: ShipmentStorageLogic.displayAmount(
                    model.detail.record.cost.totalCostCny,
                    currencyCode: "CNY"
                ),
                highlighted: true
            )
        }
    }

    private func summaryTile(title: String, value: String, highlighted: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        return VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
            Text(value)
                .font(highlighted
                    ? AppTypography.secondary.weight(.semibold).monospacedDigit()
                    : AppTypography.caption.weight(.medium))
                .foregroundStyle(highlighted ? AppColor.brand : AppColor.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, AppSpacing.sm)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .background(AppColor.tile, in: shape)
        .overlay {
            shape.strokeBorder(AppColor.hair, lineWidth: 0.75)
        }
    }

    // MARK: - 目标销售订单

    private var targetOrderSection: some View {
        SalesOrderFormSection(title: "调货目标") {
            SalesOrderFormSelectField(
                title: "目标销售订单",
                value: model.selectedOrderDisplay,
                placeholder: model.orderSelectPlaceholder,
                isDisabled: model.isFormLocked || model.isLoadingOrders || model.orderOptions.isEmpty
            ) {
                presentOrderPicker()
            }

            if let ordersError = model.ordersErrorMessage {
                SalesOrderFormNotice(style: .danger, message: ordersError)
                QsSecondaryButton("重新加载销售订单", isLoading: model.isLoadingOrders) {
                    Task { await model.retryOrders() }
                }
            }
            else if !model.isLoadingOrders, model.orderOptions.isEmpty {
                SalesOrderFormNotice(
                    style: .info,
                    message: "暂无待采购销售订单\n\(model.emptyOrderHint)"
                )
            }

            if model.isLoadingOrder {
                HStack(spacing: AppSpacing.sm) {
                    ProgressView()
                        .controlSize(.small)
                        .tint(AppColor.titanium)
                    Text("正在加载销售行…")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                }
            }
            else if let orderError = model.orderDetailErrorMessage {
                SalesOrderFormNotice(style: .danger, message: orderError)
                QsSecondaryButton("重新加载订单详情", isDisabled: model.isFormLocked) {
                    Task { await model.retrySelectedOrder() }
                }
            }
        }
    }

    private func presentOrderPicker() {
        let options = model.orderOptions.map { order in
            SalesOrderPickerOption(
                id: order.id,
                title: order.orderNo,
                subtitle: order.customerName
            )
        }
        picker = SalesOrderPickerRequest(
            title: "选择目标销售订单",
            options: options,
            selectedID: model.selectedOrderID
        ) { orderID in
            Task { await model.selectOrder(id: orderID) }
        }
    }

    // MARK: - 认领映射

    private var mappingSection: some View {
        let mapping = model.mapping
        return SalesOrderFormSection(title: "认领映射") {
            ForEach(mapping.rows) { row in
                mappingRow(row)
            }

            if !model.manualTargetSources.isEmpty {
                if !model.hasCustomTargetLines {
                    SalesOrderFormNotice(
                        style: .danger,
                        message: "目标订单没有自定义产品行\n\(model.missingCustomTargetMessage)"
                    )
                }
                else {
                    manualTargetBox
                }
            }

            if !model.unmatchedToDisplay.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(model.unmatchedToDisplay) { item in
                        Text("\(item.productName) × \(item.remaining) 无法匹配目标订单行。")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.destructive)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            if mapping.requiresConfirmation {
                overrideConfirmationBox
            }
            else if mapping.complete {
                Text("首期只支持整件认领；映射按库存分配行生成，每行数量完整对应。")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium2Text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            else {
                Text("库存产品无法完整映射到目标订单行，不能整件走货。")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.destructive)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func mappingRow(_ row: ShipmentStorageClaimMappingRow) -> some View {
        HStack(alignment: .top, spacing: AppSpacing.sm) {
            VStack(alignment: .leading, spacing: 3) {
                Text(row.sourceProductName)
                    .font(AppTypography.caption.weight(.medium))
                    .foregroundStyle(AppColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if let description = row.sourceProductDescription, !description.isEmpty {
                    Text(description)
                        .font(AppTypography.captionSmall)
                        .foregroundStyle(AppColor.titanium2Text)
                        .lineLimit(2)
                }
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("→ 第\(row.targetLineNumber)行 \(row.targetProductName)")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                    if row.mismatch {
                        Text("（跨产品，需确认）")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.warning)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                if let description = row.targetProductDescription, !description.isEmpty {
                    Text(description)
                        .font(AppTypography.captionSmall)
                        .foregroundStyle(AppColor.titanium2Text)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            Text("× \(row.quantity)")
                .font(AppTypography.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(AppColor.ink)
                .lineLimit(1)
        }
    }

    private var manualTargetBox: some View {
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text("以下自定义库存产品没有同名目标行，请选择目标销售行：")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(model.manualTargetSources) { source in
                let selectedID = model.manualTargets[source.lineID]
                let selectedTitle = model.manualTargetOptions.first { $0.id == selectedID }?.title
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(source.productName) × \(model.unmatchedRemaining(for: source.lineID))")
                        .font(AppTypography.caption.weight(.medium))
                        .foregroundStyle(AppColor.ink)
                        .lineLimit(2)
                    Button {
                        presentManualTargetPicker(sourceID: source.lineID)
                    } label: {
                        HStack(spacing: AppSpacing.sm) {
                            Text(selectedTitle ?? "选择目标行")
                                .font(AppTypography.caption)
                                .foregroundStyle(selectedTitle == nil ? AppColor.titanium2Text : AppColor.ink)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(AppColor.titanium)
                        }
                        .padding(.horizontal, AppSpacing.md)
                        .frame(maxWidth: .infinity, minHeight: AppControlSize.inputHeight, alignment: .leading)
                        .background(
                            AppColor.surface,
                            in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                                .strokeBorder(AppColor.hair, lineWidth: 1)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(model.isFormLocked || model.manualTargetOptions.isEmpty)
                    .opacity(model.isFormLocked ? 0.55 : 1)
                    .accessibilityLabel("为 \(source.productName) 选择目标销售行")
                }
            }
        }
        .padding(AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.warningWash, in: shape)
        .overlay {
            shape.strokeBorder(AppColor.warningBorder, lineWidth: 1)
        }
    }

    private func presentManualTargetPicker(sourceID: String) {
        picker = SalesOrderPickerRequest(
            title: "选择目标销售行",
            options: model.manualTargetOptions,
            selectedID: model.manualTargets[sourceID]
        ) { targetID in
            model.setManualTarget(sourceID: sourceID, targetLineID: targetID)
        }
    }

    private var overrideConfirmationBox: some View {
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Button {
                model.setOverrideConfirmed(!model.overrideConfirmed)
            } label: {
                HStack(alignment: .center, spacing: AppSpacing.sm) {
                    Image(systemName: model.overrideConfirmed ? "checkmark.square.fill" : "square")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(model.overrideConfirmed ? AppColor.brand : AppColor.titanium2)
                    Text("我已核对以上跨产品为同一产品")
                        .font(AppTypography.caption.weight(.medium))
                        .foregroundStyle(AppColor.ink)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: AppControlSize.minimumTouchTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(model.isFormLocked)
            .accessibilityLabel("我已核对以上跨产品为同一产品")
            .accessibilityAddTraits(model.overrideConfirmed ? .isSelected : [])

            SalesOrderActionFieldHeader(
                title: "确认原因",
                count: model.overrideReason.unicodeScalars.count,
                maxLength: ShipmentStorageClaimLogic.overrideReasonMaxLength,
                isRequired: true
            )
            SalesOrderActionTextArea(
                placeholder: "填写确认原因（必填）",
                text: Binding(
                    get: { model.overrideReason },
                    set: { model.updateOverrideReason($0) }
                ),
                maxLength: ShipmentStorageClaimLogic.overrideReasonMaxLength,
                minHeight: 72,
                isDisabled: model.isFormLocked || !model.overrideConfirmed
            )
        }
        .padding(AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.warningWash, in: shape)
        .overlay {
            shape.strokeBorder(AppColor.warningBorder, lineWidth: 1)
        }
    }

    // MARK: - 装柜收件信息

    private var containerSection: some View {
        SalesOrderFormSection(
            title: "装柜收件信息",
            subtitle: "按装柜明细逐行核对；收件人信息默认取目标订单客户，可修改。收件人姓名、电话、地址必填。"
        ) {
            ForEach(Array(model.containerItems.enumerated()), id: \.element.id) { index, item in
                if index > 0 {
                    Rectangle()
                        .fill(AppColor.hair)
                        .frame(height: 0.5)
                }
                containerItemEditor(item)
            }
        }
    }

    private func containerItemEditor(_ item: ShipmentStorageContainerItem) -> some View {
        let draft = model.draft(for: item.id)
        return VStack(alignment: .leading, spacing: AppSpacing.md) {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                Text("\(item.containerBatch.containerBatchName) · 第\(item.lineNumber)行 · \(ShipmentStorageLogic.displayText(item.oceanShippingMarkText))")
                    .font(AppTypography.caption.weight(.semibold))
                    .foregroundStyle(AppColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Text(item.goodsName)
                    .font(AppTypography.captionSmall)
                    .foregroundStyle(AppColor.titanium2Text)
                    .lineLimit(1)
            }

            claimTextField(
                title: "收件人姓名",
                isRequired: true,
                text: Binding(
                    get: { draft.recipientName },
                    set: { model.updateRecipientName(itemID: item.id, value: $0) }
                ),
                placeholder: "必填",
                keyboardType: .default,
                maxLength: 128
            )
            claimTextField(
                title: "收件人电话",
                isRequired: true,
                text: Binding(
                    get: { draft.recipientPhone },
                    set: { model.updateRecipientPhone(itemID: item.id, value: $0) }
                ),
                placeholder: "必填",
                keyboardType: .phonePad,
                maxLength: 128
            )

            VStack(alignment: .leading, spacing: 6) {
                SalesOrderActionFieldHeader(
                    title: "收件人地址",
                    count: draft.recipientAddress.unicodeScalars.count,
                    maxLength: 2000,
                    isRequired: true
                )
                SalesOrderActionTextArea(
                    placeholder: "必填",
                    text: Binding(
                        get: { draft.recipientAddress },
                        set: { model.updateRecipientAddress(itemID: item.id, value: $0) }
                    ),
                    maxLength: 2000,
                    minHeight: 64,
                    isDisabled: model.isFormLocked
                )
            }

            VStack(alignment: .leading, spacing: 6) {
                SalesOrderActionFieldHeader(
                    title: "此票代收金额（TWD）",
                    count: nil,
                    maxLength: nil
                )
                TextField("0.00", text: Binding(
                    get: { draft.codAmountTwd ?? "" },
                    set: { model.updateCodAmount(itemID: item.id, value: $0) }
                ))
                .font(AppTypography.body.monospacedDigit())
                .foregroundStyle(AppColor.ink)
                .keyboardType(.decimalPad)
                .disabled(model.isFormLocked)
                .padding(.horizontal, AppSpacing.sm)
                .frame(maxWidth: .infinity, minHeight: AppControlSize.inputHeight, alignment: .leading)
                .background(
                    AppColor.tile,
                    in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                        .strokeBorder(AppColor.hair, lineWidth: 1)
                }
                .opacity(model.isFormLocked ? 0.55 : 1)
                .accessibilityLabel("此票代收金额（TWD）")
                Text("留空或填 0 表示本行不涉及代收；修改后会按「取消代收」通知。")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func claimTextField(
        title: String,
        isRequired: Bool,
        text: Binding<String>,
        placeholder: String,
        keyboardType: UIKeyboardType,
        maxLength: Int
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            SalesOrderActionFieldHeader(
                title: title,
                count: text.wrappedValue.unicodeScalars.count,
                maxLength: maxLength,
                isRequired: isRequired
            )
            TextField(placeholder, text: text)
                .font(AppTypography.body)
                .foregroundStyle(AppColor.ink)
                .keyboardType(keyboardType)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .disabled(model.isFormLocked)
                .padding(.horizontal, AppSpacing.sm)
                .frame(maxWidth: .infinity, minHeight: AppControlSize.inputHeight, alignment: .leading)
                .background(
                    AppColor.tile,
                    in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                        .strokeBorder(AppColor.hair, lineWidth: 1)
                }
                .opacity(model.isFormLocked ? 0.55 : 1)
                .accessibilityLabel(title)
        }
    }

    // MARK: - 底部

    private var footer: some View {
        QsSheetFooter {
            QsSecondaryButton("取消", isDisabled: !model.canClose) {
                dismiss()
            }
        } trailing: {
            QsPrimaryButton(
                model.submitButtonTitle,
                isLoading: model.isSubmitting,
                isDisabled: !model.canSubmit
            ) {
                Task { await model.submit() }
            }
        }
    }
}
