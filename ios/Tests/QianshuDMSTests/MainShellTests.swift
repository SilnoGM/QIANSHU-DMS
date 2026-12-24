import Testing

@testable import QianshuDMS

@Suite("主导航壳")
@MainActor
struct MainShellTests {
    /// 底部导航固定为首页/通知/业务/社群；个人中心不占 Tab。
    @Test
    func mainTabsMatchDecidedOrder() {
        #expect(MainTab.allCases.map(\.title) == ["首页", "通知", "业务", "社群"])
        #expect(MainTab.allCases.map(\.rawValue) == ["home", "notifications", "business", "community"])
    }

    /// 底部 Tab 图标固定使用定制矢量资源，未选中线框、选中实心成对映射。
    @Test
    func mainTabIconAssetsMatchCustomSet() {
        #expect(MainTab.allCases.map(\.iconName) == [
            "TabIconHome",
            "TabIconNotifications",
            "TabIconBusiness",
            "TabIconCommunity",
        ])
        #expect(MainTab.allCases.map(\.selectedIconName) == [
            "TabIconHomeFill",
            "TabIconNotificationsFill",
            "TabIconBusinessFill",
            "TabIconCommunityFill",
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
