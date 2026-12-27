import Auth
import Foundation
import Testing

@testable import QianshuDMS

@Suite("业务 Tab 模型")
@MainActor
struct BusinessTabModelTests {
    /// 首次进入默认选中第一个可见工作台；财务角色依次看到报表、财务两个 Tab。
    @Test
    func defaultSelectionUsesFirstVisibleWorkbench() {
        let context = BusinessTestSupport.context(permissions: BusinessTestSupport.financePermissions)
        let (model, defaults) = makeModel(context: context)
        defer { cleanup(defaults) }

        #expect(model.visibleWorkbenches.map(\.title) == ["报表", "财务"])
        #expect(model.selectedWorkbenchID == "operations-report")
        #expect(model.commonDestinations.count == 4)
        #expect(model.sections.map(\.title) == [nil])
    }

    /// 从常用或宫格进入入口时：记录次数、切到入口所属工作台、常用区同步刷新。
    @Test
    func openingDestinationRecordsUsageAndSwitchesWorkbench() {
        let context = BusinessTestSupport.context(permissions: BusinessTestSupport.financePermissions)
        let (model, defaults) = makeModel(context: context)
        defer { cleanup(defaults) }

        guard let target = BusinessCatalog.destination(withID: BusinessDestinationID("qsFinanceRealtimeSalesReceipts")) else {
            Issue.record("目录缺少销售收款入口")
            return
        }
        model.open(target)

        #expect(model.selectedWorkbenchID == "finance")
        #expect(model.commonDestinations.first?.id == target.id)
        #expect(model.sections.map(\.title) == ["实收实付", "发票管理", "账户管理", "海快对账", "海运对账"])
        #expect(model.sections.first { $0.title == "发票管理" }?.destinations.map(\.title) == ["开票审批"])

        // 不可见工作台不能被选中。
        model.select("admin")
        #expect(model.selectedWorkbenchID == "finance")
        model.select("operations-report")
        #expect(model.selectedWorkbenchID == "operations-report")
    }

    /// 没有任何工作台准入权限的账号得到空目录，而不是崩溃或显示空白 Tab。
    @Test
    func accountWithoutWorkbenchPermissionsGetsEmptyCatalog() {
        let context = BusinessTestSupport.context(permissions: ["sales-orders:read"])
        let (model, defaults) = makeModel(context: context)
        defer { cleanup(defaults) }

        #expect(model.visibleWorkbenches.isEmpty)
        #expect(model.selectedWorkbenchID == nil)
        #expect(model.sections.isEmpty)
        #expect(model.commonDestinations.isEmpty)
    }

    private func makeModel(
        context: AuthContext
    ) -> (BusinessTabModel, UserDefaults) {
        let suiteName = "BusinessTabModelTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        let store = BusinessUsageStore(userID: context.user.id, defaults: defaults)
        return (BusinessTabModel(context: context, usageStore: store), defaults)
    }

    private func cleanup(_ defaults: UserDefaults) {
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("business.usage.v1.") {
            defaults.removeObject(forKey: key)
        }
    }
}
