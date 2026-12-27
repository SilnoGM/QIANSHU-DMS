import Foundation
import Testing

@testable import QianshuDMS

@Suite("常用业务与计数")
@MainActor
struct BusinessUsageTests {
    /// 无历史记录时按目录默认权重补满 8 个常用入口。
    @Test
    func defaultFillUsesCatalogWeights() {
        let defaults = makeDefaults()
        defer { clear(defaults) }
        let store = BusinessUsageStore(userID: "user-1", defaults: defaults)
        let visible = BusinessCatalog.visibleDestinations(permissions: BusinessTestSupport.operationsPermissions)

        let common = store.commonDestinations(from: visible)
        #expect(BusinessCatalog.commonLimit == 8)
        #expect(common.map(\.title) == [
            "待办订单",
            "待办采购",
            "看机预约",
            "产品库",
            "海运柜次",
            "到仓货件",
            "开票记录",
            "提款申请",
        ])

        let reportVisible = BusinessCatalog.visibleDestinations(permissions: ["workbench:operations-report"])
        #expect(store.commonDestinations(from: reportVisible).count == 5)
    }

    /// 打开次数优先，次数相同按最近打开时间，再按目录展示顺序。
    @Test
    func orderingUsesCountThenRecencyThenCatalogOrder() {
        let defaults = makeDefaults()
        defer { clear(defaults) }
        var now = Date(timeIntervalSince1970: 1_800_000_000)
        let store = BusinessUsageStore(userID: "user-1", defaults: defaults, now: { now })
        let visible = BusinessCatalog.visibleDestinations(permissions: BusinessTestSupport.allPermissions)

        let lowWeight = destination("qsOperationsNetworkAdsAdvertisingRecharges", in: visible)
        let highWeight = destination("qsOperationsPendingSalesOrders", in: visible)
        let invoiceRecord = destination("qsOperationsInvoicesRecords", in: visible)
        let productLibrary = destination("qsOperationsProducts", in: visible)

        // 最近打开的同次数入口排在前面。
        store.recordOpen(lowWeight.id)
        now = now.addingTimeInterval(60)
        store.recordOpen(highWeight.id)
        #expect(store.commonDestinations(from: visible).prefix(2).map(\.id) == [highWeight.id, lowWeight.id])

        // 打开次数更高者优先于最近时间。
        now = now.addingTimeInterval(60)
        store.recordOpen(lowWeight.id)
        #expect(store.commonDestinations(from: visible).first?.id == lowWeight.id)
        #expect(store.records[lowWeight.id]?.count == 2)

        // 次数与最近时间都相同时，按目录展示顺序（产品库在开票记录之前）。
        let sameTime = now.addingTimeInterval(120)
        now = sameTime
        store.recordOpen(invoiceRecord.id)
        store.recordOpen(productLibrary.id)
        let top = store.commonDestinations(from: visible).prefix(3).map(\.id)
        #expect(top == [lowWeight.id, productLibrary.id, invoiceRecord.id])
    }

    /// 最多返回 8 个；已下架/无权限入口即使有历史记录也不进入常用。
    @Test
    func limitAndVisibilityFilterApply() {
        let defaults = makeDefaults()
        defer { clear(defaults) }
        var now = Date(timeIntervalSince1970: 1_800_000_000)
        let store = BusinessUsageStore(userID: "user-1", defaults: defaults, now: { now })
        let all = BusinessCatalog.visibleDestinations(permissions: BusinessTestSupport.allPermissions)
        let financeOnly = destination("qsFinanceRealtimeSalesReceipts", in: all)

        // 记录 9 个入口，常用只保留前 8 个。
        var openedIDs: [BusinessDestinationID] = []
        for destination in all.suffix(9) {
            store.recordOpen(destination.id)
            openedIDs.append(destination.id)
            now = now.addingTimeInterval(1)
        }
        let limited = store.commonDestinations(from: all)
        #expect(limited.count == 8)
        #expect(Set(limited.map(\.id)).isSubset(of: Set(openedIDs)))

        // 运营视角看不到财务入口：历史记录保留，但常用列表不出现该入口。
        let operationsVisible = BusinessCatalog.visibleDestinations(permissions: BusinessTestSupport.operationsPermissions)
        store.recordOpen(financeOnly.id)
        let visibleCommon = store.commonDestinations(from: operationsVisible)
        #expect(!visibleCommon.contains { $0.id == financeOnly.id })
        #expect(visibleCommon.count == 8)
    }

    /// 计数按用户隔离并持久化：同一用户重载保留，另一用户不受影响。
    @Test
    func persistenceIsIsolatedByUser() {
        let suiteName = "BusinessUsageTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let visible = BusinessCatalog.visibleDestinations(permissions: BusinessTestSupport.operationsPermissions)
        let target = destination("qsOperationsNetworkAdsAdvertisingRecharges", in: visible)

        let first = BusinessUsageStore(userID: "user-a", defaults: defaults)
        first.recordOpen(target.id)
        first.recordOpen(target.id)

        let reloaded = BusinessUsageStore(userID: "user-a", defaults: defaults)
        #expect(reloaded.records[target.id]?.count == 2)

        let other = BusinessUsageStore(userID: "user-b", defaults: defaults)
        #expect(other.records.isEmpty)
        #expect(!other.commonDestinations(from: visible).contains { $0.id == target.id })
    }

    private func destination(
        _ id: String,
        in visible: [BusinessDestination]
    ) -> BusinessDestination {
        guard let destination = visible.first(where: { $0.id.rawValue == id }) else {
            Issue.record("测试夹具缺少入口：\(id)")
            return visible[0]
        }
        return destination
    }

    private func makeDefaults() -> UserDefaults {
        let suiteName = "BusinessUsageTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }

    private func clear(_ defaults: UserDefaults) {
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("business.usage.v1.") {
            defaults.removeObject(forKey: key)
        }
    }
}
