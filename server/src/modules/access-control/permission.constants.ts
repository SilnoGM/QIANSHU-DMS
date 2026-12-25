/**
 * 内置系统管理员角色的稳定技术标识。
 *
 * 该值必须与首个认证迁移中的 seed 保持一致，业务代码不得依赖角色显示名称。
 */
export const SYSTEM_ADMIN_ROLE_CODE = 'system_admin' as const

/**
 * 产品管理当前完整权限边界。
 *
 * 查看详情复用读取权限；独立编辑页面和 PATCH operation 使用更新权限。状态仍随
 * 产品资料一并编辑，本期不拆分启停权限。
 */
export const PRODUCT_MANAGEMENT_PERMISSION_CODES = [
  'products:read',
  'products:create',
  'products:update',
] as const

/**
 * 产品媒体内容的独立读取权限。
 *
 * 该权限不隐式要求 products:read，使未来订单等已确认领域可以在自己的授权边界内读取产品媒体；
 * 产品媒体写入仍由 products:update 控制。
 */
export const PRODUCT_MEDIA_PERMISSION_CODES = ['product-media:read'] as const

/**
 * 运营个人产品别名的读写权限。
 *
 * 别名只属于当前登录用户；服务端从登录上下文取 userId，不提供跨用户读写入口。
 */
export const PRODUCT_ALIAS_PERMISSION_CODES = ['product-aliases:manage'] as const

/**
 * 分类/产品头目录权限。读取供产品表单/列表使用，create 覆盖管理页与产品保存时的
 * 内联新建；update/delete 只授予目录维护者。
 */
export const PRODUCT_TAXONOMY_PERMISSION_CODES = [
  'product-categories:read',
  'product-categories:create',
  'product-categories:update',
  'product-categories:delete',
] as const

/**
 * 资金账户管理的完整人工权限边界。
 *
 * 该域权限自 2026-10-01（迁移 `20261001140000_fund_account_permissions_delegable`）起
 * 可委派给普通角色，财务工作台的账户管理整组需要它们；服务端 PermissionGuard 与审计
 * 逻辑不变，仍按角色权限集合判定。同一 Server 内业务域动账不使用这些人工权限，
 * 而由可信来源白名单约束。
 */
export const FUND_ACCOUNT_PERMISSION_CODES = [
  'fund-accounts:read',
  'fund-accounts:create',
  'fund-accounts:update-share-rate',
  'fund-accounts:manual-adjust',
  'fund-transactions:reverse',
  'fund-posting-types:manage',
  'fund-business-sources:manage',
] as const

/**
 * 销售订单域按读取、创建、通用更新、收款和凭证拆分权限。
 *
 * 付款状态由收款事实派生，不单独暴露手工写权限；凭证内容读取随订单读取权限，
 * 上传和关联则由 document 权限控制。
 */
export const SALES_ORDER_PERMISSION_CODES = [
  'sales-orders:read',
  'sales-orders:create',
  'sales-orders:update',
  'sales-orders:payment',
  'sales-orders:document',
  'sales-orders:reverse-termination',
] as const

/** 财务读取、审核与纠错分别授予；不隐式附送资金管理权限。 */
export const SALES_RECEIPT_PERMISSION_CODES = [
  'sales-receipts:read',
  'sales-receipts:review',
  'sales-receipts:void',
] as const

/**
 * 采购订单域按读取、创建、备货创建、审核、通用更新、付款、凭证和误建纠正拆分权限。
 *
 * `purchase-orders:create-stock` 与 `purchase-orders:correction` 在数据库中标记为
 * systemOnly，只能保留给 `system_admin`；服务端仍必须在各自事务中复核能力，
 * 不能只依赖前端隐藏按钮。`purchase-orders:review` 默认仅授予系统管理员，
 * 但允许通过角色权限管理配置。
 */
export const PURCHASE_ORDER_PERMISSION_CODES = [
  'purchase-orders:read',
  'purchase-orders:create',
  'purchase-orders:create-stock',
  'purchase-orders:review',
  'purchase-orders:auto-review',
  'purchase-orders:price-revision',
  'purchase-orders:update',
  'purchase-orders:warehouse-move',
  'purchase-orders:payment',
  'purchase-orders:document',
  'purchase-orders:correction',
] as const

