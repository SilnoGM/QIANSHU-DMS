import CoreKit
import DesignSystem
import SwiftUI
import UIKit

/// 登录页：用户名密码登录，不提供注册、第三方登录或找回密码入口。
struct LoginView: View {
    let session: AppSession
    @State private var model = LoginModel()
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var isShowingContactAlert = false
    @State private var didApplyPrototypePreset = false
    @FocusState private var isUsernameFocused: Bool
    @FocusState private var isPasswordFocused: Bool

    private var configuration: AppConfiguration {
        session.configuration
    }

    /// 品牌区与登录卡片的间距：默认按参考稿保留约 96pt 顶部呼吸空间，大字号下收紧避免首屏看不到表单。
    private var headerToCardSpacing: CGFloat {
        dynamicTypeSize.isAccessibilitySize ? AppSpacing.xxl : AppSpacing.xxl * 3
    }

    var body: some View {
        ZStack {
            BrandBackgroundView()

            GeometryReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        brandHeader
                        welcomeCard
                            .padding(.top, headerToCardSpacing)
                        helperCaption
                            .padding(.top, AppSpacing.lg)
                        Spacer(minLength: AppSpacing.xl)
                        footer
                    }
                    .padding(.horizontal, AppSpacing.pageHorizontal)
                    .padding(.top, AppSpacing.xxl)
                    .padding(.bottom, AppSpacing.md)
                    .frame(minHeight: proxy.size.height, alignment: .top)
                }
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .alert("联系管理员", isPresented: $isShowingContactAlert) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text("如无法登录或忘记密码，请联系系统管理员为您重置密码或处理账号问题。")
        }
        .onAppear {
            applyPrototypePresetIfNeeded()
        }
    }

    private var brandHeader: some View {
        HStack(spacing: AppSpacing.md) {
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
    }

    private var welcomeCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            loginNoticeBanner

            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text("欢迎登录")
                    .font(AppTypography.pageTitle)
                    .foregroundStyle(AppColor.textPrimary)

                Text("请使用管理员分配的账号登录")
                    .font(AppTypography.secondary)
                    .foregroundStyle(AppColor.textSecondary)
            }

            usernameField
            passwordField
            optionsRow
            errorBanner
            submitButton
        }
        .padding(AppSpacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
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
            labelSystemImage: "person",
            leadingSystemImage: "person",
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
            labelSystemImage: "key",
            leadingSystemImage: "lock",
            errorMessage: model.passwordError,
            isDisabled: model.isSubmitting,
            textContentType: .password,
            submitLabel: .done,
            focus: $isPasswordFocused,
            onSubmit: submit
        )
    }

    @ViewBuilder
    private var optionsRow: some View {
        if dynamicTypeSize.isAccessibilitySize {
            // 大字号下「记住账号」与「联系管理员」改为纵向排列，避免文字被挤压断行。
            VStack(alignment: .leading, spacing: 0) {
                rememberAccountButton
                contactAdminButton
            }
        }
        else {
            HStack(spacing: AppSpacing.md) {
                rememberAccountButton
                Spacer(minLength: AppSpacing.sm)
                contactAdminButton
            }
        }
    }

    private var rememberAccountButton: some View {
        Button {
            model.remembersAccount.toggle()
        }
        label: {
            HStack(spacing: AppSpacing.sm) {
                rememberCheckbox

                Text("记住账号")
                    .font(AppTypography.secondary)
                    .foregroundStyle(AppColor.textSecondary)
            }
            .frame(minHeight: AppControlSize.minimumTouchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("记住账号")
        .accessibilityValue(model.remembersAccount ? "已勾选" : "未勾选")
    }

    private var rememberCheckbox: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(model.remembersAccount ? AppColor.brand.opacity(0.55) : Color.clear)

            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .strokeBorder(
                    model.remembersAccount ? Color.clear : AppColor.separator,
                    lineWidth: 1.5
                )

            if model.remembersAccount {
                Image(systemName: "checkmark")
                    .font(AppTypography.caption.weight(.bold))
                    .foregroundStyle(AppColor.onBrand)
            }
        }
        .frame(width: 20, height: 20)
        .accessibilityHidden(true)
    }

    private var contactAdminButton: some View {
        Button {
            isShowingContactAlert = true
        }
        label: {
            Text("联系管理员")
                .font(AppTypography.secondary)
                .foregroundStyle(AppColor.textSecondary)
                .frame(minHeight: AppControlSize.minimumTouchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
            "登录",
            trailingSystemImage: "arrow.right",
            isLoading: model.isSubmitting
        ) {
            submit()
        }
    }

    private var helperCaption: some View {
        Text("账号由管理员分配，如无法登录请联系系统管理员")
            .font(AppTypography.caption)
            .foregroundStyle(AppColor.textTertiary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var footer: some View {
        VStack(spacing: AppSpacing.lg) {
            Divider()
                .overlay(AppColor.separator.opacity(0.5))

            HStack(spacing: AppSpacing.sm) {
                EnvironmentBadge(
                    environment: configuration.environment,
                    style: .solid
                )

                Text("v\(configuration.appVersion) (\(configuration.buildNumber))")
                    .font(AppTypography.captionData)
                    .foregroundStyle(AppColor.textSecondary)
            }
            .frame(maxWidth: .infinity)
        }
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
