import CoreKit
import DesignSystem
import SwiftUI
import UIKit

/// 登录页：用户名密码登录，不提供注册、第三方登录或找回密码入口。
struct LoginView: View {
    let session: AppSession
    @State private var model = LoginModel()

    private var configuration: AppConfiguration {
        session.configuration
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.xxl) {
                brandHeader

                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    Text("登录")
                        .font(AppTypography.pageTitle)
                        .foregroundStyle(AppColor.textPrimary)

                    QsTextField(
                        "用户名",
                        text: $model.username,
                        placeholder: "请输入用户名",
                        errorMessage: model.usernameError,
                        isDisabled: model.isSubmitting,
                        textContentType: .username,
                        submitLabel: .next
                    )

                    QsSecureField(
                        "密码",
                        text: $model.password,
                        placeholder: "请输入密码",
                        errorMessage: model.passwordError,
                        isDisabled: model.isSubmitting,
                        textContentType: .password,
                        submitLabel: .done,
                        onSubmit: submit
                    )

                    if let message = model.bannerMessage {
                        QsErrorBanner(
                            message,
                            onRetry: submit,
                            onDismiss: { model.bannerMessage = nil }
                        )
                    }

                    QsPrimaryButton("登录", isLoading: model.isSubmitting) {
                        submit()
                    }
                }

                Text("请使用管理员分配的账号登录")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.textTertiary)
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.vertical, AppSpacing.xxl)
        }
        .background(AppColor.groupedBackground.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
    }

    private var brandHeader: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text("千树DMS")
                .font(AppTypography.brandTitle)
                .foregroundStyle(AppColor.brand)

            Text("内部业务管理系统")
                .font(AppTypography.secondary)
                .foregroundStyle(AppColor.textSecondary)

            Text("\(configuration.environment.displayName)环境 · v\(configuration.appVersion) (\(configuration.buildNumber))")
                .font(AppTypography.captionData)
                .foregroundStyle(AppColor.textTertiary)
        }
    }

    private func submit() {
        Task {
            await model.submit(session: session)
        }
    }
}
