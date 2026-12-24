import Testing

@testable import QianshuDMS

@Suite("主导航壳")
@MainActor
struct MainShellTests {
    /// 底部左侧固定首页/业务/社群三个 Tab；通知为右下角独立按钮。
    @Test
    func mainTabsMatchDecidedOrder() {
        #expect(MainTab.allCases.map(\.title) == ["首页", "业务", "社群", "通知"])
        #expect(MainTab.allCases.map(\.rawValue) == ["home", "business", "community", "notifications"])
        #expect(MainTab.bottomTabs.map(\.title) == ["首页", "业务", "社群"])
    }

    /// 底部 Tab 图标固定使用定制矢量资源，未选中线框、选中实心成对映射。
    @Test
    func mainTabIconAssetsMatchCustomSet() {
        #expect(MainTab.allCases.map(\.iconName) == [
            "TabIconHome",
            "TabIconBusiness",
            "TabIconCommunity",
            "TabIconNotifications",
        ])
        #expect(MainTab.allCases.map(\.selectedIconName) == [
            "TabIconHomeFill",
            "TabIconBusinessFill",
            "TabIconCommunityFill",
            "TabIconNotificationsFill",
        ])
    }

    /// 通知角标初始为 0，写入时收敛非负，退出登录时可重置。
    @Test
    func notificationBadgeStoreClampsAndResets() {
        let store = NotificationBadgeStore()
        #expect(store.unreadCount == 0)

        store.update(unreadCount: 5)
        #expect(store.unreadCount == 5)

        store.update(unreadCount: -2)
        #expect(store.unreadCount == 0)

        store.update(unreadCount: 3)
        store.reset()
        #expect(store.unreadCount == 0)
    }
}
