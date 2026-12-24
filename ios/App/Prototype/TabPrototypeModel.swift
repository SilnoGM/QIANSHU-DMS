#if DEBUG
import Auth
import CoreKit
import Foundation
import Observation

/// Tab 原型底部导航项；仅 Debug 原型使用，正式导航结构落地后由业务路由替换。
///
/// 2026-12-24 最终调整：首页 / 通知 / 业务 / 社群；个人中心改为首页右上角图标入口。
enum PrototypeTab: String, Hashable, CaseIterable {
    case home
    case notifications
    case business
    case community

    /// 底部 Tab 标题。
    var title: String {
        switch self {
        case .home:
            "首页"
        case .notifications:
            "通知"
        case .business:
            "业务"
        case .community:
            "社群"
        }
    }

    /// 与 Tab 标题一一对应的系统图标。
    var systemImage: String {
        switch self {
        case .home:
            "house"
        case .notifications:
            "bell"
        case .business:
            "square.grid.2x2"
        case .community:
            "bubble.left.and.bubble.right"
        }
    }
}

/// 通知列表筛选状态；对应站内通知接口的 all/unread/archived 语义。
enum PrototypeNotificationFilter: String, Hashable, CaseIterable {
    case all
    case unread
    case archived

    var title: String {
        switch self {
        case .all:
            "全部"
        case .unread:
            "未读"
        case .archived:
            "已归档"
        }
    }
}

/// 通知业务域；原型只用于标签文案与语义色，正式实现以服务端返回值为准。
enum PrototypeNotificationDomain: String, Hashable, CaseIterable {
    case sales
    case purchase
    case shipment
    case finance
    case invoice
    case reconciliation
    case operations
    case system

    var title: String {
        switch self {
        case .sales:
            "销售"
        case .purchase:
            "采购"
        case .shipment:
            "货件运输"
        case .finance:
            "财务"
        case .invoice:
            "发票"
        case .reconciliation:
            "对账"
        case .operations:
            "运营"
        case .system:
            "系统"
        }
    }
}

/// 原型通知条目：模拟站内收件箱列表/详情所需字段。
struct PrototypeNotification: Identifiable, Hashable {
    let id: String
    let title: String
    let body: String
    let domain: PrototypeNotificationDomain
    let timeText: String
    var isRead: Bool
    var isArchived: Bool
}

/// 业务目录中的模块入口；`permission` 用于模拟按权限码过滤，正式实现读取 `/me` 权限。
struct PrototypeModule: Identifiable, Hashable {
    let id: String
    let title: String
    let systemImage: String
    let permission: String
}

/// 业务目录分组；只保留当前用户至少有一个可见模块的分组。
struct PrototypeModuleGroup: Identifiable {
    let id: String
    let title: String
    let modules: [PrototypeModule]

