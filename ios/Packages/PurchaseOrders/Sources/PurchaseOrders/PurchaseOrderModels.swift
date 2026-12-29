import Foundation
import Networking

/// 采购订单领域错误：统一收敛网络、登录状态与会话失效错误，供页面区分未配置、404 与普通失败。
public enum PurchaseOrderError: Error, Sendable, Equatable {
    case network(NetworkError)
    case missingToken
    case storage
    case notConfigured

    /// 服务端结构化错误（如有）。
    public var apiError: APIErrorResponse? {
        if case .network(.api(let response)) = self {
            return response
        }
        return nil
    }

    /// 可直接展示给用户的文案。
    public var userMessage: String {
        switch self {
        case .network(.api(let response)):
            if response.statusCode == 401 {
                return "登录已失效，请重新登录"
            }
            if response.statusCode == 403 {
                return "当前账号没有访问采购订单的权限"
            }
            return response.message
        case .network(let error):
            return error.userMessage
        case .missingToken:
            return "登录已失效，请重新登录"
        case .storage:
            return "无法读取登录状态，请重试"
        case .notConfigured:
            return "采购订单服务暂不可用，请稍后重试"
        }
    }

    /// 是否为登录失效，需要 AppSession 回到登录页。
    public var isUnauthorized: Bool {
        switch self {
        case .missingToken:
            return true
        default:
            return apiError?.statusCode == 401
        }
    }

    /// 采购订单不存在或不可见（404）。
    public var isNotFound: Bool {
        apiError?.statusCode == 404
    }

    /// 状态已变化或版本冲突（409）。
    public var isConflict: Bool {
        apiError?.statusCode == 409
    }

    /// 写操作结果未知（传输失败、解码失败或服务端 5xx）。
    public var isOutcomeUnknown: Bool {
        switch self {
        case .network(.transport), .network(.decoding):
            return true
        case .network(.api(let response)):
            return response.statusCode >= 500
        default:
            return false
        }
    }
}

/// 状态语义色（App 层映射为设计系统颜色），避免领域包依赖 DesignSystem。
public enum PurchaseOrderTone: Equatable, Sendable {
    case success
    case warning
    case info
    case danger
    case neutral
}

/// 采购订单视图模式：待办采购按任务队列展示，全部采购按订单状态检索。
public enum PurchaseOrderViewMode: String, Sendable, Equatable, CaseIterable {
    case pending
    case all

    /// 页面大标题。
    public var title: String {
        switch self {
        case .pending: "待办采购"
        case .all: "全部采购"
        }
    }

    /// 列表空态说明。
    public var emptyDescription: String {
        switch self {
        case .pending: "当前分类下暂无需要处理的采购订单"
        case .all: "当前没有符合条件的采购订单"
        }
    }
}

/// 采购类型。
public enum PurchaseOrderType: String, Sendable, Equatable, CaseIterable {
    case salesLinked = "SALES_LINKED"
    case stock = "STOCK"

    /// 完整展示文案。
    public var title: String {
        switch self {
        case .salesLinked: "销售关联采购"
        case .stock: "备货采购"
        }
    }

    /// 列表短标签文案。
    public var shortTitle: String {
        switch self {
        case .salesLinked: "关联"
        case .stock: "备货"
        }
    }
}

/// 采购产品模式。
public enum PurchaseOrderProductMode: String, Sendable, Equatable, CaseIterable {
    case catalog = "CATALOG"
    case custom = "CUSTOM"
    case mixed = "MIXED"

    /// 展示文案。
    public var title: String {
        switch self {
        case .catalog: "产品库"
        case .custom: "自定义"
        case .mixed: "混合"
        }
    }
}

/// 采购订单状态（持久化 orderStatus）。
public enum PurchaseOrderOrderStatus: String, Sendable, Equatable, CaseIterable {
    case pendingReview = "PENDING_REVIEW"
    case confirmed = "CONFIRMED"
    case completed = "COMPLETED"
    case cancelled = "CANCELLED"

    /// 展示文案。
    public var title: String {
        switch self {
        case .pendingReview: "采购审核中"
        case .confirmed: "已确认"
        case .completed: "已完成"
        case .cancelled: "已取消"
        }
    }
}

/// 采购履约状态。
public enum PurchaseOrderFulfillmentStatus: String, Sendable, Equatable, CaseIterable {
    case ordered = "ORDERED"
    case preparing = "PREPARING"
    case partiallyShipped = "PARTIALLY_SHIPPED"
    case shipped = "SHIPPED"
    case signed = "SIGNED"

    /// 展示文案：`SIGNED` 在采购语境表示已入仓，避免与销售订单「已签收」混淆。
    public var title: String {
        switch self {
        case .ordered: "已下单"
        case .preparing: "备货中"
        case .partiallyShipped: "部分发货"
        case .shipped: "已发货"
        case .signed: "已入仓"
        }
    }
}

/// 采购付款状态。
public enum PurchaseOrderPaymentStatus: String, Sendable, Equatable, CaseIterable {
    case unpaid = "UNPAID"
    case partiallyPaid = "PARTIALLY_PAID"
    case paid = "PAID"

