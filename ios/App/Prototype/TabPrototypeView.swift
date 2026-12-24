#if DEBUG
import Auth
import CoreKit
import DesignSystem
import SwiftUI

/// Debug 原型入口：通过启动参数进入 4-Tab 原型；未传参时由应用入口使用真实流程。
///
/// 会话恢复成功时展示 Tab 主壳；退出登录后复用现有 `RootView` 的登录流程，
/// 便于在原型中验证“登录 → Tab → 退出”完整链路。正式实现时该入口与 Mock 鉴权一起移除。
struct TabPrototypeEntryView: View {
    @State private var session: AppSession
    private let initialTab: PrototypeTab
    private let opensProfileInitially: Bool

    init(
        initialTab: PrototypeTab = .home,
        opensProfileInitially: Bool = false
    ) {
        let context = PrototypeFixtures.context
        self.initialTab = initialTab
        self.opensProfileInitially = opensProfileInitially
        _session = State(initialValue: AppSession(
            authService: PrototypeAuthService(context: context),
            configuration: AppConfiguration()
        ))
    }

    var body: some View {
        Group {
            if case .authenticated(let context) = session.state {
                MainTabPrototypeView(
                    session: session,
                    context: context,
                    initialTab: initialTab,
                    opensProfileInitially: opensProfileInitially
                )
            }
            else {
                RootView(session: session)
            }
        }
        .task {
            await session.bootstrapIfNeeded()
        }
    }
}

/// 四 Tab 主壳原型：首页 / 通知 / 业务 / 社群。
///
/// 使用系统 `TabView` 保留 iOS 26 Liquid Glass 外观与系统手势；
/// 各 Tab 内部各自持有 `NavigationStack`；通知恢复为独立 Tab 并由共享模型驱动未读角标，
/// 个人中心改为首页右上角图标入口，在首页导航栈内压栈展示。
struct MainTabPrototypeView: View {
    let session: AppSession
    let context: AuthContext

    @State private var selection: PrototypeTab
    @State private var model = TabPrototypeModel()
    private let opensProfileInitially: Bool

    init(
        session: AppSession,
        context: AuthContext,
        initialTab: PrototypeTab = .home,
        opensProfileInitially: Bool = false
    ) {
        self.session = session
        self.context = context
        self.opensProfileInitially = opensProfileInitially
        _selection = State(initialValue: initialTab)
    }

    var body: some View {
        TabView(selection: $selection) {
            Tab(PrototypeTab.home.title, systemImage: PrototypeTab.home.systemImage, value: PrototypeTab.home) {
                TabPrototypeHomeView(
                    session: session,
                    context: context,
                    opensProfileInitially: opensProfileInitially
                ) {
                    selection = .business
                }
            }

            Tab(
                PrototypeTab.notifications.title,
                systemImage: PrototypeTab.notifications.systemImage,
                value: PrototypeTab.notifications
            ) {
                PrototypeNotificationsView(model: model)
            }
            .badge(model.unreadCount)

            Tab(PrototypeTab.business.title, systemImage: PrototypeTab.business.systemImage, value: PrototypeTab.business) {
                TabPrototypeBusinessView(context: context)
            }

            Tab(PrototypeTab.community.title, systemImage: PrototypeTab.community.systemImage, value: PrototypeTab.community) {
                TabPrototypeCommunityView()
            }
        }
        .tint(AppColor.brand)
    }
}

/// 业务模块占位页：验证从业务目录/首页快捷入口进入后的导航压栈与返回行为。
struct PrototypeModulePlaceholderView: View {
    let module: PrototypeModule

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                VStack(spacing: AppSpacing.md) {
                    Image(systemName: module.systemImage)
                        .font(.title.weight(.semibold))
                        .foregroundStyle(AppColor.brand)
                        .frame(width: 64, height: 64)
                        .background(
                            AppColor.brand.opacity(0.12),
                            in: RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                        )

                    Text(module.title)
                        .font(AppTypography.pageTitle)
                        .foregroundStyle(AppColor.textPrimary)

                    Text("该模块的列表与详情将在后续版本接入；当前页面用于验证业务入口与导航跳转。")
                        .font(AppTypography.secondary)
                        .foregroundStyle(AppColor.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity)
                .padding(AppSpacing.xl)
                .cardSurface()
            }
            .padding(AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.lg)
        }
        .background(AppColor.groupedBackground)
        .navigationTitle(module.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// 首页公告/社群等次级内容占位页。
struct PrototypeContentPlaceholderView: View {
    let title: String
    let systemImage: String
    let message: String

    var body: some View {
        ScrollView {
            VStack(spacing: AppSpacing.md) {
                Image(systemName: systemImage)
                    .font(.title.weight(.semibold))
                    .foregroundStyle(AppColor.brand)
                    .frame(width: 64, height: 64)
                    .background(
                        AppColor.brand.opacity(0.12),
                        in: RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                    )

                Text(title)
                    .font(AppTypography.pageTitle)
                    .foregroundStyle(AppColor.textPrimary)

                Text(message)
                    .font(AppTypography.secondary)
                    .foregroundStyle(AppColor.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .padding(AppSpacing.xl)
            .cardSurface()
            .padding(AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.lg)
        }
        .background(AppColor.groupedBackground)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview("Tab 原型 · 首页") {
    TabPrototypeEntryView(initialTab: .home)
}

#Preview("Tab 原型 · 通知") {
    TabPrototypeEntryView(initialTab: .notifications)
}

#Preview("Tab 原型 · 业务") {
    TabPrototypeEntryView(initialTab: .business)
}

#Preview("Tab 原型 · 社群") {
    TabPrototypeEntryView(initialTab: .community)
}

#Preview("Tab 原型 · 个人中心") {
    TabPrototypeEntryView(initialTab: .home, opensProfileInitially: true)
}
#endif
