import DesignSystem
import MachineViewing
import SwiftUI
import UIKit

/// 填写/修改看机反馈 Sheet：反馈必填且不超过 500 字，提交 `FEEDBACK_GIVEN`。
struct MachineViewingFeedbackSheet: View {
    let viewing: MachineViewing
    let service: (any MachineViewingServing)?
    let onUnauthorized: @MainActor () -> Void
    let onUpdated: (MachineViewing) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var feedback: String
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    init(
        viewing: MachineViewing,
        service: (any MachineViewingServing)?,
        onUnauthorized: @escaping @MainActor () -> Void,
        onUpdated: @escaping (MachineViewing) -> Void
    ) {
        self.viewing = viewing
        self.service = service
        self.onUnauthorized = onUnauthorized
        self.onUpdated = onUpdated
        _feedback = State(initialValue: viewing.feedback ?? "")
    }

    private var isEditing: Bool {
        viewing.status == .feedbackGiven
    }

    private var title: String {
        isEditing ? "修改看机反馈" : "填写看机反馈"
    }

    private var trimmedFeedback: String {
        feedback.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSubmit: Bool {
        !trimmedFeedback.isEmpty
            && feedback.unicodeScalars.count <= MachineViewingLimits.feedbackMaxLength
            && !isSubmitting
    }

    var body: some View {
        MachineViewingAdaptiveSheet(
            title: title,
            subtitle: "\(viewing.appointmentNo) · \(MachineViewingLogic.formatListTime(appointmentDate: viewing.appointmentDate, period: viewing.period, hour: viewing.hour))",
            isCloseDisabled: isSubmitting,
            maxContentHeight: 520,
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

                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    MachineViewingFieldHeader(
                        title: "反馈内容",
                        count: feedback.unicodeScalars.count,
                        maxLength: MachineViewingLimits.feedbackMaxLength,
                        isRequired: true
                    )
                    MachineViewingTextArea(
                        placeholder: "请填写客户到场情况与看机结果（最多 500 字）",
                        text: $feedback,
                        maxLength: MachineViewingLimits.feedbackMaxLength,
                        minHeight: 132,
                        isDisabled: isSubmitting
                    )
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
            .padding(.bottom, AppSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
        } footer: {
            QsSheetFooter {
                QsSecondaryButton("取消", isDisabled: isSubmitting) {
                    dismiss()
                }
            } trailing: {
                QsPrimaryButton(
                    isEditing ? "保存反馈" : "提交反馈",
                    isLoading: isSubmitting,
                    isDisabled: !canSubmit || isSubmitting
                ) {
                    Task {
                        await submit()
                    }
                }
            }
        }
    }

    private func submit() async {
        guard canSubmit, let service else {
            return
        }
        isSubmitting = true
        errorMessage = nil
        defer {
            isSubmitting = false
        }
        do {
            let updated = try await service.transitionStatus(
                id: viewing.id,
                status: .feedbackGiven,
                feedback: trimmedFeedback,
                cancelReason: nil
            )
            onUpdated(updated)
            dismiss()
        }
        catch let error as MachineViewingError {
            if error.isUnauthorized {
                onUnauthorized()
                return
            }
            errorMessage = error.userMessage
        }
        catch is CancellationError {
            return
        }
        catch {
            errorMessage = "反馈提交失败，请稍后重试"
        }
    }
}

/// 取消看机预约 Sheet：原因选填（≤500，仅入审计），危险红二次确认。
struct MachineViewingCancelSheet: View {
    let viewing: MachineViewing
    let service: (any MachineViewingServing)?
    let onUnauthorized: @MainActor () -> Void
    let onUpdated: (MachineViewing) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var reason = ""
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    private var canSubmit: Bool {
        reason.unicodeScalars.count <= MachineViewingLimits.cancelReasonMaxLength && !isSubmitting
    }

    var body: some View {
        MachineViewingAdaptiveSheet(
            title: "取消看机预约",
            subtitle: "\(viewing.appointmentNo) · \(MachineViewingLogic.formatListTime(appointmentDate: viewing.appointmentDate, period: viewing.period, hour: viewing.hour))",
            isCloseDisabled: isSubmitting,
            maxContentHeight: 480,
            maxSheetHeight: 680
        ) {
            if !isSubmitting {
                dismiss()
            }
        } content: {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                if let errorMessage {
                    QsErrorBanner(errorMessage)
                }

                Text("取消后该预约不可恢复，也不会保留可填写的反馈。")
                    .font(AppTypography.secondary)
                    .foregroundStyle(AppColor.titanium)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    MachineViewingFieldHeader(
                        title: "取消原因（选填）",
                        count: reason.unicodeScalars.count,
                        maxLength: MachineViewingLimits.cancelReasonMaxLength
                    )
                    MachineViewingTextArea(
                        placeholder: "可填写取消原因，最多 500 字",
                        text: $reason,
                        maxLength: MachineViewingLimits.cancelReasonMaxLength,
                        minHeight: 96,
                        isDisabled: isSubmitting
                    )
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
            .padding(.bottom, AppSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
        } footer: {
            QsSheetFooter {
                QsSecondaryButton("取消", isDisabled: isSubmitting) {
                    dismiss()
                }
            } trailing: {
                QsDestructiveButton(
                    "确认取消预约",
                    isLoading: isSubmitting,
                    isDisabled: !canSubmit || isSubmitting
                ) {
                    Task {
                        await submit()
                    }
                }
            }
        }
    }

    private func submit() async {
        guard canSubmit, let service else {
            return
        }
        isSubmitting = true
        errorMessage = nil
        defer {
            isSubmitting = false
        }
        let trimmedReason = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let updated = try await service.transitionStatus(
                id: viewing.id,
                status: .cancelled,
                feedback: nil,
                cancelReason: trimmedReason.isEmpty ? nil : trimmedReason
            )
            onUpdated(updated)
            dismiss()
        }
        catch let error as MachineViewingError {
            if error.isUnauthorized {
                onUnauthorized()
                return
            }
            errorMessage = error.userMessage
        }
        catch is CancellationError {
            return
        }
        catch {
            errorMessage = "取消预约失败，请稍后重试"
        }
    }
}

/// 手动标记已预约 Sheet：加载通知文案 → 复制到剪贴板 → 调用标记接口。
struct MachineViewingManualNotifySheet: View {
    let viewing: MachineViewing
    let service: (any MachineViewingServing)?
    let onUnauthorized: @MainActor () -> Void
    let onUpdated: (MachineViewing) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var manualText: MachineViewingManualNotificationText?
    @State private var isLoading = false
    @State private var isMarking = false
    @State private var errorMessage: String?
    @State private var didCopy = false

    var body: some View {
        MachineViewingAdaptiveSheet(
            title: "手动标记已预约",
            subtitle: "\(viewing.appointmentNo) · \(MachineViewingLogic.formatListTime(appointmentDate: viewing.appointmentDate, period: viewing.period, hour: viewing.hour)) · \(viewing.customerName)",
            isCloseDisabled: isMarking,
            maxContentHeight: 480,
            maxSheetHeight: 700
        ) {
            if !isMarking {
                dismiss()
            }
        } content: {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                if let errorMessage {
                    QsErrorBanner(errorMessage, onRetry: {
                        Task {
                            await loadText()
                        }
                    })
                }

                if isLoading {
                    HStack(spacing: AppSpacing.sm) {
                        ProgressView()
                            .controlSize(.small)
                            .tint(AppColor.titanium)
                        Text("正在生成通知文案…")
                            .font(AppTypography.secondary)
                            .foregroundStyle(AppColor.titanium)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, AppSpacing.lg)
                }
                else if let manualText {
                    VStack(alignment: .leading, spacing: AppSpacing.sm) {
                        Text("通知文案")
                            .font(AppTypography.fieldLabel)
                            .foregroundStyle(AppColor.titanium)

                        Text(manualText.displayText)
                            .font(AppTypography.body)
                            .foregroundStyle(AppColor.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(AppSpacing.md)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                AppColor.surface,
                                in: RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous)
                            )
                            .overlay {
                                RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous)
                                    .strokeBorder(AppColor.hair, lineWidth: 0.75)
                            }
                            .textSelection(.enabled)
                    }

                    Text(didCopy ? "已复制到剪贴板，请粘贴发送后确认标记。" : "复制成功后会把预约标记为已预约；不会自动发送系统通知。")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                        .fixedSize(horizontal: false, vertical: true)
                }
                else {
                    Text("暂时无法生成通知文案。")
                        .font(AppTypography.secondary)
                        .foregroundStyle(AppColor.titanium)
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
            .padding(.bottom, AppSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
        } footer: {
            QsSheetFooter {
                QsSecondaryButton("取消", isDisabled: isMarking) {
                    dismiss()
                }
            } trailing: {
                QsPrimaryButton(
                    "复制并标记已预约",
                    isLoading: isMarking,
                    isDisabled: manualText == nil || isLoading || isMarking
                ) {
                    Task {
                        await copyAndMark()
                    }
                }
            }
        }
        .task {
            await loadText()
        }
    }

    private func loadText() async {
        guard !isLoading, let service else {
            return
        }
        isLoading = true
        errorMessage = nil
        defer {
            isLoading = false
        }
        do {
            manualText = try await service.manualNotificationText(id: viewing.id)
        }
        catch let error as MachineViewingError {
            if error.isUnauthorized {
                onUnauthorized()
                return
            }
            errorMessage = error.userMessage
        }
        catch is CancellationError {
            return
        }
        catch {
            errorMessage = "通知文案生成失败，请重试"
        }
    }

    private func copyAndMark() async {
        guard let manualText, let service, !isMarking else {
            return
        }
        let text = manualText.displayText
        guard !text.isEmpty else {
            errorMessage = "通知文案为空，无法复制"
            return
        }
        UIPasteboard.general.string = text
        didCopy = true
        isMarking = true
        errorMessage = nil
        defer {
            isMarking = false
        }
        do {
            let updated = try await service.markManuallyNotified(id: viewing.id)
            onUpdated(updated)
            dismiss()
        }
        catch let error as MachineViewingError {
            if error.isUnauthorized {
                onUnauthorized()
                return
            }
            errorMessage = error.userMessage
        }
        catch is CancellationError {
            return
        }
        catch {
            errorMessage = "标记失败，请稍后重试"
        }
    }
}
