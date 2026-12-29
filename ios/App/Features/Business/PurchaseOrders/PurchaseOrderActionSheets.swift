import DesignSystem
import PurchaseOrders
import SwiftUI

// MARK: - 工厂发货

/// 采购单工厂发货 Sheet：加载最新采购单详情与目的仓字典，逐货件选择目的仓并可选填物流单号。
struct PurchaseOrderFactoryShipmentSheet: View {
    let orderID: String
    let orderNo: String
    let service: (any PurchaseOrdersServing)?
    let onUnauthorized: @MainActor () -> Void
    let onCompleted: (String) -> Void
    let onRefreshRequested: @MainActor () async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var detail: PurchaseOrderDetail?
    @State private var warehouses: [PurchaseOrderWarehouseOption] = []
    @State private var isLoading = true
    @State private var loadErrorMessage: String?
    @State private var selectedPartIDs: Set<String> = []
    @State private var destinations: [String: String] = [:]
    @State private var trackingNumbers: [String: String] = [:]
    @State private var reason = ""
    @State private var errorMessage: String?
    @State private var picker: SalesOrderPickerRequest?
    @State private var isSubmitting = false
    @State private var isOutcomeUnknown = false

    private var isLocked: Bool { isSubmitting || isOutcomeUnknown }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "工厂发货",
            subtitle: orderNo,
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
                    QsLoadingView("正在加载采购单详情…")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, AppSpacing.xl)
                }
                else if let loadErrorMessage {
                    QsErrorBanner(loadErrorMessage, onRetry: {
                        Task { await loadDetail(preserveSelection: false) }
                    })
                }
                else if let detail {
                    content(detail)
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
                    isDisabled: isSubmitting || isLoading || isOutcomeUnknown || selectedPartIDs.isEmpty || detail == nil
                ) {
                    Task { await submit() }
                }
            }
        }
        .task {
            await loadDetail(preserveSelection: false)
        }
        .sheet(item: $picker) { request in
            SalesOrderOptionPickerSheet(request: request)
        }
    }

    @ViewBuilder
    private func content(_ detail: PurchaseOrderDetail) -> some View {
        let eligible = PurchaseOrdersLogic.eligibleFactoryShipmentParts(detail)
            .sorted { $0.partNumber < $1.partNumber }
        let eligibleIDs = Set(eligible.map(\.id))

        SalesOrderFormNotice(
            style: .info,
            message: "提交后将记录所选货件的发货时间；全部货件发完后采购单履约状态自动推进。"
        )
        PurchaseOrderActionOrderSummary(
            orderNo: detail.orderNo,
            supplier: detail.supplier.label,
            primaryLabel: "采购总价",
            primaryValue: "\(detail.currencyCode) \(PurchaseOrdersFormatting.formatAmount(detail.amounts.purchaseTotalAmount))",
            secondaryLabel: "待发货货件",
            secondaryValue: "\(eligible.count) / \(detail.partCount) 件"
        )

        if eligible.isEmpty {
            SalesOrderFormNotice(style: .warning, message: "当前采购单没有可发货货件，请刷新后重试。")
        }
        else {
            SalesOrderFormSection(
                title: "待发货货件（\(eligible.count)）",
                subtitle: "每个所选货件必须选择目的仓；物流单号选填，最多 100 字。"
            ) {
                if eligible.count > 1 {
                    HStack(spacing: AppSpacing.sm) {
                        QsSecondaryButton(selectedPartIDs == eligibleIDs ? "已全选" : "全选未发货") {
                            selectedPartIDs = eligibleIDs
                        }
                        .disabled(isLocked || selectedPartIDs == eligibleIDs)
                        if !selectedPartIDs.isEmpty {
                            Button("清空选择") {
                                selectedPartIDs.removeAll()
                            }
                            .font(AppTypography.caption.weight(.medium))
                            .foregroundStyle(AppColor.titanium)
                            .disabled(isLocked)
                        }
                    }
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
                            toggle(part: part)
                        }
                        if isSelected {
                            SalesOrderFormSelectField(
                                title: "目的仓",
                                value: warehouseLabel(for: destinations[part.id]),
                                placeholder: "请选择目的仓",
                                isDisabled: isLocked,
                                isRequired: true
                            ) {
                                presentWarehousePicker(part: part)
                            }
                            SalesOrderCompactInput(
                                label: "物流单号（选填）",
                                text: Binding(
                                    get: { trackingNumbers[part.id] ?? "" },
                                    set: { trackingNumbers[part.id] = $0; errorMessage = nil }
                                ),
                                placeholder: "最多 100 字",
                                isDisabled: isLocked
                            )
                        }
                    }
                }
            }

            SalesOrderFormSection(title: "原因（选填）") {
                SalesOrderActionFieldHeader(
                    title: "原因",
                    count: reason.unicodeScalars.count,
                    maxLength: 500
                )
                SalesOrderActionTextArea(
                    placeholder: "填写本次发货说明（选填，最多 500 字）",
                    text: $reason,
                    maxLength: 500,
                    minHeight: 76,
                    isDisabled: isLocked
                )
            }
        }
    }

    private func partSubtitle(_ part: PurchaseOrderPart) -> String? {
        var pieces: [String] = []
        if !part.itemsSummary.isEmpty { pieces.append(part.itemsSummary) }
        if let mark = part.shippingMarkText?.trimmingCharacters(in: .whitespacesAndNewlines), !mark.isEmpty {
            pieces.append("唛头 \(mark)")
        }
        return pieces.isEmpty ? nil : pieces.joined(separator: " · ")
    }

    private func warehouseLabel(for value: String?) -> String? {
        guard let value, !value.isEmpty else { return nil }
        return warehouses.first { $0.value == value }?.label ?? value
    }

    private func presentWarehousePicker(part: PurchaseOrderPart) {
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
            errorMessage = nil
        }
    }

    private func toggle(part: PurchaseOrderPart) {
        guard !isLocked else { return }
        if selectedPartIDs.contains(part.id) {
            selectedPartIDs.remove(part.id)
        }
        else {
            selectedPartIDs.insert(part.id)
        }
        errorMessage = nil
    }

    private func loadDetail(preserveSelection: Bool) async {
        guard let service else {
            isLoading = false
            loadErrorMessage = PurchaseOrderError.notConfigured.userMessage
            return
        }
        if detail == nil { isLoading = true }
        loadErrorMessage = nil
        do {
            let loaded = try await service.detail(id: orderID)
            if warehouses.isEmpty {
                warehouses = try await service.warehouseOptions(code: "mainland.warehouse")
                    .filter(\.isEnabled)
            }
            let eligibleIDs = Set(PurchaseOrdersLogic.eligibleFactoryShipmentParts(loaded).map(\.id))
            if preserveSelection {
                selectedPartIDs = selectedPartIDs.intersection(eligibleIDs)
            }
            else {
                selectedPartIDs = PurchaseOrdersLogic.defaultFactoryShipmentSelection(detail: loaded)
            }
            detail = loaded
            isLoading = false
        }
        catch is CancellationError {
            return
        }
        catch {
            isLoading = false
            if PurchaseOrderActionErrorMapper.isUnauthorized(error) {
                onUnauthorized()
                return
            }
            loadErrorMessage = Self.message(for: error, fallback: "采购单详情加载失败，请重试")
        }
    }

    private func submit() async {
        guard !isSubmitting, !isOutcomeUnknown else { return }
        guard let service, let detail else {
            errorMessage = PurchaseOrderError.notConfigured.userMessage
            return
        }
        errorMessage = nil
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            let submission = try PurchaseOrdersLogic.makeFactoryShipmentSubmission(
                detail: detail,
                selectedPartIDs: selectedPartIDs,
                destinations: destinations,
                trackingNumbers: trackingNumbers,
                reason: reason
            )
            let result = try await service.submitFactoryShipment(
                orderID: orderID,
                submission: submission
            )
            onCompleted(result.successMessage)
            dismiss()
        }
        catch is CancellationError {
            return
        }
        catch {
            await handleSubmitError(error, preserveSelectionOnReload: true)
        }
    }

    private func handleSubmitError(_ error: Error, preserveSelectionOnReload: Bool) async {
        if let validation = error as? PurchaseOrderValidationError {
            errorMessage = validation.message
            return
        }
        if PurchaseOrderActionErrorMapper.isUnauthorized(error) {
            onUnauthorized()
            return
        }
        if PurchaseOrderActionErrorMapper.isOutcomeUnknown(error) {
            isOutcomeUnknown = true
            errorMessage = "发货结果未知，请关闭后刷新订单确认状态，不要重复提交。"
            await onRefreshRequested()
            return
        }
        errorMessage = Self.message(for: error, fallback: "工厂发货失败，请稍后重试")
        if PurchaseOrderActionErrorMapper.isConflict(error) {
            await loadDetail(preserveSelection: preserveSelectionOnReload)
        }
    }

    private static func message(for error: Error, fallback: String) -> String {
        if let error = error as? PurchaseOrderError {
            return error.userMessage
        }
        if let error = error as? PurchaseOrderValidationError {
            return error.message
        }
        return fallback
    }
}

