import Auth
import DesignSystem
import SwiftUI

/// 登录后主界面：五个一级入口（首页 / 业务 / 通知 / 社群 / 我的），各页面持有独立 `NavigationStack`。
///
/// 底部导航采用自绘 Liquid Glass 控制层：四个 Tab 放在 regular glass 胶囊中，
/// 「我的」拆为胶囊右侧的独立 64pt 圆形玻璃按钮；原生 TabView 保留页面状态但隐藏系统 Tab Bar。
/// 首页不再提供右上角个人中心入口。当前为正式导航壳，业务内容与接口在后续版本分批接入。
struct MainShellView: View {
    let session: AppSession
    let context: AuthContext

    @State private var selection: MainTab = .home
    @State private var notificationBadge = NotificationBadgeStore()

    var body: some View {
        TabView(selection: $selection) {
            Tab(value: MainTab.home) {
                HomeTabView(session: session, context: context)
                    .toolbar(.hidden, for: .tabBar)
            } label: {
                tabLabel(for: .home)
            }

            Tab(value: MainTab.business) {
                BusinessTabView(context: context)
                    .toolbar(.hidden, for: .tabBar)
            } label: {
                tabLabel(for: .business)
            }

            Tab(value: MainTab.notifications) {
                NotificationsTabView()
                    .toolbar(.hidden, for: .tabBar)
            } label: {
                tabLabel(for: .notifications)
            }

            Tab(value: MainTab.community) {
                CommunityTabView()
                    .toolbar(.hidden, for: .tabBar)
            } label: {
                tabLabel(for: .community)
            }

            Tab(value: MainTab.profile) {
                NavigationStack {
                    PersonalCenterView(session: session, context: context)
                }
                .toolbar(.hidden, for: .tabBar)
            } label: {
                tabLabel(for: .profile)
            }
        }
        .tint(AppColor.brand)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            bottomBar
        }
    }

    /// 原生 Tab 仍保留页面状态与无障碍信息，选中态图标由自绘底部栏呈现。
    private func tabLabel(for tab: MainTab) -> some View {
        let isSelected = selection == tab
        return Label {
            Text(tab.title)
        } icon: {
            Image(isSelected ? tab.selectedIconName : tab.iconName)
                .renderingMode(.template)
        }
    }

    /// 自绘底部导航：4 个 Tab 的玻璃胶囊 + 右侧独立圆形「我的」玻璃按钮。
    private var bottomBar: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                HStack(spacing: 0) {
                    ForEach(MainTab.bottomTabs, id: \.self) { tab in
                        tabBarButton(tab)
                    }
                }
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: 64)
                .qsGlassCapsule()

                profileCircleButton
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.xs)
            .padding(.bottom, AppSpacing.xs)
        }
    }

    private func tabBarButton(_ tab: MainTab) -> some View {
        let isSelected = selection == tab
        let badgeCount = tab == .notifications ? notificationBadge.unreadCount : 0
        return Button {
            selection = tab
        } label: {
            VStack(spacing: 3) {
                Image(isSelected ? tab.selectedIconName : tab.iconName)
                    .renderingMode(.template)
                    .frame(width: 24, height: 24)
                    .overlay(alignment: .topTrailing) {
                        if badgeCount > 0 {
                            Text(badgeCount > 99 ? "99+" : "\(badgeCount)")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(AppColor.onDestructive)
                                .padding(.horizontal, 4)
                                .frame(minWidth: 16, minHeight: 16)
                                .background(AppColor.destructive, in: Capsule())
                                .offset(x: 10, y: -6)
                        }
                    }

                Text(tab.title)
                    .font(AppTypography.captionSmall.weight(isSelected ? .semibold : .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? AppColor.brand : AppColor.ink)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(isSelected ? AppColor.brandWash : Color.clear, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel(for: tab, badgeCount: badgeCount))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var profileCircleButton: some View {
        let isSelected = selection == .profile
        return Button {
            selection = .profile
        } label: {
            Image(isSelected ? MainTab.profile.selectedIconName : MainTab.profile.iconName)
                .renderingMode(.template)
                .frame(width: 26, height: 26)
                .foregroundStyle(isSelected ? AppColor.brand : AppColor.ink)
                .frame(width: 64, height: 64)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .qsGlassCircle(interactive: true)
        .accessibilityLabel("我的")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func accessibilityLabel(for tab: MainTab, badgeCount: Int) -> String {
        badgeCount > 0 ? "\(tab.title)，\(badgeCount) 条未读" : tab.title
    }
}
