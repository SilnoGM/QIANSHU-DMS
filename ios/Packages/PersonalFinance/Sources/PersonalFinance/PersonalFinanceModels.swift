import Foundation

/// 资金/流水/提款状态胶囊的语义色。
public enum FundTone: Sendable, Equatable {
    case success
    case warning
    case danger
    case neutral
    case accent
}

/// 资金流水方向。
public enum FundTransactionDirection: String, Sendable, Equatable, CaseIterable {
    case credit = "CREDIT"
    case debit = "DEBIT"

    /// 方向文案。
    public var title: String {
        switch self {
        case .credit: "入账"
        case .debit: "出账"
        }
    }

    /// 方向语义色（入账品牌绿 / 出账危险红）。
    public var tone: FundTone {
        switch self {
        case .credit: .success
        case .debit: .danger
        }
    }
}

/// 资金流水业务分类。
public enum FundBusinessCategory: String, Sendable, Equatable, CaseIterable {
    case revenue = "REVENUE"
    case cost = "COST"
    case adjustment = "ADJUSTMENT"
    case neutral = "NEUTRAL"

    /// 分类文案（与 Web 资金流水一致）。
    public var title: String {
        switch self {
        case .revenue: "营收类"
        case .cost: "成本类"
        case .adjustment: "调账类"
        case .neutral: "中性类"
        }
    }

    /// 分类语义色。
    public var tone: FundTone {
        switch self {
        case .revenue: .success
        case .cost: .warning
        case .adjustment: .accent
        case .neutral: .neutral
        }
    }
}

/// 资金入账批次类别。
public enum FundPostingBatchKind: String, Sendable, Equatable, CaseIterable {
    case business = "BUSINESS"
    case manualAdjustment = "MANUAL_ADJUSTMENT"
    case reversal = "REVERSAL"

    /// 批次标签；正常业务批次不显示标签。
    public var title: String? {
        switch self {
        case .business: nil
        case .manualAdjustment: "手动调账"
        case .reversal: "冲账批次"
        }
    }

    /// 批次标签语义色。
    public var tone: FundTone {
        switch self {
        case .business: .neutral
        case .manualAdjustment: .accent
        case .reversal: .danger
        }
    }
}

/// 资金流水冲账状态。
public enum FundTransactionReversalStatus: String, Sendable, Equatable, CaseIterable {
    case none = "NONE"
    case partial = "PARTIAL"
    case full = "FULL"
    case notApplicable = "NOT_APPLICABLE"

    /// 冲账标签；未冲账或不适用不显示。
    public var title: String? {
        switch self {
        case .none, .notApplicable: nil
        case .partial: "已部分冲账"
        case .full: "已全额冲账"
        }
    }

    /// 冲账标签语义色。
    public var tone: FundTone {
        switch self {
        case .none, .notApplicable: .neutral
        case .partial: .warning
        case .full: .danger
        }
    }
}

/// 资金流水来源明细键值。
public struct FundTransactionSourceDetail: Equatable, Sendable {
    /// 标签。
    public let label: String
    /// 值。
    public let value: String

    public init(label: String, value: String) {
        self.label = label
        self.value = value
    }
}

/// 资金流水来源说明（仅本人视图返回，已按接口降级/解析）。
public struct FundTransactionSource: Equatable, Sendable {
    /// 业务类别原文。
    public let kind: String
    /// 来源标题。
    public let headline: String
    /// 主体名称。
    public let subjectName: String?
    /// 动作短语。
    public let actionLabel: String?
    /// 客户名称。
    public let customerName: String?
    /// 供应商名称。
    public let supplierName: String?
    /// 单据编号。
    public let documentNo: String?
    /// 来源详情键值。
    public let details: [FundTransactionSourceDetail]
    /// 是否已完整解析；false 表示仅摘要降级待回填。
    public let resolved: Bool

    public init(
        kind: String,
        headline: String,
        subjectName: String?,
        actionLabel: String?,
        customerName: String?,
        supplierName: String?,
        documentNo: String?,
        details: [FundTransactionSourceDetail],
        resolved: Bool
    ) {
        self.kind = kind
        self.headline = headline
        self.subjectName = subjectName
        self.actionLabel = actionLabel
        self.customerName = customerName
        self.supplierName = supplierName
        self.documentNo = documentNo
        self.details = details
        self.resolved = resolved
    }
}

/// 本人资金流水条目。
public struct FundTransaction: Equatable, Sendable, Identifiable {
    /// 条目标识。
    public let entryID: String
    /// 批次编号。
    public let batchNo: String
    /// 批次类别。
    public let batchKind: FundPostingBatchKind
    /// 入账类型标识。
    public let postingTypeID: String
    /// 入账类型名称。
    public let postingTypeName: String
    /// 业务分类。
    public let businessCategory: FundBusinessCategory
    /// 业务来源名称。
    public let businessSourceName: String
    /// 方向。
    public let direction: FundTransactionDirection
    /// 动账金额（两位小数字符串）。
    public let amount: String
    /// 变动前余额。
    public let balanceBefore: String
    /// 变动后余额。
    public let balanceAfter: String
    /// 账户序号（正整数文本）。
    public let accountSequence: String
    /// 业务核算基准金额。
    public let businessAmount: String
    /// 用户分成比例快照（不展示）。
    public let userShareRateSnapshot: String?
    /// 业务编号。
    public let businessNo: String?
    /// 摘要。
    public let summary: String
    /// 业务发生时间。
    public let businessOccurredAt: Date
    /// 冲账状态。
    public let reversalStatus: FundTransactionReversalStatus
    /// 已入账时间。
    public let postedAt: Date
    /// 来源说明（可空）。
    public let source: FundTransactionSource?

