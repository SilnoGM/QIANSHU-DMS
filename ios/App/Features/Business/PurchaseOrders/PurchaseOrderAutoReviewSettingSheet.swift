import DesignSystem
import PurchaseOrders
import SwiftUI

/// 采购审核自动托管设置抽屉：读取最新设置并按 `expectedVersion` 切换开启/关闭。
///
/// 写入需要 `purchase-orders:auto-review`；409 版本冲突时展示错误并重载最新设置，
/// 401 交会话失效；关闭后尚未开始的自动任务由服务端取消，存量待审核单不受影响。
struct PurchaseOrderAutoReviewSettingSheet: View {
    let service: (any PurchaseOrdersReviewExtrasServing)?
    let canManage: Bool
    let onUnauthorized: @MainActor () -> Void
    let onUpdated: (PurchaseAutoReviewSetting) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var setting: PurchaseAutoReviewSetting?
    @State private var isLoading = true
    @State private var isSubmitting = false
    @State private var loadErrorMessage: String?
    @State private var actionErrorMessage: String?

    private var targetEnabled: Bool {
        setting.map { !$0.enabled } ?? false
    }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "采购审核自动托管设置",
            subtitle: "开启或关闭新采购单的自动审核流程。",
            isCloseDisabled: isSubmitting,
            maxContentHeight: 540,
            maxSheetHeight: 760
        ) {
            if !isSubmitting { dismiss() }
        } content: {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                if let actionErrorMessage {
                    QsErrorBanner(actionErrorMessage)
                }
                if isLoading, setting == nil {
                    QsLoadingView("正在加载自动托管设置…")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, AppSpacing.xl)
                }
                else if let loadErrorMessage, setting == nil {
                    QsErrorBanner(loadErrorMessage, onRetry: {
                        Task { await loadSetting() }
                    })
                }
                else if let setting {
                    statusSection(setting)
                    impactSection
                    if setting.enabled {
                        SalesOrderFormNotice(
                            style: .danger,
                            message: "关闭后，尚未开始的自动任务会被取消，订单留在待审核列表，由人工审核。"
                        )
                    }
                    else {
                        SalesOrderFormNotice(
                            style: .info,
                            message: "该开关会跳过人工复核，开启后仅对此后新建的采购单生效；存量待审核单不受影响。"
                        )
                    }
                    if let loadErrorMessage {
                        QsErrorBanner(loadErrorMessage, onRetry: {
                            Task { await loadSetting() }
                        })
                    }
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
            .padding(.bottom, AppSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
        } footer: {
            if setting != nil {
                QsSheetFooter {
                    QsSecondaryButton("取消", isDisabled: isSubmitting) {
                        dismiss()
                    }
                } trailing: {
                    if targetEnabled {
                        QsPrimaryButton(
                            "开启自动托管",
                            isLoading: isSubmitting,
                            isDisabled: !canManage || isSubmitting
                        ) {
                            Task { await submit() }
                        }
                    }
                    else {
                        QsDestructiveButton(
                            "关闭自动托管",
                            isLoading: isSubmitting,
                            isDisabled: !canManage || isSubmitting
                        ) {
                            Task { await submit() }
                        }
                    }
                }
            }
            else {
                QsSheetFooterBar {
                    QsSecondaryButton("关闭", isDisabled: isSubmitting) {
                        dismiss()
                    }
                    .padding(.horizontal, AppSpacing.pageHorizontal)
                    .padding(.vertical, AppSpacing.sm)
                }
            }
        }
        .task {
            await loadSetting()
        }
    }

    private func statusSection(_ setting: PurchaseAutoReviewSetting) -> some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact, cornerRadius: 16) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: AppSpacing.sm) {
                    Text(setting.enabled ? "当前状态：已开启" : "当前状态：未开启")
                        .font(AppTypography.secondary.weight(.semibold))
                        .foregroundStyle(AppColor.ink)
                    Spacer(minLength: 0)
                    PurchaseOrderMicroTag(
                        title: setting.enabled ? "已开启" : "未开启",
                        style: setting.enabled ? .brand : .neutral
                    )
                }
                if let updatedAt = setting.updatedAt {
                    Text("最后修改：\(setting.updatedBy?.displayName ?? "—") · \(PurchaseOrdersFormatting.formatDateTime(updatedAt))")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                }
                else {
                    Text("尚未修改过设置")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                }
                if setting.enabled {
                    Text(setting.isScanStale() ? "扫描任务似乎未运行" : "自动任务运行正常")
                        .font(AppTypography.caption)
                        .foregroundStyle(setting.isScanStale() ? AppColor.warning : AppColor.titanium)
                }
            }
        }
    }

    private var impactSection: some View {
        SalesOrderFormSection(title: "开启后系统会自动执行：") {
            VStack(alignment: .leading, spacing: 8) {
                impactRow("派发采购单与货件唛头编号")
                impactRow("生成采购单图片并归档为采购单凭证")
                impactRow("审核通过并进入备货")
                impactRow("生成定金与尾款应付")
                impactRow("失败时停止重试并通知采购审核人")
            }
        }
    }

    private func impactRow(_ text: String) -> some View {
        HStack(alignment: .top, spacing: AppSpacing.sm) {
            Circle()
                .fill(AppColor.titanium2)
                .frame(width: 4, height: 4)
                .padding(.top, 7)
                .accessibilityHidden(true)
            Text(text)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func loadSetting() async {
        guard let service else {
            isLoading = false
            loadErrorMessage = PurchaseOrderError.notConfigured.userMessage
            return
        }
        isLoading = true
        loadErrorMessage = nil
        do {
            let loaded = try await service.autoReviewSetting()
            setting = loaded
            isLoading = false
        }
        catch is CancellationError {
            isLoading = false
        }
        catch {
            isLoading = false
            if Self.isUnauthorized(error) {
                onUnauthorized()
                return
            }
            loadErrorMessage = "自动托管设置加载失败"
        }
    }

    private func submit() async {
        guard !isSubmitting, canManage, let service, let setting else { return }
        actionErrorMessage = nil
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            let updated = try await service.updateAutoReviewSetting(
                enabled: !setting.enabled,
                expectedVersion: setting.version
            )
            self.setting = updated
            onUpdated(updated)
            dismiss()
        }
        catch is CancellationError {
            return
        }
        catch {
            if Self.isUnauthorized(error) {
                onUnauthorized()
                return
            }
            if let purchaseError = error as? PurchaseOrderError, purchaseError.isConflict {
                actionErrorMessage = "\(purchaseError.userMessage)（已重新加载最新设置）"
                if let latest = try? await service.autoReviewSetting() {
                    self.setting = latest
                    onUpdated(latest)
                }
                return
            }
            actionErrorMessage = (error as? PurchaseOrderError)?.userMessage ?? "自动托管设置更新失败，请重试"
        }
    }

    private static func isUnauthorized(_ error: Error) -> Bool {
        (error as? PurchaseOrderError)?.isUnauthorized == true
    }
}
