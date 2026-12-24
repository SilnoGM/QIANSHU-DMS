import Auth
import CoreKit
import DesignSystem
import SwiftUI

/// 个人中心：展示当前账号、环境与登录安全操作，替代 ios-v0.0.1 的已登录占位页。
///
/// 页面不发起业务请求，直接使用登录/恢复会话时拿到的 `AuthContext`；
/// 修改密码以 Sheet 呈现，退出全部登录需要二次确认并保留错误重试入口。
struct PersonalCenterView: View {
    let session: AppSession
    let context: AuthContext
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var isShowingChangePassword = false
    @State private var isShowingLogoutAll = false
    @State private var isLoggingOut = false
    @State private var isLoggingOutAll = false
    @State private var actionError: String?
    @State private var didApplyPrototypePreset = false

    private var configuration: AppConfiguration {
        session.configuration
    }

    private var isBusy: Bool {
        isLoggingOut || isLoggingOutAll
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.xl) {
                    profileCard
                    securitySection
                    aboutSection
                    logoutAllSection
                    footer
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.vertical, AppSpacing.lg)
            }
            .background {
                BrandBackgroundView(intensity: 0.35)
            }
            .navigationTitle("个人中心")
            .navigationBarTitleDisplayMode(.large)
        }
        .sheet(isPresented: $isShowingChangePassword) {
            PasswordChangeView(mode: .normal, session: session) {
                isShowingChangePassword = false
            }
        }
        .qsConfirmationDialog(
            isPresented: $isShowingLogoutAll,
            title: "退出全部登录？",
            message: "此操作会使当前账号在所有设备上的登录失效，包括 Web 端与小程序。",
            confirmTitle: "退出全部登录",
            isDestructive: true
        ) {
            Task {
                await performLogoutAll()
            }
        }
        .onAppear {
            applyPrototypePresetIfNeeded()
        }
    }

    private var profileCard: some View {
        profileCardContent
            .padding(AppSpacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface()
    }

    /// 辅助功能大字号下把环境与权限摘要换到姓名下方，避免横向挤压出现单字换行。
    @ViewBuilder
    private var profileCardContent: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                HStack(alignment: .center, spacing: AppSpacing.lg) {
                    avatarView
                    nameBlock
                    Spacer(minLength: 0)
                }

                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    EnvironmentBadge(environment: configuration.environment)
                    permissionBadge
                }
            }
        }
        else {
            HStack(alignment: .center, spacing: AppSpacing.lg) {
                avatarView

                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    nameBlock

                    HStack(spacing: AppSpacing.sm) {
                        EnvironmentBadge(environment: configuration.environment)
                        permissionBadge
                    }
                }

                Spacer(minLength: 0)
            }
        }
    }

    private var avatarView: some View {
        AccountAvatarView(
            displayName: context.user.displayName,
            username: context.user.username
        )
    }

    private var nameBlock: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text(displayName)
                .font(AppTypography.accountName)
                .foregroundStyle(AppColor.textPrimary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            Text("@\(context.user.username)")
                .font(AppTypography.body)
                .foregroundStyle(AppColor.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    private var permissionBadge: some View {
        Text(permissionSummary)
            .font(AppTypography.caption.weight(.medium))
            .foregroundStyle(permissionTint)
            .padding(.horizontal, AppSpacing.sm)
            .padding(.vertical, AppSpacing.xs)
            .background(permissionTint.opacity(0.14), in: Capsule())
            .fixedSize()
    }

    private var securitySection: some View {
        sectionCard("登录与安全") {
            QsSettingsRow(
                "修改密码",
                subtitle: "更新当前登录密码",
                systemImage: "lock",
                iconTint: AppColor.brand,
                isDisabled: isBusy
            ) {
                isShowingChangePassword = true
            }
            .padding(.horizontal, AppSpacing.lg)

            Divider()
                .overlay(AppColor.separator.opacity(0.6))
                .padding(.horizontal, AppSpacing.lg)

            QsSettingsRow(
                "退出当前登录",
                subtitle: "仅退出当前设备上的登录",
                systemImage: "rectangle.portrait.and.arrow.right",
                iconTint: AppColor.brand,
                isDisabled: isBusy
            ) {
                Task {
                    await performLogout()
                }
            }
            .padding(.horizontal, AppSpacing.lg)
        }
    }

    private var aboutSection: some View {
        sectionCard("应用信息") {
            QsSettingsRow(
                "版本",
                value: "v\(configuration.appVersion) (\(configuration.buildNumber))",
                systemImage: "info.circle",
                iconTint: AppColor.brand
            )
            .padding(.horizontal, AppSpacing.lg)
        }
    }

    private var logoutAllSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            QsDestructiveButton(
                "退出全部登录",
                systemImage: "rectangle.portrait.and.arrow.right",
                isLoading: isLoggingOutAll,
                isDisabled: isLoggingOut
            ) {
                actionError = nil
                isShowingLogoutAll = true
            }

            Text("退出后，当前账号在所有设备（含 Web 端与小程序）上的登录都会失效。")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if let actionError {
                QsErrorBanner(
                    actionError,
                    onRetry: {
                        Task {
                            await performLogoutAll()
                        }
                    },
                    onDismiss: { self.actionError = nil }
                )
            }
        }
    }

    private var footer: some View {
        Text("千树DMS · 仅限授权人员使用")
            .font(AppTypography.caption)
            .foregroundStyle(AppColor.textTertiary)
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)
            .padding(.top, AppSpacing.xs)
    }

    private var displayName: String {
        let trimmed = context.user.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? context.user.username : trimmed
    }

    private var permissionSummary: String {
        context.permissions.isEmpty ? "暂无可用权限" : "已授权 \(context.permissions.count) 项权限"
    }

    private var permissionTint: Color {
        context.permissions.isEmpty ? AppColor.textSecondary : AppColor.brand
    }

    /// 分区卡片：标题与分隔线位于卡片内部，行内容由调用方提供。
    private func sectionCard<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(AppTypography.sectionTitle)
                .foregroundStyle(AppColor.textPrimary)
                .padding(.horizontal, AppSpacing.lg)
                .padding(.vertical, AppSpacing.md)

            Divider()
                .overlay(AppColor.separator.opacity(0.6))

            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }

    private func performLogout() async {
        guard !isBusy else {
            return
        }
        isLoggingOut = true
        actionError = nil
        defer { isLoggingOut = false }
        await session.logout()
    }

    private func performLogoutAll() async {
        guard !isBusy else {
            return
        }
        isLoggingOutAll = true
        actionError = nil
        defer { isLoggingOutAll = false }

        do {
            try await session.logoutAll()
        }
        catch let error as AuthError {
            actionError = error.userMessage
            announceAccessibility(error.userMessage)
        }
        catch {
            actionError = "退出失败，请稍后重试"
            announceAccessibility(actionError ?? "")
        }
    }

    /// 原型启动参数预设：直接打开修改密码 Sheet 或退出全部确认弹窗，便于截图验收。
    private func applyPrototypePresetIfNeeded() {
#if DEBUG
        guard !didApplyPrototypePreset else {
            return
        }
        didApplyPrototypePreset = true
        if PrototypeLaunchOptions.opensChangePasswordSheet {
            isShowingChangePassword = true
        }
        else if PrototypeLaunchOptions.opensLogoutAllDialog {
            isShowingLogoutAll = true
        }
#endif
    }
}

/// 个人中心头像：无后端头像资源时使用姓名/用户名首字符，品牌色圆形底。
private struct AccountAvatarView: View {
    let displayName: String
    let username: String

    // 个人中心头部头像固定 64pt，与界面设计稿保持一致。
    private let avatarSize: CGFloat = 64

    var body: some View {
        Text(initial)
            .font(AppTypography.pageTitle)
            .foregroundStyle(AppColor.onBrand)
            .frame(width: avatarSize, height: avatarSize)
            .background(AppColor.brand, in: Circle())
            .accessibilityHidden(true)
    }

    private var initial: String {
        let trimmedName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let source = trimmedName.isEmpty ? username : trimmedName
        guard let first = source.trimmingCharacters(in: .whitespacesAndNewlines).first else {
            return "?"
        }
        return String(first).uppercased()
    }
}
