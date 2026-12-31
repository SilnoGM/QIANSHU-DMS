import Foundation
import Networking

/// 网络与广告页面的语义色。
public enum NetworkAdsTone: Sendable, Equatable {
    case success
    case warning
    case danger
    case neutral
    case info
}

// MARK: - 静态代理

/// 静态节点来源。
public enum ProxyNodeSource: String, Sendable, Equatable, CaseIterable {
    case ipfoxy = "IPFOXY"
    case manual = "MANUAL"

    /// 来源展示文案。
    public var title: String {
        switch self {
        case .ipfoxy: "IPFoxy"
        case .manual: "手动维护"
        }
    }
}

/// 静态节点 IP 类型。
public enum ProxyNodeIPType: String, Sendable, Equatable, CaseIterable {
    case staticDataCenter = "STATIC_DATACENTER"
    case staticISP = "STATIC_ISP"
    case staticISPPro = "STATIC_ISP_PRO"
    case manual = "MANUAL"

    /// 节点类型展示文案（对齐 Web）。
    public var title: String {
        switch self {
        case .staticDataCenter: "静态数据中心"
        case .staticISP: "静态住宅"
        case .staticISPPro: "静态住宅 Pro"
        case .manual: "手动维护"
        }
    }
}

/// 静态节点到期状态（与 Web 和服务端同口径）。
public enum ProxyNodeStatus: String, Sendable, Equatable, CaseIterable {
    case active = "ACTIVE"
    case expiringSoon = "EXPIRING_SOON"
    case expiringCritical = "EXPIRING_CRITICAL"
    case expired = "EXPIRED"

    /// 状态语义色。
    public var tone: NetworkAdsTone {
        switch self {
        case .active: .success
        case .expiringSoon: .warning
        case .expiringCritical, .expired: .danger
        }
    }
}

/// 静态节点筛选（顺序对齐 Web：默认正常）。
public enum ProxyNodeFilter: String, Sendable, Equatable, CaseIterable {
    case active
    case expiring
    case expiring2d
    case expired
    case all

    /// 筛选标题。
    public var title: String {
        switch self {
        case .active: "正常"
        case .expiring: "7 天内到期"
        case .expiring2d: "2 天内到期"
        case .expired: "已过期"
        case .all: "全部"
        }
    }
}

/// 静态节点卡片使用的服务端字段。
public struct ProxyNode: Identifiable, Equatable, Sendable {
    public let id: String
    public let providerProxyID: String
    public let source: ProxyNodeSource
    public let host: String
    public let publicIP: String?
    public let port: Int
    public let proto: String
    public let countryCode: String?
    public let countryName: String?
    public let areaID: String?
    public let ipType: ProxyNodeIPType
    public let ipVersion: String
    public let autoExtend: Bool
    public let boughtAt: Date?
    public let expiresAt: Date
    public let lastRenewedAt: Date?
    public let username: String?
    public let password: String?
    public let credentialURI: String?
    public let remark: String?
    public let credentialUnavailable: Bool
    public let status: ProxyNodeStatus
    public let assignedUserName: String?
    public let assignedAt: Date?
    public let vendorMissing: Bool
    public let lastSyncedAt: Date

    public init(
        id: String,
        providerProxyID: String,
        source: ProxyNodeSource,
        host: String,
        publicIP: String?,
        port: Int,
        proto: String,
        countryCode: String?,
        countryName: String?,
        areaID: String?,
        ipType: ProxyNodeIPType,
        ipVersion: String,
        autoExtend: Bool,
        boughtAt: Date?,
        expiresAt: Date,
        lastRenewedAt: Date?,
        username: String?,
        password: String?,
        credentialURI: String?,
        remark: String?,
        credentialUnavailable: Bool,
        status: ProxyNodeStatus,
        assignedUserName: String?,
        assignedAt: Date?,
        vendorMissing: Bool,
        lastSyncedAt: Date
    ) {
        self.id = id
        self.providerProxyID = providerProxyID
        self.source = source
        self.host = host
        self.publicIP = publicIP
        self.port = port
        self.proto = proto
        self.countryCode = countryCode
        self.countryName = countryName
        self.areaID = areaID
        self.ipType = ipType
        self.ipVersion = ipVersion
        self.autoExtend = autoExtend
        self.boughtAt = boughtAt
        self.expiresAt = expiresAt
        self.lastRenewedAt = lastRenewedAt
        self.username = username
        self.password = password
        self.credentialURI = credentialURI
        self.remark = remark
        self.credentialUnavailable = credentialUnavailable
        self.status = status
        self.assignedUserName = assignedUserName
        self.assignedAt = assignedAt
        self.vendorMissing = vendorMissing
        self.lastSyncedAt = lastSyncedAt
    }
}