// MARK: - 仓库收货

/// 采购单仓库收货 Sheet：加载最新详情，选择一个或多个待入仓货件并可选指定入仓时间与备注。
struct PurchaseOrderWarehouseReceiptSheet: View {
    let orderID: String
    let orderNo: String
    let service: (any PurchaseOrdersServing)?
    let onUnauthorized: @MainActor () -> Void
    let onUpdated: (PurchaseOrderDetail, String) -> Void
    let onRefreshRequested: @MainActor () async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var detail: PurchaseOrderDetail?
    @State private var isLoading = true
    @State private var loadErrorMessage: String?
    @State private var selectedPartIDs: Set<String> = []
    @State private var specifyReceivedAt = false
    @State private var receivedAt = Date()
    @State private var remark = ""
    @State private var errorMessage: String?
    @State private var isSubmitting = false
    @State private var isOutcomeUnknown = false

    private var isLocked: Bool { isSubmitting || isOutcomeUnknown }

    private static let timeErrorCodes: Set<String> = [
        "PURCHASE_WAREHOUSE_RECEIPT_TIME_BEFORE_SHIPMENT",
        "PURCHASE_WAREHOUSE_RECEIPT_TIME_FUTURE",
    ]

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "货物入仓",
            subtitle: orderNo,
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
                    QsLoadingView("正在加载采购单详情…")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, AppSpacing.xl)
                }
                else if let loadErrorMessage {
                    QsErrorBanner(loadErrorMessage, onRetry: {
                        Task { await loadDetail(preserveSelection: false) }
                    })
                }
                else if let detail {
                    content(detail)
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
                    isDisabled: isSubmitting || isLoading || isOutcomeUnknown || selectedPartIDs.isEmpty || detail == nil
                ) {
                    Task { await submit() }
                }
            }
        }
        .task {
            await loadDetail(preserveSelection: false)
        }
    }

    @ViewBuilder
    private func content(_ detail: PurchaseOrderDetail) -> some View {
        let eligible = PurchaseOrdersLogic.eligibleWarehouseReceiptParts(detail)
            .sorted { $0.partNumber < $1.partNumber }
        let eligibleIDs = Set(eligible.map(\.id))

        SalesOrderFormNotice(
            style: .info,
            message: "提交后将记录所选货件的入仓时间；全部货件入仓后采购单履约状态自动推进。"
        )
        PurchaseOrderActionOrderSummary(
            orderNo: detail.orderNo,
            supplier: detail.supplier.label,
            primaryLabel: "采购总价",
            primaryValue: "\(detail.currencyCode) \(PurchaseOrdersFormatting.formatAmount(detail.amounts.purchaseTotalAmount))",
            secondaryLabel: "待入仓货件",
            secondaryValue: "\(eligible.count) / \(detail.partCount) 件"
        )

        if eligible.isEmpty {
            SalesOrderFormNotice(style: .warning, message: "当前采购单没有待入仓货件，请刷新后重试。")
        }
        else {
            SalesOrderFormSection(
                title: "待入仓货件（\(eligible.count)）",
                subtitle: "可选择一个或多个货件；入仓时间不得早于所选货件发货时间。"
            ) {
                if eligible.count > 1 {
                    HStack(spacing: AppSpacing.sm) {
                        QsSecondaryButton(selectedPartIDs == eligibleIDs ? "已全选" : "全选待入仓") {
                            selectedPartIDs = eligibleIDs
                            errorMessage = nil
                        }
                        .disabled(isLocked || selectedPartIDs == eligibleIDs)
                        if !selectedPartIDs.isEmpty {
                            Button("清空选择") {
                                selectedPartIDs.removeAll()
                                errorMessage = nil
                            }
                            .font(AppTypography.caption.weight(.medium))
                            .foregroundStyle(AppColor.titanium)
                            .disabled(isLocked)
                        }
                    }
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
                            errorMessage = nil
                        }
                    }
                }
            }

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
                .onChange(of: specifyReceivedAt) { _, _ in
                    errorMessage = nil
                }

                if specifyReceivedAt {
                    DatePicker(
                        "入仓时间",
                        selection: $receivedAt,
                        in: ...Date(),
                        displayedComponents: [.date, .hourAndMinute]
                    )
                    .font(AppTypography.secondary)
                    .disabled(isLocked)
                    .onChange(of: receivedAt) { _, _ in
                        errorMessage = nil
                    }
                }

                SalesOrderActionFieldHeader(
                    title: "备注",
                    count: remark.unicodeScalars.count,
                    maxLength: 500
                )
                SalesOrderActionTextArea(
                    placeholder: "填写本次入仓说明（选填，最多 500 字）",
                    text: $remark,
                    maxLength: 500,
                    minHeight: 76,
                    isDisabled: isLocked
                )
            }
        }
    }

    private func partSubtitle(_ part: PurchaseOrderPart) -> String? {
        var pieces: [String] = []
        if let shippedAt = part.shippedAt {
            pieces.append("发货 \(PurchaseOrdersFormatting.formatDateTime(shippedAt))")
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

    private func loadDetail(preserveSelection: Bool) async {
        guard let service else {
            isLoading = false
            loadErrorMessage = PurchaseOrderError.notConfigured.userMessage
            return
        }
        if detail == nil { isLoading = true }
        loadErrorMessage = nil
        do {
            let loaded = try await service.detail(id: orderID)
            let eligibleIDs = Set(PurchaseOrdersLogic.eligibleWarehouseReceiptParts(loaded).map(\.id))
            if preserveSelection {
                selectedPartIDs = selectedPartIDs.intersection(eligibleIDs)
            }
            else {
                selectedPartIDs = PurchaseOrdersLogic.defaultWarehouseReceiptSelection(detail: loaded)
            }
            detail = loaded
            isLoading = false
        }
        catch is CancellationError {
            return
        }
        catch {
            isLoading = false
            if PurchaseOrderActionErrorMapper.isUnauthorized(error) {
                onUnauthorized()
                return
            }
            loadErrorMessage = Self.message(for: error, fallback: "采购单详情加载失败，请重试")
        }
    }

    private func submit() async {
        guard !isSubmitting, !isOutcomeUnknown else { return }
        guard let service, let detail else {
            errorMessage = PurchaseOrderError.notConfigured.userMessage
            return
        }
        errorMessage = nil
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            let submission = try PurchaseOrdersLogic.makeWarehouseReceiptSubmission(
                detail: detail,
                selectedPartIDs: selectedPartIDs,
                receivedAt: specifyReceivedAt ? receivedAt : nil,
                remark: remark
            )
            let updated = try await service.submitWarehouseReceipt(
                orderID: orderID,
                submission: submission
            )
            onUpdated(updated, PurchaseOrdersLogic.warehouseReceiptSuccessMessage(updated))
            dismiss()
        }
        catch is CancellationError {
            return
        }
        catch {
            await handleSubmitError(error)
        }
    }

    private func handleSubmitError(_ error: Error) async {
        if let validation = error as? PurchaseOrderValidationError {
            errorMessage = validation.message
            return
        }
        if PurchaseOrderActionErrorMapper.isUnauthorized(error) {
            onUnauthorized()
            return
        }
        if PurchaseOrderActionErrorMapper.isOutcomeUnknown(error) {
            isOutcomeUnknown = true
            errorMessage = "入仓结果未知，请关闭后刷新订单确认状态，不要重复提交。"
            await onRefreshRequested()
            return
        }
        if let apiError = (error as? PurchaseOrderError)?.apiError,
           Self.timeErrorCodes.contains(apiError.code) {
            // 时间边界属于可修正输入，保留表单与选择供用户调整时间后直接重提。
            errorMessage = apiError.message
            return
        }
        errorMessage = Self.message(for: error, fallback: "货物入仓失败，请稍后重试")
        if PurchaseOrderActionErrorMapper.isConflict(error) {
            await loadDetail(preserveSelection: true)
        }
    }

    private static func message(for error: Error, fallback: String) -> String {
        if let error = error as? PurchaseOrderError {
            return error.userMessage
        }
        if let error = error as? PurchaseOrderValidationError {
            return error.message
        }
        return fallback
    }
}

