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
