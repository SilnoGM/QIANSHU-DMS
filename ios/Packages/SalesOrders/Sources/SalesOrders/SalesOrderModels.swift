import Foundation
import Networking

/// 销售订单领域错误：统一收敛网络/登录状态失败，供页面与模型区分会话失效、冲突与不存在。
///
/// 服务端结构化错误保留在 `apiError` 中；`userMessage` 可直接展示给用户，401 会触发
/// `AppSession.handleSessionExpiry()`，409 由页面刷新详情或列表后提示业务原因。
public enum SalesOrderError: Error, Sendable, Equatable {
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
                return "当前账号没有访问销售订单的权限"
            }
            return response.message
        case .network(let error):
            return error.userMessage
        case .missingToken:
            return "登录已失效，请重新登录"
        case .storage:
            return "无法读取登录状态，请重试"
        case .notConfigured:
            return "销售订单服务暂不可用，请稍后重试"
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

    /// 当前账号缺少权限（403）。
    public var isForbidden: Bool {
        apiError?.statusCode == 403
    }

    /// 订单不存在或已不可见（404）。
    public var isNotFound: Bool {
        apiError?.statusCode == 404
    }

    /// 状态已变化、版本冲突或业务规则拒绝（409）。
    public var isConflict: Bool {
        apiError?.statusCode == 409
    }
}

/// 状态语义色（App 层映射为 `QsStatusTagTone`），避免领域包依赖 DesignSystem。
public enum SalesOrderTone: Equatable, Sendable {
    case success
    case warning
    case info
    case danger
    case neutral
}

/// 销售订单视图模式：待办订单是任务队列，全部订单是检索档案。
public enum SalesOrderViewMode: String, Sendable, Equatable, CaseIterable {
    case pending
    case all

    /// 页面大标题。
    public var title: String {
        switch self {
        case .pending: "待办订单"
        case .all: "全部订单"
        }
    }

    /// 列表空态说明。
    public var emptyDescription: String {
        switch self {
        case .pending: "当前没有需要跟进的待办订单"
        case .all: "当前没有符合条件的销售订单"
        }
    }
}

/// 订单币种（服务端仅支持 TWD/MYR）。
public enum SalesOrderCurrency: String, Sendable, Equatable, CaseIterable, Identifiable {
    case twd = "TWD"
    case myr = "MYR"

    public var id: String { rawValue }

    /// 筛选与详情展示名称。
    public var title: String {
        switch self {
        case .twd: "TWD 新台币"
        case .myr: "MYR 马来西亚林吉特"
        }
    }
}

/// 订单状态（持久化 orderStatus）。
public enum SalesOrderStatus: String, Sendable, Equatable, CaseIterable {
    case draft = "DRAFT"
    case confirmed = "CONFIRMED"
    case pendingReconciliation = "PENDING_RECONCILIATION"
    case completed = "COMPLETED"
    case cancelled = "CANCELLED"
    case terminated = "TERMINATED"

    /// 展示文案与 Web 一致；`ALL` 视图不返回历史 DRAFT。
    public var title: String {
        switch self {
        case .draft: "草稿"
        case .confirmed: "已确认"
        case .pendingReconciliation: "待对账"
        case .completed: "已完成"
        case .cancelled: "已取消"
        case .terminated: "已终止"
        }
    }
}

/// 履约状态（顺序推进，`SIGNED` 为终点）。
public enum SalesOrderFulfillmentStatus: String, Sendable, Equatable, CaseIterable {
    case pending = "PENDING"
    case preparing = "PREPARING"
    case landTransit = "LAND_TRANSIT"
    case warehouseArrived = "WAREHOUSE_ARRIVED"
    case seaTransit = "SEA_TRANSIT"
    case signed = "SIGNED"

    /// 展示文案沿用 Web 待办分桶名称（待采购/待发货/待入仓/待装柜/待签收）。
    public var title: String {
        switch self {
        case .pending: "待采购"
        case .preparing: "待发货"
        case .landTransit: "待入仓"
        case .warehouseArrived: "待装柜"
        case .seaTransit: "待签收"
        case .signed: "已签收"
        }
    }
}

/// 付款状态（由服务端根据未作废实收与约定总额派生）。
public enum SalesOrderPaymentStatus: String, Sendable, Equatable, CaseIterable {
    case unpaid = "UNPAID"
    case partiallyPaid = "PARTIALLY_PAID"
    case paid = "PAID"

    /// 展示文案；契约描述把 PARTIALLY_PAID 误写为「已付」，这里以业务口径为准。
    public var title: String {
        switch self {
        case .unpaid: "未付款"
        case .partiallyPaid: "部分已付"
        case .paid: "已付清"
        }
    }
}

