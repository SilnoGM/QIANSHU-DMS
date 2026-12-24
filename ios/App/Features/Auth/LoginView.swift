import CoreKit
import DesignSystem
import SwiftUI
import UIKit

/// 登录页：用户名密码登录，不提供注册、第三方登录或找回密码入口。
///
/// 视觉采用 air mesh + 26pt 内容卡 + 12pt 内嵌 tile 字段 + 卡内品牌绿胶囊主操作；
/// 环境胶囊、版本号与版权信息固定在页面底部安全区上方；页面逻辑、校验、错误映射与记住账号行为保持不变。
struct LoginView: View {
    let session: AppSession
    @State private var model = LoginModel()
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var isShowingContactAlert = false
    @FocusState private var isUsernameFocused: Bool
    @FocusState private var isPasswordFocused: Bool

    private var configuration: AppConfiguration {
        session.configuration
    }

    /// 品牌区与登录卡片的间距：默认保留约 64pt 顶部呼吸空间，大字号下收紧避免首屏看不到表单。
    private var headerToCardSpacing: CGFloat {
        dynamicTypeSize.isAccessibilitySize ? AppSpacing.xxl : AppSpacing.xxl * 2
    }

    /// 版权年份：起始年 2023 固定，结束年取当前年份，跨年后自动更新。
    private var copyrightText: String {
        let currentYear = Calendar.current.component(.year, from: Date())
        return "© 2023-\(currentYear) Liaocheng Qianshu Culture Media Co., Ltd."
    }

    var body: some View {
        ZStack {
            AirBackground()

            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        brandHeader
                        welcomeCard
                            .padding(.top, headerToCardSpacing)
                            // 在统一页边距 16pt 基础上再加 4pt，让登录卡外边距略宽于其他页面。
                            .padding(.horizontal, AppSpacing.xs)
                    }
                    .padding(.horizontal, AppSpacing.pageHorizontal)
                    .padding(.top, AppSpacing.xxl)
                    .padding(.bottom, AppSpacing.xl)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)

                // 底部版权区固定在安全区之上，避开 Home Indicator。
                footer
                    .padding(.horizontal, AppSpacing.pageHorizontal)
                    .padding(.top, AppSpacing.sm)
                    .padding(.bottom, AppSpacing.sm)
            }
        }
        .alert("联系管理员", isPresented: $isShowingContactAlert) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text("如无法登录或忘记密码，请联系系统管理员为您重置密码或处理账号问题。")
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

                Text("千树内部数据管理系统")
                    .font(AppTypography.secondary)
                    .foregroundStyle(AppColor.titanium)
            }
        }
    }

    private var welcomeCard: some View {
        QsContentCard(padding: AppSpacing.cardPaddingForm) {
            VStack(alignment: .leading, spacing: AppSpacing.xl) {
                loginNoticeBanner

                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    Text("欢迎登录")
                        .font(AppTypography.pageTitle)
                        .foregroundStyle(AppColor.ink)

                    Text("请使用管理员分配的账号登录")
                        .font(AppTypography.secondary)
                        .foregroundStyle(AppColor.titanium)
                }

                usernameField
                passwordField
                optionsRow
                errorBanner
                submitButton
            }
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
            // 大字号下「记住账号」与「忘记密码」改为纵向排列，避免文字被挤压断行。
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
                    .foregroundStyle(AppColor.titanium)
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
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(model.remembersAccount ? AppColor.brand : Color.clear)

            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(
                    model.remembersAccount ? Color.clear : AppColor.titanium,
                    lineWidth: 1.5
                )

            if model.remembersAccount {
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .bold))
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
            Text("忘记密码")
                .font(AppTypography.secondary.weight(.medium))
                .foregroundStyle(AppColor.brand)
                .underline()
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

    private var footer: some View {
        VStack(spacing: AppSpacing.sm) {
            HStack(spacing: AppSpacing.sm) {
                EnvironmentBadge(
                    environment: configuration.environment,
                    style: .solid
                )

                Text("v\(configuration.appVersion) (\(configuration.buildNumber))")
                    .font(AppTypography.captionData)
                    .foregroundStyle(AppColor.titanium)
            }

            Text(copyrightText)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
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
}
