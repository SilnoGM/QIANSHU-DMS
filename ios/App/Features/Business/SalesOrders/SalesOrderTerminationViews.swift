import DesignSystem
import SalesOrders
import SwiftUI

// MARK: - 终止订单

/// 终止订单 Sheet：加载终止上下文，展示全部待处理货件；有已装柜货件时必须选择海外仓与合并组处理方式。
struct SalesOrderTerminationSheet: View {
    let detail: SalesOrderDetail
    let service: (any SalesOrdersPhase4Serving)?
    let onUnauthorized: @MainActor () -> Void
    let onUpdated: (SalesOrderDetail) -> Void
    let onCompleted: (String) -> Void
    let onRefreshRequested: @MainActor () async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var context: SalesOrderTerminationContext?
    @State private var isLoading = true
    @State private var loadErrorMessage: String?
    @State private var reason = ""
    @State private var reasonError: String?
    @State private var errorMessage: String?
    @State private var overseasWarehouseValue: String?
    @State private var warehouseOptions: [SalesOrderWarehouseOption] = []
    @State private var loadGroupHandling: SalesOrderLoadGroupHandling = .revoke
    @State private var picker: SalesOrderPickerRequest?
    @State private var isSubmitting = false
    @State private var isOutcomeUnknown = false

    private var isLocked: Bool { isSubmitting || isOutcomeUnknown }
    private var selectedWarehouseLabel: String? {
        warehouseOptions.first { $0.value == overseasWarehouseValue }?.label
    }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "终止订单",
            subtitle: "\(detail.orderNo) · \(detail.customer.name)",
            isCloseDisabled: isSubmitting,
            maxContentHeight: 600,
            maxSheetHeight: 780
        ) {
            if !isSubmitting { dismiss() }
        } content: {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                if let errorMessage {
                    QsErrorBanner(errorMessage)
                }
                if isLoading {
                    QsLoadingView("正在加载终止条件…")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, AppSpacing.xl)
                }
                else if let loadErrorMessage {
                    QsErrorBanner(loadErrorMessage, onRetry: {
                        Task { await loadContext() }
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
                    "确认终止",
                    isLoading: isSubmitting,
                    isDisabled: isSubmitting || isLoading || isOutcomeUnknown || context?.canTerminate != true
                ) {
                    Task { await submit() }
                }
            }
        }
        .task {
            await loadContext()
        }
        .sheet(item: $picker) { request in
            SalesOrderOptionPickerSheet(request: request)
        }
    }

    @ViewBuilder
    private func contextContent(_ context: SalesOrderTerminationContext) -> some View {
        SalesOrderFormNotice(style: .danger, message: "终止后订单进入终态且不可恢复；待处理货件将随终止一并处理。")
        SalesOrderActionOrderSummary(detail: detail)

        if !context.canTerminate {
            SalesOrderFormNotice(
                style: .warning,
                message: context.blockedReason?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty
                    ?? "当前订单不满足终止条件，请刷新详情后重试"
            )
        }
        if context.pendingReceiptCount > 0 {
            SalesOrderFormNotice(style: .warning, message: "当前有 \(context.pendingReceiptCount) 笔在途收款申请，需先处理后再终止。")
        }

        let pending = context.pendingShipments
        SalesOrderFormSection(
            title: "待处理货件（\(pending.count)）",
            subtitle: pending.isEmpty
                ? "没有待处理货件；确认后将直接通过状态更新终止订单。"
                : "服务端要求同时处理全部待处理货件，以下货件将全部随订单终止。"
        ) {
            if pending.isEmpty {
                Text("已处理货件 \(context.processedShipmentCount) 个不受影响")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
            }
            else {
                ForEach(pending) { shipment in
                    SalesOrderPhase4Tile {
                        HStack(alignment: .center, spacing: AppSpacing.sm) {
                            Text(shipment.displayNo)
                                .font(AppTypography.body.weight(.semibold).monospacedDigit())
                                .foregroundStyle(AppColor.ink)
                            Spacer(minLength: 0)
                            SalesOrderFormBadge(
                                title: shipment.viewStatus.isEmpty ? shipment.status : shipment.viewStatus,
                                style: shipment.loaded ? phase4WarningTagStyle : phase4NeutralTagStyle
                            )
                        }
                        let mark = shipment.shippingMarkText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                        if !mark.isEmpty {
                            Text("唛头 \(mark)")
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.titanium)
                        }
                        HStack(spacing: 6) {
                            if shipment.loaded {
                                Text("已装柜")
                                    .font(AppTypography.caption)
                                    .foregroundStyle(AppColor.warning)
                            }
                            if shipment.releasable {
                                Text("可释放装柜")
                                    .font(AppTypography.caption)
                                    .foregroundStyle(AppColor.info)
                            }
                            if let blocked = shipment.blockedReason, !blocked.isEmpty {
                                Text(blocked)
                                    .font(AppTypography.caption)
                                    .foregroundStyle(AppColor.destructive)
                            }
                        }
                    }
                }
                if context.processedShipmentCount > 0 {
                    Text("另有 \(context.processedShipmentCount) 个已处理货件不受影响")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                }
            }
        }

        if context.hasLoadedPendingShipment {
            SalesOrderFormSection(title: "已装柜货件处理") {
                SalesOrderFormSelectField(
                    title: "海外仓",
                    value: selectedWarehouseLabel,
                    placeholder: "请选择海外仓",
                    isDisabled: isLocked,
                    isRequired: true
                ) {
                    picker = SalesOrderPickerRequest(
                        title: "选择海外仓",
                        options: warehouseOptions.map {
                            SalesOrderPickerOption(
                                id: $0.value,
                                title: $0.label,
                                subtitle: $0.value,
                                isDisabled: !$0.isEnabled
                            )
                        },
                        selectedID: overseasWarehouseValue
                    ) { value in
                        overseasWarehouseValue = value
                    }
                }
                SalesOrderPhase4Segmented(
                    options: [
                        (.revoke, SalesOrderLoadGroupHandling.revoke.title),
                        (.keep, SalesOrderLoadGroupHandling.keep.title),
                    ],
                    selection: loadGroupHandling,
                    isDisabled: isLocked
                ) { handling in
                    loadGroupHandling = handling
                }
                Text(loadGroupHandling.detail)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }

        SalesOrderFormSection(title: "终止原因") {
            SalesOrderActionFieldHeader(
                title: "原因",
                count: reason.unicodeScalars.count,
                maxLength: SalesOrderPhase4Logic.reasonMaxLength,
                isRequired: true
            )
            SalesOrderActionTextArea(
                placeholder: "请填写终止原因（最多 500 字）",
                text: $reason,
                maxLength: SalesOrderPhase4Logic.reasonMaxLength,
                minHeight: 96,
                isDisabled: isLocked
            )
            if let reasonError {
                QsInlineError(reasonError)
            }
        }
    }

    private func loadContext() async {
        guard let service else {
            isLoading = false
            loadErrorMessage = SalesOrderError.notConfigured.userMessage
            return
        }
        if context == nil {
            isLoading = true
        }
        loadErrorMessage = nil
        do {
            let loaded = try await service.terminationContext(orderID: detail.id)
            context = loaded
            if loaded.hasLoadedPendingShipment {
                loadGroupHandling = SalesOrderPhase4Logic.defaultLoadGroupHandling(for: loaded) ?? .revoke
                if warehouseOptions.isEmpty {
                    warehouseOptions = try await service.dictionaryOptions(code: "overseas.warehouse")
                        .filter(\.isEnabled)
                }
            }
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
            loadErrorMessage = SalesOrderPhase4ErrorMapper.message(for: error, fallback: "终止条件加载失败，请重试")
        }
    }

    private func submit() async {
        guard !isSubmitting, !isOutcomeUnknown else { return }
        guard let service, let context else {
            errorMessage = SalesOrderError.notConfigured.userMessage
            return
        }
        if SalesOrderPhase4Logic.normalizedReason(reason) == nil {
            reasonError = "请填写终止原因（1–500 字）"
            return
        }
        reasonError = nil
        errorMessage = nil
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            let submission = try SalesOrderPhase4Logic.makeTerminationSubmission(
                context: context,
                reason: reason,
                overseasWarehouseValue: context.hasLoadedPendingShipment ? overseasWarehouseValue : nil,
                loadGroupHandling: context.hasLoadedPendingShipment ? loadGroupHandling : nil
            )
            let updated = try await service.terminateOrder(orderID: detail.id, submission: submission)
            onUpdated(updated)
            onCompleted("订单已终止")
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
                errorMessage = "终止结果未知，请关闭后刷新订单确认状态，不要重复提交。"
                await onRefreshRequested()
            }
            else {
                errorMessage = SalesOrderPhase4ErrorMapper.message(for: error, fallback: "终止订单失败，请稍后重试")
                if SalesOrderPhase4ErrorMapper.isConflict(error) {
                    await loadContext()
                }
            }
        }
    }
}