    /// 展示文案。
    public var title: String {
        switch self {
        case .unpaid: "未付款"
        case .partiallyPaid: "部分付款"
        case .paid: "已付清"
        }
    }
}

/// 列表状态筛选：待办任务与全部订单状态共用一个可收敛的选择枚举。
public enum PurchaseOrderStatusSelection: String, Sendable, Equatable, CaseIterable, Identifiable {
    case all = "ALL"
    case awaitingReview = "AWAITING_REVIEW"
    case awaitingShipment = "AWAITING_SHIPMENT"
    case awaitingWarehouse = "AWAITING_WAREHOUSE"
    case awaitingPayment = "AWAITING_PAYMENT"
    case pendingReview = "PENDING_REVIEW"
    case confirmed = "CONFIRMED"
    case completed = "COMPLETED"
    case cancelled = "CANCELLED"

    public var id: String { rawValue }

    /// 待办采购可选任务（无「全部待办」）。
    public static let pendingOptions: [PurchaseOrderStatusSelection] = [
        .awaitingReview,
        .awaitingShipment,
        .awaitingWarehouse,
        .awaitingPayment,
    ]

    /// 全部采购可选订单状态。
    public static let allOptions: [PurchaseOrderStatusSelection] = [
        .all,
        .pendingReview,
        .confirmed,
        .completed,
        .cancelled,
    ]

    /// 当前视图模式下的有序选项。
    public static func options(for viewMode: PurchaseOrderViewMode) -> [PurchaseOrderStatusSelection] {
        switch viewMode {
        case .pending: pendingOptions
        case .all: allOptions
        }
    }

    /// 默认状态：待办采购默认「待发货」，全部采购默认「全部采购」。
    public static func defaultSelection(for viewMode: PurchaseOrderViewMode) -> PurchaseOrderStatusSelection {
        switch viewMode {
        case .pending: .awaitingShipment
        case .all: .all
        }
    }

    /// 是否为当前视图模式允许的筛选。
    public func isValid(for viewMode: PurchaseOrderViewMode) -> Bool {
        Self.options(for: viewMode).contains(self)
    }

    /// 状态展示文案。
    public func title(in viewMode: PurchaseOrderViewMode) -> String {
        switch self {
        case .all:
            return viewMode == .pending ? "全部待办" : "全部采购"
        case .awaitingReview: return "采购审核中"
        case .awaitingShipment: return "待发货"
        case .awaitingWarehouse: return "待入仓"
        case .awaitingPayment: return "待付款"
        case .pendingReview: return "采购审核中"
        case .confirmed: return "已确认"
        case .completed: return "已完成"
        case .cancelled: return "已取消"
        }
    }

    /// 待办任务对应的网络枚举；非待办任务返回 nil。
    var pendingTaskValue: PurchaseOrderPendingTaskValue? {
        switch self {
        case .awaitingReview: .awaitingReview
        case .awaitingShipment: .awaitingShipment
        case .awaitingWarehouse: .awaitingWarehouse
        case .awaitingPayment: .awaitingPayment
        default: nil
        }
    }

    /// 订单状态对应的网络枚举；非订单状态返回 nil。
    var orderStatusValue: PurchaseOrderOrderStatusValue? {
        switch self {
        case .pendingReview: .pendingReview
        case .confirmed: .confirmed
        case .completed: .completed
        case .cancelled: .cancelled
        default: nil
        }
    }
}

/// 供应商筛选项（来自 `service_provider.supplier` 字典）。
public struct PurchaseOrderSupplierOption: Equatable, Sendable, Identifiable, Hashable {
    public let value: String
    public let label: String
    public let isEnabled: Bool

    public var id: String { value }

    public init(value: String, label: String, isEnabled: Bool) {
        self.value = value
        self.label = label
        self.isEnabled = isEnabled
    }

    /// 筛选胶囊展示文案；停用项保留并标注停用。
    public var title: String {
        isEnabled ? label : "\(label)（已停用）"
    }
}

/// 仓库字典选项（`mainland.warehouse` 等）。
public struct PurchaseOrderWarehouseOption: Equatable, Sendable, Identifiable, Hashable {
    public let value: String
    public let label: String
    public let isEnabled: Bool

    public var id: String { value }

    public init(value: String, label: String, isEnabled: Bool) {
        self.value = value
        self.label = label
        self.isEnabled = isEnabled
    }
}

/// 付款方式字典选项（`payment.method`）。
public struct PurchaseOrderPaymentMethodOption: Equatable, Sendable, Identifiable, Hashable {
    public let value: String
    public let label: String
    public let isEnabled: Bool

    public var id: String { value }

    public init(value: String, label: String, isEnabled: Bool) {
        self.value = value
        self.label = label
        self.isEnabled = isEnabled
    }
}