/// 静态节点列表响应。
public struct ProxyNodeList: Equatable, Sendable {
    public let items: [ProxyNode]
    public let serverNow: Date
    public let lastSyncedAt: Date?

    public init(items: [ProxyNode], serverNow: Date, lastSyncedAt: Date?) {
        self.items = items
        self.serverNow = serverNow
        self.lastSyncedAt = lastSyncedAt
    }
}

// MARK: - 猎豹广告户

/// 广告账户来源。
public enum AdAccountSource: String, Sendable, Equatable, CaseIterable {
    case selfOwned = "SELF"
    case authorized = "AUTHORIZED"

    /// 是否授权户（卡片显示「授权户」标签）。
    public var isAuthorized: Bool {
        self == .authorized
    }
}

/// 猎豹广告户筛选。
public enum AdAccountFilter: String, Sendable, Equatable, CaseIterable {
    case all
    case low
    case exhausted
    case frozen

    /// 筛选标题（对齐 Web）。
    public var title: String {
        switch self {
        case .all: "全部"
        case .low: "余额预警 <$30"
        case .exhausted: "已耗尽"
        case .frozen: "冻结"
        }
    }
}

/// 猎豹广告账户卡片数据。
public struct AdAccount: Identifiable, Equatable, Sendable {
    public let id: String
    public let accountID: String
    public let accountName: String
    public let accountSource: AdAccountSource
    public let companyCN: String?
    public let accountStatus: Int
    public let accountStatusText: String?
    public let freeze: Int?
    public let disableReason: Int
    public let spendCap: String
    public let amountSpent: String
    public let dailySpendLimit: String?
    public let disabledTransferAmount: String
    public let availableBalance: String?
    public let sevenDayAverage: String?
    public let sustainableDays: Int?
    public let lowBalance: Bool
    public let balanceAlertThreshold: Double
    public let vendorMissing: Bool
    public let createdTime: Date
    public let vendorUpdatedAt: Date?
    public let lastSyncedAt: Date

    public init(
        id: String,
        accountID: String,
        accountName: String,
        accountSource: AdAccountSource,
        companyCN: String?,
        accountStatus: Int,
        accountStatusText: String?,
        freeze: Int?,
        disableReason: Int,
        spendCap: String,
        amountSpent: String,
        dailySpendLimit: String?,
        disabledTransferAmount: String,
        availableBalance: String?,
        sevenDayAverage: String?,
        sustainableDays: Int?,
        lowBalance: Bool,
        balanceAlertThreshold: Double,
        vendorMissing: Bool,
        createdTime: Date,
        vendorUpdatedAt: Date?,
        lastSyncedAt: Date
    ) {
        self.id = id
        self.accountID = accountID
        self.accountName = accountName
        self.accountSource = accountSource
        self.companyCN = companyCN
        self.accountStatus = accountStatus
        self.accountStatusText = accountStatusText
        self.freeze = freeze
        self.disableReason = disableReason
        self.spendCap = spendCap
        self.amountSpent = amountSpent
        self.dailySpendLimit = dailySpendLimit
        self.disabledTransferAmount = disabledTransferAmount
        self.availableBalance = availableBalance
        self.sevenDayAverage = sevenDayAverage
        self.sustainableDays = sustainableDays
        self.lowBalance = lowBalance
        self.balanceAlertThreshold = balanceAlertThreshold
        self.vendorMissing = vendorMissing
        self.createdTime = createdTime
        self.vendorUpdatedAt = vendorUpdatedAt
        self.lastSyncedAt = lastSyncedAt
    }
}

// MARK: - 静态续费

