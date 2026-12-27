import Testing
import UIKit

@testable import QianshuDMS

@Suite("业务目录")
@MainActor
struct BusinessCatalogTests {
    /// 六个工作台顺序、标题与 67 个首批入口与 Web 菜单裁剪结果一致（报表不含个人首页）。
    @Test
    func catalogMatchesWorkbenchOrderAndCounts() {
        #expect(BusinessCatalog.workbenches.map(\.title) == ["运营", "报表", "财务", "采运", "管理", "系统"])
        #expect(BusinessCatalog.workbenches.map(\.fullTitle) == [
            "千树运营工作台",
            "千树运营报表",
            "千树财务工作台",
            "千树采运工作台",
            "管理员工作台",
            "系统管理",
        ])

        let counts = Dictionary(grouping: BusinessCatalog.destinations, by: \.workbenchID)
            .mapValues(\.count)
        #expect(counts == [
            "operations": 18,
            "operations-report": 5,
            "finance": 15,
            "purchase-transport": 9,
            "admin": 14,
            "system": 6,
        ])
        #expect(BusinessCatalog.destinations.count == 67)
        #expect(Set(BusinessCatalog.destinations.map(\.id)).count == 67)
        #expect(!BusinessCatalog.destinations.contains { $0.id.rawValue == "qsOperationsReportPersonalHome" })
    }

    /// 每个入口必须有可渲染的 SF Symbol、非空权限来源与合法归属。
    @Test
    func everyDestinationHasResolvableSymbolAndPermissionSource() {
        for destination in BusinessCatalog.destinations {
            #expect(!destination.title.isEmpty)
            #expect(!destination.subtitle.isEmpty)
            #expect(destination.subtitle.count <= 5, "副标题需控制在 5 个字以内：\(destination.subtitle)")
            #expect(!destination.compactTitle.isEmpty)
            #expect(destination.compactTitle.count <= 5, "常用方块标题需控制在 5 个字以内：\(destination.compactTitle)")
            #expect(
                UIImage(systemName: destination.symbol) != nil,
                "SF Symbol 不存在：\(destination.symbol)（\(destination.title)）"
            )
            #expect(!BusinessCatalog.effectivePermissionCodes(for: destination).isEmpty)
            #expect(BusinessCatalog.workbench(withID: destination.workbenchID) != nil)
            if let groupID = destination.groupID {
                #expect(BusinessCatalog.group(withID: groupID)?.workbenchID == destination.workbenchID)
            }
        }
    }

    /// 三个业务角色看到的 Tab 与入口数量，以及全权限看到的完整 6 个 Tab。
    @Test
    func seededRolesSeeExpectedTabsAndDestinationCounts() {
        #expect(tabTitles(BusinessTestSupport.operationsPermissions) == ["运营", "报表"])
        #expect(BusinessCatalog.visibleDestinations(permissions: BusinessTestSupport.operationsPermissions).count == 23)

        #expect(tabTitles(BusinessTestSupport.financePermissions) == ["报表", "财务"])
        #expect(BusinessCatalog.visibleDestinations(permissions: BusinessTestSupport.financePermissions).count == 20)

        #expect(tabTitles(BusinessTestSupport.purchasingPermissions) == ["报表", "采运"])
        #expect(BusinessCatalog.visibleDestinations(permissions: BusinessTestSupport.purchasingPermissions).count == 14)

        #expect(tabTitles(BusinessTestSupport.allPermissions) == ["运营", "报表", "财务", "采运", "管理", "系统"])
        #expect(BusinessCatalog.visibleDestinations(permissions: BusinessTestSupport.allPermissions).count == 67)
    }

    /// 准入码与叶子权限必须同时满足；没有可见入口的工作台整体隐藏，不留空 Tab。
    @Test
    func emptyOrUnauthorizedWorkbenchIsHidden() {
        // 销售订单两个叶子同样要求 sales-orders:read；只持工作台准入码看不到该组。
        let workbenchOnlyOperations = BusinessCatalog.sections(for: "operations", permissions: ["workbench:operations"])
        #expect(workbenchOnlyOperations.isEmpty)
        let salesOrderReadOnly = BusinessCatalog.sections(
            for: "operations",
            permissions: ["workbench:operations", "sales-orders:read"]
        )
        #expect(salesOrderReadOnly.map(\.title) == ["销售订单", "仓储运输"])
        #expect(salesOrderReadOnly.first?.destinations.map(\.title) == ["待办订单", "全部订单"])
        #expect(BusinessCatalog.sections(for: "finance", permissions: ["workbench:finance"]).isEmpty)
        #expect(BusinessCatalog.sections(for: "purchase-transport", permissions: ["workbench:purchase-transport"]).isEmpty)
        #expect(BusinessCatalog.sections(for: "admin", permissions: ["workbench:admin"]).isEmpty)

        let reportSections = BusinessCatalog.sections(
            for: "operations-report",
            permissions: ["workbench:operations-report"]
        )
        #expect(reportSections.count == 1)
        #expect(reportSections.first?.destinations.count == 5)

        let systemSections = BusinessCatalog.sections(for: "system", permissions: ["audit:read"])
        #expect(Set(systemSections.flatMap(\.destinations).map(\.title)) == ["审计日志", "应用配置"])

        let productOnly = BusinessCatalog.sections(
            for: "operations",
            permissions: ["workbench:operations", "products:read"]
        )
        #expect(productOnly.map(\.title) == [nil])
        #expect(productOnly.first?.destinations.map(\.id.rawValue) == ["qsOperationsProducts"])

        let productAndSales = BusinessCatalog.sections(
            for: "operations",
            permissions: ["workbench:operations", "products:read", "sales-orders:read"]
        )
        #expect(productAndSales.map(\.title) == [nil, "销售订单", "仓储运输"])
        #expect(productAndSales.first { $0.title == "销售订单" }?.destinations.map(\.id.rawValue) == [
            "qsOperationsPendingSalesOrders",
            "qsOperationsSalesOrders",
        ])

        // 财务工作台准入码缺失时，即使持有采购付款权限也不能进入财务工作台。
        #expect(BusinessCatalog.sections(
            for: "finance",
            permissions: ["workbench:operations", "purchase-orders:payment"]
        ).isEmpty)
    }

    /// 分组一律保留分组标题（含单入口分组）；一级直接页面放入无标题宫格卡；
    /// 分区顺序与 Web 菜单保持一致（直接页面与分组按 Web 顶级顺序交错、连续直接页面合并）。
    @Test
    func sectionsKeepGroupTitlesAndFollowWebOrder() {
        let financeSections = BusinessCatalog.sections(
            for: "finance",
            permissions: BusinessTestSupport.financePermissions
        )
        #expect(financeSections.map(\.title) == ["实收实付", "发票管理", "账户管理", "海快对账", "海运对账"])
        #expect(financeSections.first?.destinations.count == 6)
        #expect(financeSections.first { $0.title == "发票管理" }?.destinations.map(\.title) == ["开票审批"])
        #expect(financeSections.first { $0.title == "海运对账" }?.destinations.map(\.title) == [
            "顺联航海运账单",
            "顺联航账单对账",
            "海运对账挂起单",
        ])

        let purchasingSections = BusinessCatalog.sections(
            for: "purchase-transport",
            permissions: BusinessTestSupport.purchasingPermissions
        )
        #expect(purchasingSections.map(\.title) == [nil, "顺联航渠道", "优集渠道", nil])
        #expect(purchasingSections[0].destinations.map(\.title) == ["看机预约", "采购审核", "货件管理"])
        #expect(purchasingSections[1].destinations.map(\.title) == ["顺联航海运", "顺联航海快"])
        #expect(purchasingSections[2].destinations.map(\.title) == ["优集海快"])
        #expect(purchasingSections[3].destinations.map(\.title) == ["寄仓管理", "静态节点", "猎豹广告户管理"])

        let operationsSections = BusinessCatalog.sections(
            for: "operations",
            permissions: BusinessTestSupport.operationsPermissions
        )
        #expect(operationsSections.map(\.title) == [
            nil,
            "销售订单",
            "采购订单",
            "仓储运输",
            "发票管理",
            "个人财务",
            "网络与广告",
        ])
        #expect(operationsSections.first?.destinations.map(\.title) == ["产品库", "看机预约"])

        let adminSections = BusinessCatalog.sections(
            for: "admin",
            permissions: BusinessTestSupport.allPermissions
        )
        #expect(adminSections.map(\.title) == ["基础数据", "产品管理", "用户与角色", nil])
        #expect(adminSections.last?.destinations.map(\.title) == ["收款资料配置", "业绩目标配置", "通知公告", "社群帖子"])

        let systemSections = BusinessCatalog.sections(
            for: "system",
            permissions: BusinessTestSupport.allPermissions
        )
        #expect(systemSections.map(\.title) == [nil, "通知中心"])
        #expect(systemSections.first?.destinations.map(\.title) == ["审计日志", "系统状态", "应用配置"])
        #expect(systemSections.last?.destinations.map(\.title) == ["企业微信", "事件配置", "通知记录"])

        let reportSections = BusinessCatalog.sections(
            for: "operations-report",
            permissions: ["workbench:operations-report"]
        )
        #expect(reportSections.count == 1)
        #expect(reportSections.first?.title == nil)
        #expect(reportSections.first?.destinations.map(\.title) == [
            "销售报表",
            "采购报表",
            "货件仓运报表",
            "订单利润报表",
            "日常运营报表",
        ])
    }

    /// 权限过滤后只剩一个入口的分组仍保留分组标题，顺序不发生折叠错位。
    @Test
    func groupFilteredToOneEntryKeepsTitle() {
        let sections = BusinessCatalog.sections(
            for: "operations",
            permissions: ["workbench:operations", "sales-orders:read"]
        )
        #expect(sections.map(\.title) == ["销售订单", "仓储运输"])
        #expect(sections.first { $0.title == "销售订单" }?.destinations.map(\.title) == ["待办订单", "全部订单"])
        #expect(sections.first { $0.title == "仓储运输" }?.destinations.map(\.title) == ["海运柜次"])
    }

    /// 搜索仅匹配当前可见入口，支持标题、副标题、工作台与分组名称；空关键字返回空。
    @Test
    func searchMatchesVisibleDestinationsByTitleSubtitleAndContext() {
        let operationsMatches = BusinessCatalog.search(
            "看机",
            permissions: BusinessTestSupport.operationsPermissions
        )
        #expect(operationsMatches.map(\.id.rawValue) == ["qsOperationsMachineViewings"])

        let allMatches = BusinessCatalog.search("看机", permissions: BusinessTestSupport.allPermissions)
        #expect(allMatches.map(\.id.rawValue) == [
            "qsOperationsMachineViewings",
            "qsPurchaseTransportMachineViewings",
        ])

        let subtitleMatches = BusinessCatalog.search(
            "账单核对",
            permissions: BusinessTestSupport.allPermissions
        )
        #expect(subtitleMatches.map(\.title) == ["顺联航海快对账", "优集海快对账"])

        let groupMatches = BusinessCatalog.search(
            "销售订单",
            permissions: BusinessTestSupport.operationsPermissions
        )
        #expect(groupMatches.map(\.title) == ["待办订单", "全部订单"])

        let financeMatches = BusinessCatalog.search(
            "财务",
            permissions: BusinessTestSupport.financePermissions
        )
        #expect(financeMatches.count == 15)

        #expect(BusinessCatalog.search("   ", permissions: BusinessTestSupport.allPermissions).isEmpty)
        #expect(BusinessCatalog.search("不存在", permissions: BusinessTestSupport.allPermissions).isEmpty)
    }

    private func tabTitles(_ permissions: Set<String>) -> [String] {
        BusinessCatalog.visibleWorkbenches(permissions: permissions).map(\.title)
    }
}