/// 采购订单列表筛选条件。
public struct PurchaseOrderFilter: Equatable, Sendable {
    public var keyword: String
    public var statusSelection: PurchaseOrderStatusSelection
    public var supplier: PurchaseOrderSupplierOption?
    public var purchaseType: PurchaseOrderType?
    public var fulfillmentStatus: PurchaseOrderFulfillmentStatus?
    public var paymentStatus: PurchaseOrderPaymentStatus?
    /// 采购日期起（含），YYYY-MM-DD。
    public var orderDateFrom: String?
    /// 采购日期止（含），YYYY-MM-DD。
    public var orderDateTo: String?

    public init(
        viewMode: PurchaseOrderViewMode,
        keyword: String = "",
        statusSelection: PurchaseOrderStatusSelection? = nil,
        supplier: PurchaseOrderSupplierOption? = nil,
        purchaseType: PurchaseOrderType? = nil,
        fulfillmentStatus: PurchaseOrderFulfillmentStatus? = nil,
        paymentStatus: PurchaseOrderPaymentStatus? = nil,
        orderDateFrom: String? = nil,
        orderDateTo: String? = nil
    ) {
        self.keyword = keyword
        self.statusSelection = statusSelection ?? .defaultSelection(for: viewMode)
        self.supplier = supplier
        self.purchaseType = purchaseType
        self.fulfillmentStatus = fulfillmentStatus
        self.paymentStatus = paymentStatus
        self.orderDateFrom = orderDateFrom
        self.orderDateTo = orderDateTo
    }

    /// 当前视图默认筛选。
    public static func defaults(for viewMode: PurchaseOrderViewMode) -> PurchaseOrderFilter {
        PurchaseOrderFilter(viewMode: viewMode)
    }

    /// 去除首尾空白并按服务端上限截断的关键字。
    public var trimmedKeyword: String {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        return String(trimmed.prefix(PurchaseOrderLimits.maxKeywordLength))
    }

    /// 日期范围是否合法。
    public var isDateRangeValid: Bool {
        guard let orderDateFrom, let orderDateTo, !orderDateFrom.isEmpty, !orderDateTo.isEmpty else {
            return true
        }
        return orderDateFrom <= orderDateTo
    }

    /// 已选筛选数量（状态非默认 + 供应商 + 类型 + 履约 + 付款 + 日期），用于筛选按钮角标。
    public func activeFilterCount(for viewMode: PurchaseOrderViewMode) -> Int {
        var count = statusSelection == .defaultSelection(for: viewMode) ? 0 : 1
        if supplier != nil { count += 1 }
        if purchaseType != nil { count += 1 }
        if fulfillmentStatus != nil { count += 1 }
        if paymentStatus != nil { count += 1 }
        if orderDateFrom != nil || orderDateTo != nil { count += 1 }
        return count
    }

    /// 是否存在任意已选筛选（含关键字）。
    public func hasAnyFilter(for viewMode: PurchaseOrderViewMode) -> Bool {
        !trimmedKeyword.isEmpty || activeFilterCount(for: viewMode) > 0
    }
}

/// 采购订单接口输入上限。
public enum PurchaseOrderLimits {
    /// 关键字最大长度。
    public static let maxKeywordLength = 128
    /// 列表默认每页条数。
    public static let defaultPageSize = 20
    /// 列表最大每页条数。
    public static let maxPageSize = 100
}

/// 采购订单列表查询参数：待办只传 `pendingTask`，全部只传 `orderStatus`，两者互斥。
public struct PurchaseOrderListQuery: Equatable, Sendable {
    public let viewMode: PurchaseOrderViewMode
    public let statusSelection: PurchaseOrderStatusSelection
    public let keyword: String?
    public let supplierValue: String?
    public let purchaseType: PurchaseOrderType?
    public let fulfillmentStatus: PurchaseOrderFulfillmentStatus?
    public let paymentStatus: PurchaseOrderPaymentStatus?
    public let orderDateFrom: String?
    public let orderDateTo: String?
    public let page: Int
    public let pageSize: Int

    public init(
        viewMode: PurchaseOrderViewMode,
        filter: PurchaseOrderFilter,
        page: Int,
        pageSize: Int = PurchaseOrderLimits.defaultPageSize
    ) {
        let selection = filter.statusSelection.isValid(for: viewMode)
            ? filter.statusSelection
            : .defaultSelection(for: viewMode)
        let keyword = filter.trimmedKeyword
        let dates = Self.normalizedDates(from: filter.orderDateFrom, to: filter.orderDateTo)
        self.viewMode = viewMode
        self.statusSelection = selection
        self.keyword = keyword.isEmpty ? nil : keyword
        self.supplierValue = filter.supplier?.value
        self.purchaseType = filter.purchaseType
        self.fulfillmentStatus = filter.fulfillmentStatus
        self.paymentStatus = filter.paymentStatus
        self.orderDateFrom = dates.from
        self.orderDateTo = dates.to
        self.page = max(page, 1)
        self.pageSize = min(max(pageSize, 1), PurchaseOrderLimits.maxPageSize)
    }

    static func normalizedDates(from: String?, to: String?) -> (from: String?, to: String?) {
        let normalizedFrom = normalizedDate(from)
        let normalizedTo = normalizedDate(to)
        if let normalizedFrom, let normalizedTo, normalizedFrom > normalizedTo {
            return (nil, nil)
        }
        return (normalizedFrom, normalizedTo)
    }