/**
 * 唛头规则绑定配置与编号维护权限分离：读取可查看供应商绑定，保存同时要求读取与修改。
 * 该域由 `20260906090104_supplier_shipping_mark_rule_bindings` 建入，补登记以对齐数据库授权目录。
 */
export const PURCHASE_SHIPPING_MARK_PERMISSION_CODES = [
  'purchase-shipping-marks:read',
  'purchase-shipping-marks:update',
] as const

/** 包装费用提报、财务读取与付款分别授权，不附带采购或销售整单权限。 */
export const PACKAGING_COST_PERMISSION_CODES = [
  'packaging-costs:create',
  'packaging-costs:read',
  'packaging-costs:pay',
] as const

export const SUPPLIER_PAYMENT_PROFILE_PERMISSION_CODES = [
  'supplier-payment-profiles:read',
  'supplier-payment-profiles:update',
] as const

/** 柜次资料维护独立授权，不附带资金账户操作权限。 */
export const CONTAINER_BATCH_PERMISSION_CODES = [
  'container-batches:read',
  'container-batches:create',
  'container-batches:update',
] as const

/** 顺联航账单：导入、查看与核对；顺序与权限目录按 code 的排序一致。 */
export const SLH_BILL_PERMISSION_CODES = [
  'slh-bills:create',
  'slh-bills:read',
  'slh-bills:reconcile',
] as const

/**
 * 开票申请与审批：提交、查看、跨提交人查看、审核并通知、退回、上传照片、结算入账、取消、代导入。
 *
 * 「运营仅可见本人」是行级归属校验而不是权限点：读单条时按提交人过滤，`:read-all`
 * 只负责把财务从「仅本人」放开到全量。顺序与权限目录按 code 的排序一致。
 * `:import` 是 system_only 的运维能力（代历史开票人建单），只授 system_admin，不参与角色委派。
 */
export const INVOICE_REQUEST_PERMISSION_CODES = [
  'invoice-requests:auto-review',
  'invoice-requests:cancel',
  'invoice-requests:create',
  'invoice-requests:document',
  'invoice-requests:import',
  'invoice-requests:read',
  'invoice-requests:read-all',
  'invoice-requests:return',
  'invoice-requests:review',
  'invoice-requests:settle',
] as const

/**
 * 个人财务（运营自助）与提款审批的权限边界。
 *
 * 运营的「个人财务」入口只处理本人数据，本人账户读取因此用独立权限
 * `fund-accounts:read-self` 表达，不能复用财务侧的 `fund-accounts:read`：
 * 后者是资金账户全量视图的服务端门槛，授予运营等于放开所有人的账户与流水。
 * 提款按提交与审批拆开，运营持有提交、财务持有审批，与开票申请的拆分口径一致。
 * 三条都是可委派权限（`system_only = false`），由 `20261016120000_personal_fund_permissions`
 * 建入、授予内置 `system_admin`，并幂等授予两个内置业务角色。
 */
export const PERSONAL_FUND_PERMISSION_CODES = [
  'fund-accounts:read-self',
  'fund-withdrawals:create',
  'fund-withdrawals:review',
] as const

/**
 * 工作台准入权限：决定顶级导航分组的可见与直接 URL 准入。
 *
 * 业务域权限码会在工作台之间共享（`purchase-orders:payment`、`purchase-orders:read`
 * 同时服务运营、财务与采运工作台），用它做分组门槛会让一个角色看到多个工作台。
 * 准入码与业务域权限解耦：分组门槛只声明准入码，组内页面仍按业务码收敛。
 *
 * `workbench:operations`、`workbench:finance` 与 `workbench:purchase-transport` 由
 * `20261001180000_workbench_access_permissions` 建入；管理员工作台曾用
 * 「四个子模块读取权限的并集」做门槛，导致持有 `exchange-rates:read` 的运营与财务
 * 也看到并进入该工作台，因此 `workbench:admin` 由 `20261016140000_workbench_admin_permission`
 * 单独建入，管理员工作台收敛到这一条准入码。`workbench:operations-report` 由
 * `20261211100000_operations_report_workbench_permission` 建入：原首页仪表盘迁入
 * 「千树运营报表 - 个人首页」，运营、财务、采运与系统管理员都需要访问。五条都授予
 * 内置 `system_admin`，普通角色由角色权限管理自行勾选。
 */
