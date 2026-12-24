import Auth
import CoreKit
import DesignSystem
import SwiftUI

/// 个人中心：展示当前账号、环境与登录安全操作，由首页右上角玻璃圆压栈进入。
///
/// 页面不发起业务请求，直接使用登录/恢复会话时拿到的 `AuthContext`；
/// 修改密码以 Sheet 呈现，退出全部登录需要二次确认并保留错误重试入口。
/// 导航容器由调用方提供，本页面隐藏系统导航栏并使用自定义玻璃返回圆。
struct PersonalCenterView: View {
    let session: AppSession
    let context: AuthContext

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var isShowingChangePassword = false
    @State private var isShowingLogoutAll = false
    @State private var isLoggingOut = false
    @State private var isLoggingOutAll = false
    @State private var actionError: String?

    private var configuration: AppConfiguration {
        session.configuration
    }

    private var isBusy: Bool {
        isLoggingOut || isLoggingOutAll
    }

    var body: some View {
        content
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
    }

    private var content: some View {
        ZStack {
            AirBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.xl) {
                    pageHeader
                    profileCard
                    securitySection
                    aboutSection
                    logoutAllSection
                    footer
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.sm)
                .padding(.bottom, AppSpacing.xxl)
            }
            .scrollEdgeEffectStyle(.soft, for: .top)
            .safeAreaBar(edge: .top, spacing: 0) {
                GlassBackBar(backLabel: "返回") {
                    dismiss()
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .qsEnablesInteractivePopGesture()
    }

    private var pageHeader: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("账号与安全")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)

            Text("个人中心")
                .font(AppTypography.largeTitle)
                .foregroundStyle(AppColor.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .accessibilityAddTraits(.isHeader)
    }

    private var profileCard: some View {
        QsContentCard(padding: AppSpacing.cardPaddingHero) {
            profileCardContent
        }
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
                .foregroundStyle(AppColor.ink)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            Text("@\(context.user.username)")
                .font(AppTypography.secondary)
                .foregroundStyle(AppColor.titanium)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var permissionBadge: some View {
        Text(permissionSummary)
            .font(AppTypography.caption.weight(.medium))
            .foregroundStyle(permissionTint)
            .padding(.horizontal, AppSpacing.sm)
            .padding(.vertical, AppSpacing.xs)
            .background(AppColor.tile, in: Capsule())
            .fixedSize()
    }

    private var securitySection: some View {
        sectionCard("登录与安全") {
            QsSettingsRow(
                "修改密码",
                subtitle: "更新当前登录密码",
                systemImage: "lock",
                iconTint: AppColor.ink,
                isDisabled: isBusy
            ) {
                isShowingChangePassword = true
            }
            .padding(.horizontal, AppSpacing.lg)

            rowDivider

            QsSettingsRow(
                "退出当前登录",
                subtitle: "仅退出当前设备上的登录",
                systemImage: "rectangle.portrait.and.arrow.right",
                iconTint: AppColor.ink,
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
                iconTint: AppColor.ink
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
                .foregroundStyle(AppColor.titanium)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, AppSpacing.xs)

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
            .foregroundStyle(AppColor.titanium2Text)
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)
            .padding(.top, AppSpacing.xs)
    }

    /// 分组卡内分割线：缩进到文字列（16pt 卡片边距 + 32pt 图标槽 + 12pt 间距）。
    private var rowDivider: some View {
        Rectangle()
            .fill(AppColor.hair)
            .frame(height: 0.5)
            .padding(.leading, AppSpacing.lg + AppControlSize.iconWell + AppSpacing.md)
            .padding(.trailing, AppSpacing.lg)
    }

    private var displayName: String {
        let trimmed = context.user.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? context.user.username : trimmed
    }

    private var permissionSummary: String {
        context.permissions.isEmpty ? "暂无可用权限" : "已授权 \(context.permissions.count) 项权限"
    }

    private var permissionTint: Color {
        context.permissions.isEmpty ? AppColor.titanium : AppColor.ink
    }

    /// 分组卡片：26pt 内容卡、卡内标题与缩进分割线，行内容由调用方提供。
    private func sectionCard<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        QsContentCard(padding: 0, cornerRadius: AppRadius.card) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(AppTypography.accountName)
                    .foregroundStyle(AppColor.ink)
                    .padding(.horizontal, AppSpacing.lg)
                    .padding(.top, AppSpacing.lg)
                    .padding(.bottom, AppSpacing.sm)

                Rectangle()
                    .fill(AppColor.hair)
                    .frame(height: 0.5)
                    .padding(.horizontal, AppSpacing.lg)

                content()
                    .padding(.vertical, AppSpacing.xs)
            }
        }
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
}

/// 个人中心头像：无后端头像资源时使用姓名/用户名首字符，tile 圆形底 + ink 字。
///
/// 头像位于内容卡内，按“内容卡不做玻璃”规则使用 tile 表面而非玻璃圆。
private struct AccountAvatarView: View {
    let displayName: String
    let username: String

    // 个人中心头部头像固定 64pt，与外部参考的 52–64pt 头像比例保持一致。
    private let avatarSize: CGFloat = 64

    var body: some View {
        Text(initial)
            .font(AppTypography.pageTitle)
            .foregroundStyle(AppColor.ink)
            .frame(width: avatarSize, height: avatarSize)
            .background(AppColor.tile, in: Circle())
            .overlay {
                Circle()
                    .strokeBorder(AppColor.hair, lineWidth: 0.5)
            }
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
