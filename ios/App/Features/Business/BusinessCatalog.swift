import Foundation

/// 业务入口稳定标识，与 Web 路由 name 对齐，用于导航栈值与后续深链映射。
struct BusinessDestinationID: Hashable, Codable, Sendable, CustomStringConvertible {
    let rawValue: String

    init(_ rawValue: String) {
        self.rawValue = rawValue
    }

    var description: String {
        rawValue
    }
}

/// 工作台定义：对应 Web 顶部导航中的一级工作台。
///
/// `title` 用于业务页横向 Tabs 短名（运营/报表/财务/采运/管理/系统），
/// `fullTitle` 用于空页面路径与无障碍说明；`permission` 是 Web 的工作台准入码。
struct BusinessWorkbench: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let fullTitle: String
    let permission: String
    let order: Int
}

/// 工作台内的二级分组定义；仅用于多入口分组的展示与面包屑语义。
struct BusinessGroup: Identifiable, Hashable, Sendable {
    let id: String
    let workbenchID: String
    let title: String
    let order: Int
}

/// 业务入口定义。
///
/// `id` 取 Web 路由 name，保证与 Web 目录可对照；`subtitle` 是入口卡片的说明副标题
/// （当前为静态业务说明，不含假数据，后续可替换为真实统计）；`permissionCodes` 为
/// any-of 权限，为空时继承所属工作台的准入码（对应 Web 中无叶子 auth、依赖工作台准入的
/// 子页面）；`defaultWeight` 仅用于无历史记录时补满常用区，不参与日常排序。
struct BusinessDestination: Identifiable, Hashable, Sendable {
    let id: BusinessDestinationID
    let title: String
    /// 常用方形区块使用的短标题（≤5 个汉字，保证 80pt 方块内单行）；为空时使用 `title`。
    let shortTitle: String?
    let subtitle: String
    let symbol: String
    let workbenchID: String
    let groupID: String?
    let permissionCodes: [String]
    let order: Int
    let defaultWeight: Int

    /// 常用方形区块展示标题：优先短标题，避免 6–7 字标题在 80pt 方块内换行撑高。
    var compactTitle: String {
        shortTitle ?? title
    }
}

/// 工作台内容分区：`title == nil` 表示无标题平铺宫格区，用于一级直接页面
/// （如产品库、看机预约）；每个分组（包含仅一个入口的分组）都保留分组标题。
struct BusinessCatalogSection: Identifiable, Hashable, Sendable {
    let id: String
    let title: String?
    let destinations: [BusinessDestination]
}

/// 工作台顶层展示节点：一级直接页面或分组；用于按 Web 菜单顺序组装分区。
private enum BusinessTopLevelNode {
    case direct(BusinessDestination)
    case group(BusinessGroup, destinations: [BusinessDestination])
}

/// 业务目录只读数据源与权限过滤规则。
///
/// 目录按移动场景从 Web 六个工作台裁剪而来（不含隐藏详情/导入/编辑路由，报表不含已由
/// iOS 首页承担的个人首页）。新增 Web 业务入口时需同步本文件，并更新单元测试中的数量与
/// 角色权限快照；客户端不读取 Web 源码，也不依赖服务端下发菜单。
enum BusinessCatalog {
    /// 常用业务展示上限：一行横向滚动的 8 个方形小区块。
    static let commonLimit = 8

    /// 工作台顺序与 Web 顶部导航一致；报表紧随运营之后。
    static let workbenches: [BusinessWorkbench] = [
        BusinessWorkbench(
            id: "operations",
            title: "运营",
            fullTitle: "千树运营工作台",
            permission: "workbench:operations",
            order: 10
        ),
        BusinessWorkbench(
            id: "operations-report",
            title: "报表",
            fullTitle: "千树运营报表",
            permission: "workbench:operations-report",
            order: 20
        ),
        BusinessWorkbench(
            id: "finance",
            title: "财务",
            fullTitle: "千树财务工作台",
            permission: "workbench:finance",
            order: 30
        ),
        BusinessWorkbench(
            id: "purchase-transport",
            title: "采运",
            fullTitle: "千树采运工作台",
            permission: "workbench:purchase-transport",
            order: 40
        ),
        BusinessWorkbench(
            id: "admin",
            title: "管理",
            fullTitle: "管理员工作台",
            permission: "workbench:admin",
            order: 50
        ),
        BusinessWorkbench(
            id: "system",
            title: "系统",
            fullTitle: "系统管理",
            permission: "audit:read",
            order: 60
        ),
    ]