    private static func normalizedDate(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

/// 状态计数查询参数：排除状态选择与分页，保留其余筛选。
public struct PurchaseOrderCountsQuery: Equatable, Sendable {
    public let viewMode: PurchaseOrderViewMode
    public let keyword: String?
    public let supplierValue: String?
    public let purchaseType: PurchaseOrderType?
    public let fulfillmentStatus: PurchaseOrderFulfillmentStatus?
    public let paymentStatus: PurchaseOrderPaymentStatus?
    public let orderDateFrom: String?
    public let orderDateTo: String?

    public init(viewMode: PurchaseOrderViewMode, filter: PurchaseOrderFilter) {
        let keyword = filter.trimmedKeyword
        let dates = PurchaseOrderListQuery.normalizedDates(from: filter.orderDateFrom, to: filter.orderDateTo)
        self.viewMode = viewMode
        self.keyword = keyword.isEmpty ? nil : keyword
        self.supplierValue = filter.supplier?.value
        self.purchaseType = filter.purchaseType
        self.fulfillmentStatus = filter.fulfillmentStatus
        self.paymentStatus = filter.paymentStatus
        self.orderDateFrom = dates.from
        self.orderDateTo = dates.to
    }
}

/// 采购订单相关操作人。
public struct PurchaseOrderActor: Equatable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let avatarURL: String

    /// 展示名兜底。
    public var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "未知人员" : trimmed
    }

    /// 无头像首字。
    public var initial: String {
        String(displayName.prefix(1))
    }
}

/// 供应商来源。
public enum PurchaseOrderSupplierSource: String, Sendable, Equatable {
    case dictionary = "DICTIONARY"
    case customText = "CUSTOM_TEXT"
}

/// 采购单供应商快照。
public struct PurchaseOrderSupplier: Equatable, Sendable {
    public let source: PurchaseOrderSupplierSource
    public let value: String?
    public let label: String
    public let effectiveEnabled: Bool

    /// 是否为字典供应商且启用。
    public var isEnabledDictionarySupplier: Bool {
        source == .dictionary && effectiveEnabled
    }
}

/// 采购产品预览主图引用；实际内容需携带 Bearer 下载。
public struct PurchaseOrderLineImage: Equatable, Sendable {
    public let mediaID: String
    public let contentURL: String
}

/// 采购单产品预览。
public struct PurchaseOrderLinePreview: Equatable, Sendable, Identifiable {
    public let lineID: String
    public let productName: String
    public let mainImage: PurchaseOrderLineImage?

    public var id: String { lineID }
}

/// 采购单产品摘要。
public struct PurchaseOrderLineSummary: Equatable, Sendable {
    public let lineCount: Int
    public let totalQuantity: Int
    public let previews: [PurchaseOrderLinePreview]

    /// 最多展示 3 张主图。
    public static let maxVisibleImages = 3

    /// 有图预览项（最多前 3 张）。
    public var visibleImages: [PurchaseOrderLinePreview] {
        Array(previews.filter { $0.mainImage != nil }.prefix(Self.maxVisibleImages))
    }

    /// 超出前 3 张的图片数量。
    public var hiddenImageCount: Int {
        max(previews.filter { $0.mainImage != nil }.count - Self.maxVisibleImages, 0)
    }

    /// 列表概要文案。
    public var summaryText: String {
        "共 \(lineCount) 项 · 共 \(totalQuantity) 件"
    }
}

/// 列表付款记录摘要。
public struct PurchaseOrderPaymentRecordSummary: Equatable, Sendable {
    public let totalCount: Int
    public let count: Int
}

/// 列表单据摘要。
public struct PurchaseOrderDocumentSummary: Equatable, Sendable {
    public let count: Int
}

/// 列表变更记录摘要。
public struct PurchaseOrderChangeSummary: Equatable, Sendable {
    public let statusCount: Int
    public let amountCount: Int

    /// 合并变更条数。
    public var totalCount: Int { statusCount + amountCount }
}

/// 采购审核驳回信息。
public struct PurchaseOrderRejection: Equatable, Sendable {
    public let rejectedAt: Date
    public let rejectedBy: PurchaseOrderActor
    public let reason: String
}

/// 采购审核结果摘要。
public struct PurchaseOrderReviewSummary: Equatable, Sendable {
    public enum Decision: String, Sendable, Equatable {
        case approved = "APPROVED"
        case rejected = "REJECTED"

        public var title: String {
            switch self {
            case .approved: "审核通过"
            case .rejected: "审核驳回"
            }
        }
    }

    public let decision: Decision
    public let reviewedAt: Date
    public let reviewedBy: PurchaseOrderActor
    public let reason: String
}