    public var id: String { entryID }

    public init(
        entryID: String,
        batchNo: String,
        batchKind: FundPostingBatchKind,
        postingTypeID: String,
        postingTypeName: String,
        businessCategory: FundBusinessCategory,
        businessSourceName: String,
        direction: FundTransactionDirection,
        amount: String,
        balanceBefore: String,
        balanceAfter: String,
        accountSequence: String,
        businessAmount: String,
        userShareRateSnapshot: String?,
        businessNo: String?,
        summary: String,
        businessOccurredAt: Date,
        reversalStatus: FundTransactionReversalStatus,
        postedAt: Date,
        source: FundTransactionSource?
    ) {
        self.entryID = entryID
        self.batchNo = batchNo
        self.batchKind = batchKind
        self.postingTypeID = postingTypeID
        self.postingTypeName = postingTypeName
        self.businessCategory = businessCategory
        self.businessSourceName = businessSourceName
        self.direction = direction
        self.amount = amount
        self.balanceBefore = balanceBefore
        self.balanceAfter = balanceAfter
        self.accountSequence = accountSequence
        self.businessAmount = businessAmount
        self.userShareRateSnapshot = userShareRateSnapshot
        self.businessNo = businessNo
        self.summary = summary
        self.businessOccurredAt = businessOccurredAt
        self.reversalStatus = reversalStatus
        self.postedAt = postedAt
        self.source = source
    }
}

/// 本人资金流水分页。
public struct FundTransactionPage: Equatable, Sendable {
    public let items: [FundTransaction]
    public let page: Int
    public let pageSize: Int
    public let total: Int

    public init(items: [FundTransaction], page: Int, pageSize: Int, total: Int) {
        self.items = items
        self.page = page
        self.pageSize = pageSize
        self.total = total
    }
}

/// 本人资金账户（不含公司分成比例等内部字段）。
public struct FundAccount: Equatable, Sendable, Identifiable {
    /// 账户标识。
    public let id: String
    /// 币种（CNY）。
    public let currency: String
    /// 余额（可为负）。
    public let balance: String
    /// 创建时间。
    public let createdAt: Date
    /// 最近更新时间。
    public let updatedAt: Date

