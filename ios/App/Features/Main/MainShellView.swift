import Auth
import DesignSystem
import SwiftUI

/// 登录后主界面：固定四 Tab（首页 / 通知 / 业务 / 社群），各 Tab 持有独立 `NavigationStack`。
///
/// 使用系统 `TabView` 保留 iOS 26 Liquid Glass 外观与系统手势；当前为正式导航壳，
/// 四个 Tab 的业务内容与真实数据接口在后续版本分批接入，不在壳内放置模拟数据。
struct MainShellView: View {
    let session: AppSession
    let context: AuthContext

    @State private var selection: MainTab = .home
    @State private var notificationBadge = NotificationBadgeStore()

    var body: some View {
        TabView(selection: $selection) {
            Tab(MainTab.home.title, systemImage: MainTab.home.systemImage, value: MainTab.home) {
                HomeTabView(session: session, context: context)
            }

            Tab(
                MainTab.notifications.title,
                systemImage: MainTab.notifications.systemImage,
                value: MainTab.notifications
            ) {
                NotificationsTabView()
            }
            .badge(notificationBadge.unreadCount)

            Tab(MainTab.business.title, systemImage: MainTab.business.systemImage, value: MainTab.business) {
                BusinessTabView(context: context)
            }

            Tab(MainTab.community.title, systemImage: MainTab.community.systemImage, value: MainTab.community) {
                CommunityTabView()
            }
        }
        .tint(AppColor.brand)
    }
}