export const WORKBENCH_ACCESS_PERMISSION_CODES = [
  'workbench:admin',
  'workbench:finance',
  'workbench:operations',
  'workbench:operations-report',
  'workbench:purchase-transport',
] as const

/**
 * 业务数据范围开关：只收窄/放开查询结果，不替代接口权限。
 *
 * 运营内置角色持有 `data-scope:self`；财务、采运与管理员持有 `data-scope:all`。
 * `data-scope:all` 优先，保证「运营+财务/采运」多角色用户仍能看全量。自定义角色
 * 默认保持历史全量行为，只有显式授予 self 才会被收窄。
 */
export const DATA_SCOPE_PERMISSION_CODES = [
  'data-scope:self',
  'data-scope:all',
] as const

/** 寄仓与调货：读取、释放、位置移动与认领分别授予；运营默认只读。 */
export const SHIPMENT_STORAGE_PERMISSION_CODES = [
  'shipment-storage:read',
  'shipment-storage:release',
  'shipment-storage:relocate',
  'shipment-storage:claim',
  'shipment-storage:claim-request',
] as const

/**
 * IPFoxy 静态节点：运营只读本人绑定节点，采运侧负责同步和绑定关系。
 *
 * 两个权限都不进入 DataScope 判定：运营接口在 SQL 层固定按 assigned_user_id
 * 过滤，管理接口直接要求 manage，避免「全量数据范围」角色意外看到他人凭证。
 */
export const PROXY_NODE_PERMISSION_CODES = [
  'proxy-nodes:read',
  'proxy-nodes:manage',
] as const

/**
 * 猎豹广告账户：运营只读本人绑定账户，采运侧维护绑定关系与手动同步。
 *
 * 与静态节点同理，两个权限都不进入 DataScope 判定：本人接口在 SQL 层固定按
 * assigned_user_id 过滤，管理接口直接要求 manage。
 */
export const AD_ACCOUNT_PERMISSION_CODES = [
  'ad-accounts:read',
  'ad-accounts:manage',
] as const

/**
 * 广告账户充值：运营提交申请与读取本人记录，财务读取全部并登记付款或作废。
 *
 * 本人读取与全量读取分开授予，避免运营因提交权限顺带看到他人申请与付款凭证。
 */
export const ADVERTISING_RECHARGE_PERMISSION_CODES = [
  'advertising-recharges:read-self',
  'advertising-recharges:create',
  'advertising-recharges:read',
  'advertising-recharges:pay',
] as const

/**
 * 静态节点续费：运营只选本人节点提交，管理员为 IPFoxy 节点补收款码，
 * 财务读取全部并登记付款或作废。
 *
 * 本人读取与全量读取分开授予，避免运营因提交权限顺带看到他人申请与付款凭证。
 */
export const PROXY_NODE_RENEWAL_PERMISSION_CODES = [
  'proxy-node-renewals:read-self',
  'proxy-node-renewals:create',
  'proxy-node-renewals:read',
  'proxy-node-renewals:pay',
] as const

/**
 * 运营杂费：财务在实收实付录入并立即入账，查看、录入并入账、作废分别授权。
 *
 * 财务持有全量读取；运营持有 `:read-self` 仅用于日常运营报表读取本人的杂费分摊，
 * 不因此获得财务杂费列表/详情页的全量读取权限。
 */
export const OPERATING_MISC_EXPENSE_PERMISSION_CODES = [
  'operating-misc-expenses:read',
  'operating-misc-expenses:read-self',
  'operating-misc-expenses:create',
  'operating-misc-expenses:void',
] as const

/**
 * 静态节点占位页遗留的只读权限。IPFoxy 静态节点落地后由 proxy-nodes:read 接管，
 * 该权限不再参与接口授权，仅随迁移保留在权限目录中，避免已应用环境出现目录差异。
 */