    public init(id: String, currency: String, balance: String, createdAt: Date, updatedAt: Date) {
        self.id = id
        self.currency = currency
        self.balance = balance
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

/// 提款申请状态。
public enum FundWithdrawalStatus: String, Sendable, Equatable, CaseIterable {
    case pending = "PENDING"
    case approved = "APPROVED"
    case rejected = "REJECTED"

    /// 状态文案。
    public var title: String {
        switch self {
        case .pending: "审核中"
        case .approved: "已通过"
        case .rejected: "已拒绝"
        }
    }

    /// 状态语义色。
    public var tone: FundTone {
        switch self {
        case .pending: .warning
        case .approved: .success
        case .rejected: .danger
        }
    }
}

/// 提款状态页签筛选。
public enum FundWithdrawalStatusFilter: String, Sendable, Equatable, CaseIterable, Identifiable {
    case all = "ALL"
    case pending = "PENDING"
    case approved = "APPROVED"
    case rejected = "REJECTED"

    public var id: String { rawValue }

    /// 页签文案。
    public var title: String {
        switch self {
        case .all: "全部"
        case .pending: "审核中"
        case .approved: "已通过"
        case .rejected: "已拒绝"
        }
    }

    /// 对应状态过滤；全部返回 nil。
    public var status: FundWithdrawalStatus? {
        switch self {
        case .all: nil
        case .pending: .pending
        case .approved: .approved
        case .rejected: .rejected
        }
    }

    public init(status: FundWithdrawalStatus) {
        switch status {
        case .pending: self = .pending
        case .approved: self = .approved
        case .rejected: self = .rejected
        }
    }
}

/// 提款申请付款截图元数据。
public struct FundWithdrawalProof: Equatable, Sendable {
    /// 媒体资产标识。
    public let mediaAssetID: String
    /// 展示文件名。
    public let fileName: String
    /// 上传时间。
    public let uploadedAt: String

    public init(mediaAssetID: String, fileName: String, uploadedAt: String) {
        self.mediaAssetID = mediaAssetID
        self.fileName = fileName
        self.uploadedAt = uploadedAt
    }
}

/// 提款申请。
public struct FundWithdrawal: Equatable, Sendable, Identifiable {
    /// 申请标识。
    public let id: String
    /// 乐观锁版本号。
    public let version: Int
    /// 提款编号。
    public let withdrawalNo: String
    /// 申请人标识。
    public let userID: String
    /// 申请人名称。
    public let applicantName: String
    /// 申请人用户名。
    public let applicantUsername: String
    /// 申请人头像地址。
    public let applicantAvatarURL: String?
    /// 提款金额（两位小数字符串，CNY）。
    public let amount: String
    /// 币种编码。
    public let currency: String
    /// 状态。
    public let status: FundWithdrawalStatus
    /// 申请人账户当前余额（仅展示，不参与审批判断）。
    public let accountBalance: String
    /// 提交时间。
    public let submittedAt: String
    /// 审核时间。
    public let reviewedAt: String?
    /// 审核人名称。
    public let reviewerName: String?
    /// 审核人头像地址。
    public let reviewerAvatarURL: String?
    /// 拒绝原因。
    public let rejectReason: String?
    /// 付款截图元数据。
    public let paymentProof: FundWithdrawalProof?
    /// 资金入账批次编号。
    public let fundPostingBatchNo: String?

    public init(
        id: String,
        version: Int,
        withdrawalNo: String,
        userID: String,
        applicantName: String,
        applicantUsername: String,
        applicantAvatarURL: String?,
        amount: String,
        currency: String,
        status: FundWithdrawalStatus,
        accountBalance: String,
        submittedAt: String,
        reviewedAt: String?,
        reviewerName: String?,
        reviewerAvatarURL: String?,
        rejectReason: String?,
        paymentProof: FundWithdrawalProof?,
        fundPostingBatchNo: String?
    ) {
        self.id = id
        self.version = version
        self.withdrawalNo = withdrawalNo
        self.userID = userID
        self.applicantName = applicantName
        self.applicantUsername = applicantUsername
        self.applicantAvatarURL = applicantAvatarURL
        self.amount = amount
        self.currency = currency
        self.status = status
        self.accountBalance = accountBalance
        self.submittedAt = submittedAt
        self.reviewedAt = reviewedAt
        self.reviewerName = reviewerName
        self.reviewerAvatarURL = reviewerAvatarURL
        self.rejectReason = rejectReason
        self.paymentProof = paymentProof
        self.fundPostingBatchNo = fundPostingBatchNo
    }
}

/// 提款各状态计数（按本人全量数据，独立于状态筛选与分页）。
public struct FundWithdrawalStatusCounts: Equatable, Sendable {
    private let counts: [FundWithdrawalStatus: Int]

    public init(counts: [FundWithdrawalStatus: Int]) {
        self.counts = counts
    }

    /// 指定筛选的计数；全部为各状态之和，缺失按 0。
    public func count(for filter: FundWithdrawalStatusFilter) -> Int {
        switch filter {
        case .all:
            return counts.values.reduce(0, +)
        case .pending:
            return counts[.pending] ?? 0
        case .approved:
            return counts[.approved] ?? 0
        case .rejected:
            return counts[.rejected] ?? 0
        }
    }
}

/// 提款申请分页。
public struct FundWithdrawalPage: Equatable, Sendable {
    public let items: [FundWithdrawal]
    public let page: Int
    public let pageSize: Int
    public let total: Int
    public let statusCounts: FundWithdrawalStatusCounts

    public init(
        items: [FundWithdrawal],
        page: Int,
        pageSize: Int,
        total: Int,
        statusCounts: FundWithdrawalStatusCounts
    ) {
        self.items = items
        self.page = page
        self.pageSize = pageSize
        self.total = total
        self.statusCounts = statusCounts
    }
}

/// 本人流水查询条件（按 Web 首版仅关键词）。
public struct FundTransactionQuery: Equatable, Sendable {
    public let page: Int
    public let pageSize: Int
    public let keyword: String?

    public init(page: Int, pageSize: Int, keyword: String?) {
        self.page = page
        self.pageSize = pageSize
        self.keyword = keyword
    }
}

/// 本人提款申请查询条件。
public struct FundWithdrawalQuery: Equatable, Sendable {
    public let page: Int
    public let pageSize: Int
    public let statusFilter: FundWithdrawalStatusFilter

    public init(page: Int, pageSize: Int, statusFilter: FundWithdrawalStatusFilter) {
        self.page = page
        self.pageSize = pageSize
        self.statusFilter = statusFilter
    }
}

/// 提款金额校验失败原因。
public enum FundWithdrawalAmountError: Equatable, Sendable {
    case required
    case invalid
}

/// 提款金额校验结果。
public enum FundWithdrawalAmountValidation: Equatable, Sendable {
    case valid(String)
    case invalid(FundWithdrawalAmountError)
}

/// 创建提款成功的最小确认。
public struct FundWithdrawalMutationResult: Equatable, Sendable {
    public let id: String
    public let withdrawalNo: String
    public let status: FundWithdrawalStatus

    public init(id: String, withdrawalNo: String, status: FundWithdrawalStatus) {
        self.id = id
        self.withdrawalNo = withdrawalNo
        self.status = status
    }
}