    /// 二级分组定义；单入口分组不在 UI 显示为分组卡，而是折叠进平铺区。
    static let groups: [BusinessGroup] = [
        BusinessGroup(id: "operations.salesOrders", workbenchID: "operations", title: "销售订单", order: 30),
        BusinessGroup(id: "operations.purchaseOrders", workbenchID: "operations", title: "采购订单", order: 40),
        BusinessGroup(id: "operations.warehouseTransport", workbenchID: "operations", title: "仓储运输", order: 50),
        BusinessGroup(id: "operations.invoices", workbenchID: "operations", title: "发票管理", order: 60),
        BusinessGroup(id: "operations.personalFinance", workbenchID: "operations", title: "个人财务", order: 70),
        BusinessGroup(id: "operations.networkAds", workbenchID: "operations", title: "网络与广告", order: 80),

        BusinessGroup(id: "finance.realtimePayments", workbenchID: "finance", title: "实收实付", order: 10),
        BusinessGroup(id: "finance.invoices", workbenchID: "finance", title: "发票管理", order: 20),
        BusinessGroup(id: "finance.fundAccounts", workbenchID: "finance", title: "账户管理", order: 30),
        BusinessGroup(id: "finance.seaExpress", workbenchID: "finance", title: "海快对账", order: 40),
        BusinessGroup(id: "finance.billReconciliation", workbenchID: "finance", title: "海运对账", order: 50),

        BusinessGroup(id: "purchaseTransport.slhChannel", workbenchID: "purchase-transport", title: "顺联航渠道", order: 40),
        BusinessGroup(id: "purchaseTransport.yujiChannel", workbenchID: "purchase-transport", title: "优集渠道", order: 60),

        BusinessGroup(id: "admin.basicData", workbenchID: "admin", title: "基础数据", order: 10),
        BusinessGroup(id: "admin.products", workbenchID: "admin", title: "产品管理", order: 20),
        BusinessGroup(id: "admin.userRoles", workbenchID: "admin", title: "用户与角色", order: 30),

        BusinessGroup(id: "system.notifications", workbenchID: "system", title: "通知中心", order: 40),
    ]