/// 静态续费状态。
public enum ProxyNodeRenewalStatus: String, Sendable, Equatable, CaseIterable {
    case pendingPaymentCode = "PENDING_PAYMENT_CODE"
    case pending = "PENDING"
    case completed = "COMPLETED"
    case rejected = "REJECTED"
    case withdrawn = "WITHDRAWN"
    case voided = "VOIDED"

    /// 状态文案（对齐 Web 中文）。
    public var title: String {
        switch self {
        case .pendingPaymentCode: "待补收款码"
        case .pending: "待付款"
        case .completed: "已完成"
        case .rejected: "已驳回"
        case .withdrawn: "已撤回"
        case .voided: "已作废"
        }
    }

    /// 状态语义色。
    public var tone: NetworkAdsTone {
        switch self {
        case .pendingPaymentCode: .info
        case .pending: .warning
        case .completed: .success
        case .rejected: .danger
        case .withdrawn, .voided: .neutral
        }
    }
}

/// 静态续费列表筛选（默认全部 + 服务端六状态）。
public enum ProxyNodeRenewalFilter: String, Sendable, Equatable, CaseIterable {
    case all = "ALL"
    case pendingPaymentCode = "PENDING_PAYMENT_CODE"
    case pending = "PENDING"
    case completed = "COMPLETED"
    case rejected = "REJECTED"
    case withdrawn = "WITHDRAWN"
    case voided = "VOIDED"

    /// 页签标题。
    public var title: String {
        switch self {
        case .all: "全部"
        default: ProxyNodeRenewalStatus(rawValue: rawValue)?.title ?? rawValue
        }
    }

    /// 对应查询参数枚举。
    public var queryValue: NetworkAdsProxyNodeRenewalStatusFilter {
        NetworkAdsProxyNodeRenewalStatusFilter(rawValue: rawValue) ?? .all
    }
}

/// 静态续费节点快照。
public struct ProxyNodeRenewalNode: Equatable, Sendable {
    public let id: String
    public let source: ProxyNodeSource
    public let providerProxyID: String
    public let host: String
    public let port: Int
    public let proto: String
    public let countryCode: String?
    public let countryName: String?
    public let ipType: String
    public let ipVersion: String
    public let expiresAt: Date

    public init(
        id: String,
        source: ProxyNodeSource,
        providerProxyID: String,
        host: String,
        port: Int,
        proto: String,
        countryCode: String?,
        countryName: String?,
        ipType: String,
        ipVersion: String,
        expiresAt: Date
    ) {
        self.id = id
        self.source = source
        self.providerProxyID = providerProxyID
        self.host = host
        self.port = port
        self.proto = proto
        self.countryCode = countryCode
        self.countryName = countryName
        self.ipType = ipType
        self.ipVersion = ipVersion
        self.expiresAt = expiresAt
    }
}

/// 静态续费人员引用。
public struct NetworkAdsPerson: Equatable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let avatarURL: String?

    public init(id: String, name: String, avatarURL: String?) {
        self.id = id
        self.name = name
        self.avatarURL = avatarURL
    }
}

/// 静态续费媒体资产。
public struct NetworkAdsMedia: Equatable, Sendable {
    public let mediaAssetID: String
    public let fileName: String
    public let uploadedAt: String

    public init(mediaAssetID: String, fileName: String, uploadedAt: String) {
        self.mediaAssetID = mediaAssetID
        self.fileName = fileName
        self.uploadedAt = uploadedAt
    }
}

/// 静态续费付款信息。
public struct ProxyNodeRenewalPayment: Equatable, Sendable {
    public let renewalCostCNY: String
    public let proof: NetworkAdsMedia
    public let paidAt: String
    public let paidBy: NetworkAdsPerson
    public let fundPostingBatchNo: String?

    public init(
        renewalCostCNY: String,
        proof: NetworkAdsMedia,
        paidAt: String,
        paidBy: NetworkAdsPerson,
        fundPostingBatchNo: String?
    ) {
        self.renewalCostCNY = renewalCostCNY
        self.proof = proof
        self.paidAt = paidAt
        self.paidBy = paidBy
        self.fundPostingBatchNo = fundPostingBatchNo
    }
}

