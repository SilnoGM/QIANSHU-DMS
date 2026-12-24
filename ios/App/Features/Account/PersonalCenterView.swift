import Auth
import CoreKit
import DesignSystem
import SwiftUI
import UIKit

/// 个人中心：作为底部最右侧「我的」Tab 的根页面，展示当前账号资料、环境与登录安全操作。
///
/// 页面基础信息来自登录/恢复会话的 `AuthContext`，手机号、邮箱、别名与真实头像
/// 通过 `ProfileService` 读取 `/api/profile` 补充；字段为空或加载失败时显示「未设置」
/// 与首字头像占位。修改密码以 Sheet 呈现，退出全部登录需要二次确认并保留错误重试入口。
/// 作为 Tab 根页面不显示返回按钮；`showsBackButton` 仅保留给后续压栈场景。
struct PersonalCenterView: View {
    let session: AppSession
    let context: AuthContext
    private let showsBackButton: Bool

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var isShowingChangePassword = false
    @State private var isShowingLogoutAll = false
    @State private var isLoggingOut = false
    @State private var isLoggingOutAll = false
    @State private var actionError: String?
    @State private var profile: UserProfileSummary?
    @State private var avatarImage: UIImage?

    init(
        session: AppSession,
        context: AuthContext,
        showsBackButton: Bool = false
    ) {
        self.session = session
        self.context = context
        self.showsBackButton = showsBackButton
    }

    private var configuration: AppConfiguration {
        session.configuration
    }

    private var isBusy: Bool {
        isLoggingOut || isLoggingOutAll
    }

    var body: some View {
        content
            .task {
                await loadProfile()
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
    }

    private var content: some View {
        ZStack {
            AirBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.xl) {
                    pageHeader
                    profileCard
                    settingsSection
                    logoutActionsSection
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.sm)
                .padding(.bottom, AppSpacing.xxl)
            }
            .scrollEdgeEffectStyle(.soft, for: .top)
            .safeAreaBar(edge: .top, spacing: 0) {
                if showsBackButton {
                    GlassBackBar(backLabel: "返回") {
                        dismiss()
                    }
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .qsEnablesInteractivePopGesture()
    }

    private var pageHeader: some View {
        Text("个人中心")
            .font(AppTypography.largeTitle)
            .foregroundStyle(AppColor.ink)
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    private var profileCard: some View {
        QsContentCard(padding: AppSpacing.cardPaddingHero) {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                profileCardContent

                Rectangle()
                    .fill(AppColor.hair)
                    .frame(height: 0.5)

                profileFields
            }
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

    /// 资料字段：手机号、邮箱、别名；值来自 `/api/profile`，为空或未加载时展示占位。
    private var profileFields: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            profileFieldRow("手机号", value: profile?.mobileE164)
            profileFieldRow("邮箱", value: profile?.email)
            profileFieldRow("别名", value: profile?.issuerPrefix)
        }
    }

    @ViewBuilder
    private func profileFieldRow(_ label: String, value: String?) -> some View {
        let normalized = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let hasValue = !normalized.isEmpty

        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 2) {
                profileFieldLabel(label)
                profileFieldValue(normalized, hasValue: hasValue)
            }
        }
        else {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.md) {
                profileFieldLabel(label)
                    .frame(width: 56, alignment: .leading)
                profileFieldValue(normalized, hasValue: hasValue)
                Spacer(minLength: 0)
            }
        }
    }

    private func profileFieldLabel(_ label: String) -> some View {
        Text(label)
            .font(AppTypography.secondary)
            .foregroundStyle(AppColor.titanium)
            .lineLimit(1)
    }

    private func profileFieldValue(_ value: String, hasValue: Bool) -> some View {
        Text(hasValue ? value : "未设置")
            .font(AppTypography.body)
            .foregroundStyle(hasValue ? AppColor.ink : AppColor.titanium2Text)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
    }

    private var avatarView: some View {
        AccountAvatarView(
            displayName: context.user.displayName,
            username: context.user.username,
            image: avatarImage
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
        QsStatusTag(
            permissionSummary,
            tone: context.permissions.isEmpty ? .neutral : .success
        )
    }

    /// 合并后的设置区块：修改密码与版本号放在同一张内容卡内。
    private var settingsSection: some View {
        sectionCard("账号设置") {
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

            rowDivider

            QsSettingsRow(
                "APP版本",
                value: "v\(configuration.appVersion) (\(configuration.buildNumber))",
                systemImage: "info.circle",
                iconTint: AppColor.brand
            )
            .padding(.horizontal, AppSpacing.lg)
        }
    }

    /// 两个退出按钮统一放在页面最下方的操作区。
    private var logoutActionsSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            QsSecondaryButton(
                "退出当前登录",
                systemImage: "rectangle.portrait.and.arrow.right",
                isLoading: isLoggingOut,
                isDisabled: isLoggingOutAll
            ) {
                Task {
                    await performLogout()
                }
            }

            QsDestructiveButton(
                "退出全部登录",
                systemImage: "rectangle.portrait.and.arrow.right",
                isLoading: isLoggingOutAll,
                isDisabled: isLoggingOut
            ) {
                actionError = nil
                isShowingLogoutAll = true
            }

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

    /// 读取 `/api/profile` 补全手机号、邮箱、别名与头像；失败时保留占位，不阻塞退出/改密。
    @MainActor
    private func loadProfile() async {
        do {
            guard let loaded = try await session.loadProfile() else {
                return
            }
            profile = loaded
            guard let avatarURL = loaded.avatarUrl else {
                return
            }
            if
                let data = try? await session.loadAvatarData(avatarURL: avatarURL),
                let image = UIImage(data: data)
            {
                avatarImage = image
            }
        }
        catch {
            // 资料属于增强信息：请求失败或取消时保持「未设置」与首字头像占位。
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

/// 个人中心头像：有真实头像图片时显示图片，否则回退到姓名首字品牌绿圆形底。
///
/// 头像位于内容卡内，按“内容卡不做玻璃”规则使用圆形裁切而非玻璃圆。
private struct AccountAvatarView: View {
    let displayName: String
    let username: String
    let image: UIImage?

    // 个人中心头部头像固定 64pt，与外部参考的 52–64pt 头像比例保持一致。
    private let avatarSize: CGFloat = 64

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: avatarSize, height: avatarSize)
                    .clipShape(Circle())
                    .overlay {
                        Circle()
                            .strokeBorder(AppColor.hair, lineWidth: 0.5)
                    }
            }
            else {
                Text(initial)
                    .font(AppTypography.pageTitle)
                    .foregroundStyle(AppColor.onBrand)
                    .frame(width: avatarSize, height: avatarSize)
                    .background(AppColor.brand, in: Circle())
                    .overlay {
                        Circle()
                            .strokeBorder(AppColor.hair, lineWidth: 0.5)
                    }
            }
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
