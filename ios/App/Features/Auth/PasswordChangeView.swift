import DesignSystem
import SwiftUI
import UIKit

/// 修改密码页：强制模式不要求当前密码；正常模式以全屏 Sheet 呈现并要求校验当前密码。
struct PasswordChangeView: View {
    let session: AppSession
    let onSuccess: (() -> Void)?
    @State private var model: PasswordChangeModel
    @State private var didSucceed = false
    @State private var didApplyPrototypePreset = false
    @FocusState private var isCurrentPasswordFocused: Bool
    @FocusState private var isNewPasswordFocused: Bool
    @FocusState private var isConfirmPasswordFocused: Bool

    init(
        mode: PasswordChangeModel.Mode,
        session: AppSession,
        onSuccess: (() -> Void)? = nil
    ) {
        self.session = session
        self.onSuccess = onSuccess
        self._model = State(initialValue: PasswordChangeModel(mode: mode))
#if DEBUG
        // 原型启动参数：直接展示正常改密的成功态，便于验收截图；正式运行不启用。
        if mode == .normal, PrototypeLaunchOptions.startsInPasswordSuccess {
            self._didSucceed = State(initialValue: true)
        }
#endif
    }

    var body: some View {
        Group {
            if model.mode == .normal {
                NavigationStack {
                    content
                        .navigationTitle("修改密码")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            if !didSucceed {
                                ToolbarItem(placement: .cancellationAction) {
                                    Button("取消") {
                                        onSuccess?()
                                    }
                                    .disabled(model.isSubmitting)
                                }
                            }
                        }
                }
                .presentationDetents([.large])
            }
            else {
                content
            }
        }
        .scrollDismissesKeyboard(.interactively)
        // 提交中禁止下滑关闭，避免请求在途丢失反馈；取消按钮同样禁用。
        .interactiveDismissDisabled(model.isSubmitting)
    }

    @ViewBuilder
    private var content: some View {
        if didSucceed {
            successContent
        }
        else {
            formContent
        }
    }

    private var formContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.xl) {
                header
                formCard
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.vertical, AppSpacing.xl)
        }
        .background {
            if model.mode == .forced {
                BrandBackgroundView(intensity: 0.7)
            }
            else {
                AppColor.groupedBackground.ignoresSafeArea()
            }
        }
        .onAppear {
            applyPrototypePresetIfNeeded()
        }
    }

    @ViewBuilder
    private var header: some View {
        switch model.mode {
        case .forced:
            forcedHeader
        case .normal:
            EmptyView()
        }
    }

    private var forcedHeader: some View {
        HStack(alignment: .center, spacing: AppSpacing.md) {
            BrandMarkView(size: 48)

            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text("千树DMS")
                    .font(AppTypography.sectionTitle)
                    .foregroundStyle(AppColor.brand)

                Text("内部业务管理系统")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.textSecondary)
            }

            Spacer(minLength: AppSpacing.sm)

            EnvironmentBadge(environment: session.configuration.environment)
        }
    }

    private var formCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            cardHeading
            fields
            errorBanner
            submitButton
            forcedLogoutButton
        }
        .padding(AppSpacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }

    @ViewBuilder
    private var cardHeading: some View {
        switch model.mode {
        case .forced:
            forcedHeading
        case .normal:
            normalHeading
        }
    }

    private var forcedHeading: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text("设置新密码")
                .font(AppTypography.pageTitle)
                .foregroundStyle(AppColor.textPrimary)

            Text("首次登录需要先修改初始密码，修改成功后即可进入应用。修改后，其他设备上的登录将失效。")
                .font(AppTypography.secondary)
                .foregroundStyle(AppColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if let accountSummary {
                Text("当前账号  \(accountSummary)")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.textSecondary)
            }
        }
    }

    private var normalHeading: some View {
        Text("修改后，当前账号在其他设备上的登录将失效。")
            .font(AppTypography.secondary)
            .foregroundStyle(AppColor.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var fields: some View {
        if model.requiresCurrentPassword {
            currentPasswordField
        }
        newPasswordField
        confirmPasswordField
    }

    private var currentPasswordField: some View {
        QsSecureField(
            "当前密码",
            text: $model.currentPassword,
            placeholder: "请输入当前密码",
            labelSystemImage: "key",
            leadingSystemImage: "lock",
            errorMessage: model.currentPasswordError,
            isDisabled: model.isSubmitting,
            textContentType: .password,
            submitLabel: .next,
            focus: $isCurrentPasswordFocused,
            onSubmit: {
                isNewPasswordFocused = true
            }
        )
    }

    private var newPasswordField: some View {
        QsSecureField(
            "新密码",
            text: $model.newPassword,
            placeholder: "请输入新密码",
            labelSystemImage: "key",
            leadingSystemImage: "lock",
            helperText: "请设置符合系统安全要求的新密码",
            errorMessage: model.newPasswordError,
            isDisabled: model.isSubmitting,
            textContentType: .newPassword,
            submitLabel: .next,
            focus: $isNewPasswordFocused,
            onSubmit: {
                isConfirmPasswordFocused = true
            }
        )
    }

    private var confirmPasswordField: some View {
        QsSecureField(
            "确认新密码",
            text: $model.confirmPassword,
            placeholder: "请再次输入新密码",
            labelSystemImage: "key",
            leadingSystemImage: "lock",
            errorMessage: model.confirmPasswordError,
            isDisabled: model.isSubmitting,
            textContentType: .newPassword,
            submitLabel: .done,
            focus: $isConfirmPasswordFocused,
            onSubmit: submit
        )
    }

    @ViewBuilder
    private var errorBanner: some View {
        if let message = model.bannerMessage {
            QsErrorBanner(
                message,
                onRetry: retryAction,
                onDismiss: { model.bannerMessage = nil }
            )
        }
    }

    private var submitButton: some View {
        QsPrimaryButton(
            primaryTitle,
            trailingSystemImage: "arrow.right",
            isLoading: model.isSubmitting
        ) {
            submit()
        }
    }

    @ViewBuilder
    private var forcedLogoutButton: some View {
        if model.mode == .forced {
            QsSecondaryButton("退出登录") {
                Task {
                    await session.logout()
                }
            }
            .disabled(model.isSubmitting)
        }
    }

    private var successContent: some View {
        ScrollView {
            VStack(spacing: AppSpacing.xl) {
                successIcon
                successMessage
                successButton
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.vertical, AppSpacing.xxl)
        }
        .background(AppColor.groupedBackground.ignoresSafeArea())
    }

    private var successIcon: some View {
        Image(systemName: "checkmark.circle.fill")
            .font(.largeTitle)
            .foregroundStyle(AppColor.success)
            .accessibilityHidden(true)
    }

    private var successMessage: some View {
        VStack(spacing: AppSpacing.sm) {
            Text("密码已修改")
                .font(AppTypography.pageTitle)
                .foregroundStyle(AppColor.textPrimary)

            Text("其他设备上的登录已失效，请使用新密码重新登录其他设备。")
                .font(AppTypography.secondary)
                .foregroundStyle(AppColor.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var successButton: some View {
        QsPrimaryButton("完成") {
            onSuccess?()
        }
        .padding(.top, AppSpacing.sm)
    }

    private var primaryTitle: String {
        model.mode == .forced ? "确认修改并进入" : "保存新密码"
    }

    private var retryAction: (() -> Void)? {
        guard model.bannerRetryable else {
            return nil
        }
        return { submit() }
    }

    private var accountSummary: String? {
        guard let user = session.currentContext?.user else {
            return nil
        }
        let name = user.displayName.isEmpty ? user.username : user.displayName
        return "\(name)（@\(user.username)）"
    }

    private func submit() {
        guard !model.isSubmitting else {
            return
        }
        Task {
            let succeeded = await model.submit(session: session)
            if succeeded {
                if model.mode == .normal {
                    didSucceed = true
                    announceAccessibility("密码已修改，其他设备上的登录已失效")
                }
                else {
                    onSuccess?()
                }
            }
            else {
                focusFirstErrorIfNeeded()
            }
        }
    }

    /// 失败后聚焦首个错误字段并播报；服务端字段错误优先于表单级 Banner。
    private func focusFirstErrorIfNeeded() {
        if let error = model.currentPasswordError {
            isCurrentPasswordFocused = true
            announceAccessibility(error)
        }
        else if let error = model.newPasswordError {
            isNewPasswordFocused = true
            announceAccessibility(error)
        }
        else if let error = model.confirmPasswordError {
            isConfirmPasswordFocused = true
            announceAccessibility(error)
        }
        else if let banner = model.bannerMessage {
            announceAccessibility(banner)
        }
    }

    /// 原型启动参数预设：自动提交一条不合规的新密码用于验收字段错误态；正式运行不启用。
    private func applyPrototypePresetIfNeeded() {
#if DEBUG
        guard PrototypeLaunchOptions.autofillsPasswordChangeError, !didApplyPrototypePreset else {
            return
        }
        didApplyPrototypePreset = true
        model.currentPassword = "old-password"
        model.newPassword = "short"
        model.confirmPassword = "short"
        submit()
#endif
    }
}
