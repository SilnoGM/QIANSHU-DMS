import Auth
import DesignSystem
import SwiftUI
import UIKit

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
            Tab(value: MainTab.home) {
                HomeTabView(session: session, context: context)
            } label: {
                tabLabel(for: .home)
            }

            Tab(value: MainTab.notifications) {
                NotificationsTabView()
            } label: {
                tabLabel(for: .notifications)
            }
            .badge(notificationBadge.unreadCount)

            Tab(value: MainTab.business) {
                BusinessTabView(context: context)
            } label: {
                tabLabel(for: .business)
            }

            Tab(value: MainTab.community) {
                CommunityTabView()
            } label: {
                tabLabel(for: .community)
            }
        }
        .tint(AppColor.brand)
    }

    /// 选中态实心、未选中线框的 Tab 标签，保持系统 Liquid Glass Tab Bar 外观。
    private func tabLabel(for tab: MainTab) -> some View {
        let isSelected = selection == tab
        return Label {
            Text(tab.title)
        } icon: {
            // iOS 26 TabView 会把 SwiftUI Image(systemName:) 自动换成实心变体；
            // 通过 UIImage(systemName:) 保留未选中线框、选中实心的视觉区分。
            Image(
                uiImage: UIImage(systemName: isSelected ? tab.selectedSystemImage : tab.systemImage)
                    ?? UIImage()
            )
            .renderingMode(.template)
        }
    }
}
