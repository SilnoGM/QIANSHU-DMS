import Foundation

/// 开票申请状态（服务端实体的六种状态）。
public enum InvoiceRequestStatus: String, Sendable, Equatable, CaseIterable {
    /// 开票审核中。
    case pendingReview = "PENDING_REVIEW"
    /// 已退回。
    case returned = "RETURNED"
    /// 已通知开票。
    case notified = "NOTIFIED"
    /// 已开出邮寄。
    case issued = "ISSUED"
    /// 已结算入账。
    case settled = "SETTLED"
    /// 已取消。
    case cancelled = "CANCELLED"

    /// 状态展示文案（与 Web 开票域一致）。
    public var title: String {
        switch self {
        case .pendingReview: "开票审核中"
        case .returned: "已退回"
        case .notified: "已通知开票"
        case .issued: "已开出邮寄"
        case .settled: "已结算入账"
        case .cancelled: "已取消"
        }
    }

    /// 状态胶囊语义色。
    public var tone: InvoiceRequestTone {
        switch self {
        case .pendingReview, .notified: .warning
        case .issued, .settled: .success
        case .returned: .danger
        case .cancelled: .neutral
        }
    }
}

/// 状态胶囊语义色。
public enum InvoiceRequestTone: Sendable, Equatable {
    case warning
    case success
    case danger
    case neutral
}

/// 开票记录状态页签（全部在首位，与 Web 开票记录默认全部一致）。
public enum InvoiceRequestStatusTab: String, Sendable, Equatable, CaseIterable, Identifiable {
    case all = "ALL"
    case pendingReview = "PENDING_REVIEW"
    case returned = "RETURNED"
    case notified = "NOTIFIED"
    case issued = "ISSUED"
    case settled = "SETTLED"
    case cancelled = "CANCELLED"

    public var id: String { rawValue }

    /// 页签文案。
    public var title: String {
        switch self {
        case .all: "全部"
        case .pendingReview: "开票审核中"
        case .returned: "已退回"
        case .notified: "已通知开票"
        case .issued: "已开出邮寄"
        case .settled: "已结算入账"
        case .cancelled: "已取消"
        }
    }

    /// 对应列表状态过滤；全部返回 nil。
    public var status: InvoiceRequestStatus? {
        switch self {
        case .all: nil
        case .pendingReview: .pendingReview
        case .returned: .returned
        case .notified: .notified
        case .issued: .issued
        case .settled: .settled
        case .cancelled: .cancelled
        }
    }

    /// 从实体状态构造页签。
    public init(status: InvoiceRequestStatus) {
        switch status {
        case .pendingReview: self = .pendingReview
        case .returned: self = .returned
        case .notified: self = .notified
        case .issued: self = .issued
        case .settled: self = .settled
        case .cancelled: self = .cancelled
        }
    }
}

/// 开票申请列表记录（含详情共用的基础字段）。
public struct InvoiceRequestRecord: Equatable, Sendable, Identifiable {
    /// 开票申请标识。
    public let id: String
    /// 乐观锁版本号。
    public let version: Int
    /// 申请单号。
    public let invoiceNo: String
    /// 当前状态。
    public let status: InvoiceRequestStatus
    /// 抬头名称。
    public let buyerName: String
    /// 统一编号。
    public let buyerTaxID: String
    /// 关联销售单标识。
    public let salesOrderID: String?
    /// 关联销售单号。
    public let salesOrderNo: String?
    /// 关联销售单客户名称。
    public let salesOrderCustomerName: String?
    /// 关联销售单状态原文（可能为空）。
    public let salesOrderStatus: String?
    /// 销售额合计（整数台币字符串）。
    public let salesAmount: String
    /// 营业税应税（整数台币字符串）。
    public let taxAmount: String
    /// 总计（整数台币字符串）。
    public let totalAmount: String
    /// 明细行数量。
    public let lineCount: Int
    /// 首行品名摘要（多行时「等 N 项」）。
    public let lineSummary: String?
    /// 发票备注（随通知发送）。
    public let invoiceRemark: String?
    /// 申请单备注（仅内部可见）。
    public let internalRemark: String?
    /// 创建人/申请人标识。
    public let creatorUserID: String
    /// 创建人/申请人名称。
    public let creatorName: String
    /// 创建人头像地址。
    public let creatorAvatarURL: String?
    /// 代导入操作人标识（非空表示代导入）。
    public let submittedOnBehalfByUserID: String?
    /// 代导入操作人名称。
    public let submittedOnBehalfByName: String?
    /// 申请日期（创建时间）。
    public let submittedAt: String
    /// 最近一次提交时间。
    public let lastSubmittedAt: String
    /// 已通知时间。
    public let notifiedAt: String?
    /// 已退回时间。
    public let returnedAt: String?
    /// 最近一次退回原因。
    public let latestReturnReason: String?
    /// 发票上传时间。
    public let documentUploadedAt: String?
    /// 可结算时刻（上传 + 120 小时）。
    public let settleableAt: String?
    /// 已结算时间。
    public let settledAt: String?
    /// 入账成本（人民币两位小数字符串）。
    public let settleAmountCNY: String?
    /// 已取消时间。
    public let cancelledAt: String?
    /// 取消原因。
    public let cancelReason: String?
    /// 发票照片媒体资产标识（非空即可读取照片内容）。
    public let documentMediaAssetID: String?
    /// 寄送姓名。
    public let recipientName: String
    /// 寄送电话。
    public let recipientPhone: String
    /// 寄送地址。
    public let recipientAddress: String