/// 静态续费驳回信息。
public struct ProxyNodeRenewalReject: Equatable, Sendable {
    public let reviewedAt: String
    public let reviewedBy: NetworkAdsPerson
    public let reason: String

    public init(reviewedAt: String, reviewedBy: NetworkAdsPerson, reason: String) {
        self.reviewedAt = reviewedAt
        self.reviewedBy = reviewedBy
        self.reason = reason
    }
}

/// 静态续费作废信息。
public struct ProxyNodeRenewalVoid: Equatable, Sendable {
    public let voidedAt: String
    public let voidedBy: NetworkAdsPerson
    public let reason: String
    public let reversalBatchNo: String?

    public init(voidedAt: String, voidedBy: NetworkAdsPerson, reason: String, reversalBatchNo: String?) {
        self.voidedAt = voidedAt
        self.voidedBy = voidedBy
        self.reason = reason
        self.reversalBatchNo = reversalBatchNo
    }
}

/// 静态续费申请。
public struct ProxyNodeRenewal: Identifiable, Equatable, Sendable {
    public let id: String
    public let version: Int
    public let renewalNo: String
    public let status: ProxyNodeRenewalStatus
    public let node: ProxyNodeRenewalNode
    public let applicant: NetworkAdsPerson
    public let submittedAt: String
    public let paymentQr: NetworkAdsMedia?
    public let payment: ProxyNodeRenewalPayment?
    public let reject: ProxyNodeRenewalReject?
    public let withdrawnAt: String?
    public let void: ProxyNodeRenewalVoid?

    public init(
        id: String,
        version: Int,
        renewalNo: String,
        status: ProxyNodeRenewalStatus,
        node: ProxyNodeRenewalNode,
        applicant: NetworkAdsPerson,
        submittedAt: String,
        paymentQr: NetworkAdsMedia?,
        payment: ProxyNodeRenewalPayment?,
        reject: ProxyNodeRenewalReject?,
        withdrawnAt: String?,
        void: ProxyNodeRenewalVoid?
    ) {
        self.id = id
        self.version = version
        self.renewalNo = renewalNo
        self.status = status
        self.node = node
        self.applicant = applicant
        self.submittedAt = submittedAt
        self.paymentQr = paymentQr
        self.payment = payment
        self.reject = reject
        self.withdrawnAt = withdrawnAt
        self.void = void
    }
}

/// 静态续费状态计数（all 为六状态求和）。
public struct ProxyNodeRenewalStatusCounts: Equatable, Sendable {
    private let counts: [ProxyNodeRenewalStatus: Int]

    public init(counts: [ProxyNodeRenewalStatus: Int]) {
        self.counts = counts
    }

    public func count(for filter: ProxyNodeRenewalFilter) -> Int {
        switch filter {
        case .all: counts.values.reduce(0, +)
        default: counts[ProxyNodeRenewalStatus(rawValue: filter.rawValue) ?? .pending] ?? 0
        }
    }
}

/// 静态续费分页响应。
public struct ProxyNodeRenewalPage: Equatable, Sendable {
    public let items: [ProxyNodeRenewal]
    public let page: Int
    public let pageSize: Int
    public let total: Int
    public let statusCounts: ProxyNodeRenewalStatusCounts

    public init(
        items: [ProxyNodeRenewal],
        page: Int,
        pageSize: Int,
        total: Int,
        statusCounts: ProxyNodeRenewalStatusCounts
    ) {
        self.items = items
        self.page = page
        self.pageSize = pageSize
        self.total = total
        self.statusCounts = statusCounts
    }
}

/// 可续费节点摘要。
public struct EligibleProxyNode: Identifiable, Equatable, Sendable {
    public let id: String
    public let source: ProxyNodeSource
    public let providerProxyID: String
    public let host: String
    public let port: Int
    public let proto: String
    public let countryCode: String?
    public let countryName: String?
    public let ipType: String
    public let ipVersion: String
    public let expiresAt: Date