// MARK: - 撤销终止

/// 撤销终止 Sheet：展示阻塞项与寄仓记录，要求精确输入订单编号；首次提交冻结幂等键。
struct SalesOrderTerminationReversalSheet: View {
    let detail: SalesOrderDetail
    let service: (any SalesOrdersPhase4Serving)?
    let onUnauthorized: @MainActor () -> Void
    let onCompleted: (String) -> Void
    let onRefreshRequested: @MainActor () async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var context: SalesOrderTerminationReversalContext?
    @State private var isLoading = true
    @State private var loadErrorMessage: String?
    @State private var confirmOrderNo = ""
    @State private var confirmError: String?
    @State private var reason = ""
    @State private var reasonError: String?
    @State private var errorMessage: String?
    @State private var idempotencyKey: String?
    @State private var isSubmitting = false
    @State private var isOutcomeUnknown = false

    private var isLocked: Bool { isSubmitting || isOutcomeUnknown }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "撤销终止",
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
                    QsLoadingView("正在加载撤销条件…")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, AppSpacing.xl)
                }
                else if let loadErrorMessage {
                    QsErrorBanner(loadErrorMessage, onRetry: {
                        Task { await loadContext() }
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
                reasonError = nil
                errorMessage = nil
            }
            .onChange(of: confirmOrderNo) { _, _ in
                confirmError = nil
                errorMessage = nil
            }
        } footer: {
            QsSheetFooter {
                QsSecondaryButton(isOutcomeUnknown ? "关闭" : "返回", isDisabled: isSubmitting) {
                    dismiss()
                }
            } trailing: {
                QsPrimaryButton(
                    "确认撤销终止",
                    isLoading: isSubmitting,
                    isDisabled: isSubmitting || isLoading || isOutcomeUnknown || context?.canApply != true
                ) {
                    Task { await submit() }
                }
            }
        }
        .task {
            await loadContext()
        }
    }

    @ViewBuilder
    private func contextContent(_ context: SalesOrderTerminationReversalContext) -> some View {
        SalesOrderActionOrderSummary(detail: detail)

        if !context.blockers.isEmpty {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                ForEach(context.blockers) { blocker in
                    SalesOrderFormNotice(style: .warning, message: blocker.message)
                }
            }
        }
        else if !context.canApply {
            SalesOrderFormNotice(style: .warning, message: "当前订单不满足撤销终止条件")
        }

        SalesOrderFormSection(
            title: "需恢复的寄仓记录（\(context.storageRecords.count)）",
            subtitle: "撤销终止将恢复以下寄仓占用，费用合计 CNY \(SalesOrdersFormatting.formatAmount(context.totalCostCNY))。"
        ) {
            if context.storageRecords.isEmpty {
                Text("没有寄仓记录")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
            }
            else {
                ForEach(context.storageRecords) { record in
                    SalesOrderPhase4Tile {
                        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                            Text(record.shipmentNo?.nonEmpty ?? "货件 \(record.shipmentID.prefix(8))")
                                .font(AppTypography.secondary.weight(.semibold).monospacedDigit())
                                .foregroundStyle(AppColor.ink)
                            Spacer(minLength: 0)
                            Text("CNY \(SalesOrdersFormatting.formatAmount(record.costCNY))")
                                .font(AppTypography.secondary.weight(.medium).monospacedDigit())
                                .foregroundStyle(AppColor.ink)
                        }
                        SalesOrderInfoRow(title: "仓库", value: record.warehouseDisplayName, monospaced: false)
                        if let mark = record.shippingMarkText?.nonEmpty {
                            SalesOrderInfoRow(title: "唛头", value: mark, monospaced: false)
                        }
                        SalesOrderInfoRow(title: "状态", value: record.status, monospaced: false)
                    }
                }
            }
        }

        if context.canApply {
            SalesOrderFormSection(title: "确认信息") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("请输入订单编号 \(context.orderNo) 以确认撤销")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .fixedSize(horizontal: false, vertical: true)
                    SalesOrderCompactInput(
                        label: "确认订单编号",
                        text: $confirmOrderNo,
                        placeholder: context.orderNo,
                        errorMessage: confirmError,
                        isDisabled: isLocked
                    )
                }
                SalesOrderActionFieldHeader(
                    title: "撤销原因",
                    count: reason.unicodeScalars.count,
                    maxLength: SalesOrderPhase4Logic.reasonMaxLength,
                    isRequired: true
                )
                SalesOrderActionTextArea(
                    placeholder: "请填写撤销终止原因（最多 500 字）",
                    text: $reason,
                    maxLength: SalesOrderPhase4Logic.reasonMaxLength,
                    minHeight: 96,
                    isDisabled: isLocked
                )
                if let reasonError {
                    QsInlineError(reasonError)
                }
            }
        }
    }

    private func loadContext() async {
        guard let service else {
            isLoading = false
            loadErrorMessage = SalesOrderError.notConfigured.userMessage
            return
        }
        if context == nil { isLoading = true }
        loadErrorMessage = nil
        do {
            context = try await service.terminationReversalContext(orderID: detail.id)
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
            loadErrorMessage = SalesOrderPhase4ErrorMapper.message(for: error, fallback: "撤销条件加载失败，请重试")
        }
    }

    private func submit() async {
        guard !isSubmitting, !isOutcomeUnknown else { return }
        guard let service, let context else {
            errorMessage = SalesOrderError.notConfigured.userMessage
            return
        }
        guard SalesOrderPhase4Logic.normalizedReason(reason) != nil else {
            reasonError = "请填写撤销原因（1–500 字）"
            return
        }
        guard SalesOrderPhase4Logic.normalizeText(confirmOrderNo) == context.orderNo else {
            confirmError = "确认订单编号不匹配，请精确输入 \(context.orderNo)"
            return
        }
        reasonError = nil
        confirmError = nil
        errorMessage = nil
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            let submission = try SalesOrderPhase4Logic.makeTerminationReversalSubmission(
                context: context,
                confirmOrderNo: confirmOrderNo,
                reason: reason
            )
            let key = idempotencyKey ?? SalesOrderActionLogic.newIdempotencyKey()
            idempotencyKey = key
            let result = try await service.reverseTermination(
                orderID: detail.id,
                idempotencyKey: key,
                submission: submission
            )
            onCompleted("已撤销终止：\(result.salesOrderNo)，可继续处理采购纠正")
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
                errorMessage = "撤销结果未知，请关闭后刷新订单确认状态，不要重复提交。"
                await onRefreshRequested()
            }
            else {
                // 明确失败说明未发生冲正；释放幂等键，避免修正或刷新上下文后复用旧快照键。
                idempotencyKey = nil
                errorMessage = SalesOrderPhase4ErrorMapper.message(for: error, fallback: "撤销终止失败，请稍后重试")
                if SalesOrderPhase4ErrorMapper.isConflict(error) {
                    await loadContext()
                }
            }
        }
    }
}