export const NETWORK_NODES_PERMISSION_CODES = ['network-nodes:read'] as const

/**
 * 看机预约：运营登记并查看本人预约，采运查看全部并由双方共同推进状态。
 *
 * 「运营只看/只改本人」复用发票申请的行级归属判定（`:read`/`:update` 只保证能进
 * 接口，是否跨用户由 `data-scope:all` 决定），因此不需要再拆 `:read-self`；
 * 采运不授予 create，避免同一页面出现两套新建口径。
 */
export const MACHINE_VIEWING_PERMISSION_CODES = [
  'machine-viewings:read',
  'machine-viewings:create',
  'machine-viewings:update',
] as const

/**
 * 通知中心：事件配置与记录权限；企业微信渠道权限在 WECOM 权限组中维护。
 *
 * 全部为 system_only；站内通知接口只要求登录，不新增权限码。
 */
export const NOTIFICATION_PERMISSION_CODES = [
  'notification-policy:read',
  'notification-policy:update',
  'notification-record:read',
  'notification-record:manage',
  'wecom-channel:read',
  'wecom-channel:update',
  'wecom-app:read',
  'wecom-app:manage',
  'wecom-app-secret:update',
  'wecom-membership:read',
  'wecom-membership:manage',
  'wecom-target:read',
  'wecom-target:manage',
  'wecom-delivery:resend',
] as const

/**
 * 系统状态页的只读诊断权限。
 *
 * 该页会展示版本、环境、宿主资源与依赖健康信息，只授予内置 `system_admin`；
 * 系统管理分组仍由 `audit:read` 收敛，两者共同保证普通角色无法进入。
 */
export const SYSTEM_STATUS_PERMISSION_CODES = [
  'system-status:read',
] as const

/**
 * 首页业绩看板：读取权限可委派给业务角色，配置权限只授内置系统管理员。
 *
 * 排行榜与本人目标读取共用 `:read`；管理员工作台的年度/月度目标维护使用 `:manage`，
 * 该权限 `system_only = true`，不参与普通角色委派。团队汇总读取使用 `:read-team`，
 * 只授系统管理员、采运、财务；运营人员即使被误授也按参与人优先看本人。
 */
export const SALES_PERFORMANCE_PERMISSION_CODES = [
  'sales-performance:read',
  'sales-performance:manage',
  'sales-performance:read-team',
] as const

/**
 * 首页公告 Banner 的配置权限；公告读取只要求登录，不新增读取权限。
 */
export const ANNOUNCEMENT_PERMISSION_CODES = [
  'announcements:manage',
] as const

/**
 * 社群帖子管理权限；发帖与作者删除只要求登录，管理员隐藏/恢复使用该权限。
 */
export const COMMUNITY_PERMISSION_CODES = [
  'community:manage',
] as const

/**
 * 首页常用外链管理权限；列表读取只要求登录，管理员在首页弹窗统一维护。
 */
export const EXTERNAL_LINK_PERMISSION_CODES = [
  'external-links:manage',
] as const

/**
 * 首页师傅名录：运营可新增并维护本人记录；管理员可修改/删除任意记录。
 *
 * 读取只要求登录。`manage-own` 同时承担新增与本人记录维护，`manage-all` 是
 * 管理员专用的跨用户维护能力，避免运营通过直接 URL 修改他人新增的记录。
 */
export const TECHNICIAN_PERMISSION_CODES = [
  'technicians:manage-own',
  'technicians:manage-all',
] as const

/**
 * 海快出货与对账：发海快/作废归采运与运营，账单导入、核对、结算与撤销归财务。
 *
 * 与海运柜次（container-batches）和顺联航账单（slh-bills）完全分开授权：
 * 两条链路的数据表与页面都不共享，权限也不复用，避免一个人只能做海运却看到海快账单。
 */
export const SEA_EXPRESS_PERMISSION_CODES = [
  'sea-express:read',
  'sea-express:dispatch',
  'sea-express:void',
  'sea-express:reconcile',
  'sea-express:settle',
  'sea-express:settle-reverse',
] as const