    /// 首批全量目录：每个入口当前都进入统一空页面，后续按域替换为真实业务页。
    static let destinations: [BusinessDestination] = [
        // MARK: 运营工作台

        destination(
            "qsOperationsProducts", title: "产品库", subtitle: "产品目录", symbol: "shippingbox",
            workbench: "operations", group: nil, permissions: ["products:read"],
            order: 10, weight: 85
        ),
        destination(
            "qsOperationsMachineViewings", title: "看机预约", subtitle: "预约记录", symbol: "calendar",
            workbench: "operations", group: nil, permissions: ["machine-viewings:read"],
            order: 20, weight: 90
        ),
        destination(
            "qsOperationsPendingSalesOrders", title: "待办订单", subtitle: "待跟进订单", symbol: "list.bullet.clipboard",
            workbench: "operations", group: "operations.salesOrders", permissions: ["sales-orders:read"],
            order: 31, weight: 100
        ),
        destination(
            "qsOperationsSalesOrders", title: "全部订单", subtitle: "全部销售单", symbol: "doc.text",
            workbench: "operations", group: "operations.salesOrders", permissions: ["sales-orders:read"],
            order: 32, weight: 55
        ),
        destination(
            "qsOperationsPendingPurchaseOrders", title: "待办采购", subtitle: "待跟进采购", symbol: "cart",
            workbench: "operations", group: "operations.purchaseOrders", permissions: ["purchase-orders:read"],
            order: 41, weight: 95
        ),
        destination(
            "qsOperationsPurchaseOrders", title: "全部采购", subtitle: "全部采购单", symbol: "bag",
            workbench: "operations", group: "operations.purchaseOrders", permissions: ["purchase-orders:read"],
            order: 42, weight: 50
        ),
        destination(
            "qsOperationsWarehouseArrivals", title: "到仓货件", subtitle: "到仓进度", symbol: "tray.and.arrow.down",
            workbench: "operations", group: "operations.warehouseTransport", permissions: ["purchase-orders:read"],
            order: 51, weight: 70
        ),
        destination(
            "qsOperationsWarehousePackagingPayments", title: "木架付款", subtitle: "木架费用", symbol: "dollarsign.circle",
            workbench: "operations", group: "operations.warehouseTransport", permissions: ["packaging-costs:read"],
            order: 52, weight: 30
        ),
        destination(
            "qsOperationsOceanContainers", title: "海运柜次", subtitle: "柜次明细", symbol: "shippingbox.fill",
            workbench: "operations", group: "operations.warehouseTransport", permissions: ["sales-orders:read"],
            order: 53, weight: 80
        ),
        destination(
            "qsOperationsGoodsStorage", title: "货物寄仓", subtitle: "寄仓货物", symbol: "archivebox",
            workbench: "operations", group: "operations.warehouseTransport", permissions: ["shipment-storage:read"],
            order: 54, weight: 45
        ),
        destination(
            "qsOperationsInvoicesCreate", title: "开票申请", subtitle: "发起开票", symbol: "doc.badge.plus",
            workbench: "operations", group: "operations.invoices", permissions: ["invoice-requests:create"],
            order: 61, weight: 40
        ),
        destination(
            "qsOperationsInvoicesRecords", title: "开票记录", subtitle: "申请记录", symbol: "doc.text",
            workbench: "operations", group: "operations.invoices", permissions: ["invoice-requests:read"],
            order: 62, weight: 65
        ),
        destination(
            "qsOperationsPersonalFinanceFundAccounts", title: "资金账户", subtitle: "个人账户", symbol: "creditcard",
            workbench: "operations", group: "operations.personalFinance", permissions: ["fund-accounts:read-self"],
            order: 71, weight: 35
        ),
        destination(
            "qsOperationsPersonalFinanceWithdrawals", title: "提款申请", subtitle: "提交提款", symbol: "arrow.down.circle",
            workbench: "operations", group: "operations.personalFinance", permissions: ["fund-withdrawals:create"],
            order: 72, weight: 60
        ),
        destination(
            "qsOperationsNetworkAdsStaticNodes", title: "静态代理", subtitle: "代理节点", symbol: "network",
            workbench: "operations", group: "operations.networkAds", permissions: ["proxy-nodes:read"],
            order: 81, weight: 20
        ),
        destination(
            "qsOperationsNetworkAdsProxyNodeRenewals", title: "静态续费", subtitle: "节点续费", symbol: "arrow.clockwise",
            workbench: "operations", group: "operations.networkAds", permissions: ["proxy-node-renewals:read-self"],
            order: 82, weight: 15
        ),
        destination(
            "qsOperationsNetworkAdsLeopardAdAccounts", title: "猎豹广告户", subtitle: "广告账户", symbol: "megaphone",
            workbench: "operations", group: "operations.networkAds", permissions: ["ad-accounts:read"],
            order: 83, weight: 10
        ),
        destination(
            "qsOperationsNetworkAdsAdvertisingRecharges", title: "广告户充值", subtitle: "广告充值", symbol: "plus.circle",
            workbench: "operations", group: "operations.networkAds", permissions: ["advertising-recharges:read-self"],
            order: 84, weight: 0
        ),

        // MARK: 千树运营报表（个人首页由 iOS 首页 Tab 承担，不作为业务入口）

        destination(
            "qsOperationsReportSalesReport", title: "销售报表", subtitle: "业绩分析", symbol: "chart.bar",
            workbench: "operations-report", group: nil, permissions: [],
            order: 10, weight: 50
        ),
        destination(
            "qsOperationsReportPurchaseReport", title: "采购报表", subtitle: "采购统计", symbol: "cart",
            workbench: "operations-report", group: nil, permissions: [],
            order: 20, weight: 45
        ),
        destination(
            "qsOperationsReportShipmentReport", title: "货件仓运报表", subtitle: "仓运时效", symbol: "truck.box",
            workbench: "operations-report", group: nil, permissions: [],
            order: 30, weight: 40, shortTitle: "仓运报表"
        ),
        destination(
            "qsOperationsReportOrderProfitReport", title: "订单利润报表", subtitle: "利润分析", symbol: "chart.line.uptrend.xyaxis",
            workbench: "operations-report", group: nil, permissions: [],
            order: 40, weight: 35, shortTitle: "利润报表"
        ),
        destination(
            "qsOperationsReportDailyOperationsReport", title: "日常运营报表", subtitle: "运营汇总", symbol: "calendar",
            workbench: "operations-report", group: nil, permissions: [],
            order: 50, weight: 30, shortTitle: "运营报表"
        ),

        // MARK: 千树财务工作台

        destination(
            "qsFinanceRealtimeSalesReceipts", title: "销售收款", subtitle: "收款审核", symbol: "dollarsign.circle",
            workbench: "finance", group: "finance.realtimePayments", permissions: ["sales-receipts:read"],
            order: 11, weight: 100
        ),
        destination(
            "qsFinanceRealtimePurchasePayments", title: "采购付款", subtitle: "付款处理", symbol: "cart",
            workbench: "finance", group: "finance.realtimePayments", permissions: ["purchase-orders:payment"],
            order: 12, weight: 95
        ),
        destination(
            "qsFinanceRealtimePackagingPayments", title: "打木架付款", subtitle: "木架费用", symbol: "shippingbox",
            workbench: "finance", group: "finance.realtimePayments", permissions: ["packaging-costs:read"],
            order: 13, weight: 80
        ),
        destination(
            "qsFinanceRealtimeAdvertisingRecharges", title: "广告充值", subtitle: "充值付款", symbol: "megaphone",
            workbench: "finance", group: "finance.realtimePayments", permissions: ["advertising-recharges:read"],
            order: 14, weight: 75
        ),
        destination(
            "qsFinanceRealtimeProxyNodeRenewals", title: "静态续费", subtitle: "续费付款", symbol: "arrow.clockwise",
            workbench: "finance", group: "finance.realtimePayments", permissions: ["proxy-node-renewals:read"],
            order: 15, weight: 70
        ),
        destination(
            "qsFinanceRealtimeOperatingMiscExpenses", title: "运营杂费", subtitle: "杂费入账", symbol: "receipt",
            workbench: "finance", group: "finance.realtimePayments", permissions: ["operating-misc-expenses:read"],
            order: 16, weight: 85
        ),
        destination(
            "qsFinanceInvoicesApproval", title: "开票审批", subtitle: "申请审批", symbol: "checkmark.seal",
            workbench: "finance", group: "finance.invoices", permissions: ["invoice-requests:review"],
            order: 21, weight: 90
        ),
        destination(
            "qsFinanceFundAccountList", title: "资金账户列表", subtitle: "全部账户", symbol: "creditcard",
            workbench: "finance", group: "finance.fundAccounts", permissions: ["fund-accounts:read"],
            order: 31, weight: 55, shortTitle: "账户列表"
        ),
        destination(
            "qsFinanceFundAccountTransactions", title: "资金账户流水", subtitle: "资金流水", symbol: "list.bullet.rectangle",
            workbench: "finance", group: "finance.fundAccounts", permissions: ["fund-accounts:read"],
            order: 32, weight: 65, shortTitle: "账户流水"
        ),
        destination(
            "qsFinanceFundWithdrawalApprovals", title: "账户提款审批", subtitle: "提款审批", symbol: "arrow.down.circle",
            workbench: "finance", group: "finance.fundAccounts", permissions: ["fund-withdrawals:review"],
            order: 33, weight: 60, shortTitle: "提款审批"
        ),
        destination(
            "qsFinanceSeaExpressSlh", title: "顺联航海快对账", subtitle: "账单核对", symbol: "doc.text.magnifyingglass",
            workbench: "finance", group: "finance.seaExpress", permissions: ["sea-express:reconcile"],
            order: 41, weight: 30, shortTitle: "顺海快对账"
        ),
        destination(
            "qsFinanceSeaExpressYouji", title: "优集海快对账", subtitle: "账单核对", symbol: "doc.text.magnifyingglass",
            workbench: "finance", group: "finance.seaExpress", permissions: ["sea-express:reconcile"],
            order: 42, weight: 25, shortTitle: "优海快对账"
        ),
        destination(
            "qsFinanceBillReconciliationSlhBillManagement", title: "顺联航海运账单", subtitle: "账单管理", symbol: "doc.text",
            workbench: "finance", group: "finance.billReconciliation", permissions: ["slh-bills:read"],
            order: 51, weight: 35, shortTitle: "顺海运账单"
        ),
        destination(
            "qsFinanceBillReconciliationSlhBillReconciliation", title: "顺联航账单对账", subtitle: "对账处理", symbol: "checklist",
            workbench: "finance", group: "finance.billReconciliation", permissions: ["slh-bills:reconcile"],
            order: 52, weight: 40, shortTitle: "顺账单对账"
        ),
        destination(
            "qsFinanceBillReconciliationSlhReconciliationIssues", title: "海运对账挂起单", subtitle: "挂起处理", symbol: "exclamationmark.triangle",
            workbench: "finance", group: "finance.billReconciliation", permissions: ["slh-bills:reconcile"],
            order: 53, weight: 20, shortTitle: "顺对账挂起"
        ),

        // MARK: 千树采运工作台

        destination(
            "qsPurchaseTransportMachineViewings", title: "看机预约", subtitle: "预约记录", symbol: "calendar",
            workbench: "purchase-transport", group: nil, permissions: ["machine-viewings:read"],
            order: 10, weight: 100
        ),
        destination(
            "qsPurchaseTransportReviews", title: "采购审核", subtitle: "待审核采购", symbol: "checkmark.circle",
            workbench: "purchase-transport", group: nil, permissions: ["purchase-orders:review"],
            order: 20, weight: 95
        ),
        destination(
            "qsPurchaseTransportShipments", title: "货件管理", subtitle: "工厂发货", symbol: "truck.box",
            workbench: "purchase-transport", group: nil, permissions: ["purchase-orders:read"],
            order: 30, weight: 90
        ),
        destination(
            "qsPurchaseTransportContainers", title: "顺联航海运", subtitle: "柜次管理", symbol: "shippingbox",
            workbench: "purchase-transport", group: "purchaseTransport.slhChannel", permissions: ["container-batches:read"],
            order: 41, weight: 85
        ),
        destination(
            "qsPurchaseTransportSlhSeaExpress", title: "顺联航海快", subtitle: "海快运单", symbol: "shippingbox.fill",
            workbench: "purchase-transport", group: "purchaseTransport.slhChannel", permissions: ["sea-express:read"],
            order: 42, weight: 80
        ),
        destination(
            "qsPurchaseTransportYujiSeaExpress", title: "优集海快", subtitle: "优集运单", symbol: "paperplane",
            workbench: "purchase-transport", group: "purchaseTransport.yujiChannel", permissions: ["sea-express:read"],
            order: 61, weight: 75
        ),
        destination(
            "qsPurchaseTransportStorage", title: "寄仓管理", subtitle: "寄仓货物", symbol: "archivebox",
            workbench: "purchase-transport", group: nil, permissions: ["shipment-storage:read"],
            order: 70, weight: 70
        ),
        destination(
            "qsPurchaseTransportProxyNodes", title: "静态节点", subtitle: "节点管理", symbol: "network",
            workbench: "purchase-transport", group: nil, permissions: ["proxy-nodes:manage"],
            order: 80, weight: 65
        ),
        destination(
            "qsPurchaseTransportLeopardAdAccounts", title: "猎豹广告户管理", subtitle: "广告账户", symbol: "megaphone",
            workbench: "purchase-transport", group: nil, permissions: ["ad-accounts:manage"],
            order: 90, weight: 60, shortTitle: "广告户管理"
        ),

        // MARK: 管理员工作台

        destination(
            "systemBasicDataRegions", title: "地区管理", subtitle: "地区维护", symbol: "map",
            workbench: "admin", group: "admin.basicData", permissions: ["regions:read"],
            order: 11, weight: 85
        ),
        destination(
            "systemBasicDataCurrencies", title: "货币汇率", subtitle: "汇率维护", symbol: "dollarsign.circle",
            workbench: "admin", group: "admin.basicData", permissions: ["currencies:read", "exchange-rates:read"],
            order: 12, weight: 75
        ),
        destination(
            "systemBasicDataNumbering", title: "编号管理", subtitle: "编号规则", symbol: "list.number",
            workbench: "admin", group: "admin.basicData", permissions: ["numbering-rules:read"],
            order: 13, weight: 50
        ),
        destination(
            "systemBasicDataDictionaries", title: "字典管理", subtitle: "字典维护", symbol: "book",
            workbench: "admin", group: "admin.basicData", permissions: ["dictionaries:read"],
            order: 14, weight: 80
        ),
        destination(
            "adminProductCreate", title: "新增产品", subtitle: "创建产品", symbol: "plus.square",
            workbench: "admin", group: "admin.products", permissions: ["products:create"],
            order: 21, weight: 50
        ),
        destination(
            "adminProductList", title: "产品列表", subtitle: "全部产品", symbol: "square.grid.2x2",
            workbench: "admin", group: "admin.products", permissions: ["products:read"],
            order: 22, weight: 95
        ),
        destination(
            "adminProductCategories", title: "产品分类", subtitle: "分类维护", symbol: "folder",
            workbench: "admin", group: "admin.products", permissions: ["product-categories:read"],
            order: 23, weight: 55
        ),
        destination(
            "systemUsers", title: "用户管理", subtitle: "账号管理", symbol: "person.2",
            workbench: "admin", group: "admin.userRoles", permissions: ["users:read"],
            order: 31, weight: 100
        ),
        destination(
            "systemRoles", title: "角色管理", subtitle: "权限配置", symbol: "key",
            workbench: "admin", group: "admin.userRoles", permissions: ["roles:read"],
            order: 32, weight: 90
        ),
        destination(
            "systemPermissions", title: "权限目录", subtitle: "权限查询", symbol: "lock.shield",
            workbench: "admin", group: "admin.userRoles", permissions: ["roles:read"],
            order: 33, weight: 60
        ),
        destination(
            "adminSupplierPaymentProfiles", title: "收款资料配置", subtitle: "收款资料", symbol: "creditcard",
            workbench: "admin", group: nil, permissions: ["supplier-payment-profiles:read"],
            order: 40, weight: 40, shortTitle: "收款资料"
        ),
        destination(
            "adminSalesPerformanceTargets", title: "业绩目标配置", subtitle: "目标设置", symbol: "target",
            workbench: "admin", group: nil, permissions: ["sales-performance:manage"],
            order: 50, weight: 45, shortTitle: "业绩目标"
        ),
        destination(
            "adminAnnouncements", title: "通知公告", subtitle: "公告维护", symbol: "megaphone",
            workbench: "admin", group: nil, permissions: ["announcements:manage"],
            order: 60, weight: 70
        ),
        destination(
            "adminCommunityPosts", title: "社群帖子", subtitle: "内容管理", symbol: "bubble.left.and.bubble.right",
            workbench: "admin", group: nil, permissions: ["community:manage"],
            order: 70, weight: 35
        ),

        // MARK: 系统管理

        destination(
            "systemAudit", title: "审计日志", subtitle: "审计记录", symbol: "list.bullet.rectangle",
            workbench: "system", group: nil, permissions: ["audit:read"],
            order: 10, weight: 100
        ),
        destination(
            "systemStatus", title: "系统状态", subtitle: "运行状态", symbol: "desktopcomputer",
            workbench: "system", group: nil, permissions: ["system-status:read"],
            order: 20, weight: 95
        ),
        destination(
            "systemApplicationSettings", title: "应用配置", subtitle: "运行配置", symbol: "gearshape",
            workbench: "system", group: nil, permissions: [],
            order: 30, weight: 75
        ),
        destination(
            "systemNotificationWecom", title: "企业微信", subtitle: "企微配置", symbol: "message",
            workbench: "system", group: "system.notifications", permissions: ["wecom-channel:read", "wecom-app:read"],
            order: 41, weight: 80
        ),
        destination(
            "systemNotificationEvents", title: "事件配置", subtitle: "通知事件", symbol: "slider.horizontal.3",
            workbench: "system", group: "system.notifications", permissions: ["notification-policy:read"],
            order: 42, weight: 85
        ),
        destination(
            "systemNotificationRecords", title: "通知记录", subtitle: "发送记录", symbol: "bell",
            workbench: "system", group: "system.notifications", permissions: ["notification-record:read"],
            order: 43, weight: 90
        ),
    ]

