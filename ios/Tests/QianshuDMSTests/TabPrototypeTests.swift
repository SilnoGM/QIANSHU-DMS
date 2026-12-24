#if DEBUG
import Auth
import CoreKit
import Foundation
import Testing

@testable import QianshuDMS

@Suite("Tab 原型数据模型")
@MainActor
struct TabPrototypeTests {
    /// 底部导航固定为首页/通知/业务/社群；个人中心不占 Tab。
    @Test
    func tabBarMatchesDecidedStructure() {
        #expect(PrototypeTab.allCases.map(\.title) == ["首页", "通知", "业务", "社群"])
    }

    /// 通知未读数随已读/未读/全部已读与归档操作正确变化，角标口径排除归档项。
    @Test
    func notificationReadAndArchiveUpdateUnreadCount() {
        let model = TabPrototypeModel()
        let initialUnread = model.unreadCount
        #expect(initialUnread > 0)

        guard let firstUnread = model.notifications(for: .unread).first else {
            Issue.record("原型数据应包含未读通知")
            return
        }

        model.markRead(id: firstUnread.id)
        #expect(model.unreadCount == initialUnread - 1)

        model.markUnread(id: firstUnread.id)
        #expect(model.unreadCount == initialUnread)

        model.markAllRead()
        #expect(model.unreadCount == 0)
        #expect(model.notifications(for: .unread).isEmpty)

        guard let activeItem = model.notifications(for: .all).first else {
            Issue.record("原型数据应包含未归档通知")
            return
        }

        model.toggleArchive(id: activeItem.id)
        #expect(model.notifications(for: .archived).contains(where: { $0.id == activeItem.id }))
        #expect(!model.notifications(for: .all).contains(where: { $0.id == activeItem.id }))
        #expect(model.unreadCount == 0)
    }

    /// 业务目录按权限码过滤，并支持按模块名称搜索；无权限时整组隐藏。
    @Test
    func businessGroupsRespectPermissionsAndSearch() {
        let permissions = PrototypeFixtures.context.permissions
        let visibleGroups = PrototypeModuleGroup.visibleGroups(permissions: permissions)

        #expect(visibleGroups.contains(where: { $0.id == "orders" }))
        #expect(!visibleGroups.contains(where: { $0.id == "system" }))

        let adminGroups = PrototypeModuleGroup.visibleGroups(permissions: ["users:read"])
        let systemGroup = adminGroups.first(where: { $0.id == "system" })
        #expect(systemGroup?.modules.map(\.id) == ["users-roles"])

        let filtered = PrototypeModuleGroup.visibleGroups(permissions: permissions, searchText: "开票")
        let filteredModules = filtered.flatMap(\.modules)
        #expect(!filteredModules.isEmpty)
        #expect(filteredModules.allSatisfy { $0.title.localizedCaseInsensitiveContains("开票") })

        #expect(PrototypeModuleGroup.visibleGroups(permissions: []).isEmpty)
    }
}
#endif