/// 列表状态分桶选择；与视图模式组合后由服务端生成单条 OR 谓词。
public enum SalesOrderStatusSelection: String, Sendable, Equatable, CaseIterable, Identifiable {
    case all = "ALL"
    case pending = "PENDING"
    case awaitingPurchaseReview = "AWAITING_PURCHASE_REVIEW"
    case preparing = "PREPARING"
    case landTransit = "LAND_TRANSIT"
    case warehouseArrived = "WAREHOUSE_ARRIVED"
    case seaTransit = "SEA_TRANSIT"
    case waitingPayment = "WAITING_PAYMENT"
    case confirmed = "CONFIRMED"
    case pendingReconciliation = "PENDING_RECONCILIATION"
    case cancelled = "CANCELLED"
    case completed = "COMPLETED"
    case terminated = "TERMINATED"

    public var id: String { rawValue }

    /// 待办视图可选分桶（包含服务端支持的全部待办起点）。
    public static let pendingOptions: [SalesOrderStatusSelection] = [
        .all,
        .pending,
        .awaitingPurchaseReview,
        .preparing,
        .landTransit,
        .warehouseArrived,
        .seaTransit,
        .waitingPayment,
    ]

    /// 全部订单可选正式状态（明确排除历史 DRAFT）。
    public static let allOptions: [SalesOrderStatusSelection] = [
        .all,
        .confirmed,
        .pendingReconciliation,
        .cancelled,
        .completed,
        .terminated,
    ]

    /// 当前视图模式下的有序筛选项。
    public static func options(for viewMode: SalesOrderViewMode) -> [SalesOrderStatusSelection] {
        switch viewMode {
        case .pending: pendingOptions
        case .all: allOptions
        }
    }

    /// 默认选中全部：待办页展示所有待跟进事项，全部页展示所有正式订单。
    public static func defaultSelection(for viewMode: SalesOrderViewMode) -> SalesOrderStatusSelection {
        _ = viewMode
        return .all
    }

    /// 是否是当前视图模式允许的分桶。
    public func isValid(for viewMode: SalesOrderViewMode) -> Bool {
        Self.options(for: viewMode).contains(self)
    }

    /// 分桶文案；`all` 在待办与全部视图含义不同。
    public func title(in viewMode: SalesOrderViewMode) -> String {
        switch self {
        case .all:
            return viewMode == .pending ? "全部待办" : "全部订单"
        case .pending: return "待采购"
        case .awaitingPurchaseReview: return "采购审核中"
        case .preparing: return "待发货"
        case .landTransit: return "待入仓"
        case .warehouseArrived: return "待装柜"
        case .seaTransit: return "待签收"
        case .waitingPayment: return "待收款"
        case .confirmed: return "已确认"
        case .pendingReconciliation: return "待对账"
        case .cancelled: return "已取消"
        case .completed: return "已完成"
        case .terminated: return "已终止"
        }
    }
}

/// 采购审核挂起原因（非持久化派生状态）。
public enum SalesOrderPurchaseHoldReason: String, Sendable, Equatable {
    case awaitingPurchaseReview = "AWAITING_PURCHASE_REVIEW"
}

/// 采购挂起信息：覆盖本单的审核中采购单数量。
public struct SalesOrderPurchaseHold: Equatable, Sendable {
    public let reason: SalesOrderPurchaseHoldReason
    public let pendingReviewOrderCount: Int

    public init(reason: SalesOrderPurchaseHoldReason, pendingReviewOrderCount: Int) {
        self.reason = reason
        self.pendingReviewOrderCount = pendingReviewOrderCount
    }

    /// 卡片/详情提示文案。
    public var message: String {
        "采购审核中 · \(pendingReviewOrderCount) 张采购单"
    }
}

/// 待对账完成挂起原因。
public enum SalesOrderCompletionHoldReason: String, Sendable, Equatable {
    case paymentIncomplete = "PAYMENT_INCOMPLETE"
    case reconciliationInProgress = "RECONCILIATION_IN_PROGRESS"
    case awaitingReconciliationCoverage = "AWAITING_RECONCILIATION_COVERAGE"

    /// 挂起原因文案。
    public var message: String {
        switch self {
        case .paymentIncomplete: "等待收齐款项"
        case .reconciliationInProgress: "对账中，尚有未核对入账明细"
        case .awaitingReconciliationCoverage: "等待对账批次覆盖"
        }
    }
}

/// 待对账挂起信息。
public struct SalesOrderCompletionHold: Equatable, Sendable {
    public let reason: SalesOrderCompletionHoldReason

    public init(reason: SalesOrderCompletionHoldReason) {
        self.reason = reason
    }

    /// 卡片/详情提示文案。
    public var message: String { reason.message }
}

/// 销售订单相关操作人/人员。
public struct SalesOrderPerson: Equatable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let avatarURL: String

    public init(id: String, name: String, avatarURL: String) {
        self.id = id
        self.name = name
        self.avatarURL = avatarURL
    }

    /// 无头像时的首字占位。
    public var initial: String {
        String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1))
    }
}