// MARK: - 作废收款

/// 作废历史收款 Sheet：仅 LEGACY 未作废收款可进入，提交时携带详情版本与原因。
struct SalesOrderPaymentVoidSheet: View {
    let detail: SalesOrderDetail
    let payment: SalesOrderPayment
    let service: (any SalesOrdersPhase4Serving)?
    let onUnauthorized: @MainActor () -> Void
    let onUpdated: (SalesOrderDetail) -> Void
    let onCompleted: (String) -> Void
    let onRefreshRequested: @MainActor () async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var reason = ""
    @State private var reasonError: String?
    @State private var errorMessage: String?
    @State private var isSubmitting = false
    @State private var isOutcomeUnknown = false

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "作废收款",
            subtitle: "\(detail.orderNo) · \(detail.customer.name)",
            isCloseDisabled: isSubmitting,
            maxContentHeight: 500,
            maxSheetHeight: 720
        ) {
            if !isSubmitting { dismiss() }
        } content: {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                if let errorMessage {
                    QsErrorBanner(errorMessage)
                }
                SalesOrderFormNotice(style: .danger, message: "作废后该笔历史收款不再计入已收金额；若订单已完成后不再付清，服务端会自动重开待对账。")

                SalesOrderPhase4Tile {
                    SalesOrderInfoRow(
                        title: "收款金额",
                        value: "\(detail.currency.rawValue) \(SalesOrdersFormatting.formatAmount(payment.amount))"
                    )
                    SalesOrderInfoRow(title: "付款类型", value: payment.paymentType.title, monospaced: false)
                    if !payment.paymentMethod.isEmpty {
                        SalesOrderInfoRow(title: "收款方式", value: payment.paymentMethod, monospaced: false)
                    }
                    SalesOrderInfoRow(
                        title: "收款时间",
                        value: SalesOrdersFormatting.formatDateTime(payment.receivedAt),
                        monospaced: false
                    )
                    if !payment.remark.isEmpty {
                        SalesOrderInfoRow(title: "备注", value: payment.remark, monospaced: false)
                    }
                }

                SalesOrderFormSection(title: "作废原因") {
                    SalesOrderActionFieldHeader(
                        title: "原因",
                        count: reason.unicodeScalars.count,
                        maxLength: SalesOrderPhase4Logic.reasonMaxLength,
                        isRequired: true
                    )
                    SalesOrderActionTextArea(
                        placeholder: "请填写作废原因（最多 500 字）",
                        text: $reason,
                        maxLength: SalesOrderPhase4Logic.reasonMaxLength,
                        minHeight: 96,
                        isDisabled: isSubmitting || isOutcomeUnknown
                    )
                    if let reasonError {
                        QsInlineError(reasonError)
                    }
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
                    "确认作废",
                    isLoading: isSubmitting,
                    isDisabled: isSubmitting || isOutcomeUnknown
                ) {
                    Task { await submit() }
                }
            }
        }
    }

    private func submit() async {
        guard !isSubmitting, !isOutcomeUnknown else { return }
        guard let service else {
            errorMessage = SalesOrderError.notConfigured.userMessage
            return
        }
        guard let normalizedReason = SalesOrderPhase4Logic.normalizedReason(reason) else {
            reasonError = "请填写作废原因（1–500 字）"
            return
        }
        reasonError = nil
        errorMessage = nil
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            let updated = try await service.voidPayment(
                orderID: detail.id,
                paymentID: payment.id,
                expectedOrderVersion: detail.version,
                reason: normalizedReason
            )
            onUpdated(updated)
            onCompleted("收款已作废")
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
                errorMessage = "作废结果未知，请关闭后刷新订单确认状态，不要重复提交。"
                await onRefreshRequested()
            }
            else {
                errorMessage = SalesOrderPhase4ErrorMapper.message(for: error, fallback: "作废收款失败，请稍后重试")
                if SalesOrderPhase4ErrorMapper.isConflict(error) {
                    await onRefreshRequested()
                }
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
