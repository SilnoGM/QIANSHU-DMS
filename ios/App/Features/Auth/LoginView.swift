import CoreKit
import DesignSystem
import SwiftUI
import UIKit

/// 登录页：用户名密码登录，不提供注册、第三方登录或找回密码入口。
struct LoginView: View {
    let session: AppSession
    @State private var model = LoginModel()
    @State private var didApplyPrototypePreset = false
    @FocusState private var isUsernameFocused: Bool
    @FocusState private var isPasswordFocused: Bool

    private var configuration: AppConfiguration {
        session.configuration
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.xxl) {
                brandHeader
                formContent
                footerText
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.vertical, AppSpacing.xxl)
        }
        .background(AppColor.groupedBackground.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
        .onAppear {
            applyPrototypePresetIfNeeded()
        }
    }

    private var brandHeader: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            HStack(spacing: AppSpacing.lg) {
                BrandMarkView(size: 64)

                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text("千树DMS")
                        .font(AppTypography.brandTitle)
                        .foregroundStyle(AppColor.brand)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)

                    Text("内部业务管理系统")
                        .font(AppTypography.secondary)
                        .foregroundStyle(AppColor.textSecondary)
                }
            }

            HStack(spacing: AppSpacing.sm) {
                EnvironmentBadge(environment: configuration.environment)

                Text("v\(configuration.appVersion) (\(configuration.buildNumber))")
                    .font(AppTypography.captionData)
                    .foregroundStyle(AppColor.textTertiary)
            }
        }
    }

    private var formContent: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            loginNoticeBanner

            Text("登录")
                .font(AppTypography.pageTitle)
                .foregroundStyle(AppColor.textPrimary)

            usernameField
            passwordField
            errorBanner
            submitButton
        }
    }

    @ViewBuilder
    private var loginNoticeBanner: some View {
        if let notice = session.loginNotice {
            QsErrorBanner(
                notice,
                onDismiss: { session.dismissLoginNotice() }
            )
        }
    }

    private var usernameField: some View {
        QsTextField(
            "用户名",
            text: $model.username,
            placeholder: "请输入用户名",
            errorMessage: model.usernameError,
            isDisabled: model.isSubmitting,
            textContentType: .username,
            submitLabel: .next,
            focus: $isUsernameFocused,
            onSubmit: {
                isPasswordFocused = true
            }
        )
    }

    private var passwordField: some View {
        QsSecureField(
            "密码",
            text: $model.password,
            placeholder: "请输入密码",
            errorMessage: model.passwordError,
            isDisabled: model.isSubmitting,
            textContentType: .password,
            submitLabel: .done,
            focus: $isPasswordFocused,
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
        QsPrimaryButton("登录", isLoading: model.isSubmitting) {
            submit()
        }
    }

    private var footerText: some View {
        Text("账号由管理员分配，如无法登录请联系系统管理员。")
            .font(AppTypography.caption)
            .foregroundStyle(AppColor.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var retryAction: (() -> Void)? {
        guard model.bannerRetryable else {
            return nil
        }
        return { submit() }
    }

    private func submit() {
        Task {
            await model.submit(session: session)
            focusFirstErrorIfNeeded()
        }
    }

    /// 失败后按字段优先级聚焦并让 VoiceOver 播报，避免错误只靠视觉颜色表达。
    private func focusFirstErrorIfNeeded() {
        if let error = model.usernameError {
            isUsernameFocused = true
            announceAccessibility(error)
        }
        else if let error = model.passwordError {
            isPasswordFocused = true
            announceAccessibility(error)
        }
        else if let banner = model.bannerMessage {
            // 凭据错误会清空密码，此时直接聚焦密码框方便重输。
            if model.password.isEmpty && !model.username.isEmpty {
                isPasswordFocused = true
            }
            announceAccessibility(banner)
        }
    }

    /// 原型启动参数预设：自动提交一组无效凭据用于验收 401 Banner；正式运行不启用。
    private func applyPrototypePresetIfNeeded() {
#if DEBUG
        guard PrototypeLaunchOptions.autofillsLoginError, !didApplyPrototypePreset else {
            return
        }
        didApplyPrototypePreset = true
        model.username = "error"
        model.password = "wrong"
        submit()
#endif
    }
}