/// 订单列表产品主图信息；`contentURL` 仅作为标识参考，实际内容需携带 Bearer 另行下载。
public struct SalesOrderLineImage: Equatable, Sendable {
    public let mediaID: String
    public let contentURL: String

    public init(mediaID: String, contentURL: String) {
        self.mediaID = mediaID
        self.contentURL = contentURL
    }
}

/// 订单列表的产品行预览。
public struct SalesOrderLinePreview: Equatable, Sendable, Identifiable {
    public let lineID: String
    public let productName: String
    public let mainImage: SalesOrderLineImage?

    public var id: String { lineID }

    public init(lineID: String, productName: String, mainImage: SalesOrderLineImage?) {
        self.lineID = lineID
        self.productName = productName
        self.mainImage = mainImage
    }
}

/// 订单列表行摘要。
public struct SalesOrderLineSummary: Equatable, Sendable {
    public let lineCount: Int
    public let totalQuantity: Int
    public let catalogCount: Int
    public let customCount: Int
    public let previews: [SalesOrderLinePreview]

    public init(
        lineCount: Int,
        totalQuantity: Int,
        catalogCount: Int,
        customCount: Int,
        previews: [SalesOrderLinePreview]
    ) {
        self.lineCount = lineCount
        self.totalQuantity = totalQuantity
        self.catalogCount = catalogCount
        self.customCount = customCount
        self.previews = previews
    }

    /// 卡片最多展示的主图缩略图数量。
    public static let maxVisibleImages = 3

    /// 列表卡片展示的图片预览（最多前 3 张）。
    public var visibleImages: [SalesOrderLinePreview] {
        Array(previews.filter { $0.mainImage != nil }.prefix(Self.maxVisibleImages))
    }

    /// 超出前 3 张的图片数量。
    public var hiddenImageCount: Int {
        max(previews.filter { $0.mainImage != nil }.count - Self.maxVisibleImages, 0)
    }

    /// 数量概要文案。
    public var summaryText: String {
        "共 \(lineCount) 项 · 共 \(totalQuantity) 件"
    }
}

/// 单据类型。
public enum SalesOrderDocumentType: String, Sendable, Equatable, CaseIterable {
    case orderIssuanceVoucher = "ORDER_ISSUANCE_VOUCHER"
    case paymentVoucher = "PAYMENT_VOUCHER"
    case deliveryReceipt = "DELIVERY_RECEIPT"

    /// 展示文案。
    public var title: String {
        switch self {
        case .orderIssuanceVoucher: "订单发出凭证"
        case .paymentVoucher: "付款凭证"
        case .deliveryReceipt: "签收单"
        }
    }
}

/// 单据媒体类型。
public enum SalesOrderDocumentMediaType: String, Sendable, Equatable, CaseIterable {
    case image = "IMAGE"
    case video = "VIDEO"
    case document = "DOCUMENT"

    /// 展示文案。
    public var title: String {
        switch self {
        case .image: "图片"
        case .video: "视频"
        case .document: "文件"
        }
    }
}

/// 订单单据/凭证。
public struct SalesOrderDocument: Equatable, Sendable, Identifiable {
    public let id: String
    public let mediaAssetID: String
    public let paymentID: String?
    public let documentType: SalesOrderDocumentType
    public let title: String
    public let remark: String
    public let originalFilename: String
    public let mimeType: String
    public let mediaType: SalesOrderDocumentMediaType
    public let sizeBytes: String
    public let contentURL: String
    public let createdBy: SalesOrderPerson
    public let createdAt: Date
    public let detachedAt: Date?
    public let detachedBy: SalesOrderPerson?

    /// 是否已解除关联。
    public var isDetached: Bool { detachedAt != nil }

    public init(
        id: String,
        mediaAssetID: String,
        paymentID: String?,
        documentType: SalesOrderDocumentType,
        title: String,
        remark: String,
        originalFilename: String,
        mimeType: String,
        mediaType: SalesOrderDocumentMediaType,
        sizeBytes: String,
        contentURL: String,
        createdBy: SalesOrderPerson,
        createdAt: Date,
        detachedAt: Date?,
        detachedBy: SalesOrderPerson?
    ) {
        self.id = id
        self.mediaAssetID = mediaAssetID
        self.paymentID = paymentID
        self.documentType = documentType
        self.title = title
        self.remark = remark
        self.originalFilename = originalFilename
        self.mimeType = mimeType
        self.mediaType = mediaType
        self.sizeBytes = sizeBytes
        self.contentURL = contentURL
        self.createdBy = createdBy
        self.createdAt = createdAt
        self.detachedAt = detachedAt
        self.detachedBy = detachedBy
    }
}