    public init(
        id: String,
        source: ProxyNodeSource,
        providerProxyID: String,
        host: String,
        port: Int,
        proto: String,
        countryCode: String?,
        countryName: String?,
        ipType: String,
        ipVersion: String,
        expiresAt: Date
    ) {
        self.id = id
        self.source = source
        self.providerProxyID = providerProxyID
        self.host = host
        self.port = port
        self.proto = proto
        self.countryCode = countryCode
        self.countryName = countryName
        self.ipType = ipType
        self.ipVersion = ipVersion
        self.expiresAt = expiresAt
    }
}

/// 静态续费查询条件。
public struct ProxyNodeRenewalQuery: Equatable, Sendable {
    public let page: Int
    public let pageSize: Int
    public let statusFilter: ProxyNodeRenewalFilter
    public let keyword: String?

    public init(page: Int, pageSize: Int, statusFilter: ProxyNodeRenewalFilter, keyword: String?) {
        self.page = page
        self.pageSize = pageSize
        self.statusFilter = statusFilter
        self.keyword = keyword
    }
}

/// 静态续费创建/撤回结果。
public struct ProxyNodeRenewalMutationResult: Equatable, Sendable {
    public let id: String
    public let version: Int
    public let renewalNo: String
    public let status: ProxyNodeRenewalStatus

    public init(id: String, version: Int, renewalNo: String, status: ProxyNodeRenewalStatus) {
        self.id = id
        self.version = version
        self.renewalNo = renewalNo
        self.status = status
    }
}

// MARK: - 广告户充值

/// 广告充值状态。
public enum AdvertisingRechargeStatus: String, Sendable, Equatable, CaseIterable {
    case pending = "PENDING"
    case pendingPaymentCode = "PENDING_PAYMENT_CODE"
    case paid = "PAID"
    case rejected = "REJECTED"
    case withdrawn = "WITHDRAWN"
    case voided = "VOIDED"

    /// 状态文案。
    public var title: String {
        switch self {
        case .pending: "待付款"
        case .pendingPaymentCode: "补充付款码"
        case .paid: "已付款"
        case .rejected: "已驳回"
        case .withdrawn: "已撤回"
        case .voided: "已作废"
        }
    }

    /// 状态语义色。
    public var tone: NetworkAdsTone {
        switch self {
        case .pending: .warning
        case .pendingPaymentCode: .info
        case .paid: .success
        case .rejected: .danger
        case .withdrawn, .voided: .neutral
        }
    }
}

/// 广告充值列表筛选（顺序对齐 Web：全部、待付款、补充付款码、已付款、已驳回、已撤回、已作废）。
public enum AdvertisingRechargeFilter: String, Sendable, Equatable, CaseIterable {
    case all = "ALL"
    case pending = "PENDING"
    case pendingPaymentCode = "PENDING_PAYMENT_CODE"
    case paid = "PAID"
    case rejected = "REJECTED"
    case withdrawn = "WITHDRAWN"
    case voided = "VOIDED"

    /// 页签标题。
    public var title: String {
        switch self {
        case .all: "全部"
        default: AdvertisingRechargeStatus(rawValue: rawValue)?.title ?? rawValue
        }
    }

    /// 对应查询参数枚举。
    public var queryValue: NetworkAdsAdvertisingRechargeStatusFilter {
        NetworkAdsAdvertisingRechargeStatusFilter(rawValue: rawValue) ?? .all
    }
}

/// 广告充值账户类型（领域层枚举）。
public enum AdvertisingAccountType: String, Sendable, Equatable, CaseIterable {
    case personal = "PERSONAL"
    case nonPersonal = "NON_PERSONAL"

    /// 展示文案。
    public var title: String {
        switch self {
        case .personal: "个人户"
        case .nonPersonal: "非个人户"
        }
    }

    /// 创建请求值。
    public var requestValue: NetworkAdsAdvertisingRechargeAccountType {
        switch self {
        case .personal: .personal
        case .nonPersonal: .nonPersonal
        }
    }
}

/// 广告充值币种（领域层枚举）。
public enum AdvertisingCurrency: String, Sendable, Equatable, CaseIterable {
    case cny = "CNY"
    case usd = "USD"

    /// 展示文案。
    public var title: String { rawValue }

    /// 默认币种（个人户 CNY、非个人户 USD）。
    public static func defaultCurrency(for type: AdvertisingAccountType) -> AdvertisingCurrency {
        type == .personal ? .cny : .usd
    }