/// 列表采购订单条目。
public struct PurchaseOrderListItem: Equatable, Sendable, Identifiable {
    public let id: String
    public let orderNo: String
    public let purchaseType: PurchaseOrderType
    public let productMode: PurchaseOrderProductMode
    public let salesOrderNo: String?
    public let customerName: String?
    public let supplier: PurchaseOrderSupplier
    public let createdBy: PurchaseOrderActor
    public let lineSummary: PurchaseOrderLineSummary
    public let orderDate: String
    public let currencyCode: String
    public let purchaseTotalAmount: String
    public let depositDueAmount: String
    public let balanceDueAmount: String
    public let paidAmount: String
    public let outstandingAmount: String
    public let orderStatus: PurchaseOrderOrderStatus
    public let fulfillmentStatus: PurchaseOrderFulfillmentStatus
    public let paymentStatus: PurchaseOrderPaymentStatus
    public let shippingMarkText: String?
    public let shippingMarks: [String]
    public let partCount: Int
    public let shippedPartCount: Int
    public let pendingPartCount: Int
    public let warehouseReceivedPartCount: Int
    public let pendingWarehousePartCount: Int
    public let remark: String?
    public let version: Int
    public let createdAt: Date
    public let updatedAt: Date
    public let paymentRecordSummary: PurchaseOrderPaymentRecordSummary
    public let documentSummary: PurchaseOrderDocumentSummary
    public let changeSummary: PurchaseOrderChangeSummary
    public let reviewSummary: PurchaseOrderReviewSummary?
    public let rejection: PurchaseOrderRejection?

    /// 是否已被审核驳回（已取消且存在驳回记录）。
    public var isRejected: Bool {
        rejection != nil
    }

    /// 来源销售单展示文案：无来源显示「独立备货」。
    public var sourceSalesOrderText: String {
        let trimmed = salesOrderNo?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? "独立备货" : trimmed
    }

    /// 客户展示文案：无来源显示不关联销售客户。
    public var customerDisplayName: String {
        let trimmed = customerName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? "不关联销售客户" : trimmed
    }

    /// 货件进度文案。
    public var shipmentProgressText: String {
        "已发 \(shippedPartCount)/\(partCount) 件 · 已入 \(warehouseReceivedPartCount)/\(partCount) 件"
    }

    /// 唛头展示：优先 `shippingMarks` 多行，否则回退基础唛头。
    public var shippingMarksDisplay: [String] {
        let values = shippingMarks
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if !values.isEmpty {
            return values
        }
        let base = shippingMarkText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return base.isEmpty ? [] : [base]
    }
}

/// 采购订单列表分页结果。
public struct PurchaseOrderPage: Equatable, Sendable {
    public let items: [PurchaseOrderListItem]
    public let page: Int
    public let pageSize: Int
    public let total: Int
}

/// 状态计数（待办返回四任务，全部返回 ALL/订单状态等）。
public struct PurchaseOrderStatusCounts: Equatable, Sendable {
    public let viewMode: PurchaseOrderViewMode
    public let counts: [PurchaseOrderStatusSelection: Int]

    /// 取某筛选计数，缺省为 0。
    public func count(for selection: PurchaseOrderStatusSelection) -> Int {
        counts[selection] ?? 0
    }
}

/// 订单金额集合。
public struct PurchaseOrderAmounts: Equatable, Sendable {
    public let lineSubtotalAmount: String
    public let purchaseTotalAmount: String
    public let depositDueAmount: String
    public let balanceDueAmount: String
    public let paidAmount: String
    public let outstandingAmount: String
}

/// 采购明细行属性。
public struct PurchaseOrderLineAttribute: Equatable, Sendable, Identifiable {
    public let title: String
    public let value: String

    public var id: String { "\(title)|\(value)" }
}

/// 采购明细行类型。
public enum PurchaseOrderLineType: String, Sendable, Equatable, CaseIterable {
    case catalog = "CATALOG"
    case custom = "CUSTOM"

    /// 展示文案。
    public var title: String {
        switch self {
        case .catalog: "产品库"
        case .custom: "自定义"
        }
    }
}

/// 采购订单明细行。
public struct PurchaseOrderLineItem: Equatable, Sendable, Identifiable {
    public let id: String
    public let lineNumber: Int
    public let lineType: PurchaseOrderLineType
    public let productID: String?
    public let sourceSalesOrderLineID: String?
    public let productNo: String?
    public let productName: String
    public let attributes: [PurchaseOrderLineAttribute]
    public let description: String?
    public let referencePurchaseUnitPriceAmount: String
    public let actualPurchaseUnitPriceAmount: String
    public let quantity: Int
    public let lineTotalAmount: String

    /// 实际采购价与参考价是否不同（按 Decimal 比较）。
    public var hasReferencePriceDifference: Bool {
        guard
            let reference = PurchaseOrdersFormatting.parseDecimal(referencePurchaseUnitPriceAmount),
            let actual = PurchaseOrdersFormatting.parseDecimal(actualPurchaseUnitPriceAmount)
        else {
            return false
        }
        return reference != actual
    }
}

/// 货件状态。
public enum PurchaseOrderPartStatus: String, Sendable, Equatable {
    case pendingReview = "PENDING_REVIEW"
    case active = "ACTIVE"
    case cancelled = "CANCELLED"

    /// 展示文案。
    public var title: String {
        switch self {
        case .pendingReview: "待审核"
        case .active: "生效"
        case .cancelled: "已取消"
        }
    }
}