/// 列表单据摘要。
public struct SalesOrderDocumentSummary: Equatable, Sendable {
    public let count: Int
    public let imageCount: Int
    public let previews: [SalesOrderDocument]

    public init(count: Int, imageCount: Int, previews: [SalesOrderDocument]) {
        self.count = count
        self.imageCount = imageCount
        self.previews = previews
    }
}

/// 列表订单条目：金额、状态、客户摘要、行/单据摘要与派生挂起原因。
public struct SalesOrderListItem: Equatable, Sendable, Identifiable {
    public let id: String
    public let orderNo: String
    public let orderDate: String
    public let issuer: SalesOrderPerson
    public let currency: SalesOrderCurrency
    public let customerName: String
    public let customerPhone: String
    public let customerProvinceStateName: String
    public let customerCityName: String
    public let customerFullAddress: String
    public let standardSubtotalAmount: String
    public let lineSubtotalAmount: String
    public let agreedTotalAmount: String
    public let depositDueAmount: String
    public let balanceDueAmount: String
    public let receivedAmount: String
    public let outstandingAmount: String
    public let remark: String
    public let isReplacementParts: Bool
    public let orderStatus: SalesOrderStatus
    public let fulfillmentStatus: SalesOrderFulfillmentStatus
    public let paymentStatus: SalesOrderPaymentStatus
    public let completionHold: SalesOrderCompletionHold?
    public let purchaseHold: SalesOrderPurchaseHold?
    public let activePurchaseOrderCount: Int
    public let paymentRecordCount: Int
    public let validPaymentRecordCount: Int
    public let pendingReceiptRequestCount: Int
    public let statusChangeRecordCount: Int
    public let amountChangeRecordCount: Int
    public let version: Int
    public let lineSummary: SalesOrderLineSummary
    public let documentSummary: SalesOrderDocumentSummary
    public let createdAt: Date
    public let updatedAt: Date

    /// 客户地区一行文本（省份/城市）。
    public var regionText: String {
        [customerProvinceStateName, customerCityName]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    /// 在途收款申请包含待发群/待确认/待入账三态，文案使用「在途收款」避免误写成待审。
    public var pendingReceiptText: String {
        "在途收款 \(pendingReceiptRequestCount) 笔"
    }

    /// 列表卡片/详情需要提示的挂起文案（采购审核优先于待对账）。
    public var holdMessages: [String] {
        var messages: [String] = []
        if let purchaseHold {
            messages.append(purchaseHold.message)
        }
        if let completionHold {
            messages.append(completionHold.message)
        }
        return messages
    }
}

/// 列表金额汇总（按币种，统计整个筛选结果而不是当前页）。
public struct SalesOrderCurrencySummary: Equatable, Sendable, Identifiable {
    public let currency: SalesOrderCurrency
    public let orderCount: Int
    public let standardSubtotalAmount: String
    public let agreedTotalAmount: String
    public let depositDueAmount: String
    public let balanceDueAmount: String
    public let receivedAmount: String
    public let outstandingAmount: String

    public var id: String { currency.rawValue }

    public init(
        currency: SalesOrderCurrency,
        orderCount: Int,
        standardSubtotalAmount: String,
        agreedTotalAmount: String,
        depositDueAmount: String,
        balanceDueAmount: String,
        receivedAmount: String,
        outstandingAmount: String
    ) {
        self.currency = currency
        self.orderCount = orderCount
        self.standardSubtotalAmount = standardSubtotalAmount
        self.agreedTotalAmount = agreedTotalAmount
        self.depositDueAmount = depositDueAmount
        self.balanceDueAmount = balanceDueAmount
        self.receivedAmount = receivedAmount
        self.outstandingAmount = outstandingAmount
    }
}

/// 销售订单列表分页结果。
public struct SalesOrderPage: Equatable, Sendable {
    public let items: [SalesOrderListItem]
    public let summariesByCurrency: [SalesOrderCurrencySummary]
    public let page: Int
    public let pageSize: Int
    public let total: Int

    public init(
        items: [SalesOrderListItem],
        summariesByCurrency: [SalesOrderCurrencySummary],
        page: Int,
        pageSize: Int,
        total: Int
    ) {
        self.items = items
        self.summariesByCurrency = summariesByCurrency
        self.page = page
        self.pageSize = pageSize
        self.total = total
    }
}

/// 状态计数（含 `ALL` 汇总，不含状态筛选本身）。
public struct SalesOrderStatusCounts: Equatable, Sendable {
    public let viewMode: SalesOrderViewMode
    public let counts: [SalesOrderStatusSelection: Int]

    public init(viewMode: SalesOrderViewMode, counts: [SalesOrderStatusSelection: Int]) {
        self.viewMode = viewMode
        self.counts = counts
    }