    public init(
        id: String,
        version: Int,
        invoiceNo: String,
        status: InvoiceRequestStatus,
        buyerName: String,
        buyerTaxID: String,
        salesOrderID: String?,
        salesOrderNo: String?,
        salesOrderCustomerName: String?,
        salesOrderStatus: String?,
        salesAmount: String,
        taxAmount: String,
        totalAmount: String,
        lineCount: Int,
        lineSummary: String?,
        invoiceRemark: String?,
        internalRemark: String?,
        creatorUserID: String,
        creatorName: String,
        creatorAvatarURL: String?,
        submittedOnBehalfByUserID: String?,
        submittedOnBehalfByName: String?,
        submittedAt: String,
        lastSubmittedAt: String,
        notifiedAt: String?,
        returnedAt: String?,
        latestReturnReason: String?,
        documentUploadedAt: String?,
        settleableAt: String?,
        settledAt: String?,
        settleAmountCNY: String?,
        cancelledAt: String?,
        cancelReason: String?,
        documentMediaAssetID: String?,
        recipientName: String,
        recipientPhone: String,
        recipientAddress: String
    ) {
        self.id = id
        self.version = version
        self.invoiceNo = invoiceNo
        self.status = status
        self.buyerName = buyerName
        self.buyerTaxID = buyerTaxID
        self.salesOrderID = salesOrderID
        self.salesOrderNo = salesOrderNo
        self.salesOrderCustomerName = salesOrderCustomerName
        self.salesOrderStatus = salesOrderStatus
        self.salesAmount = salesAmount
        self.taxAmount = taxAmount
        self.totalAmount = totalAmount
        self.lineCount = lineCount
        self.lineSummary = lineSummary
        self.invoiceRemark = invoiceRemark
        self.internalRemark = internalRemark
        self.creatorUserID = creatorUserID
        self.creatorName = creatorName
        self.creatorAvatarURL = creatorAvatarURL
        self.submittedOnBehalfByUserID = submittedOnBehalfByUserID
        self.submittedOnBehalfByName = submittedOnBehalfByName
        self.submittedAt = submittedAt
        self.lastSubmittedAt = lastSubmittedAt
        self.notifiedAt = notifiedAt
        self.returnedAt = returnedAt
        self.latestReturnReason = latestReturnReason
        self.documentUploadedAt = documentUploadedAt
        self.settleableAt = settleableAt
        self.settledAt = settledAt
        self.settleAmountCNY = settleAmountCNY
        self.cancelledAt = cancelledAt
        self.cancelReason = cancelReason
        self.documentMediaAssetID = documentMediaAssetID
        self.recipientName = recipientName
        self.recipientPhone = recipientPhone
        self.recipientAddress = recipientAddress
    }