    /// 请求值。
    public var requestValue: NetworkAdsAdvertisingRechargeCurrency {
        self == .cny ? .cny : .usd
    }
}

/// 广告充值付款信息。
public struct AdvertisingRechargePayment: Equatable, Sendable {
    public let amountCNY: String
    public let proof: NetworkAdsMedia
    public let paidAt: String
    public let paidBy: NetworkAdsPerson
    public let fundPostingBatchNo: String?

    public init(
        amountCNY: String,
        proof: NetworkAdsMedia,
        paidAt: String,
        paidBy: NetworkAdsPerson,
        fundPostingBatchNo: String?
    ) {
        self.amountCNY = amountCNY
        self.proof = proof
        self.paidAt = paidAt
        self.paidBy = paidBy
        self.fundPostingBatchNo = fundPostingBatchNo
    }
}

/// 广告充值驳回信息。
public struct AdvertisingRechargeReject: Equatable, Sendable {
    public let reviewedAt: String
    public let reviewedBy: NetworkAdsPerson
    public let reason: String

    public init(reviewedAt: String, reviewedBy: NetworkAdsPerson, reason: String) {
        self.reviewedAt = reviewedAt
        self.reviewedBy = reviewedBy
        self.reason = reason
    }
}

/// 广告充值作废信息。
public struct AdvertisingRechargeVoid: Equatable, Sendable {
    public let voidedAt: String
    public let voidedBy: NetworkAdsPerson
    public let reason: String
    public let reversalBatchNo: String?

    public init(voidedAt: String, voidedBy: NetworkAdsPerson, reason: String, reversalBatchNo: String?) {
        self.voidedAt = voidedAt
        self.voidedBy = voidedBy
        self.reason = reason
        self.reversalBatchNo = reversalBatchNo
    }
}

/// 广告充值申请。
public struct AdvertisingRecharge: Identifiable, Equatable, Sendable {
    public let id: String
    public let version: Int
    public let rechargeNo: String
    public let status: AdvertisingRechargeStatus
    public let accountType: AdvertisingAccountType
    public let adAccountName: String
    public let adAccountNo: String
    public let rechargeAmount: String
    public let rechargeCurrency: AdvertisingCurrency
    public let remark: String?
    public let applicant: NetworkAdsPerson
    public let submittedAt: String
    public let paymentQr: NetworkAdsMedia?
    public let payment: AdvertisingRechargePayment?
    public let reject: AdvertisingRechargeReject?
    public let withdrawnAt: String?
    public let void: AdvertisingRechargeVoid?

    public init(
        id: String,
        version: Int,
        rechargeNo: String,
        status: AdvertisingRechargeStatus,
        accountType: AdvertisingAccountType,
        adAccountName: String,
        adAccountNo: String,
        rechargeAmount: String,
        rechargeCurrency: AdvertisingCurrency,
        remark: String?,
        applicant: NetworkAdsPerson,
        submittedAt: String,
        paymentQr: NetworkAdsMedia?,
        payment: AdvertisingRechargePayment?,
        reject: AdvertisingRechargeReject?,
        withdrawnAt: String?,
        void: AdvertisingRechargeVoid?
    ) {
        self.id = id
        self.version = version
        self.rechargeNo = rechargeNo
        self.status = status
        self.accountType = accountType
        self.adAccountName = adAccountName
        self.adAccountNo = adAccountNo
        self.rechargeAmount = rechargeAmount
        self.rechargeCurrency = rechargeCurrency
        self.remark = remark
        self.applicant = applicant
        self.submittedAt = submittedAt
        self.paymentQr = paymentQr
        self.payment = payment
        self.reject = reject
        self.withdrawnAt = withdrawnAt
        self.void = void
    }
}

/// 广告充值状态计数（all 为六状态求和）。
public struct AdvertisingRechargeStatusCounts: Equatable, Sendable {
    private let counts: [AdvertisingRechargeStatus: Int]

    public init(counts: [AdvertisingRechargeStatus: Int]) {
        self.counts = counts
    }

    public func count(for filter: AdvertisingRechargeFilter) -> Int {
        switch filter {
        case .all: counts.values.reduce(0, +)
        default: counts[AdvertisingRechargeStatus(rawValue: filter.rawValue) ?? .pending] ?? 0
        }
    }
}