    /// 取某分桶计数，缺省为 0。
    public func count(for selection: SalesOrderStatusSelection) -> Int {
        counts[selection] ?? 0
    }
}

/// 出单人筛选项（历史停用账号也会返回）。
public struct SalesOrderIssuerOption: Equatable, Sendable, Identifiable, Hashable {
    public let id: String
    public let displayName: String
    public let isDisabled: Bool

    public init(id: String, displayName: String, isDisabled: Bool) {
        self.id = id
        self.displayName = displayName
        self.isDisabled = isDisabled
    }

    /// 筛选 chip / 下拉展示文案。
    public var title: String {
        isDisabled ? "\(displayName)（已停用）" : displayName
    }
}

/// 已应用的列表筛选条件。
public struct SalesOrderFilter: Equatable, Sendable {
    public var keyword: String
    public var statusSelection: SalesOrderStatusSelection
    public var currency: SalesOrderCurrency?
    public var issuer: SalesOrderIssuerOption?
    public var paymentStatus: SalesOrderPaymentStatus?
    /// 下单日期起（含），YYYY-MM-DD。
    public var dateFrom: String?
    /// 下单日期止（含），YYYY-MM-DD。
    public var dateTo: String?

    public init(
        viewMode: SalesOrderViewMode,
        keyword: String = "",
        statusSelection: SalesOrderStatusSelection? = nil,
        currency: SalesOrderCurrency? = nil,
        issuer: SalesOrderIssuerOption? = nil,
        paymentStatus: SalesOrderPaymentStatus? = nil,
        dateFrom: String? = nil,
        dateTo: String? = nil
    ) {
        self.keyword = keyword
        self.statusSelection = statusSelection ?? .defaultSelection(for: viewMode)
        self.currency = currency
        self.issuer = issuer
        self.paymentStatus = paymentStatus
        self.dateFrom = dateFrom
        self.dateTo = dateTo
    }

    /// 指定视图模式的默认筛选（状态为全部、无其他条件）。
    public static func defaults(for viewMode: SalesOrderViewMode) -> SalesOrderFilter {
        SalesOrderFilter(viewMode: viewMode)
    }

    /// 去除首尾空白的关键字，按服务端 maxLength 截断。
    public var trimmedKeyword: String {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        return String(trimmed.prefix(SalesOrderLimits.maxKeywordLength))
    }

    /// 日期范围是否合法（起止都可选；两者都有时起始不得晚于结束）。
    public var isDateRangeValid: Bool {
        guard let dateFrom, let dateTo, !dateFrom.isEmpty, !dateTo.isEmpty else {
            return true
        }
        return dateFrom <= dateTo
    }

    /// 已选筛选数量（状态非默认 + 币种 + 出单人 + 付款状态 + 日期范围），用于筛选按钮角标。
    public func activeFilterCount(for viewMode: SalesOrderViewMode) -> Int {
        var count = statusSelection == .defaultSelection(for: viewMode) ? 0 : 1
        if currency != nil { count += 1 }
        if issuer != nil { count += 1 }
        if viewMode == .all, paymentStatus != nil { count += 1 }
        if dateFrom != nil || dateTo != nil { count += 1 }
        return count
    }

    /// 是否存在任意已选筛选（含关键字）。
    public func hasAnyFilter(for viewMode: SalesOrderViewMode) -> Bool {
        !trimmedKeyword.isEmpty || activeFilterCount(for: viewMode) > 0
    }
}

/// 销售订单接口输入上限（与契约校验保持一致）。
public enum SalesOrderLimits {
    /// 关键词最大长度。
    public static let maxKeywordLength = 128
    /// 列表默认每页条数（与 Web 一致）。
    public static let defaultPageSize = 20
    /// 列表最大每页条数。
    public static let maxPageSize = 100
}

/// 列表查询参数：始终同时传 `view + statusSelection`，不能再混用单状态参数。
public struct SalesOrderListQuery: Equatable, Sendable {
    public let viewMode: SalesOrderViewMode
    public let statusSelection: SalesOrderStatusSelection
    public let keyword: String?
    public let currency: SalesOrderCurrency?
    public let issuerUserID: String?
    public let paymentStatus: SalesOrderPaymentStatus?
    public let orderDateFrom: String?
    public let orderDateTo: String?
    public let page: Int
    public let pageSize: Int