/// 货件分配项。
public struct PurchaseOrderPartItem: Equatable, Sendable, Identifiable {
    public let purchaseOrderLineID: String
    public let lineNumber: Int
    public let quantity: Int

    public var id: String { "\(purchaseOrderLineID)-\(lineNumber)" }
}

/// 采购货件。
public struct PurchaseOrderPart: Equatable, Sendable, Identifiable {
    public let id: String
    public let shipmentNo: String?
    public let partNumber: Int
    public let status: PurchaseOrderPartStatus
    public let shippingMarkText: String?
    public let shippingMarkSuffix: String?
    public let shippedAt: Date?
    public let shippedBy: PurchaseOrderActor?
    public let shipmentRecordedAt: Date?
    public let shipmentRemark: String?
    public let trackingNo: String?
    public let destinationWarehouseValue: String?
    public let warehouseReceivedAt: Date?
    public let warehouseReceivedBy: PurchaseOrderActor?
    public let warehouseRecordedAt: Date?
    public let warehouseRemark: String?
    public let items: [PurchaseOrderPartItem]

    /// 展示名称：永久货件编号为空时回退货件序号。
    public var displayNo: String {
        let value = shipmentNo?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return value.isEmpty ? "货件 #\(partNumber)" : value
    }

    /// 货件分配数量摘要。
    public var itemsSummary: String {
        items
            .sorted { $0.lineNumber < $1.lineNumber }
            .map { "第\($0.lineNumber)行 × \($0.quantity)" }
            .joined(separator: " · ")
    }
}

/// 采购付款类型。
public enum PurchaseOrderPaymentType: String, Sendable, Equatable, CaseIterable {
    case deposit = "DEPOSIT"
    case balance = "BALANCE"
    case other = "OTHER"

    /// 展示文案。
    public var title: String {
        switch self {
        case .deposit: "定金"
        case .balance: "余额"
        case .other: "其他"
        }
    }
}

/// 采购实际付款记录。
public struct PurchaseOrderPayment: Equatable, Sendable, Identifiable {
    public let id: String
    public let paymentType: PurchaseOrderPaymentType
    public let amount: String
    public let paidAt: Date
    public let paymentMethod: String
    public let remark: String?
    public let createdBy: PurchaseOrderActor
    public let createdAt: Date
    public let voidedAt: Date?
    public let voidedBy: PurchaseOrderActor?
    public let voidReason: String?

    /// 是否已作废。
    public var isVoided: Bool { voidedAt != nil }
}

/// 采购单据类型。
public enum PurchaseOrderDocumentType: String, Sendable, Equatable, CaseIterable {
    case paymentVoucher = "PAYMENT_VOUCHER"
    case orderIssuanceVoucher = "ORDER_ISSUANCE_VOUCHER"
    case deliveryReceipt = "DELIVERY_RECEIPT"

    /// 展示文案，与契约/Web 一致。
    public var title: String {
        switch self {
        case .paymentVoucher: "付款凭证"
        case .orderIssuanceVoucher: "订单发出凭证"
        case .deliveryReceipt: "交付收款"
        }
    }
}

/// 采购单据媒体类型。
public enum PurchaseOrderDocumentMediaType: String, Sendable, Equatable, CaseIterable {
    case image = "IMAGE"
    case video = "VIDEO"
    case document = "DOCUMENT"
}

/// 采购单单据。
public struct PurchaseOrderDocument: Equatable, Sendable, Identifiable {
    public let id: String
    public let mediaAssetID: String
    public let paymentID: String?
    public let documentType: PurchaseOrderDocumentType
    public let title: String?
    public let remark: String?
    public let originalFilename: String
    public let mimeType: String?
    public let mediaType: PurchaseOrderDocumentMediaType
    public let sizeBytes: String?
    public let contentURL: String
    public let createdBy: PurchaseOrderActor
    public let createdAt: Date
    public let detachedAt: Date?
    public let detachedBy: PurchaseOrderActor?

    /// 是否已解除关联。
    public var isDetached: Bool { detachedAt != nil }

    /// 单据展示名称：标题为空回退原始文件名。
    public var displayTitle: String {
        let trimmed = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !trimmed.isEmpty {
            return trimmed
        }
        let filename = originalFilename.trimmingCharacters(in: .whitespacesAndNewlines)
        return filename.isEmpty ? "未命名单据" : filename
    }
}

/// 采购状态变更历史维度。
public enum PurchaseOrderStatusDimension: String, Sendable, Equatable, CaseIterable {
    case order = "ORDER"
    case fulfillment = "FULFILLMENT"
    case payment = "PAYMENT"

    /// 展示文案。
    public var title: String {
        switch self {
        case .order: "订单状态"
        case .fulfillment: "履约状态"
        case .payment: "付款状态"
        }
    }
}

/// 采购状态变更历史。
public struct PurchaseOrderStatusHistory: Equatable, Sendable, Identifiable {
    public let id: String
    public let dimension: PurchaseOrderStatusDimension
    public let fromStatus: String
    public let toStatus: String
    public let reason: String
    public let changedBy: PurchaseOrderActor
    public let changedAt: Date
}

