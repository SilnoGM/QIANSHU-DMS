import Auth
import CoreKit
import DesignSystem
import SwiftUI

/// `ios-v0.0.1` 的已登录占位页：只展示当前用户与账号操作，不提供业务模块入口。
struct AuthenticatedHomeView: View {
    let session: AppSession
    let context: AuthContext
    @State private var isShowingChangePassword = false
    @State private var isShowingLogoutAll = false
    @State private var isLoggingOutAll = false
    @State private var actionError: String?

    private var configuration: AppConfiguration {
        session.configuration
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.xl) {
                header

                userCard

                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    Text("账号操作")
                        .font(AppTypography.sectionTitle)
                        .foregroundStyle(AppColor.textPrimary)

                    VStack(spacing: 0) {
                        QsSettingsRow(
                            "修改密码",
                            subtitle: "更新当前登录密码",
                            systemImage: "lock",
                            isDisabled: isLoggingOutAll
                        ) {
                            isShowingChangePassword = true
                        }

                        Divider()
                            .overlay(AppColor.separator)

                        QsSettingsRow(
                            "退出当前登录",
                            subtitle: "仅退出当前设备上的登录",
                            systemImage: "rectangle.portrait.and.arrow.right",
                            isDisabled: isLoggingOutAll
                        ) {
                            Task {
                                await session.logout()
                            }
                        }
                    }
                    .padding(.horizontal, AppSpacing.lg)
                    .background(
                        AppColor.surface,
                        in: RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                    )

                    QsDestructiveButton("退出全部登录", isLoading: isLoggingOutAll) {
                        actionError = nil
                        isShowingLogoutAll = true
                    }

                    if let actionError {
                        QsErrorBanner(
                            actionError,
                            onDismiss: { self.actionError = nil }
                        )
                    }
                }

                Text("当前为登录与鉴权功能，业务页面将在后续版本提供。")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.vertical, AppSpacing.xl)
        }
        .background(AppColor.groupedBackground.ignoresSafeArea())
        .sheet(isPresented: $isShowingChangePassword) {
            NavigationStack {
                PasswordChangeView(
                    mode: .normal,
                    session: session,
                    onSuccess: { isShowingChangePassword = false }
                )
                .navigationTitle("修改密码")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("取消") {
                            isShowingChangePassword = false
                        }
                    }
                }
            }
        }
        .qsConfirmationDialog(
            isPresented: $isShowingLogoutAll,
            title: "退出全部登录？",
            message: "此操作会使当前账号在所有设备上的登录失效。",
            confirmTitle: "退出全部登录",
            isDestructive: true
        ) {
            Task {
                await performLogoutAll()
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text("千树DMS")
                .font(AppTypography.brandTitle)
                .foregroundStyle(AppColor.brand)

            Text("\(configuration.environment.displayName)环境 · v\(configuration.appVersion) (\(configuration.buildNumber))")
                .font(AppTypography.captionData)
                .foregroundStyle(AppColor.textTertiary)
        }
    }

    private var userCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text(context.user.displayName)
                .font(AppTypography.sectionTitle)
                .foregroundStyle(AppColor.textPrimary)

            Text("@\(context.user.username)")
                .font(AppTypography.body)
                .foregroundStyle(AppColor.textSecondary)

            Text("已加载 \(context.permissions.count) 项权限")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AppSpacing.lg)
        .background(
            AppColor.surface,
            in: RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
        )
    }

    private func performLogoutAll() async {
        isLoggingOutAll = true
        actionError = nil
        defer { isLoggingOutAll = false }

        do {
            try await session.logoutAll()
        }
        catch let error as AuthError {
            actionError = error.userMessage
        }
        catch {
            actionError = "退出失败，请稍后重试"
        }
    }
}