/// 广告充值分页响应。
public struct AdvertisingRechargePage: Equatable, Sendable {
    public let items: [AdvertisingRecharge]
    public let page: Int
    public let pageSize: Int
    public let total: Int
    public let statusCounts: AdvertisingRechargeStatusCounts

    public init(
        items: [AdvertisingRecharge],
        page: Int,
        pageSize: Int,
        total: Int,
        statusCounts: AdvertisingRechargeStatusCounts
    ) {
        self.items = items
        self.page = page
        self.pageSize = pageSize
        self.total = total
        self.statusCounts = statusCounts
    }
}

/// 广告充值查询条件。
public struct AdvertisingRechargeQuery: Equatable, Sendable {
    public let page: Int
    public let pageSize: Int
    public let statusFilter: AdvertisingRechargeFilter
    public let keyword: String?

    public init(page: Int, pageSize: Int, statusFilter: AdvertisingRechargeFilter, keyword: String?) {
        self.page = page
        self.pageSize = pageSize
        self.statusFilter = statusFilter
        self.keyword = keyword
    }
}

/// 广告充值创建输入（领域层）。
public struct AdvertisingRechargeCreateInput: Equatable, Sendable {
    public let accountType: AdvertisingAccountType
    public let adAccountName: String
    public let adAccountNo: String
    public let rechargeAmount: String
    public let rechargeCurrency: AdvertisingCurrency
    public let paymentQrMediaAssetID: String?
    public let remark: String?

    public init(
        accountType: AdvertisingAccountType,
        adAccountName: String,
        adAccountNo: String,
        rechargeAmount: String,
        rechargeCurrency: AdvertisingCurrency,
        paymentQrMediaAssetID: String?,
        remark: String?
    ) {
        self.accountType = accountType
        self.adAccountName = adAccountName
        self.adAccountNo = adAccountNo
        self.rechargeAmount = rechargeAmount
        self.rechargeCurrency = rechargeCurrency
        self.paymentQrMediaAssetID = paymentQrMediaAssetID
        self.remark = remark
    }

    /// 映射为网络层严格请求输入。
    public var networkInput: NetworkAdsAdvertisingRechargeCreateInput {
        NetworkAdsAdvertisingRechargeCreateInput(
            accountType: accountType.requestValue,
            adAccountName: adAccountName,
            adAccountNo: adAccountNo,
            rechargeAmount: rechargeAmount,
            rechargeCurrency: rechargeCurrency.requestValue,
            paymentQrMediaAssetID: paymentQrMediaAssetID,
            remark: remark
        )
    }
}

/// 广告充值创建/撤回结果。
public struct AdvertisingRechargeMutationResult: Equatable, Sendable {
    public let id: String
    public let version: Int
    public let rechargeNo: String
    public let status: AdvertisingRechargeStatus

    public init(id: String, version: Int, rechargeNo: String, status: AdvertisingRechargeStatus) {
        self.id = id
        self.version = version
        self.rechargeNo = rechargeNo
        self.status = status
    }
}

/// 收款码上传结果。
public struct NetworkAdsMediaUpload: Equatable, Sendable {
    public let mediaAssetID: String
    public let fileName: String

    public init(mediaAssetID: String, fileName: String) {
        self.mediaAssetID = mediaAssetID
        self.fileName = fileName
    }
}

/// 私有图片类型（用于会话级图片缓存与加载分发）。
public enum NetworkAdsImageKind: String, Sendable, Equatable, CaseIterable {
    case proxyNodeRenewalQR
    case proxyNodeRenewalProof
    case advertisingRechargeQR
    case advertisingRechargeProof
}

/// 广告充值粘贴识别结果。
public struct AdvertisingRechargePasteResult: Equatable, Sendable {
    public let adAccountName: String?
    public let adAccountNo: String?
    public let conflictingNumbers: Bool

    public init(adAccountName: String?, adAccountNo: String?, conflictingNumbers: Bool) {
        self.adAccountName = adAccountName
        self.adAccountNo = adAccountNo
        self.conflictingNumbers = conflictingNumbers
    }
}