/// 金额修订行级变更。
public struct PurchaseOrderAmountRevisionLineChange: Equatable, Sendable, Identifiable {
    public let lineID: String
    public let lineNumber: Int
    public let productName: String
    public let productNo: String?
    public let quantity: Int
    public let oldUnitPriceAmount: String
    public let newUnitPriceAmount: String
    public let oldLineTotalAmount: String
    public let newLineTotalAmount: String

    public var id: String { "\(lineID)-\(lineNumber)" }
}

/// 采购金额修订记录。
public struct PurchaseOrderAmountRevision: Equatable, Sendable, Identifiable {
    public let id: String
    public let oldLineSubtotalAmount: String
    public let oldPurchaseTotalAmount: String
    public let oldDepositDueAmount: String
    public let oldBalanceDueAmount: String
    public let newLineSubtotalAmount: String
    public let newPurchaseTotalAmount: String
    public let newDepositDueAmount: String
    public let newBalanceDueAmount: String
    public let lineChanges: [PurchaseOrderAmountRevisionLineChange]
    public let reason: String
    public let changedBy: PurchaseOrderActor
    public let changedAt: Date
}

/// 来源销售订单快照。
public struct PurchaseOrderSourceSalesOrder: Equatable, Sendable {
    public let id: String
    public let orderNo: String
    public let customerName: String
    public let issuerPrefix: String?
}

/// 收款人账户（只读展示）。
public struct PurchaseOrderPaymentRecipientAccount: Equatable, Sendable, Identifiable {
    public let id: String
    public let paymentMethod: String
    public let recipientName: String
    public let qrContentURL: String?
    public let bankName: String?
    public let bankAccount: String?
    public let bankBranch: String?

    /// 付款方式文案。
    public var paymentMethodTitle: String {
        switch paymentMethod {
        case "ALIPAY": "支付宝"
        case "WECHAT": "微信"
        case "BANK_TRANSFER": "银行转账"
        default: paymentMethod
        }
    }
}

/// 收款人资料。
public struct PurchaseOrderPaymentRecipientProfile: Equatable, Sendable {
    public let id: String
    public let version: Int
    public let accounts: [PurchaseOrderPaymentRecipientAccount]
}

/// 采购订单完整详情。
public struct PurchaseOrderDetail: Equatable, Sendable, Identifiable {
    public let id: String
    public let orderNo: String
    public let purchaseType: PurchaseOrderType
    public let productMode: PurchaseOrderProductMode
    public let salesOrderNo: String?
    public let customerName: String?
    public let supplier: PurchaseOrderSupplier
    public let createdBy: PurchaseOrderActor
    public let lineSummary: PurchaseOrderLineSummary
    public let orderDate: String
    public let currencyCode: String
    public let orderStatus: PurchaseOrderOrderStatus
    public let fulfillmentStatus: PurchaseOrderFulfillmentStatus
    public let paymentStatus: PurchaseOrderPaymentStatus
    public let shippingMarkText: String?
    public let shippingMarks: [String]
    public let partCount: Int
    public let shippedPartCount: Int
    public let pendingPartCount: Int
    public let warehouseReceivedPartCount: Int
    public let pendingWarehousePartCount: Int
    public let remark: String?
    public let version: Int
    public let createdAt: Date
    public let updatedAt: Date
    public let paymentRecordSummary: PurchaseOrderPaymentRecordSummary
    public let documentSummary: PurchaseOrderDocumentSummary
    public let changeSummary: PurchaseOrderChangeSummary
    public let reviewSummary: PurchaseOrderReviewSummary?
    public let rejection: PurchaseOrderRejection?
    public let paymentRecipientProfile: PurchaseOrderPaymentRecipientProfile?
    public let parts: [PurchaseOrderPart]
    public let sourceSalesOrder: PurchaseOrderSourceSalesOrder?
    public let amounts: PurchaseOrderAmounts
    public let lines: [PurchaseOrderLineItem]
    public let payments: [PurchaseOrderPayment]
    public let documents: [PurchaseOrderDocument]
    public let statusHistory: [PurchaseOrderStatusHistory]
    public let amountRevisions: [PurchaseOrderAmountRevision]

    /// 是否已被审核驳回。
    public var isRejected: Bool { rejection != nil }

    /// 有效单据（未解除）。
    public var activeDocuments: [PurchaseOrderDocument] {
        documents.filter { !$0.isDetached }
    }

    /// 已解除单据。
    public var detachedDocuments: [PurchaseOrderDocument] {
        documents.filter(\.isDetached)
    }

    /// 来源销售单展示文案。
    public var sourceSalesOrderDisplayNo: String {
        if let sourceSalesOrder {
            return sourceSalesOrder.orderNo
        }
        let trimmed = salesOrderNo?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? "独立备货" : trimmed
    }

    /// 客户展示文案。
    public var customerDisplayName: String {
        if let sourceSalesOrder, !sourceSalesOrder.customerName.isEmpty {
            return sourceSalesOrder.customerName
        }
        let trimmed = customerName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? "不关联销售客户" : trimmed
    }