    public init(
        viewMode: SalesOrderViewMode,
        filter: SalesOrderFilter,
        page: Int,
        pageSize: Int = SalesOrderLimits.defaultPageSize
    ) {
        let selection = filter.statusSelection.isValid(for: viewMode)
            ? filter.statusSelection
            : .defaultSelection(for: viewMode)
        let keyword = filter.trimmedKeyword
        let dates = Self.normalizedDates(from: filter.dateFrom, to: filter.dateTo)
        self.viewMode = viewMode
        self.statusSelection = selection
        self.keyword = keyword.isEmpty ? nil : keyword
        self.currency = filter.currency
        self.issuerUserID = filter.issuer?.id
        self.paymentStatus = viewMode == .all ? filter.paymentStatus : nil
        self.orderDateFrom = dates.from
        self.orderDateTo = dates.to
        self.page = max(page, 1)
        self.pageSize = min(max(pageSize, 1), SalesOrderLimits.maxPageSize)
    }

    /// 空字符串日期视为未选择；起止同时存在但顺序非法时丢弃整个日期范围。
    private static func normalizedDates(from: String?, to: String?) -> (from: String?, to: String?) {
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

/// 状态计数查询参数：复用列表基础筛选，排除状态选择与分页。
public struct SalesOrderCountsQuery: Equatable, Sendable {
    public let viewMode: SalesOrderViewMode
    public let keyword: String?
    public let currency: SalesOrderCurrency?
    public let issuerUserID: String?
    public let paymentStatus: SalesOrderPaymentStatus?
    public let orderDateFrom: String?
    public let orderDateTo: String?

    public init(viewMode: SalesOrderViewMode, filter: SalesOrderFilter) {
        let keyword = filter.trimmedKeyword
        let dates = Self.normalizedDates(from: filter.dateFrom, to: filter.dateTo)
        self.viewMode = viewMode
        self.keyword = keyword.isEmpty ? nil : keyword
        self.currency = filter.currency
        self.issuerUserID = filter.issuer?.id
        self.paymentStatus = viewMode == .all ? filter.paymentStatus : nil
        self.orderDateFrom = dates.from
        self.orderDateTo = dates.to
    }

    private static func normalizedDates(from: String?, to: String?) -> (from: String?, to: String?) {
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

/// 订单客户快照（详情）。
public struct SalesOrderCustomer: Equatable, Sendable {
    public let name: String
    public let phone: String
    public let fbName: String
    public let lineName: String
    public let countryRegionName: String
    public let provinceStateName: String
    public let cityName: String
    public let addressDetail: String
    public let fullAddress: String

    /// 省/市一行文本。
    public var regionText: String {
        [provinceStateName, cityName]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    /// 联系平台名称展示（仅非空项）。
    public var socialNames: String? {
        var parts: [String] = []
        let fb = fbName.trimmingCharacters(in: .whitespacesAndNewlines)
        let line = lineName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !fb.isEmpty { parts.append("FB：\(fb)") }
        if !line.isEmpty { parts.append("LINE：\(line)") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

/// 订单金额集合。
public struct SalesOrderAmounts: Equatable, Sendable {
    public let lineSubtotalAmount: String
    public let agreedTotalAmount: String
    public let depositDueAmount: String
    public let balanceDueAmount: String
    public let receivedAmount: String
    public let outstandingAmount: String

    public init(
        lineSubtotalAmount: String,
        agreedTotalAmount: String,
        depositDueAmount: String,
        balanceDueAmount: String,
        receivedAmount: String,
        outstandingAmount: String
    ) {
        self.lineSubtotalAmount = lineSubtotalAmount
        self.agreedTotalAmount = agreedTotalAmount
        self.depositDueAmount = depositDueAmount
        self.balanceDueAmount = balanceDueAmount
        self.receivedAmount = receivedAmount
        self.outstandingAmount = outstandingAmount
    }
}

/// 订单行类型。
public enum SalesOrderLineType: String, Sendable, Equatable, CaseIterable {
    case catalog = "CATALOG"
    case custom = "CUSTOM"

    /// 展示文案。
    public var title: String {
        switch self {
        case .catalog: "目录产品"
        case .custom: "自定义"
        }
    }
}

/// 订单行属性（服务端为键值对象，展示时转为有序键值对）。
public struct SalesOrderLineAttribute: Equatable, Sendable, Identifiable {
    public let title: String
    public let value: String

    public var id: String { "\(title)|\(value)" }

    public init(title: String, value: String) {
        self.title = title
        self.value = value
    }
}

/// 订单明细行。
public struct SalesOrderLine: Equatable, Sendable, Identifiable {
    public let id: String
    public let lineNumber: Int
    public let lineType: SalesOrderLineType
    public let productID: String?
    public let productNo: String
    public let productName: String
    public let attributes: [SalesOrderLineAttribute]
    public let description: String
    public let standardUnitPriceAmount: String
    public let actualUnitPriceAmount: String
    public let quantity: Int
    public let lineTotalAmount: String

    /// 实际单价是否偏离标准价（两者都能解析且不相等）。
    public var hasPriceDifference: Bool {
        guard
            let standard = SalesOrdersFormatting.parseDecimal(standardUnitPriceAmount),
            let actual = SalesOrdersFormatting.parseDecimal(actualUnitPriceAmount)
        else {
            return false
        }
        return standard != actual
    }
}

/// 付款来源。
public enum SalesOrderPaymentOrigin: String, Sendable, Equatable, CaseIterable {
    case legacy = "LEGACY"
    case reviewed = "REVIEWED"
    case codSettlement = "COD_SETTLEMENT"

    /// 展示文案。
    public var title: String {
        switch self {
        case .legacy: "历史收款"
        case .reviewed: "审核收款"
        case .codSettlement: "代收货款结算"
        }
    }
}

/// 付款类型（`COD_BALANCE` 为系统专用，不在人工收款申请中开放）。
public enum SalesOrderPaymentType: String, Sendable, Equatable, CaseIterable {
    case deposit = "DEPOSIT"
    case progress = "PROGRESS"
    case invoiceTax = "INVOICE_TAX"
    case balance = "BALANCE"
    case other = "OTHER"
    case codBalance = "COD_BALANCE"

    /// 展示文案。
    public var title: String {
        switch self {
        case .deposit: "定金"
        case .progress: "进度款"
        case .invoiceTax: "开票税金"
        case .balance: "尾款"
        case .other: "其他"
        case .codBalance: "代收尾款"
        }
    }
}

/// 已入账/待入账的收款记录。
public struct SalesOrderPayment: Equatable, Sendable, Identifiable {
    public let id: String
    public let origin: SalesOrderPaymentOrigin
    public let paymentType: SalesOrderPaymentType
    public let amount: String
    public let receivedAt: Date
    public let paymentMethod: String
    public let remark: String
    public let createdBy: SalesOrderPerson
    public let createdAt: Date
    public let voidedAt: Date?
    public let voidedBy: SalesOrderPerson?
    public let voidReason: String
    public let voucher: SalesOrderDocument?

    /// 是否已作废。
    public var isVoided: Bool { voidedAt != nil }
}

/// 变更记录维度。
public enum SalesOrderStatusDimension: String, Sendable, Equatable, CaseIterable {
    case order = "ORDER"
    case fulfillment = "FULFILLMENT"
    case payment = "PAYMENT"
    case customer = "CUSTOMER"
    case salesInfo = "SALES_INFO"

    /// 展示文案。
    public var title: String {
        switch self {
        case .order: "订单状态"
        case .fulfillment: "履约状态"
        case .payment: "付款状态"
        case .customer: "客户信息"
        case .salesInfo: "销售信息"
        }
    }
}

/// 状态变更历史。
public struct SalesOrderStatusHistory: Equatable, Sendable, Identifiable {
    public let id: String
    public let dimension: SalesOrderStatusDimension
    public let fromStatus: String
    public let toStatus: String
    public let reason: String
    public let changedBy: SalesOrderPerson
    public let changedAt: Date
}

/// 金额修订记录。
public struct SalesOrderAmountRevision: Equatable, Sendable, Identifiable {
    public let id: String
    public let oldLineSubtotalAmount: String
    public let oldAgreedTotalAmount: String
    public let oldDepositDueAmount: String
    public let oldBalanceDueAmount: String
    public let newLineSubtotalAmount: String
    public let newAgreedTotalAmount: String
    public let newDepositDueAmount: String
    public let newBalanceDueAmount: String
    public let reason: String
    public let changedBy: SalesOrderPerson
    public let changedAt: Date
}

/// 销售订单完整详情。
public struct SalesOrderDetail: Equatable, Sendable, Identifiable {
    public let id: String
    public let orderNo: String
    public let orderDate: String
    public let issuer: SalesOrderPerson
    public let currency: SalesOrderCurrency
    public let customer: SalesOrderCustomer
    public let amounts: SalesOrderAmounts
    public let orderStatus: SalesOrderStatus
    public let fulfillmentStatus: SalesOrderFulfillmentStatus
    public let paymentStatus: SalesOrderPaymentStatus
    public let completionHold: SalesOrderCompletionHold?
    public let remark: String
    public let isReplacementParts: Bool
    public let version: Int
    public let lines: [SalesOrderLine]
    public let payments: [SalesOrderPayment]
    public let documents: [SalesOrderDocument]
    public let statusHistory: [SalesOrderStatusHistory]
    public let amountRevisions: [SalesOrderAmountRevision]
    public let createdAt: Date
    public let updatedAt: Date

    /// 有效单据（未解除）。
    public var activeDocuments: [SalesOrderDocument] {
        documents.filter { !$0.isDetached }
    }

    /// 已解除单据。
    public var detachedDocuments: [SalesOrderDocument] {
        documents.filter(\.isDetached)
    }

    /// 持有凭证的收款记录。
    public var paymentsWithVoucher: [SalesOrderPayment] {
        payments.filter { $0.voucher != nil }
    }
}

/// 收款申请状态（六种持久化状态；`PENDING_REVIEW/CONFIRM/POSTING` 为在途三态）。
public enum SalesReceiptRequestStatus: String, Sendable, Equatable, CaseIterable {
    case pendingReview = "PENDING_REVIEW"
    case pendingConfirm = "PENDING_CONFIRM"
    case pendingPosting = "PENDING_POSTING"
    case approved = "APPROVED"
    case rejected = "REJECTED"
    case cancelled = "CANCELLED"

    /// 展示文案与 Web 一致。
    public var title: String {
        switch self {
        case .pendingReview: "待发群"
        case .pendingConfirm: "待确认"
        case .pendingPosting: "待入账"
        case .approved: "已通过"
        case .rejected: "已驳回"
        case .cancelled: "已取消"
        }
    }

    /// 是否处于在途处理中。
    public var isInFlight: Bool {
        switch self {
        case .pendingReview, .pendingConfirm, .pendingPosting: true
        default: false
        }
    }
}

/// 收款申请凭证信息。
public struct SalesReceiptVoucher: Equatable, Sendable {
    public let mediaAssetID: String
    public let title: String
    public let mimeType: String
    public let mediaType: SalesOrderDocumentMediaType
}

/// 订单侧收款申请记录（只读展示）。
public struct SalesReceiptRequest: Equatable, Sendable, Identifiable {
    public let id: String
    public let collectionNo: String?
    public let paymentType: SalesOrderPaymentType
    public let amount: String
    public let currency: SalesOrderCurrency
    public let receivedAt: Date
    public let paymentMethodName: String
    public let remark: String
    public let status: SalesReceiptRequestStatus
    public let submittedAt: Date
    public let submittedBy: SalesOrderPerson
    public let reviewedAt: Date?
    public let reviewRemark: String
    public let cancelledAt: Date?
    public let cancelReason: String
    public let voucher: SalesReceiptVoucher?

    /// 展示编号优先使用收款编号，缺失历史申请回退短标识。
    public var displayNo: String {
        if let collectionNo, !collectionNo.isEmpty {
            return collectionNo
        }
        return String(id.prefix(8)).uppercased()
    }
}

/// 收款申请分页结果（订单侧）。
public struct SalesReceiptRequestPage: Equatable, Sendable {
    public let items: [SalesReceiptRequest]
    public let pendingAmount: String?
    public let total: Int
    public let page: Int
    public let pageSize: Int

    public init(
        items: [SalesReceiptRequest],
        pendingAmount: String?,
        total: Int,
        page: Int,
        pageSize: Int
    ) {
        self.items = items
        self.pendingAmount = pendingAmount
        self.total = total
        self.page = page
        self.pageSize = pageSize
    }
}

/// 待办/全部列表与详情的状态展示逻辑（文案与语义色由领域统一，App 只负责映射）。
public enum SalesOrdersPresentation {
    /// 订单状态胶囊展示。
    public static func orderStatus(_ status: SalesOrderStatus) -> (title: String, tone: SalesOrderTone) {
        let tone: SalesOrderTone = switch status {
        case .draft, .cancelled, .terminated: .neutral
        case .confirmed, .completed: .success
        case .pendingReconciliation: .warning
        }
        return (status.title, tone)
    }

    /// 履约状态胶囊展示。
    public static func fulfillmentStatus(
        _ status: SalesOrderFulfillmentStatus
    ) -> (title: String, tone: SalesOrderTone) {
        let tone: SalesOrderTone = switch status {
        case .pending: .warning
        case .preparing, .landTransit, .warehouseArrived, .seaTransit: .info
        case .signed: .success
        }
        return (status.title, tone)
    }

    /// 付款状态胶囊展示。
    public static func paymentStatus(_ status: SalesOrderPaymentStatus) -> (title: String, tone: SalesOrderTone) {
        let tone: SalesOrderTone = switch status {
        case .unpaid: .warning
        case .partiallyPaid: .info
        case .paid: .success
        }
        return (status.title, tone)
    }

    /// 列表卡片主状态：全部页显示订单状态；待办页显示当前卡点（采购审核/履约阶段/待收款）。
    public static func primaryStatus(
        for item: SalesOrderListItem,
        viewMode: SalesOrderViewMode
    ) -> (title: String, tone: SalesOrderTone) {
        if viewMode == .all {
            return orderStatus(item.orderStatus)
        }
        if item.purchaseHold != nil {
            return ("采购审核中", .warning)
        }
        if item.orderStatus != .confirmed {
            return orderStatus(item.orderStatus)
        }
        if item.fulfillmentStatus == .signed {
            if item.paymentStatus == .paid {
                return ("已签收", .success)
            }
            return ("待收款", .warning)
        }
        return fulfillmentStatus(item.fulfillmentStatus)
    }
}