    /// 按权限码与搜索关键词过滤业务目录；空分组不返回。
    static func visibleGroups(
        permissions: [String],
        searchText: String = ""
    ) -> [PrototypeModuleGroup] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let permissionSet = Set(permissions)
        return all.compactMap { group in
            let modules = group.modules.filter { module in
                let hasPermission = module.permission.isEmpty || permissionSet.contains(module.permission)
                let matchesQuery = query.isEmpty || module.title.localizedCaseInsensitiveContains(query)
                return hasPermission && matchesQuery
            }
            guard !modules.isEmpty else {
                return nil
            }
            return PrototypeModuleGroup(id: group.id, title: group.title, modules: modules)
        }
    }

    static let all: [PrototypeModuleGroup] = [
        PrototypeModuleGroup(
            id: "orders",
            title: "订单与预约",
            modules: [
                PrototypeModule(id: "sales-orders", title: "销售订单", systemImage: "doc.text", permission: "sales-orders:read"),
                PrototypeModule(id: "purchase-orders", title: "采购订单", systemImage: "cart", permission: "purchase-orders:read"),
                PrototypeModule(id: "machine-viewings", title: "看机预约", systemImage: "calendar.badge.clock", permission: "machine-viewings:read"),
                PrototypeModule(id: "products", title: "产品库", systemImage: "shippingbox", permission: "products:read"),
            ]
        ),
        PrototypeModuleGroup(
            id: "warehouse",
            title: "仓储与运输",
            modules: [
                PrototypeModule(id: "warehouse-arrivals", title: "到仓货件", systemImage: "tray.and.arrow.down", permission: "purchase-orders:read"),
                PrototypeModule(id: "ocean-containers", title: "海运柜次", systemImage: "ferry", permission: "sales-orders:read"),
                PrototypeModule(id: "goods-storage", title: "货物寄仓", systemImage: "building.2", permission: "shipment-storage:read"),
                PrototypeModule(id: "packaging-payments", title: "木架付款", systemImage: "shippingbox", permission: "packaging-costs:read"),
                PrototypeModule(id: "purchase-review", title: "采购审核", systemImage: "checkmark.seal", permission: "purchase-orders:review"),
            ]
        ),
        PrototypeModuleGroup(
            id: "finance",
            title: "开票与财务",
            modules: [
                PrototypeModule(id: "invoice-create", title: "开票申请", systemImage: "doc.plaintext", permission: "invoice-requests:create"),
                PrototypeModule(id: "invoice-records", title: "开票记录", systemImage: "doc.text.magnifyingglass", permission: "invoice-requests:read"),
                PrototypeModule(id: "invoice-approval", title: "开票审批", systemImage: "checkmark.circle", permission: "invoice-requests:review"),
                PrototypeModule(id: "sales-receipts", title: "销售收款", systemImage: "banknote", permission: "sales-receipts:read"),
                PrototypeModule(id: "purchase-payments", title: "采购付款", systemImage: "creditcard", permission: "purchase-orders:payment"),
                PrototypeModule(id: "operating-misc", title: "运营杂费", systemImage: "list.bullet.rectangle", permission: "operating-misc-expenses:read"),
                PrototypeModule(id: "fund-accounts", title: "资金账户", systemImage: "wallet.pass", permission: "fund-accounts:read"),
                PrototypeModule(id: "withdrawal-approval", title: "提款审批", systemImage: "arrow.up.right.circle", permission: "fund-withdrawals:review"),
            ]
        ),
        PrototypeModuleGroup(
            id: "reconciliation",
            title: "对账",
            modules: [
                PrototypeModule(id: "slh-bills", title: "顺联航账单", systemImage: "doc.plaintext", permission: "slh-bills:read"),
                PrototypeModule(id: "slh-reconciliation", title: "顺联航对账", systemImage: "arrow.triangle.2.circlepath", permission: "slh-bills:reconcile"),
                PrototypeModule(id: "slh-issues", title: "对账挂起单", systemImage: "exclamationmark.triangle", permission: "slh-bills:reconcile"),
                PrototypeModule(id: "sea-express", title: "海快对账", systemImage: "water.waves", permission: "sea-express:reconcile"),
            ]
        ),
        PrototypeModuleGroup(
            id: "reports",
            title: "报表",
            modules: [
                PrototypeModule(id: "sales-report", title: "销售报表", systemImage: "chart.bar", permission: "workbench:operations-report"),
                PrototypeModule(id: "purchase-report", title: "采购报表", systemImage: "chart.bar.xaxis", permission: "workbench:operations-report"),
                PrototypeModule(id: "shipment-report", title: "货件仓运报表", systemImage: "chart.line.uptrend.xyaxis", permission: "workbench:operations-report"),
                PrototypeModule(id: "order-profit-report", title: "订单利润报表", systemImage: "chart.pie", permission: "workbench:operations-report"),
            ]
        ),
        PrototypeModuleGroup(
            id: "network-ads",
            title: "网络与广告",
            modules: [
                PrototypeModule(id: "proxy-nodes", title: "静态代理", systemImage: "network", permission: "proxy-nodes:read"),
                PrototypeModule(id: "proxy-renewals", title: "静态续费", systemImage: "clock.arrow.circlepath", permission: "proxy-node-renewals:read-self"),
                PrototypeModule(id: "ad-accounts", title: "猎豹广告户", systemImage: "megaphone", permission: "ad-accounts:read"),
                PrototypeModule(id: "ad-recharges", title: "广告户充值", systemImage: "yensign.circle", permission: "advertising-recharges:read-self"),
            ]
        ),
        // 系统管理默认对原型账号隐藏，用于验证「无权限则整组不显示」；正式版本按管理端范围另行确认。
        PrototypeModuleGroup(
            id: "system",
            title: "系统管理",
            modules: [
                PrototypeModule(id: "users-roles", title: "用户与角色", systemImage: "person.2", permission: "users:read"),
                PrototypeModule(id: "basic-data", title: "基础数据", systemImage: "square.stack.3d.up", permission: "regions:read"),
                PrototypeModule(id: "audit-log", title: "审计日志", systemImage: "doc.text.magnifyingglass", permission: "audit:read"),
                PrototypeModule(id: "system-status", title: "系统状态", systemImage: "waveform.path.ecg", permission: "system-status:read"),
            ]
        ),
    ]
}

