import DesignSystem
import SwiftUI
import UIKit

/// 修改密码页：强制模式不要求当前密码；正常模式以全屏 Sheet 呈现并要求校验当前密码。
///
/// 视觉采用 air mesh + 26pt 表单卡 + 12pt 内嵌 tile 字段 + 底部 ink 玻璃胶囊主操作；
/// 提交、错误映射、焦点切换、取消禁用与成功态行为保持不变。
struct PasswordChangeView: View {
    let session: AppSession
    let onSuccess: (() -> Void)?
    @State private var model: PasswordChangeModel
    @State private var didSucceed = false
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
    }

    var body: some View {
        Group {
            if model.mode == .normal {
                NavigationStack {
                    content
                        .toolbar(.hidden, for: .navigationBar)
                        .safeAreaBar(edge: .top, spacing: 0) {
                            if !didSucceed {
                                sheetTopBar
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
        ZStack {
            AirBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.xl) {
                    header
                    formCard
                    forcedLogoutLink
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.lg)
                .padding(.bottom, AppSpacing.xxl)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                submitButton
                    .padding(.horizontal, AppSpacing.cardPaddingHero)
                    .padding(.vertical, AppSpacing.sm)
            }
        }
    }

    /// 正常模式的玻璃关闭顶栏：提交中禁用关闭，避免请求在途丢失反馈。
    private var sheetTopBar: some View {
        HStack(spacing: AppSpacing.sm) {
            QsGlassIconButton(
                systemImage: "xmark",
                accessibilityLabel: "取消",
                isDisabled: model.isSubmitting
            ) {
                onSuccess?()
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.vertical, AppSpacing.sm)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var header: some View {
        switch model.mode {
        case .forced:
            forcedHeader
        case .normal:
            sheetHeading
        }
    }

    private var forcedHeader: some View {
        HStack(alignment: .center, spacing: AppSpacing.md) {
            BrandMarkView(size: 48)

            VStack(alignment: .leading, spacing: 2) {
                Text("千树DMS")
                    .font(AppTypography.sectionTitle)
                    .foregroundStyle(AppColor.brand)

                Text("内部业务管理系统")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
            }

            Spacer(minLength: AppSpacing.sm)

            EnvironmentBadge(environment: session.configuration.environment)
        }
    }

    private var sheetHeading: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text("修改密码")
                .font(AppTypography.largeTitle)
                .foregroundStyle(AppColor.ink)

            Text("账号与安全")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
        }
        .accessibilityAddTraits(.isHeader)
    }

    private var formCard: some View {
        QsContentCard(padding: AppSpacing.cardPaddingHero) {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                cardHeading
                fields
                errorBanner
            }
        }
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
                .foregroundStyle(AppColor.ink)

            Text("首次登录需要先修改初始密码，修改成功后即可进入应用。修改后，其他设备上的登录将失效。")
                .font(AppTypography.secondary)
                .foregroundStyle(AppColor.titanium)
                .fixedSize(horizontal: false, vertical: true)

            if let accountSummary {
                Text("当前账号  \(accountSummary)")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
            }
        }
    }

    private var normalHeading: some View {
        Text("修改后，当前账号在其他设备上的登录将失效。")
            .font(AppTypography.secondary)
            .foregroundStyle(AppColor.titanium)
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

    /// 强制模式下的退出登录次要操作：使用 ink 下划线链接，不占用主操作视觉。
    @ViewBuilder
    private var forcedLogoutLink: some View {
        if model.mode == .forced {
            Button {
                Task {
                    await session.logout()
                }
            } label: {
                Text("退出登录")
                    .font(AppTypography.secondary.weight(.medium))
                    .foregroundStyle(AppColor.brand)
                    .underline()
                    .frame(maxWidth: .infinity, minHeight: AppControlSize.minimumTouchTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(model.isSubmitting)
            .opacity(model.isSubmitting ? 0.55 : 1)
            .accessibilityLabel("退出登录")
        }
    }

    private var successContent: some View {
        ZStack {
            AirBackground()

            ScrollView {
                VStack(spacing: AppSpacing.xl) {
                    QsGlassOrb {
                        Image(systemName: "checkmark")
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundStyle(AppColor.brand)
                    }
                    .accessibilityHidden(true)

                    successMessage

                    QsPrimaryButton("完成") {
                        onSuccess?()
                    }
                    .frame(maxWidth: 240)
                    .padding(.top, AppSpacing.sm)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.vertical, AppSpacing.xxl)
            }
        }
    }

    private var successMessage: some View {
        VStack(spacing: AppSpacing.sm) {
            Text("密码已修改")
                .font(AppTypography.pageTitle)
                .foregroundStyle(AppColor.ink)

            Text("其他设备上的登录已失效，请使用新密码重新登录其他设备。")
                .font(AppTypography.secondary)
                .foregroundStyle(AppColor.titanium)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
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
}
