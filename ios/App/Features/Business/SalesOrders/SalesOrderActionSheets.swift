import DesignSystem
import PhotosUI
import SalesOrders
import SwiftUI

// MARK: - 货物签收

/// 货物签收 Sheet：必传 1 张签收单图片 + 选填备注；提交后订单及其全部货件签收。
struct SalesOrderSignSheet: View {
    let detail: SalesOrderDetail
    let service: (any SalesOrdersServing)?
    let onUnauthorized: @MainActor () -> Void
    let onUpdated: (SalesOrderDetail) -> Void
    let onRefreshRequested: @MainActor () async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var preparedImage: SalesOrderPreparedImage?
    @State private var uploadedDocument: SalesOrderTemporaryDocument?
    @State private var remark = ""
    @State private var isUploading = false
    @State private var isSubmitting = false
    @State private var isOutcomeUnknown = false
    @State private var imageError: String?
    @State private var remarkError: String?
    @State private var errorMessage: String?

    private var isLocked: Bool {
        isUploading || isSubmitting || isOutcomeUnknown
    }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "货物签收",
            subtitle: "\(detail.orderNo) · \(detail.customer.name)",
            isCloseDisabled: isSubmitting,
            maxContentHeight: 560,
            maxSheetHeight: 760
        ) {
            if !isSubmitting {
                dismiss()
            }
        } content: {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                if let errorMessage {
                    QsErrorBanner(errorMessage)
                }

                Text("只需上传一份签收单（仅支持 JPG/PNG/WebP 图片）。提交后将作为订单级凭证保存，并自动签收该订单下全部货件；若仍有货件未装柜或待审核，提交会被服务端阻断。")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                    .fixedSize(horizontal: false, vertical: true)

                SalesOrderActionOrderSummary(detail: detail)

                SalesOrderImageField(
                    title: "签收单",
                    image: preparedImage,
                    isUploaded: uploadedDocument != nil,
                    isUploading: isUploading,
                    isDisabled: isLocked,
                    errorMessage: imageError,
                    onPick: { item in
                        await handlePick(item)
                    },
                    onRemove: {
                        guard !isLocked else { return }
                        preparedImage = nil
                        uploadedDocument = nil
                        imageError = nil
                    }
                )

                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    SalesOrderActionFieldHeader(
                        title: "备注",
                        count: remark.unicodeScalars.count,
                        maxLength: SalesOrderActionLogic.remarkMaxLength
                    )
                    SalesOrderActionTextArea(
                        placeholder: "填写本次货物签收说明（选填，最多 500 字）",
                        text: $remark,
                        maxLength: SalesOrderActionLogic.remarkMaxLength,
                        minHeight: 88,
                        isDisabled: isLocked
                    )
                    if let remarkError {
                        QsInlineError(remarkError)
                    }
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
            .padding(.bottom, AppSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onChange(of: remark) { _, _ in
                remarkError = nil
            }
        } footer: {
            QsSheetFooter {
                QsSecondaryButton(isOutcomeUnknown ? "关闭" : "取消", isDisabled: isSubmitting) {
                    dismiss()
                }
            } trailing: {
                QsPrimaryButton(
                    "确认货物签收",
                    isLoading: isSubmitting,
                    isDisabled: isSubmitting || isUploading || isOutcomeUnknown
                ) {
                    Task {
                        await submit()
                    }
                }
            }
        }
    }

    private func handlePick(_ item: PhotosPickerItem) async {
        guard !isLocked else {
            return
        }
        guard let data = try? await item.loadTransferable(type: Data.self) else {
            if !Task.isCancelled {
                imageError = "无法读取所选图片，请重试"
            }
            return
        }
        await uploadImage(data)
    }

    private func uploadImage(_ data: Data) async {
        guard !isUploading, !isLocked, let service else {
            if service == nil {
                imageError = SalesOrderError.notConfigured.userMessage
            }
            return
        }
        let prepared: SalesOrderPreparedImage
        do {
            prepared = try SalesOrderImagePreparation.prepare(data)
        }
        catch let error as SalesOrderImagePreparationError {
            imageError = error.message
            return
        }
        catch {
            imageError = "所选图片无法读取，请重试"
            return
        }
        isUploading = true
        imageError = nil
        defer {
            isUploading = false
        }
        do {
            let document = try await service.uploadTemporaryDocument(
                purpose: .deliveryReceipt,
                data: prepared.data,
                fileName: prepared.fileName,
                mimeType: prepared.mimeType
            )
            preparedImage = prepared
            uploadedDocument = document
        }
        catch let error as SalesOrderError {
            if error.isUnauthorized {
                onUnauthorized()
                return
            }
            imageError = error.userMessage
        }
        catch is CancellationError {
            return
        }
        catch {
            imageError = "签收单上传失败，请重试"
        }
    }

    private func submit() async {
        guard !isSubmitting, !isUploading, !isOutcomeUnknown else {
            return
        }
        guard let service else {
            errorMessage = SalesOrderError.notConfigured.userMessage
            return
        }
        guard let uploadedDocument else {
            imageError = "请上传签收单图片"
            return
        }
        if SalesOrderActionLogic.isRemarkTooLong(remark) {
            remarkError = "备注最多 500 个字符"
            return
        }
        remarkError = nil
        isSubmitting = true
        errorMessage = nil
        defer {
            isSubmitting = false
        }
        do {
            let updated = try await service.submitDeliveryReceipt(
                orderID: detail.id,
                input: SalesOrderDeliveryReceiptSubmission(
                    mediaAssetID: uploadedDocument.mediaAssetID,
                    remark: SalesOrderActionLogic.normalizedOptionalRemark(remark)
                )
            )
            onUpdated(updated)
            dismiss()
        }
        catch let error as SalesOrderError {
            if error.isUnauthorized {
                onUnauthorized()
                return
            }
            if error.isOutcomeUnknown {
                isOutcomeUnknown = true
                errorMessage = "签收结果未知，请关闭后刷新订单确认状态，不要重复提交。"
                await onRefreshRequested()
            }
            else {
                errorMessage = error.userMessage
                if error.isConflict {
                    await onRefreshRequested()
                }
            }
        }
        catch is CancellationError {
            return
        }
        catch {
            isOutcomeUnknown = true
            errorMessage = "签收结果未知，请关闭后刷新订单确认状态，不要重复提交。"
            await onRefreshRequested()
        }
    }
}

