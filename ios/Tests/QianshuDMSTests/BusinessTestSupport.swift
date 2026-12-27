import Auth
import Foundation

@testable import QianshuDMS

/// 业务目录测试共用夹具：角色权限快照取自服务端 seed 的三个业务角色。
@MainActor
enum BusinessTestSupport {
    /// 运营人员：服务端 seed 中 `operations_staff` 的权限集合。
    static let operationsPermissions: Set<String> = [
        "ad-accounts:read",
        "advertising-recharges:create",
        "advertising-recharges:read-self",
        "data-scope:self",
        "exchange-rates:read",
        "fund-accounts:read-self",
        "fund-withdrawals:create",
        "invoice-requests:cancel",
        "invoice-requests:create",
        "invoice-requests:read",
        "machine-viewings:create",
        "machine-viewings:read",
        "machine-viewings:update",
        "operating-misc-expenses:read-self",
        "packaging-costs:create",
        "packaging-costs:read",
        "product-aliases:manage",
        "product-media:read",
        "products:read",
        "proxy-node-renewals:create",
        "proxy-node-renewals:read-self",
        "proxy-nodes:read",
        "purchase-orders:create",
        "purchase-orders:document",
        "purchase-orders:payment",
        "purchase-orders:price-revision",
        "purchase-orders:read",
        "purchase-orders:update",
        "sales-orders:create",
        "sales-orders:document",
        "sales-orders:payment",
        "sales-orders:read",
        "sales-orders:update",
        "sales-performance:read",
        "sales-receipts:void",
        "sea-express:dispatch",
        "sea-express:read",
        "sea-express:void",
        "shipment-storage:claim-request",
        "shipment-storage:read",
        "shipment-storage:release",
        "technicians:manage-own",
        "workbench:operations",
        "workbench:operations-report",
    ]

    /// 财务人员：服务端 seed 中 `finance_staff` 的权限集合。
    static let financePermissions: Set<String> = [
        "advertising-recharges:pay",
        "advertising-recharges:read",
        "data-scope:all",
        "exchange-rates:read",
        "fund-accounts:create",
        "fund-accounts:manual-adjust",
        "fund-accounts:read",
        "fund-accounts:update-share-rate",
        "fund-business-sources:manage",
        "fund-posting-types:manage",
        "fund-transactions:reverse",
        "fund-withdrawals:review",
        "invoice-requests:cancel",
        "invoice-requests:document",
        "invoice-requests:read",
        "invoice-requests:read-all",
        "invoice-requests:return",
        "invoice-requests:review",
        "invoice-requests:settle",
        "operating-misc-expenses:create",
        "operating-misc-expenses:read",
        "operating-misc-expenses:void",
        "packaging-costs:pay",
        "packaging-costs:read",
        "proxy-node-renewals:pay",
        "proxy-node-renewals:read",
        "purchase-orders:payment",
        "sales-orders:read",
        "sales-performance:read",
        "sales-performance:read-team",
        "sales-receipts:read",
        "sales-receipts:review",
        "sales-receipts:void",
        "sea-express:read",
        "sea-express:reconcile",
        "sea-express:settle",
        "sea-express:settle-reverse",
        "slh-bills:create",
        "slh-bills:read",
        "slh-bills:reconcile",
        "slh-reconciliation:adjust-sales-amount",
        "slh-reconciliation:fix-loading-item",
        "workbench:finance",
        "workbench:operations-report",
    ]

    /// 采运人员：服务端 seed 中 `purchasing_staff` 的权限集合。
    static let purchasingPermissions: Set<String> = [
        "ad-accounts:manage",
        "ad-accounts:read",
        "container-batches:create",
        "container-batches:read",
        "container-batches:update",
        "data-scope:all",
        "machine-viewings:read",
        "machine-viewings:update",
        "proxy-nodes:manage",
        "proxy-nodes:read",
        "purchase-orders:price-revision",
        "purchase-orders:read",
        "purchase-orders:review",
        "purchase-orders:update",
        "purchase-orders:warehouse-move",
        "sales-orders:read",
        "sales-performance:read",
        "sales-performance:read-team",
        "sea-express:dispatch",
        "sea-express:read",
        "sea-express:void",
        "shipment-storage:claim",
        "shipment-storage:read",
        "shipment-storage:release",
        "shipment-storage:relocate",
        "workbench:operations-report",
        "workbench:purchase-transport",
    ]

    /// 系统管理员模拟权限：覆盖目录声明的全部工作台准入码与入口权限码。
    static var allPermissions: Set<String> {
        Set(BusinessCatalog.workbenches.map(\.permission))
            .union(BusinessCatalog.destinations.flatMap(\.permissionCodes))
    }

    /// 构造可复用的已登录上下文。
    static func context(
        userID: String = "user-1",
        permissions: Set<String>
    ) -> AuthContext {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        return AuthContext(
            user: AuthUser(
                id: userID,
                username: "tester",
                displayName: "测试用户",
                mustChangePassword: false
            ),
            permissions: permissions.sorted(),
            session: AuthSessionInfo(
                createdAt: now,
                lastActivityAt: now,
                idleExpiresAt: now.addingTimeInterval(48 * 3600),
                absoluteExpiresAt: now.addingTimeInterval(30 * 24 * 3600)
            )
        )
    }
}