/**
 * 顺联航对账页内的差异处置动作：修正装柜信息与调整销售金额。
 *
 * 两者只在「本行核对有误」的处置弹窗内生效，单独授权以避免把
 * `sales-orders:update` / `container-batches:update` 的跨域写权限放大给财务。
 */
export const SLH_RECONCILIATION_PERMISSION_CODES = [
  'slh-reconciliation:fix-loading-item',
  'slh-reconciliation:adjust-sales-amount',
] as const

/**
 * 首期用户、角色与审计管理功能使用的完整权限目录。
 *
 * 顺序与数据库 seed 一致，既便于契约审查，也避免各业务模块各自拼写字符串。
 * 新权限必须同时更新迁移、设计文档与此处，不能只在运行时代码中隐式出现。
 */
export const MANAGEMENT_PERMISSION_CODES = [
  'users:read',
  'users:create',
  'users:update',
  'users:enable',
  'users:disable',
  'users:assign-roles',
  'users:reset-password',
  'roles:read',
  'roles:create',
  'roles:update',
  'roles:assign-permissions',
  'audit:read',
  'regions:read',
  'regions:create',
  'regions:update',
  'regions:enable',
  'regions:disable',
  'currencies:read',
  'currencies:create',
  'currencies:update',
  'currencies:enable',
  'currencies:disable',
  'exchange-rates:read',
  'exchange-rates:create',
  'exchange-rates:update',
  'numbering-rules:read',
  'numbering-rules:create',
  'numbering-rules:update',
  'numbering-rules:publish',
  'numbering-rules:enable',
  'numbering-rules:disable',
  'numbering-rules:read-issuances',
  'dictionaries:read',
  'dictionaries:create',
  'dictionaries:update',
  'dictionaries:enable',
  'dictionaries:disable',
  ...PRODUCT_MEDIA_PERMISSION_CODES,
  ...PRODUCT_MANAGEMENT_PERMISSION_CODES,
  ...PRODUCT_ALIAS_PERMISSION_CODES,
  ...PRODUCT_TAXONOMY_PERMISSION_CODES,
  ...FUND_ACCOUNT_PERMISSION_CODES,
  ...PERSONAL_FUND_PERMISSION_CODES,
  ...SALES_ORDER_PERMISSION_CODES,
  ...SALES_RECEIPT_PERMISSION_CODES,
  ...SHIPMENT_STORAGE_PERMISSION_CODES,
  ...PURCHASE_ORDER_PERMISSION_CODES,
  ...PURCHASE_SHIPPING_MARK_PERMISSION_CODES,
  ...PACKAGING_COST_PERMISSION_CODES,
  ...SUPPLIER_PAYMENT_PROFILE_PERMISSION_CODES,
  ...CONTAINER_BATCH_PERMISSION_CODES,
  ...SLH_BILL_PERMISSION_CODES,
  ...INVOICE_REQUEST_PERMISSION_CODES,
  ...WORKBENCH_ACCESS_PERMISSION_CODES,
  ...DATA_SCOPE_PERMISSION_CODES,
  ...PROXY_NODE_PERMISSION_CODES,
  ...AD_ACCOUNT_PERMISSION_CODES,
  ...ADVERTISING_RECHARGE_PERMISSION_CODES,
  ...PROXY_NODE_RENEWAL_PERMISSION_CODES,
  ...OPERATING_MISC_EXPENSE_PERMISSION_CODES,
  ...MACHINE_VIEWING_PERMISSION_CODES,
  ...NOTIFICATION_PERMISSION_CODES,
  ...NETWORK_NODES_PERMISSION_CODES,
  ...SYSTEM_STATUS_PERMISSION_CODES,
  ...SALES_PERFORMANCE_PERMISSION_CODES,
  ...ANNOUNCEMENT_PERMISSION_CODES,
  ...COMMUNITY_PERMISSION_CODES,
  ...EXTERNAL_LINK_PERMISSION_CODES,
  ...TECHNICIAN_PERMISSION_CODES,
  ...SEA_EXPRESS_PERMISSION_CODES,
  ...SLH_RECONCILIATION_PERMISSION_CODES,
] as const

export type ManagementPermissionCode =
  (typeof MANAGEMENT_PERMISSION_CODES)[number]