// MARK: - 取消收款申请

/// 取消收款申请 Sheet：仅待发群/待确认可取消，原因必填并携带申请版本号。
struct SalesOrderCancelRequestSheet: View {
    let orderID: String
    let orderNo: String
    let customerName: String
    let request: SalesReceiptRequest
    let service: (any SalesOrdersServing)?
    let onUnauthorized: @MainActor () -> Void
    let onUpdated: (SalesReceiptRequest) -> Void
    let onRefreshRequested: @MainActor () async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var reason = ""
    @State private var reasonError: String?
    @State private var errorMessage: String?
    @State private var isSubmitting = false

    private var trimmedReason: String {
        SalesOrderActionLogic.normalizeText(reason)
    }

    private var isReasonEmpty: Bool {
        trimmedReason.isEmpty
    }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "取消收款申请",
            subtitle: "\(orderNo) · \(customerName)",
            isCloseDisabled: isSubmitting,
            maxContentHeight: 480,
            maxSheetHeight: 700
        ) {
            if !isSubmitting {
                dismiss()
            }
        } content: {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                if let errorMessage {
                    QsErrorBanner(errorMessage)
                }

                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    summaryRow("收款编号", request.displayNo, monospaced: true)
                    summaryRow("申请状态", request.status.title)
                    summaryRow("金额", "\(request.currency.rawValue) \(SalesOrdersFormatting.formatAmount(request.amount))", monospaced: true)
                    summaryRow("收款类型", request.paymentType.title)
                }
                .padding(AppSpacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    AppColor.tile,
                    in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                )

                destructiveNotice("取消后申请进入终态且不能恢复，且会释放其占用的订单可收额度。")

                if request.status == .pendingConfirm, !request.voucherSendSkipped {
                    warningNotice("该申请的水单已发送到企业微信群，取消后请自行通知财务。")
                }

                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    SalesOrderActionFieldHeader(
                        title: "取消原因",
                        count: reason.unicodeScalars.count,
                        maxLength: SalesOrderActionLogic.reasonMaxLength,
                        isRequired: true
                    )
                    SalesOrderActionTextArea(
                        placeholder: "请填写取消原因（最多 500 字）",
                        text: $reason,
                        maxLength: SalesOrderActionLogic.reasonMaxLength,
                        minHeight: 96,
                        isDisabled: isSubmitting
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
                QsSecondaryButton("取消", isDisabled: isSubmitting) {
                    dismiss()
                }
            } trailing: {
                QsDestructiveButton(
                    "确认取消",
                    isLoading: isSubmitting,
                    isDisabled: isSubmitting
                ) {
                    Task {
                        await submit()
                    }
                }
            }
        }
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
        }
    }

    private func submit() async {
        guard !isSubmitting else {
            return
        }
        if isReasonEmpty {
            reasonError = "请填写取消原因"
            return
        }
        guard let normalizedReason = SalesOrderActionLogic.normalizedRequiredReason(reason) else {
            reasonError = "取消原因最多 500 个字符"
            return
        }
        guard let service else {
            errorMessage = SalesOrderError.notConfigured.userMessage
            return
        }
        isSubmitting = true
        errorMessage = nil
        reasonError = nil
        defer {
            isSubmitting = false
        }
        do {
            let updated = try await service.cancelReceiptRequest(
                orderID: orderID,
                requestID: request.id,
                expectedVersion: request.version,
                reason: normalizedReason
            )
            onUpdated(updated)
            dismiss()
        }
        catch let error as SalesOrderError {
            if error.isUnauthorized {
                onUnauthorized()
                return
            }
            errorMessage = error.userMessage
            if error.isConflict {
                await onRefreshRequested()
            }
        }
        catch is CancellationError {
            return
        }
        catch {
            errorMessage = "取消申请失败，请稍后重试"
        }
    }
}