    /// 唛头列表。
    public var shippingMarksDisplay: [String] {
        let values = shippingMarks
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if !values.isEmpty {
            return values
        }
        let base = shippingMarkText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return base.isEmpty ? [] : [base]
    }
}

/// 采购 Phase 2 表单/状态校验失败（仅承载可直接展示的中文原因）。
public struct PurchaseOrderValidationError: Error, Equatable, Sendable {
    public let message: String

    public init(message: String) {
        self.message = message
    }
}

/// 工厂发货单个货件提交配置。
public struct PurchaseOrderFactoryShipmentPartSubmission: Equatable, Sendable {
    public let partID: String
    public let destinationWarehouseValue: String
    public let trackingNo: String?

    public init(
        partID: String,
        destinationWarehouseValue: String,
        trackingNo: String? = nil
    ) {
        self.partID = partID
        self.destinationWarehouseValue = destinationWarehouseValue
        self.trackingNo = trackingNo
    }
}

/// 采购单工厂发货提交载荷（单采购单维度，携带详情版本）。
public struct PurchaseOrderFactoryShipmentSubmission: Equatable, Sendable {
    public let expectedVersion: Int
    public let parts: [PurchaseOrderFactoryShipmentPartSubmission]
    public let reason: String?

    public init(
        expectedVersion: Int,
        parts: [PurchaseOrderFactoryShipmentPartSubmission],
        reason: String? = nil
    ) {
        self.expectedVersion = expectedVersion
        self.parts = parts
        self.reason = reason
    }
}

/// 采购单仓库收货提交载荷。
public struct PurchaseOrderWarehouseReceiptSubmission: Equatable, Sendable {
    public let expectedVersion: Int
    public let partIDs: [String]
    public let receivedAt: Date?
    public let remark: String?

    public init(
        expectedVersion: Int,
        partIDs: [String],
        receivedAt: Date? = nil,
        remark: String? = nil
    ) {
        self.expectedVersion = expectedVersion
        self.partIDs = partIDs
        self.receivedAt = receivedAt
        self.remark = remark
    }
}

/// 采购单工厂发货结果摘要（销售联动状态以服务端返回为准）。
public struct PurchaseOrderFactoryShipmentResult: Equatable, Sendable {
    public let changedPurchaseOrderCount: Int
    public let alreadySatisfiedCount: Int
    public let remainingPendingShipmentCount: Int
    /// 关联销售订单是否已推进至陆运中；nil 表示服务端未返回销售联动信息。
    public let salesOrderAdvanced: Bool?

    /// 成功提示文案（覆盖本次变更、幂等回放与销售联动结果）。
    public var successMessage: String {
        if changedPurchaseOrderCount == 0 {
            return alreadySatisfiedCount > 0
                ? "所选货件已发货，无需重复提交"
                : "工厂发货状态已是最新"
        }
        guard let salesOrderAdvanced else {
            return "所选货件已发货"
        }
        if salesOrderAdvanced {
            return "所选货件已发货，关联销售订单已进入陆运中"
        }
        return "所选货件已发货，关联销售订单仍有 \(remainingPendingShipmentCount) 张采购单待发货"
    }
}

/// 采购订单展示规则：状态语义色、主状态胶囊与历史文案。
public enum PurchaseOrdersPresentation {
    /// 订单状态胶囊；存在驳回记录时显示「已驳回」。
    public static func orderStatus(
        _ status: PurchaseOrderOrderStatus,
        isRejected: Bool = false
    ) -> (title: String, tone: PurchaseOrderTone) {
        if isRejected {
            return ("已驳回", .danger)
        }
        let tone: PurchaseOrderTone = switch status {
        case .pendingReview: .warning
        case .confirmed: .success
        case .completed: .success
        case .cancelled: .neutral
        }
        return (status.title, tone)
    }

    /// 履约状态胶囊。
    public static func fulfillmentStatus(
        _ status: PurchaseOrderFulfillmentStatus
    ) -> (title: String, tone: PurchaseOrderTone) {
        let tone: PurchaseOrderTone = switch status {
        case .ordered: .info
        case .preparing, .partiallyShipped: .warning
        case .shipped: .info
        case .signed: .success
        }
        return (status.title, tone)
    }

    /// 付款状态胶囊。
    public static func paymentStatus(
        _ status: PurchaseOrderPaymentStatus
    ) -> (title: String, tone: PurchaseOrderTone) {
        let tone: PurchaseOrderTone = switch status {
        case .unpaid: .danger
        case .partiallyPaid: .warning
        case .paid: .success
        }
        return (status.title, tone)
    }

    /// 列表主状态（订单状态/驳回）。
    public static func primaryStatus(for item: PurchaseOrderListItem) -> (title: String, tone: PurchaseOrderTone) {
        orderStatus(item.orderStatus, isRejected: item.isRejected)
    }

    /// 单据类型徽标语气。
    public static func documentTypeTone(_ type: PurchaseOrderDocumentType) -> PurchaseOrderTone {
        switch type {
        case .paymentVoucher: .info
        case .orderIssuanceVoucher: .warning
        case .deliveryReceipt: .success
        }
    }
}
