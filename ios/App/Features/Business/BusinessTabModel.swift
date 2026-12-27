import Auth
import Foundation
import Observation

/// 业务 Tab 的界面状态：可见工作台、当前选中工作台、常用入口与当前分区。
///
/// 创建时按当前登录上下文权限计算可见工作台与默认常用；首次进入默认选中第一个可见
/// 工作台。从常用或宫格进入入口时统一在此记录打开次数并切到入口所属工作台，
/// 保证返回业务页时停留在对应分组上下文。
@MainActor
@Observable
final class BusinessTabModel {
    let context: AuthContext
    let usageStore: BusinessUsageStore
    private(set) var visibleWorkbenches: [BusinessWorkbench]
    private(set) var selectedWorkbenchID: String?
    private(set) var commonDestinations: [BusinessDestination]

    private let permissionSet: Set<String>
    private let visibleDestinations: [BusinessDestination]

    init(context: AuthContext, usageStore: BusinessUsageStore? = nil) {
        self.context = context
        let store = usageStore ?? BusinessUsageStore(userID: context.user.id)
        self.usageStore = store
        let permissions = Set(context.permissions)
        self.permissionSet = permissions
        let destinations = BusinessCatalog.visibleDestinations(permissions: permissions)
        self.visibleDestinations = destinations
        let workbenches = BusinessCatalog.visibleWorkbenches(permissions: permissions)
        self.visibleWorkbenches = workbenches
        self.selectedWorkbenchID = workbenches.first?.id
        self.commonDestinations = store.commonDestinations(from: destinations)
    }

    /// 当前选中工作台的分区（无标题平铺区 + 多入口分组卡）；无可见工作台时为空。
    var sections: [BusinessCatalogSection] {
        guard let selectedWorkbenchID else {
            return []
        }
        return BusinessCatalog.sections(for: selectedWorkbenchID, permissions: permissionSet)
    }

    /// 在当前账号可见业务入口中按关键字搜索（供业务搜索弹窗调用）。
    func search(_ query: String) -> [BusinessDestination] {
        BusinessCatalog.search(query, permissions: permissionSet)
    }

    /// 切换工作台 Tab；不在当前可见列表中的工作台会被忽略。
    func select(_ workbenchID: String) {
        guard visibleWorkbenches.contains(where: { $0.id == workbenchID }) else {
            return
        }
        selectedWorkbenchID = workbenchID
    }

    /// 打开一个业务入口：先计数再切换工作台并刷新常用区。
    func open(_ destination: BusinessDestination) {
        usageStore.recordOpen(destination.id)
        if visibleWorkbenches.contains(where: { $0.id == destination.workbenchID }) {
            selectedWorkbenchID = destination.workbenchID
        }
        commonDestinations = usageStore.commonDestinations(from: visibleDestinations)
    }
}