/// 首页快捷入口配置；`moduleID` 为空表示跳转到业务 Tab。
struct PrototypeQuickAction: Identifiable, Hashable {
    let id: String
    let title: String
    let systemImage: String
    let permission: String
    let moduleID: String?
}

/// 原型静态数据；不发起网络请求，只用于验证 Tab 结构、导航层级与权限过滤表现。
enum PrototypeFixtures {
    /// 原型账号上下文：覆盖常见运营/财务业务权限，不包含系统管理权限。
    static let context: AuthContext = {
        let permissions = [
            "workbench:operations-report",
            "sales-performance:read",
            "sales-orders:read",
            "purchase-orders:read",
            "machine-viewings:read",
            "products:read",
            "shipment-storage:read",
            "packaging-costs:read",
            "purchase-orders:review",
            "invoice-requests:create",
            "invoice-requests:read",
            "invoice-requests:review",
            "sales-receipts:read",
            "purchase-orders:payment",
            "operating-misc-expenses:read",
            "fund-accounts:read",
            "fund-withdrawals:review",
            "slh-bills:read",
            "slh-bills:reconcile",
            "sea-express:reconcile",
            "proxy-nodes:read",
            "proxy-node-renewals:read-self",
            "ad-accounts:read",
            "advertising-recharges:read-self",
        ]
        let now = Date()
        return AuthContext(
            user: AuthUser(
                id: "prototype-user",
                username: "zhangsan",
                displayName: "张三",
                mustChangePassword: false
            ),
            permissions: permissions,
            session: AuthSessionInfo(
                createdAt: now,
                lastActivityAt: now,
                idleExpiresAt: now.addingTimeInterval(48 * 3600),
                absoluteExpiresAt: now.addingTimeInterval(30 * 24 * 3600)
            )
        )
    }()

    static let quickActions: [PrototypeQuickAction] = [
        PrototypeQuickAction(id: "sales-orders", title: "销售订单", systemImage: "doc.text", permission: "sales-orders:read", moduleID: "sales-orders"),
        PrototypeQuickAction(id: "purchase-orders", title: "采购订单", systemImage: "cart", permission: "purchase-orders:read", moduleID: "purchase-orders"),
        PrototypeQuickAction(id: "invoice-create", title: "开票申请", systemImage: "doc.plaintext", permission: "invoice-requests:create", moduleID: "invoice-create"),
        PrototypeQuickAction(id: "machine-viewings", title: "看机预约", systemImage: "calendar.badge.clock", permission: "machine-viewings:read", moduleID: "machine-viewings"),
        PrototypeQuickAction(id: "products", title: "产品库", systemImage: "shippingbox", permission: "products:read", moduleID: "products"),
        PrototypeQuickAction(id: "sales-receipts", title: "销售收款", systemImage: "banknote", permission: "sales-receipts:read", moduleID: "sales-receipts"),
        PrototypeQuickAction(id: "ocean-containers", title: "海运柜次", systemImage: "ferry", permission: "sales-orders:read", moduleID: "ocean-containers"),
        PrototypeQuickAction(id: "all-modules", title: "全部功能", systemImage: "square.grid.2x2", permission: "", moduleID: nil),
    ]