// MARK: - 取消订单

/// 取消订单 Sheet：仅全部订单入口可用；终态不可恢复且原因必填。
struct SalesOrderCancelOrderSheet: View {
    let detail: SalesOrderDetail
    let service: (any SalesOrdersServing)?
    let onUnauthorized: @MainActor () -> Void
    let onUpdated: (SalesOrderDetail) -> Void
    let onRefreshRequested: @MainActor () async -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var reason = ""
    @State private var reasonError: String?
    @State private var errorMessage: String?
    @State private var isSubmitting = false
    @State private var isOutcomeUnknown = false

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "取消订单",
            subtitle: "\(detail.orderNo) · \(detail.customer.name)",
            isCloseDisabled: isSubmitting,
            maxContentHeight: 500,
            maxSheetHeight: 720
        ) {
            if !isSubmitting {
                dismiss()
            }
        } content: {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                if let errorMessage {
                    QsErrorBanner(errorMessage)
                }

                SalesOrderActionOrderSummary(detail: detail)

                destructiveNotice("取消后订单进入终态且不能恢复；订单、明细和凭证不会被删除。若本单已认领寄仓货件，会自动退回寄仓池。")

                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    SalesOrderActionFieldHeader(
                        title: "取消原因",
                        count: reason.unicodeScalars.count,
                        maxLength: SalesOrderActionLogic.reasonMaxLength,
                        isRequired: true
                    )
                    SalesOrderActionTextArea(
                        placeholder: "请填写取消原因（最多 500 字）",
                        text: $reason,
                        maxLength: SalesOrderActionLogic.reasonMaxLength,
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
                    "确认取消",
                    isLoading: isSubmitting,
                    isDisabled: isSubmitting || isOutcomeUnknown
                ) {
                    Task {
                        await submit()
                    }
                }
            }
        }
    }

    private func submit() async {
        guard !isSubmitting, !isOutcomeUnknown else {
            return
        }
        if SalesOrderActionLogic.isReasonEmpty(reason) {
            reasonError = "请填写取消原因"
            return
        }
        guard let normalizedReason = SalesOrderActionLogic.normalizedRequiredReason(reason) else {
            reasonError = "取消原因最多 500 个字符"
            return
        }
        guard let service else {
            errorMessage = SalesOrderError.notConfigured.userMessage
            return
        }
        isSubmitting = true
        errorMessage = nil
        reasonError = nil
        defer {
            isSubmitting = false
        }
        do {
            let updated = try await service.cancelOrder(orderID: detail.id, reason: normalizedReason)
            onUpdated(updated)
            dismiss()
        }
        catch let error as SalesOrderError {
            if error.isUnauthorized {
                onUnauthorized()
                return
            }
            if error.isOutcomeUnknown {
                isOutcomeUnknown = true
                errorMessage = "取消结果未知，请关闭后刷新订单确认状态，不要重复提交。"
                await onRefreshRequested()
            }
            else {
                errorMessage = error.userMessage
                await onRefreshRequested()
            }
        }
        catch is CancellationError {
            return
        }
        catch {
            isOutcomeUnknown = true
            errorMessage = "取消结果未知，请关闭后刷新订单确认状态，不要重复提交。"
            await onRefreshRequested()
        }
    }
}

// MARK: - 公共提示

private func destructiveNotice(_ text: String) -> some View {
    HStack(alignment: .top, spacing: AppSpacing.sm) {
        Image(systemName: "exclamationmark.triangle.fill")
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(AppColor.destructive)
            .padding(.top, 2)
            .accessibilityHidden(true)
        Text(text)
            .font(AppTypography.caption)
            .foregroundStyle(AppColor.destructive)
            .fixedSize(horizontal: false, vertical: true)
    }
    .padding(AppSpacing.md)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(
        AppColor.destructiveWash,
        in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
    )
}

private func warningNotice(_ text: String) -> some View {
    HStack(alignment: .top, spacing: AppSpacing.sm) {
        Image(systemName: "exclamationmark.triangle.fill")
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(AppColor.warning)
            .padding(.top, 2)
            .accessibilityHidden(true)
        Text(text)
            .font(AppTypography.caption)
            .foregroundStyle(AppColor.warning)
            .fixedSize(horizontal: false, vertical: true)
    }
    .padding(AppSpacing.md)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(
        AppColor.warningWash,
        in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
    )
}