// MARK: - 取消采购单

/// 取消采购单 Sheet：重读详情后按运营列表口径校验可取消性，原因必填。
struct PurchaseOrderCancelSheet: View {
    let orderID: String
    let orderNo: String
    let permissions: [String]
    let entryMode: PurchaseOrderViewMode
    let service: (any PurchaseOrdersServing)?
    let onUnauthorized: @MainActor () -> Void
    let onUpdated: (PurchaseOrderDetail, String) -> Void
    let onRefreshRequested: @MainActor () async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var detail: PurchaseOrderDetail?
    @State private var isLoading = true
    @State private var loadErrorMessage: String?
    @State private var reason = ""
    @State private var reasonError: String?
    @State private var errorMessage: String?
    @State private var isSubmitting = false
    @State private var isOutcomeUnknown = false

    private var isLocked: Bool { isSubmitting || isOutcomeUnknown }

    private var blockedMessage: String? {
        guard let detail else { return nil }
        return PurchaseOrdersLogic.cancelBlockedMessage(
            detail: detail,
            permissions: permissions,
            entryMode: entryMode
        )
    }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "取消采购单",
            subtitle: orderNo,
            isCloseDisabled: isSubmitting,
            maxContentHeight: 560,
            maxSheetHeight: 760
        ) {
            if !isSubmitting { dismiss() }
        } content: {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                if let errorMessage {
                    QsErrorBanner(errorMessage)
                }
                if isLoading {
                    QsLoadingView("正在加载采购单详情…")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, AppSpacing.xl)
                }
                else if let loadErrorMessage {
                    QsErrorBanner(loadErrorMessage, onRetry: {
                        Task { await loadDetail() }
                    })
                }
                else if let detail {
                    content(detail)
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
            .padding(.bottom, AppSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onChange(of: reason) { _, _ in
                reasonError = nil
                errorMessage = nil
            }
        } footer: {
            QsSheetFooter {
                QsSecondaryButton(isOutcomeUnknown ? "关闭" : "返回", isDisabled: isSubmitting) {
                    dismiss()
                }
            } trailing: {
                QsDestructiveButton(
                    "确认取消",
                    isLoading: isSubmitting,
                    isDisabled: isSubmitting || isLoading || isOutcomeUnknown || detail == nil || blockedMessage != nil
                ) {
                    Task { await submit() }
                }
            }
        }
        .task {
            await loadDetail()
        }
    }

    @ViewBuilder
    private func content(_ detail: PurchaseOrderDetail) -> some View {
        SalesOrderFormNotice(
            style: .danger,
            message: "取消后采购单进入已取消终态，停止履约与付款；已有货件发出或存在有效付款时无法取消。"
        )
        if let blockedMessage {
            SalesOrderFormNotice(style: .warning, message: blockedMessage)
        }
        PurchaseOrderActionOrderSummary(
            orderNo: detail.orderNo,
            supplier: detail.supplier.label,
            primaryLabel: "采购总价",
            primaryValue: "\(detail.currencyCode) \(PurchaseOrdersFormatting.formatAmount(detail.amounts.purchaseTotalAmount))",
            secondaryLabel: "已付 / 未付",
            secondaryValue: "\(PurchaseOrdersFormatting.formatAmount(detail.amounts.paidAmount)) / \(PurchaseOrdersFormatting.formatAmount(detail.amounts.outstandingAmount))"
        )
        SalesOrderFormSection(title: "取消原因") {
            SalesOrderActionFieldHeader(
                title: "原因",
                count: reason.unicodeScalars.count,
                maxLength: 500,
                isRequired: true
            )
            SalesOrderActionTextArea(
                placeholder: "请填写取消原因（最多 500 字）",
                text: $reason,
                maxLength: 500,
                minHeight: 96,
                isDisabled: isLocked || blockedMessage != nil
            )
            if let reasonError {
                QsInlineError(reasonError)
            }
        }
    }

    private func loadDetail() async {
        guard let service else {
            isLoading = false
            loadErrorMessage = PurchaseOrderError.notConfigured.userMessage
            return
        }
        if detail == nil { isLoading = true }
        loadErrorMessage = nil
        do {
            detail = try await service.detail(id: orderID)
            isLoading = false
        }
        catch is CancellationError {
            return
        }
        catch {
            isLoading = false
            if PurchaseOrderActionErrorMapper.isUnauthorized(error) {
                onUnauthorized()
                return
            }
            loadErrorMessage = Self.message(for: error, fallback: "采购单详情加载失败，请重试")
        }
    }

    private func submit() async {
        guard !isSubmitting, !isOutcomeUnknown else { return }
        guard let service, let detail = detail else {
            errorMessage = PurchaseOrderError.notConfigured.userMessage
            return
        }
        if let blockedMessage {
            errorMessage = blockedMessage
            return
        }
        guard let normalizedReason = PurchaseOrdersLogic.normalizedRequiredReason(reason, maxLength: 500) else {
            reasonError = "请填写取消原因（1–500 字）"
            return
        }
        reasonError = nil
        errorMessage = nil
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            let updated = try await service.cancelOrder(orderID: orderID, reason: normalizedReason)
            onUpdated(updated, "采购单已取消")
            dismiss()
        }
        catch is CancellationError {
            return
        }
        catch {
            if PurchaseOrderActionErrorMapper.isUnauthorized(error) {
                onUnauthorized()
                return
            }
            if PurchaseOrderActionErrorMapper.isOutcomeUnknown(error) {
                isOutcomeUnknown = true
                errorMessage = "取消结果未知，请关闭后刷新订单确认状态，不要重复提交。"
                await onRefreshRequested()
                return
            }
            errorMessage = Self.message(for: error, fallback: "取消采购单失败，请稍后重试")
            if PurchaseOrderActionErrorMapper.isConflict(error) {
                await loadDetail()
            }
            _ = detail
        }
    }

    private static func message(for error: Error, fallback: String) -> String {
        if let error = error as? PurchaseOrderError {
            return error.userMessage
        }
        if let error = error as? PurchaseOrderValidationError {
            return error.message
        }
        return fallback
    }
}