    static let announcement = PrototypeAnnouncement(
        title: "2026 年元旦放假及值班安排",
        summary: "放假时间 1 月 1 日至 1 月 3 日，请各组提前安排值班与收款。",
        dateText: "12 月 24 日"
    )

    static let performance = PrototypePerformanceSummary(
        monthAchievedText: "¥78,600",
        monthTargetText: "¥120,000",
        progress: 0.655,
        progressText: "65.5%",
        orderCountText: "18 单",
        teamRankText: "#3",
        remainingText: "¥41,400"
    )

    static let communityPosts: [PrototypeCommunityPost] = [
        PrototypeCommunityPost(
            id: "post-1",
            title: "年会节目征集，欢迎各组报名",
            content: "今年年会节目开始征集，形式不限，唱歌、舞蹈、小品都欢迎。请各组在本周五前把节目名字和参与人员发到群里。",
            authorName: "小林",
            timeText: "2 小时前",
            category: .activity,
            likeCount: 18,
            commentCount: 6
        ),
        PrototypeCommunityPost(
            id: "post-2",
            title: "本周外贸单证注意事项汇总",
            content: "整理了几条本周单证容易出错的地方：装箱单毛重单位统一用 KG、发票金额小数位保留两位、柜号核对以装柜单为准。",
            authorName: "阿珍",
            timeText: "昨天",
            category: .business,
            likeCount: 9,
            commentCount: 3
        ),
        PrototypeCommunityPost(
            id: "post-3",
            title: "台湾维修师傅联系方式已更新",
            content: "常用维修师傅和堆高机师傅的联系方式已重新核对，主页师傅名录同步更新，有问题可以在帖子下面留言。",
            authorName: "老周",
            timeText: "12-22",
            category: .announcement,
            likeCount: 12,
            commentCount: 2
        ),
        PrototypeCommunityPost(
            id: "post-4",
            title: "楼下新开的咖啡店，中午可以试试",
            content: "办公室楼下新开了一家咖啡店，午休时间去试了手冲，味道不错，同事说有会员折扣。",
            authorName: "小美",
            timeText: "12-21",
            category: .life,
            likeCount: 25,
            commentCount: 8
        ),
    ]

    static let notifications: [PrototypeNotification] = [
        PrototypeNotification(
            id: "notification-1",
            title: "销售收款待审核",
            body: "SO/20261224-0008 提交了表外收款 ¥25,000.00，请及时审核。",
            domain: .finance,
            timeText: "今天 09:32",
            isRead: false,
            isArchived: false
        ),
        PrototypeNotification(
            id: "notification-2",
            title: "开票申请等待审核",
            body: "INV/20261224-0012 开票申请已提交，等待审核处理。",
            domain: .invoice,
            timeText: "今天 08:50",
            isRead: false,
            isArchived: false
        ),
        PrototypeNotification(
            id: "notification-3",
            title: "采购应付待付款",
            body: "PO/20261223-0016 已确认，应付金额 ¥36,800.00，请安排付款。",
            domain: .purchase,
            timeText: "昨天 18:20",
            isRead: false,
            isArchived: false
        ),
        PrototypeNotification(
            id: "notification-4",
            title: "销售订单已签收",
            body: "SO/20261222-0031 已完成签收，等待后续对账。",
            domain: .sales,
            timeText: "昨天 15:05",
            isRead: true,
            isArchived: false
        ),
        PrototypeNotification(
            id: "notification-5",
            title: "顺联航账单对账挂起",
            body: "CBILL/202612-12 第 8 行存在差异，已挂起等待处理。",
            domain: .reconciliation,
            timeText: "12-22 16:40",
            isRead: true,
            isArchived: false
        ),
        PrototypeNotification(
            id: "notification-6",
            title: "系统例行维护通知",
            body: "本周日 02:00–04:00 将进行系统例行维护，请提前保存工作。",
            domain: .system,
            timeText: "12-21 10:00",
            isRead: true,
            isArchived: true
        ),
    ]

