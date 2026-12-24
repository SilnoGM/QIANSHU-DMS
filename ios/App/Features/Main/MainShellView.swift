import Auth
import DesignSystem
import SwiftUI

/// 登录后主界面：三个底部 Tab（首页 / 业务 / 社群）+ 右下角独立通知按钮，通知即第四个页面。
///
/// 底部导航采用自绘 Liquid Glass 控制层：三个 Tab 放在 regular glass 胶囊中，
/// 通知为胶囊右侧独立 64pt 圆形玻璃按钮；原生 TabView 保留页面状态但隐藏系统 Tab Bar。
/// 个人中心不占底部导航，由首页右上角头像+用户名椭圆入口压栈进入。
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

            Tab(value: MainTab.community) {
                CommunityTabView()
                    .toolbar(.hidden, for: .tabBar)
            } label: {
                tabLabel(for: .community)
            }

            Tab(value: MainTab.notifications) {
                NotificationsTabView()
                    .toolbar(.hidden, for: .tabBar)
            } label: {
                tabLabel(for: .notifications)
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

    /// 自绘底部导航：3 个 Tab 的玻璃胶囊 + 右侧独立圆形通知玻璃按钮。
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

                notificationCircleButton
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.xs)
            .padding(.bottom, AppSpacing.xs)
        }
    }

    private func tabBarButton(_ tab: MainTab) -> some View {
        let isSelected = selection == tab
        return Button {
            selection = tab
        } label: {
            VStack(spacing: 3) {
                Image(isSelected ? tab.selectedIconName : tab.iconName)
                    .renderingMode(.template)
                    .frame(width: 24, height: 24)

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
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// 通知独立圆形玻璃按钮：右下角，显示铃铛图标与未读角标。
    private var notificationCircleButton: some View {
        let isSelected = selection == .notifications
        let badgeCount = notificationBadge.unreadCount
        return Button {
            selection = .notifications
        } label: {
            Image(isSelected ? MainTab.notifications.selectedIconName : MainTab.notifications.iconName)
                .renderingMode(.template)
                .frame(width: 26, height: 26)
                .foregroundStyle(isSelected ? AppColor.brand : AppColor.ink)
                .frame(width: 64, height: 64)
                .overlay(alignment: .topTrailing) {
                    if badgeCount > 0 {
                        Text(badgeCount > 99 ? "99+" : "\(badgeCount)")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(AppColor.onDestructive)
                            .padding(.horizontal, 4)
                            .frame(minWidth: 16, minHeight: 16)
                            .background(AppColor.destructive, in: Capsule())
                            .padding(.top, 8)
                            .padding(.trailing, 8)
                    }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .qsGlassCircle(interactive: true)
        .accessibilityLabel(accessibilityLabel(for: .notifications, badgeCount: badgeCount))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func accessibilityLabel(for tab: MainTab, badgeCount: Int) -> String {
        badgeCount > 0 ? "\(tab.title)，\(badgeCount) 条未读" : tab.title
    }
}