// MARK: - 公共摘要

/// 采购写操作 Sheet 顶部订单摘要。
private struct PurchaseOrderActionOrderSummary: View {
    let orderNo: String
    let supplier: String
    let primaryLabel: String
    let primaryValue: String
    let secondaryLabel: String
    let secondaryValue: String

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            summaryRow("采购单号", orderNo, monospaced: true)
            summaryRow("供应商", supplier)
            summaryRow(primaryLabel, primaryValue, monospaced: true)
            summaryRow(secondaryLabel, secondaryValue, monospaced: true)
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

/// 采购写操作错误判定：只识别采购领域错误，避免与销售订单错误混淆。
enum PurchaseOrderActionErrorMapper {
    static func isUnauthorized(_ error: Error) -> Bool {
        (error as? PurchaseOrderError)?.isUnauthorized == true
    }

    static func isOutcomeUnknown(_ error: Error) -> Bool {
        (error as? PurchaseOrderError)?.isOutcomeUnknown == true
    }

    static func isConflict(_ error: Error) -> Bool {
        (error as? PurchaseOrderError)?.isConflict == true
    }
}

/// 采购列表/详情写操作 Sheet 路由。
enum PurchaseOrderWriteSheet: Identifiable {
    case factoryShipment(orderID: String, orderNo: String)
    case warehouseReceipt(orderID: String, orderNo: String)
    case cancel(orderID: String, orderNo: String)

    var id: String {
        switch self {
        case .factoryShipment(let id, _): "ship-\(id)"
        case .warehouseReceipt(let id, _): "warehouse-\(id)"
        case .cancel(let id, _): "cancel-\(id)"
        }
    }
}