    static func workbench(withID id: String) -> BusinessWorkbench? {
        workbenches.first { $0.id == id }
    }

    static func group(withID id: String) -> BusinessGroup? {
        groups.first { $0.id == id }
    }

    static func destination(withID id: BusinessDestinationID) -> BusinessDestination? {
        destinations.first { $0.id == id }
    }

    /// 返回入口的有效权限码集合：显式声明优先，空数组表示继承工作台准入码。
    static func effectivePermissionCodes(for destination: BusinessDestination) -> [String] {
        if !destination.permissionCodes.isEmpty {
            return destination.permissionCodes
        }
        guard let workbench = workbench(withID: destination.workbenchID) else {
            return []
        }
        return [workbench.permission]
    }

    /// 判定入口在当前权限集合下是否可见：任一有效权限码命中即可（与 Web `meta.auth` any-of 一致）。
    static func isVisible(_ destination: BusinessDestination, permissions: Set<String>) -> Bool {
        let codes = effectivePermissionCodes(for: destination)
        return codes.contains { permissions.contains($0) }
    }

    /// 按工作台生成可见分区，顺序与 Web 菜单的顶级顺序一致：一级直接页面与分组按
    /// 各自 `order` 交错排列，连续的一级直接页面合并为一个无标题宫格卡；每个有可见
    /// 入口的分组（包含过滤后仅剩一个入口的分组）都保留分组标题卡。工作台准入码
    /// 缺失或没有可见入口时返回空。
    static func sections(for workbenchID: String, permissions: Set<String>) -> [BusinessCatalogSection] {
        guard let workbench = workbench(withID: workbenchID), permissions.contains(workbench.permission) else {
            return []
        }
        let visible = destinations.filter {
            $0.workbenchID == workbenchID && isVisible($0, permissions: permissions)
        }
        guard !visible.isEmpty else {
            return []
        }

        let workbenchGroups = groups
            .filter { $0.workbenchID == workbenchID }
            .sorted { $0.order < $1.order }
        let knownGroupIDs = Set(workbenchGroups.map(\.id))

        // 防御性兜底：入口引用了不存在或跨工作台的分组时按一级直接页面展示，避免静默丢失入口。
        let directDestinations = visible
            .filter { destination in
                guard let groupID = destination.groupID else {
                    return true
                }
                return !knownGroupIDs.contains(groupID)
            }
            .sorted { $0.order < $1.order }

        var nodes: [(order: Int, tieBreak: Int, node: BusinessTopLevelNode)] = []
        for (index, destination) in directDestinations.enumerated() {
            nodes.append((destination.order, index, .direct(destination)))
        }
        for group in workbenchGroups {
            let members = visible
                .filter { $0.groupID == group.id }
                .sorted { $0.order < $1.order }
                guard !members.isEmpty else {
                    continue
                }
            nodes.append((group.order, 1_000 + group.order, .group(group, destinations: members)))
        }
        nodes.sort { lhs, rhs in
            if lhs.order != rhs.order {
                return lhs.order < rhs.order
            }
            return lhs.tieBreak < rhs.tieBreak
        }

        var sections: [BusinessCatalogSection] = []
        var pendingDirects: [BusinessDestination] = []
        func flushPendingDirects() {
            guard let first = pendingDirects.first else {
                return
            }
            sections.append(BusinessCatalogSection(
                id: "\(workbenchID).direct.\(first.order)",
                title: nil,
                destinations: pendingDirects
            ))
            pendingDirects.removeAll()
        }

        for item in nodes {
            switch item.node {
            case .direct(let destination):
                pendingDirects.append(destination)
            case .group(let group, let members):
                flushPendingDirects()
                sections.append(BusinessCatalogSection(
                    id: group.id,
                    title: group.title,
                    destinations: members
                ))
            }
        }
        flushPendingDirects()
        return sections
    }