    /// 按模块 ID 查找业务目录模块，供首页快捷入口复用同一占位页。
    static func module(id: String) -> PrototypeModule? {
        for group in PrototypeModuleGroup.all {
            if let module = group.modules.first(where: { $0.id == id }) {
                return module
            }
        }
        return nil
    }
}

/// 首页公告原型数据。
struct PrototypeAnnouncement: Hashable {
    let title: String
    let summary: String
    let dateText: String
}

/// 首页业绩摘要原型数据。
struct PrototypePerformanceSummary: Hashable {
    let monthAchievedText: String
    let monthTargetText: String
    let progress: Double
    let progressText: String
    let orderCountText: String
    let teamRankText: String
    let remainingText: String
}

/// 社群帖子分类；原型用于标签文案与语义色，正式实现以服务端分类为准。
enum PrototypeCommunityCategory: String, Hashable, CaseIterable {
    case business
    case announcement
    case activity
    case life

    var title: String {
        switch self {
        case .business:
            "业务交流"
        case .announcement:
            "公告"
        case .activity:
            "活动"
        case .life:
            "生活分享"
        }
    }
}

/// 社群帖子原型数据；用于社群 Tab 列表与帖子占位详情。
struct PrototypeCommunityPost: Identifiable, Hashable {
    let id: String
    let title: String
    let content: String
    let authorName: String
    let timeText: String
    let category: PrototypeCommunityCategory
    let likeCount: Int
    let commentCount: Int
}

/// Tab 原型共享状态：通知读写状态驱动“通知”Tab 角标与列表筛选。
@MainActor
@Observable
final class TabPrototypeModel {
    private(set) var notifications: [PrototypeNotification]

    init(notifications: [PrototypeNotification] = PrototypeFixtures.notifications) {
        self.notifications = notifications
    }

    /// 未读且未归档的通知数量；与“通知”Tab 角标保持一致。
    var unreadCount: Int {
        notifications.filter { !$0.isRead && !$0.isArchived }.count
    }

    /// 按当前筛选返回通知；“全部”不包含已归档条目。
    func notifications(for filter: PrototypeNotificationFilter) -> [PrototypeNotification] {
        switch filter {
        case .all:
            notifications.filter { !$0.isArchived }
        case .unread:
            notifications.filter { !$0.isRead && !$0.isArchived }
        case .archived:
            notifications.filter(\.isArchived)
        }
    }

    func notification(id: String) -> PrototypeNotification? {
        notifications.first { $0.id == id }
    }

    func markRead(id: String) {
        guard let index = notifications.firstIndex(where: { $0.id == id }) else {
            return
        }
        notifications[index].isRead = true
    }

    func markUnread(id: String) {
        guard let index = notifications.firstIndex(where: { $0.id == id }) else {
            return
        }
        notifications[index].isRead = false
    }

    /// 归档时同时标为已读，避免归档条目继续占用未读角标。
    func toggleArchive(id: String) {
        guard let index = notifications.firstIndex(where: { $0.id == id }) else {
            return
        }
        notifications[index].isArchived.toggle()
        if notifications[index].isArchived {
            notifications[index].isRead = true
        }
    }

    func markAllRead() {
        for index in notifications.indices where !notifications[index].isArchived {
            notifications[index].isRead = true
        }
    }
}
#endif
