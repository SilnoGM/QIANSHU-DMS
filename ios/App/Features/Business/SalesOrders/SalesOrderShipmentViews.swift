import DesignSystem
import SalesOrders
import SwiftUI

// MARK: - 工厂发货

/// 工厂发货 Sheet：按采购单展示可发货货件，逐货件选择目的仓并可选填物流单号。
struct SalesOrderFactoryShipmentSheet: View {
    let detail: SalesOrderDetail
    let service: (any SalesOrdersPhase4Serving)?
    let onUnauthorized: @MainActor () -> Void
    let onCompleted: (String) -> Void
    let onRefreshRequested: @MainActor () async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var context: SalesOrderFactoryShipmentContext?
    @State private var isLoading = true
    @State private var loadErrorMessage: String?
    @State private var errorMessage: String?
    @State private var selectedPartIDs: Set<String> = []
    @State private var destinations: [String: String] = [:]
    @State private var trackingNumbers: [String: String] = [:]
    @State private var mode: SalesOrderFactoryShipmentMode = .selected
    @State private var reason = ""
    @State private var warehouses: [SalesOrderWarehouseOption] = []
    @State private var picker: SalesOrderPickerRequest?
    @State private var isSubmitting = false
    @State private var isOutcomeUnknown = false

    private var isLocked: Bool { isSubmitting || isOutcomeUnknown }
    private var eligibleIDs: [String] {
        context?.eligibleParts.map(\.id) ?? []
    }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "工厂发货",
            subtitle: "\(detail.orderNo) · \(detail.customer.name)",
            isCloseDisabled: isSubmitting,
            maxContentHeight: 620,
            maxSheetHeight: 800
        ) {
            if !isSubmitting { dismiss() }
        } content: {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                if let errorMessage {
                    QsErrorBanner(errorMessage)
                }
                if isLoading {
                    QsLoadingView("正在加载待发货货件…")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, AppSpacing.xl)
                }
                else if let loadErrorMessage {
                    QsErrorBanner(loadErrorMessage, onRetry: {
                        Task { await loadContext(initial: true) }
                    })
                }
                else if let context {
                    contextContent(context)
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
            .padding(.bottom, AppSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onChange(of: reason) { _, _ in
                errorMessage = nil
            }
        } footer: {
            QsSheetFooter {
                QsSecondaryButton(isOutcomeUnknown ? "关闭" : "返回", isDisabled: isSubmitting) {
                    dismiss()
                }
            } trailing: {
                QsPrimaryButton(
                    "确认发货",
                    isLoading: isSubmitting,
                    isDisabled: isSubmitting || isLoading || isOutcomeUnknown || selectedPartIDs.isEmpty
                ) {
                    Task { await submit() }
                }
            }
        }
        .task {
            await loadContext(initial: true)
        }
        .sheet(item: $picker) { request in
            SalesOrderOptionPickerSheet(request: request)
        }
    }

    @ViewBuilder
    private func contextContent(_ context: SalesOrderFactoryShipmentContext) -> some View {
        SalesOrderFormNotice(
            style: .info,
            message: "提交后将记录所选货件的发货时间；全部货件发完时订单自动进入待入仓。"
        )

        let eligibleTotal = context.eligibleParts.count
        SalesOrderFormSection(
            title: "待发货采购单（\(context.purchaseOrders.count)）",
            subtitle: "待发货货件 \(eligibleTotal) 个 · 已满足货件 \(context.shipmentSatisfiedCount) 张采购单"
        ) {
            if eligibleTotal > 0 {
                HStack(spacing: AppSpacing.sm) {
                    QsSecondaryButton(allPendingSelected ? "已全选" : "全选未发货") {
                        selectAllPending()
                    }
                    .disabled(isLocked || allPendingSelected)
                    if !selectedPartIDs.isEmpty {
                        Button("清空选择") {
                            selectedPartIDs.removeAll()
                            mode = .selected
                        }
                        .font(AppTypography.caption.weight(.medium))
                        .foregroundStyle(AppColor.titanium)
                        .disabled(isLocked)
                    }
                }
            }
            if context.purchaseOrders.isEmpty {
                Text("当前没有可发货的采购单")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
            }
        }

        ForEach(context.purchaseOrders) { order in
            orderSection(order)
        }

        if eligibleTotal > 0 {
            SalesOrderFormSection(title: "原因（选填）") {
                SalesOrderActionFieldHeader(
                    title: "原因",
                    count: reason.unicodeScalars.count,
                    maxLength: SalesOrderPhase4Logic.reasonMaxLength
                )
                SalesOrderActionTextArea(
                    placeholder: "填写本次发货说明（选填，最多 500 字）",
                    text: $reason,
                    maxLength: SalesOrderPhase4Logic.reasonMaxLength,
                    minHeight: 76,
                    isDisabled: isLocked
                )
            }
        }
    }

    private var selectedAllPending: Bool {
        !eligibleIDs.isEmpty && selectedPartIDs == Set(eligibleIDs)
    }

    /// 只有通过「全选未发货」进入 ALL_PENDING 模式且当前仍包含全部可发货货件时才显示「已全选」。
    private var allPendingSelected: Bool {
        mode == .allPending && selectedAllPending
    }

    @ViewBuilder
    private func orderSection(_ order: SalesOrderFactoryShipmentContextPurchaseOrder) -> some View {
        let eligible = order.eligibleParts
        let ineligible = order.parts.filter { !$0.isEligibleForFactoryShipment }
        if !eligible.isEmpty || !ineligible.isEmpty {
            SalesOrderFormSection(
                title: order.orderNo,
                subtitle: "\(order.supplierLabel) · \(order.productModeTitle) · \(order.lineSummary.lineCount) 项 / \(order.lineSummary.totalQuantity) 件"
            ) {
                if let mark = order.shippingMarkText?.trimmingCharacters(in: .whitespacesAndNewlines), !mark.isEmpty {
                    SalesOrderInfoRow(title: "唛头", value: mark, monospaced: false)
                }
                if !order.lineSummary.previews.isEmpty {
                    Text(order.lineSummary.previews.map { "\($0.productName) × \($0.quantity)" }.joined(separator: "、"))
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(eligible) { part in
                    let isSelected = selectedPartIDs.contains(part.id)
                    SalesOrderPhase4Tile {
                        SalesOrderCheckRow(
                            title: part.displayNo,
                            subtitle: partSubtitle(part),
                            isSelected: isSelected,
                            isEnabled: !isLocked
                        ) {
                            toggle(part: part, in: order)
                        }
                        if isSelected {
                            SalesOrderFormSelectField(
                                title: "目的仓",
                                value: warehouseLabel(for: destinations[part.id]),
                                placeholder: "请选择目的仓",
                                isDisabled: isLocked,
                                isRequired: true
                            ) {
                                presentWarehousePicker(part: part, order: order)
                            }
                            SalesOrderCompactInput(
                                label: "物流单号（选填）",
                                text: Binding(
                                    get: { trackingNumbers[part.id] ?? "" },
                                    set: { trackingNumbers[part.id] = $0 }
                                ),
                                placeholder: "最多 100 字",
                                isDisabled: isLocked
                            )
                        }
                    }
                }
                ForEach(ineligible) { part in
                    HStack(alignment: .center, spacing: AppSpacing.sm) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 15))
                            .foregroundStyle(AppColor.titanium2Text)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(part.displayNo) · 已发货")
                                .font(AppTypography.secondary)
                                .foregroundStyle(AppColor.titanium)
                            if let shippedAt = part.shippedAt {
                                Text("发货时间 \(SalesOrdersFormatting.formatDateTime(shippedAt))")
                                    .font(AppTypography.caption)
                                    .foregroundStyle(AppColor.titanium2Text)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    private func partSubtitle(_ part: SalesOrderPurchasePart) -> String? {
        var parts: [String] = []
        if !part.itemsSummary.isEmpty {
            parts.append(part.itemsSummary)
        }
        if let mark = part.shippingMarkText?.trimmingCharacters(in: .whitespacesAndNewlines), !mark.isEmpty {
            parts.append("唛头 \(mark)")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func warehouseLabel(for value: String?) -> String? {
        guard let value, !value.isEmpty else { return nil }
        return warehouses.first { $0.value == value }?.label ?? value
    }

    private func presentWarehousePicker(part: SalesOrderPurchasePart, order: SalesOrderFactoryShipmentContextPurchaseOrder) {
        _ = order
        picker = SalesOrderPickerRequest(
            title: "选择货件 \(part.displayNo) 目的仓",
            options: warehouses.map {
                SalesOrderPickerOption(
                    id: $0.value,
                    title: $0.label,
                    subtitle: $0.value,
                    isDisabled: !$0.isEnabled
                )
            },
            selectedID: destinations[part.id]
        ) { value in
            destinations[part.id] = value
        }
    }

    private func toggle(part: SalesOrderPurchasePart, in order: SalesOrderFactoryShipmentContextPurchaseOrder) {
        guard !isLocked else { return }
        mode = .selected
        if selectedPartIDs.contains(part.id) {
            selectedPartIDs.remove(part.id)
        }
        else {
            selectedPartIDs.insert(part.id)
        }
        _ = order
    }

    private func selectAllPending() {
        guard !isLocked else { return }
        selectedPartIDs = Set(eligibleIDs)
        mode = .allPending
    }

    private func loadContext(initial: Bool) async {
        guard let service else {
            isLoading = false
            loadErrorMessage = SalesOrderError.notConfigured.userMessage
            return
        }
        if initial || context == nil {
            isLoading = true
        }
        loadErrorMessage = nil
        do {
            let loaded = try await service.factoryShipmentContext(orderID: detail.id)
            if warehouses.isEmpty {
                warehouses = try await service.dictionaryOptions(code: "mainland.warehouse")
                    .filter(\.isEnabled)
            }
            let newEligible = Set(loaded.eligibleParts.map(\.id))
            if initial {
                let defaultSelection = SalesOrderPhase4Logic.defaultFactoryShipmentSelection(context: loaded)
                selectedPartIDs = defaultSelection
                mode = (!defaultSelection.isEmpty && defaultSelection == newEligible)
                    ? .allPending
                    : .selected
            }
            else {
                selectedPartIDs = selectedPartIDs.intersection(newEligible)
                if mode == .allPending, selectedPartIDs != newEligible {
                    mode = .selected
                }
            }
            context = loaded
            isLoading = false
        }
        catch is CancellationError {
            return
        }
        catch {
            isLoading = false
            if SalesOrderPhase4ErrorMapper.isUnauthorized(error) {
                onUnauthorized()
                return
            }
            loadErrorMessage = SalesOrderPhase4ErrorMapper.message(for: error, fallback: "待发货货件加载失败，请重试")
        }
    }

    private func submit() async {
        guard !isSubmitting, !isOutcomeUnknown else { return }
        guard let service, let context else {
            errorMessage = SalesOrderError.notConfigured.userMessage
            return
        }
        errorMessage = nil
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            let submission = try SalesOrderPhase4Logic.makeFactoryShipmentSubmission(
                context: context,
                selectedPartIDs: selectedPartIDs,
                destinations: destinations,
                trackingNumbers: trackingNumbers,
                mode: mode,
                reason: reason
            )
            let result = try await service.submitFactoryShipment(orderID: detail.id, submission: submission)
            onCompleted(result.successMessage)
            dismiss()
        }
        catch is CancellationError {
            return
        }
        catch {
            if SalesOrderPhase4ErrorMapper.isUnauthorized(error) {
                onUnauthorized()
                return
            }
            if SalesOrderPhase4ErrorMapper.isOutcomeUnknown(error) {
                isOutcomeUnknown = true
                errorMessage = "发货结果未知，请关闭后刷新订单确认状态，不要重复提交。"
                await onRefreshRequested()
            }
            else {
                errorMessage = SalesOrderPhase4ErrorMapper.message(for: error, fallback: "工厂发货失败，请稍后重试")
                if SalesOrderPhase4ErrorMapper.isConflict(error) {
                    await loadContext(initial: false)
                }
            }
        }
    }
}

// MARK: - 货物入仓

/// 仓库入仓 Sheet：选择待入仓货件、可选指定入仓时间与备注；时间类错误保留表单供修正。
struct SalesOrderWarehouseReceiptSheet: View {
    let detail: SalesOrderDetail
    let service: (any SalesOrdersPhase4Serving)?
    let onUnauthorized: @MainActor () -> Void
    let onCompleted: (String) -> Void
    let onRefreshRequested: @MainActor () async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var context: SalesOrderWarehouseReceiptContext?
    @State private var isLoading = true
    @State private var loadErrorMessage: String?
    @State private var errorMessage: String?
    @State private var selectedPartIDs: Set<String> = []
    @State private var specifyReceivedAt = false
    @State private var receivedAt = Date()
    @State private var remark = ""
    @State private var isSubmitting = false
    @State private var isOutcomeUnknown = false

    private var isLocked: Bool { isSubmitting || isOutcomeUnknown }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "货物入仓",
            subtitle: "\(detail.orderNo) · \(detail.customer.name)",
            isCloseDisabled: isSubmitting,
            maxContentHeight: 620,
            maxSheetHeight: 800
        ) {
            if !isSubmitting { dismiss() }
        } content: {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                if let errorMessage {
                    QsErrorBanner(errorMessage)
                }
                if isLoading {
                    QsLoadingView("正在加载待入仓货件…")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, AppSpacing.xl)
                }
                else if let loadErrorMessage {
                    QsErrorBanner(loadErrorMessage, onRetry: {
                        Task { await loadContext(initial: true) }
                    })
                }
                else if let context {
                    contextContent(context)
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
            .padding(.bottom, AppSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onChange(of: remark) { _, _ in
                errorMessage = nil
            }
        } footer: {
            QsSheetFooter {
                QsSecondaryButton(isOutcomeUnknown ? "关闭" : "返回", isDisabled: isSubmitting) {
                    dismiss()
                }
            } trailing: {
                QsPrimaryButton(
                    "确认入仓",
                    isLoading: isSubmitting,
                    isDisabled: isSubmitting || isLoading || isOutcomeUnknown || selectedPartIDs.isEmpty
                ) {
                    Task { await submit() }
                }
            }
        }
        .task {
            await loadContext(initial: true)
        }
    }

    @ViewBuilder
    private func contextContent(_ context: SalesOrderWarehouseReceiptContext) -> some View {
        SalesOrderFormNotice(
            style: .info,
            message: "提交后所选货件将记录入仓；全部货件入仓后订单自动进入待装柜。"
        )

        ForEach(context.purchaseOrders) { order in
            orderSection(order)
        }

        if context.eligibleParts.isEmpty {
            SalesOrderFormNotice(style: .warning, message: "当前没有待入仓货件，请刷新后重试。")
        }

        if !context.eligibleParts.isEmpty {
            SalesOrderFormSection(title: "入仓设置") {
                Toggle(isOn: $specifyReceivedAt) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("指定入仓时间")
                            .font(AppTypography.body)
                            .foregroundStyle(AppColor.ink)
                        Text("不指定时由服务端使用当前时间")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                    }
                }
                .tint(AppColor.brand)
                .disabled(isLocked)

                if specifyReceivedAt {
                    DatePicker(
                        "入仓时间",
                        selection: $receivedAt,
                        in: ...Date(),
                        displayedComponents: [.date, .hourAndMinute]
                    )
                    .font(AppTypography.secondary)
                    .disabled(isLocked)
                }

                SalesOrderActionFieldHeader(
                    title: "备注",
                    count: remark.unicodeScalars.count,
                    maxLength: SalesOrderPhase4Logic.reasonMaxLength
                )
                SalesOrderActionTextArea(
                    placeholder: "填写本次入仓说明（选填，最多 500 字）",
                    text: $remark,
                    maxLength: SalesOrderPhase4Logic.reasonMaxLength,
                    minHeight: 76,
                    isDisabled: isLocked
                )
            }
        }
    }

    @ViewBuilder
    private func orderSection(_ order: SalesOrderWarehouseReceiptContextPurchaseOrder) -> some View {
        let eligible = order.eligibleParts
        if !eligible.isEmpty {
            SalesOrderFormSection(
                title: order.orderNo,
                subtitle: "\(order.supplierLabel) · \(order.lineSummary.lineCount) 项 / \(order.lineSummary.totalQuantity) 件"
            ) {
                if let mark = order.shippingMarkText?.trimmingCharacters(in: .whitespacesAndNewlines), !mark.isEmpty {
                    SalesOrderInfoRow(title: "唛头", value: mark, monospaced: false)
                }
                if !order.lineSummary.previews.isEmpty {
                    Text(order.lineSummary.previews.map { "\($0.productName) × \($0.quantity)" }.joined(separator: "、"))
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(eligible) { part in
                    SalesOrderPhase4Tile {
                        SalesOrderCheckRow(
                            title: part.displayNo,
                            subtitle: partSubtitle(part),
                            isSelected: selectedPartIDs.contains(part.id),
                            isEnabled: !isLocked
                        ) {
                            if selectedPartIDs.contains(part.id) {
                                selectedPartIDs.remove(part.id)
                            }
                            else {
                                selectedPartIDs.insert(part.id)
                            }
                        }
                    }
                }
            }
        }
    }

    private func partSubtitle(_ part: SalesOrderPurchasePart) -> String? {
        var pieces: [String] = []
        if let shippedAt = part.shippedAt {
            pieces.append("发货 \(SalesOrdersFormatting.formatDateTime(shippedAt))")
        }
        if let tracking = part.trackingNo?.trimmingCharacters(in: .whitespacesAndNewlines), !tracking.isEmpty {
            pieces.append("单号 \(tracking)")
        }
        if let mark = part.shippingMarkText?.trimmingCharacters(in: .whitespacesAndNewlines), !mark.isEmpty {
            pieces.append("唛头 \(mark)")
        }
        if !part.itemsSummary.isEmpty {
            pieces.append(part.itemsSummary)
        }
        return pieces.isEmpty ? nil : pieces.joined(separator: " · ")
    }

    private func loadContext(initial: Bool) async {
        guard let service else {
            isLoading = false
            loadErrorMessage = SalesOrderError.notConfigured.userMessage
            return
        }
        if initial || context == nil {
            isLoading = true
        }
        loadErrorMessage = nil
        do {
            let loaded = try await service.warehouseReceiptContext(orderID: detail.id)
            if initial {
                selectedPartIDs = SalesOrderPhase4Logic.defaultWarehouseReceiptSelection(context: loaded)
            }
            else {
                selectedPartIDs = selectedPartIDs.intersection(Set(loaded.eligibleParts.map(\.id)))
            }
            context = loaded
            isLoading = false
        }
        catch is CancellationError {
            return
        }
        catch {
            isLoading = false
            if SalesOrderPhase4ErrorMapper.isUnauthorized(error) {
                onUnauthorized()
                return
            }
            loadErrorMessage = SalesOrderPhase4ErrorMapper.message(for: error, fallback: "待入仓货件加载失败，请重试")
        }
    }

    private func submit() async {
        guard !isSubmitting, !isOutcomeUnknown else { return }
        guard let service, let context else {
            errorMessage = SalesOrderError.notConfigured.userMessage
            return
        }
        errorMessage = nil
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            let submission = try SalesOrderPhase4Logic.makeWarehouseReceiptSubmission(
                context: context,
                selectedPartIDs: selectedPartIDs,
                receivedAt: specifyReceivedAt ? receivedAt : nil,
                remark: remark
            )
            let result = try await service.submitWarehouseReceipt(orderID: detail.id, submission: submission)
            onCompleted(result.successMessage)
            dismiss()
        }
        catch is CancellationError {
            return
        }
        catch {
            if SalesOrderPhase4ErrorMapper.isUnauthorized(error) {
                onUnauthorized()
                return
            }
            if SalesOrderPhase4ErrorMapper.isOutcomeUnknown(error) {
                isOutcomeUnknown = true
                errorMessage = "入仓结果未知，请关闭后刷新订单确认状态，不要重复提交。"
                await onRefreshRequested()
            }
            else if let apiError = (error as? SalesOrderError)?.apiError,
                    apiError.code == "SALES_WAREHOUSE_RECEIPT_TIME_FUTURE"
                        || apiError.code == "SALES_WAREHOUSE_RECEIPT_TIME_BEFORE_SHIPMENT" {
                // 时间校验错误属于可修正表单错误：保留表单与已选货件，供用户调整时间后重试。
                errorMessage = apiError.message
            }
            else {
                errorMessage = SalesOrderPhase4ErrorMapper.message(for: error, fallback: "货物入仓失败，请稍后重试")
                if SalesOrderPhase4ErrorMapper.isConflict(error) {
                    await loadContext(initial: false)
                }
            }
        }
    }
}