    /// 返回当前权限下可见的工作台顺序：必须同时具备准入码且至少有一个可见入口。
    static func visibleWorkbenches(permissions: Set<String>) -> [BusinessWorkbench] {
        workbenches
            .sorted { $0.order < $1.order }
            .filter { !sections(for: $0.id, permissions: permissions).isEmpty }
    }

    /// 在当前权限可见的业务入口中按关键字搜索：匹配入口标题、说明副标题、工作台短名/全名
    /// 与分组名称（不区分大小写，忽略首尾空白）；空关键字返回空，结果保持目录展示顺序。
    static func search(_ query: String, permissions: Set<String>) -> [BusinessDestination] {
        let keyword = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else {
            return []
        }
        return visibleDestinations(permissions: permissions).filter { destination in
            if destination.title.localizedCaseInsensitiveContains(keyword)
                || destination.subtitle.localizedCaseInsensitiveContains(keyword) {
                return true
            }
            if let workbench = workbench(withID: destination.workbenchID),
               workbench.title.localizedCaseInsensitiveContains(keyword)
                || workbench.fullTitle.localizedCaseInsensitiveContains(keyword) {
                return true
            }
            if let groupID = destination.groupID,
               let group = group(withID: groupID),
               group.title.localizedCaseInsensitiveContains(keyword) {
                return true
            }
            return false
        }
    }

    /// 返回当前权限下所有可见入口，按工作台、Web 菜单分区与组内顺序展平；用于常用业务补位与排序。
    static func visibleDestinations(permissions: Set<String>) -> [BusinessDestination] {
        visibleWorkbenches(permissions: permissions).flatMap { workbench in
            sections(for: workbench.id, permissions: permissions).flatMap(\.destinations)
        }
    }

    private static func destination(
        _ id: String,
        title: String,
        subtitle: String,
        symbol: String,
        workbench: String,
        group: String?,
        permissions: [String],
        order: Int,
        weight: Int,
        shortTitle: String? = nil
    ) -> BusinessDestination {
        BusinessDestination(
            id: BusinessDestinationID(id),
            title: title,
            shortTitle: shortTitle,
            subtitle: subtitle,
            symbol: symbol,
            workbenchID: workbench,
            groupID: group,
            permissionCodes: permissions,
            order: order,
            defaultWeight: weight
        )
    }
}