    /// 是否已上传发票照片。
    public var hasDocument: Bool {
        guard let documentMediaAssetID else { return false }
        return !documentMediaAssetID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// 开票申请明细行。
public struct InvoiceRequestLine: Equatable, Sendable, Identifiable {
    /// 行号。
    public let lineNo: Int
    /// 品名。
    public let productName: String
    /// 数量。
    public let quantity: Int
    /// 未税单价（整数台币字符串）。
    public let unitPrice: String
    /// 金额（数量 × 单价）。
    public let amount: String

    public var id: Int { lineNo }

    public init(lineNo: Int, productName: String, quantity: Int, unitPrice: String, amount: String) {
        self.lineNo = lineNo
        self.productName = productName
        self.quantity = quantity
        self.unitPrice = unitPrice
        self.amount = amount
    }
}

/// 开票申请流程历史条目。
public struct InvoiceRequestHistoryEntry: Equatable, Sendable, Identifiable {
    /// 动作原文（SUBMIT / RESUBMIT / RETURN / NOTIFY / UPLOAD_DOCUMENT / SETTLE / CANCEL）。
    public let action: String
    /// 动作发生前状态。
    public let fromStatus: InvoiceRequestStatus?
    /// 动作发生后状态。
    public let toStatus: InvoiceRequestStatus
    /// 退回/取消原因。
    public let reason: String?
    /// 操作人标识。
    public let actorUserID: String
    /// 操作人名称。
    public let actorName: String
    /// 操作人头像地址。
    public let actorAvatarURL: String?
    /// 代导入受益开票人标识。
    public let actingForUserID: String?
    /// 代导入受益开票人名称。
    public let actingForName: String?
    /// 发生时间。
    public let occurredAt: String

    public var id: String { "\(action)-\(occurredAt)-\(actorUserID)" }

    /// 动作中文标题。
    public var actionTitle: String {
        InvoiceRequestLogic.historyActionTitle(action)
    }

    /// 状态流转文案：首次提交只显示目标状态，其余为 `前状态 → 后状态`。
    public var transitionText: String {
        guard let fromStatus else { return toStatus.title }
        return "\(fromStatus.title) → \(toStatus.title)"
    }

    public init(
        action: String,
        fromStatus: InvoiceRequestStatus?,
        toStatus: InvoiceRequestStatus,
        reason: String?,
        actorUserID: String,
        actorName: String,
        actorAvatarURL: String?,
        actingForUserID: String?,
        actingForName: String?,
        occurredAt: String
    ) {
        self.action = action
        self.fromStatus = fromStatus
        self.toStatus = toStatus
        self.reason = reason
        self.actorUserID = actorUserID
        self.actorName = actorName
        self.actorAvatarURL = actorAvatarURL
        self.actingForUserID = actingForUserID
        self.actingForName = actingForName
        self.occurredAt = occurredAt
    }
}

/// 发票照片读取变体：详情/预览取原件，列表缩略图取 WebP 变体。
public enum InvoiceRequestDocumentVariant: Sendable, Equatable, Hashable {
    /// 原始照片。
    case original
    /// 列表缩略图（`variant=thumb`）。
    case thumb
}

/// 发票照片元数据。
public struct InvoiceRequestDocument: Equatable, Sendable {
    /// 媒体资产标识。
    public let mediaAssetID: String
    /// 文件名。
    public let fileName: String
    /// 上传时间。
    public let uploadedAt: String

    public init(mediaAssetID: String, fileName: String, uploadedAt: String) {
        self.mediaAssetID = mediaAssetID
        self.fileName = fileName
        self.uploadedAt = uploadedAt
    }
}

/// 跨提交人查看时的疑似重复申请摘要。
public struct InvoiceRequestDuplicateSuspect: Equatable, Sendable, Identifiable {
    /// 疑似重复申请单号。
    public let invoiceNo: String
    /// 该单当前状态。
    public let status: InvoiceRequestStatus
    /// 该单创建时间。
    public let createdAt: String

    public var id: String { invoiceNo }

    public init(invoiceNo: String, status: InvoiceRequestStatus, createdAt: String) {
        self.invoiceNo = invoiceNo
        self.status = status
        self.createdAt = createdAt
    }
}

/// 开票申请详情：基础记录 + 明细、历史、照片与结算快照。
public struct InvoiceRequestDetail: Equatable, Sendable, Identifiable {
    /// 基础记录。
    public let record: InvoiceRequestRecord
    /// 明细行。
    public let lines: [InvoiceRequestLine]
    /// 流程历史（按发生时间正序）。
    public let history: [InvoiceRequestHistoryEntry]
    /// 发票照片元数据。
    public let document: InvoiceRequestDocument?
    /// 全库疑似重复提示（仅跨提交人权限返回）。
    public let duplicateSuspected: Bool
    /// 疑似重复单据（最多 5 条）。
    public let duplicateSuspects: [InvoiceRequestDuplicateSuspect]
    /// 结算时冻结的汇率（1 人民币 = 多少台币）。
    public let foreignUnitsPerCNYSnapshot: String?
    /// 汇率版本快照。
    public let exchangeRateVersionSnapshot: Int?
    /// 汇率取数时间。
    public let rateCapturedAt: String?
    /// 资金入账批次标识。
    public let fundPostingBatchID: String?

    public var id: String { record.id }

    public init(
        record: InvoiceRequestRecord,
        lines: [InvoiceRequestLine],
        history: [InvoiceRequestHistoryEntry],
        document: InvoiceRequestDocument?,
        duplicateSuspected: Bool,
        duplicateSuspects: [InvoiceRequestDuplicateSuspect],
        foreignUnitsPerCNYSnapshot: String?,
        exchangeRateVersionSnapshot: Int?,
        rateCapturedAt: String?,
        fundPostingBatchID: String?
    ) {
        self.record = record
        self.lines = lines
        self.history = history
        self.document = document
        self.duplicateSuspected = duplicateSuspected
        self.duplicateSuspects = duplicateSuspects
        self.foreignUnitsPerCNYSnapshot = foreignUnitsPerCNYSnapshot
        self.exchangeRateVersionSnapshot = exchangeRateVersionSnapshot
        self.rateCapturedAt = rateCapturedAt
        self.fundPostingBatchID = fundPostingBatchID
    }

    /// 最近一次指定动作的操作人（退回可多次，取最新）。
    public func latestActor(action: String) -> (name: String, avatarURL: String?)? {
        guard let entry = history.last(where: { $0.action == action }) else {
            return nil
        }
        return (entry.actorName, entry.actorAvatarURL)
    }
}

/// 开票申请分页结果。
public struct InvoiceRequestPage: Equatable, Sendable {
    /// 当前页记录。
    public let items: [InvoiceRequestRecord]
    /// 当前页码。
    public let page: Int
    /// 每页条数。
    public let pageSize: Int
    /// 总条数。
    public let total: Int

    public init(items: [InvoiceRequestRecord], page: Int, pageSize: Int, total: Int) {
        self.items = items
        self.page = page
        self.pageSize = pageSize
        self.total = total
    }
}

/// 开票申请状态统计。
public struct InvoiceRequestStatusCounts: Equatable, Sendable {
    private let counts: [InvoiceRequestStatusTab: Int]
    /// 「已开出邮寄」中未满 120 小时的数量。
    public let issuedWaiting: Int
    /// 「已开出邮寄」中已满 120 小时可结算的数量。
    public let issuedSettleable: Int

    public init(
        counts: [InvoiceRequestStatusTab: Int],
        issuedWaiting: Int = 0,
        issuedSettleable: Int = 0
    ) {
        self.counts = counts
        self.issuedWaiting = issuedWaiting
        self.issuedSettleable = issuedSettleable
    }

    /// 指定页签的计数；缺失按 0。
    public func count(for tab: InvoiceRequestStatusTab) -> Int {
        counts[tab] ?? 0
    }
}

/// 开票申请列表查询条件。
public struct InvoiceRequestQuery: Equatable, Sendable {
    /// 页码（从 1 开始）。
    public let page: Int
    /// 每页条数。
    public let pageSize: Int
    /// 关键词（已归一化）。
    public let keyword: String?
    /// 状态过滤（nil 表示全部）。
    public let status: InvoiceRequestStatus?

    public init(page: Int, pageSize: Int, keyword: String?, status: InvoiceRequestStatus?) {
        self.page = page
        self.pageSize = pageSize
        self.keyword = keyword
        self.status = status
    }
}

/// 开票申请状态统计查询条件（仅关键词）。
public struct InvoiceRequestStatusQuery: Equatable, Sendable {
    /// 关键词（已归一化）。
    public let keyword: String?

    public init(keyword: String?) {
        self.keyword = keyword
    }
}

/// 表单明细行草稿（字符串形态，允许输入过程为空）。
public struct InvoiceRequestFormLineDraft: Equatable, Sendable {
    /// 品名。
    public var productName: String
    /// 数量字符串。
    public var quantity: String
    /// 未税单价正整数字符串。
    public var unitPrice: String

    public init(productName: String = "", quantity: String = "1", unitPrice: String = "") {
        self.productName = productName
        self.quantity = quantity
        self.unitPrice = unitPrice
    }
}

/// 开票申请表单状态（用于校验与纯计算）。
public struct InvoiceRequestFormState: Equatable, Sendable {
    /// 抬头名称。
    public var buyerName: String
    /// 统一编号。
    public var buyerTaxID: String
    /// 开票主体是否已核验。
    public var buyerVerified: Bool
    /// 发票备注。
    public var invoiceRemark: String
    /// 申请单备注。
    public var internalRemark: String
    /// 关联销售单标识。
    public var salesOrderID: String?
    /// 寄送姓名。
    public var recipientName: String
    /// 寄送电话。
    public var recipientPhone: String
    /// 寄送地址。
    public var recipientAddress: String
    /// 明细草稿。
    public var lines: [InvoiceRequestFormLineDraft]
    /// 票面含税总计输入（空串表示自动计算）。
    public var totalAmount: String

    public init(
        buyerName: String = "",
        buyerTaxID: String = "",
        buyerVerified: Bool = false,
        invoiceRemark: String = "",
        internalRemark: String = "",
        salesOrderID: String? = nil,
        recipientName: String = "",
        recipientPhone: String = "",
        recipientAddress: String = "",
        lines: [InvoiceRequestFormLineDraft] = [InvoiceRequestFormLineDraft()],
        totalAmount: String = ""
    ) {
        self.buyerName = buyerName
        self.buyerTaxID = buyerTaxID
        self.buyerVerified = buyerVerified
        self.invoiceRemark = invoiceRemark
        self.internalRemark = internalRemark
        self.salesOrderID = salesOrderID
        self.recipientName = recipientName
        self.recipientPhone = recipientPhone
        self.recipientAddress = recipientAddress
        self.lines = lines
        self.totalAmount = totalAmount
    }
}

/// 表单金额汇总（字符串以保持整数台币精度）。
public struct InvoiceRequestFormTotals: Equatable, Sendable {
    /// 销售额合计。
    public let salesAmount: String?
    /// 营业税应税。
    public let taxAmount: String?
    /// 总计（手填有效时按手填，否则自动）。
    public let totalAmount: String?
    /// 各行金额（不完整为 nil）。
    public let lineAmounts: [String?]
    /// 不填票面总计时自动计算的合计。
    public let computedTotalAmount: String?
    /// 税额由票面总计倒推，与 5% 自动值不同。
    public let taxAdjusted: Bool
    /// 手填总计越界或为负税额。
    public let totalInvalid: Bool

    public init(
        salesAmount: String?,
        taxAmount: String?,
        totalAmount: String?,
        lineAmounts: [String?],
        computedTotalAmount: String?,
        taxAdjusted: Bool,
        totalInvalid: Bool
    ) {
        self.salesAmount = salesAmount
        self.taxAmount = taxAmount
        self.totalAmount = totalAmount
        self.lineAmounts = lineAmounts
        self.computedTotalAmount = computedTotalAmount
        self.taxAdjusted = taxAdjusted
        self.totalInvalid = totalInvalid
    }
}

/// 表单首个校验失败字段（供页面定位并高亮）。
public enum InvoiceRequestFieldError: Equatable, Sendable {
    /// 抬头名称为空。
    case buyerName
    /// 统一编号不是 8 位数字。
    case buyerTaxID
    /// 非个人抬头尚未完成主体核验。
    case buyerVerified
    /// 寄送姓名为空。
    case recipientName
    /// 寄送电话为空。
    case recipientPhone
    /// 寄送地址为空。
    case recipientAddress
    /// 明细行数为 0 或超过上限。
    case lines
    /// 指定行品名为空。
    case lineProductName(Int)
    /// 指定行数量非法。
    case lineQuantity(Int)
    /// 指定行单价非法。
    case lineUnitPrice(Int)
    /// 票面总计非法。
    case totalAmount
}

/// 表单构建结果。
public enum InvoiceRequestFormBuildResult: Equatable, Sendable {
    /// 校验通过，返回可提交载荷。
    case success(InvoiceRequestSubmission)
    /// 第一个校验失败字段。
    case invalid(InvoiceRequestFieldError)
}

/// 已校验的提交明细行（领域层载荷，服务层再映射为网络输入）。
public struct InvoiceRequestLineSubmission: Equatable, Sendable {
    /// 品名。
    public let productName: String
    /// 数量。
    public let quantity: Int
    /// 未税单价正整数台币字符串。
    public let unitPrice: String

    public init(productName: String, quantity: Int, unitPrice: String) {
        self.productName = productName
        self.quantity = quantity
        self.unitPrice = unitPrice
    }
}

/// 已校验的开票申请提交载荷（新建与重提共用）。
public struct InvoiceRequestSubmission: Equatable, Sendable {
    /// 抬头名称。
    public let buyerName: String
    /// 统一编号。
    public let buyerTaxID: String
    /// 发票备注（nil 表示未填写）。
    public let invoiceRemark: String?
    /// 申请单备注（nil 表示未填写）。
    public let internalRemark: String?
    /// 关联销售单标识。
    public let salesOrderID: String?
    /// 寄送姓名。
    public let recipientName: String
    /// 寄送电话。
    public let recipientPhone: String
    /// 寄送地址。
    public let recipientAddress: String
    /// 明细行。
    public let lines: [InvoiceRequestLineSubmission]
    /// 票面含税总计（nil 表示按 5% 自动计算）。
    public let totalAmount: String?
    /// 是否已确认疑似重复。
    public let duplicateAcknowledged: Bool

    public init(
        buyerName: String,
        buyerTaxID: String,
        invoiceRemark: String?,
        internalRemark: String?,
        salesOrderID: String?,
        recipientName: String,
        recipientPhone: String,
        recipientAddress: String,
        lines: [InvoiceRequestLineSubmission],
        totalAmount: String?,
        duplicateAcknowledged: Bool
    ) {
        self.buyerName = buyerName
        self.buyerTaxID = buyerTaxID
        self.invoiceRemark = invoiceRemark
        self.internalRemark = internalRemark
        self.salesOrderID = salesOrderID
        self.recipientName = recipientName
        self.recipientPhone = recipientPhone
        self.recipientAddress = recipientAddress
        self.lines = lines
        self.totalAmount = totalAmount
        self.duplicateAcknowledged = duplicateAcknowledged
    }
}

/// 写操作结果确认。
public struct InvoiceRequestMutationResult: Equatable, Sendable {
    /// 申请标识。
    public let id: String
    /// 申请单号。
    public let invoiceNo: String
    /// 最新状态。
    public let status: InvoiceRequestStatus
    /// 最新版本号。
    public let version: Int

    public init(id: String, invoiceNo: String, status: InvoiceRequestStatus, version: Int) {
        self.id = id
        self.invoiceNo = invoiceNo
        self.status = status
        self.version = version
    }
}

/// 重复申请确认项（由 409 `fieldErrors.duplicateSuspects` 解析）。
public struct InvoiceRequestDuplicateSuspectItem: Equatable, Sendable {
    /// 申请单号。
    public let invoiceNo: String
    /// 状态原文。
    public let statusRaw: String
    /// 申请日期（yyyy-MM-dd）。
    public let date: String

    public init(invoiceNo: String, statusRaw: String, date: String) {
        self.invoiceNo = invoiceNo
        self.statusRaw = statusRaw
        self.date = date
    }

    /// 状态展示文案；未知状态回退原文。
    public var statusTitle: String {
        InvoiceRequestStatus(rawValue: statusRaw)?.title ?? statusRaw
    }
}
