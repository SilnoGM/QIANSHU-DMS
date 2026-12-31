import Auth
import Foundation
import NetworkAds
import Networking

/// 解析测试用 ISO 时间（必须带时区）。
func networkAdsDate(_ raw: String) -> Date {
    let fractional = ISO8601DateFormatter()
    fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let date = fractional.date(from: raw) { return date }
    let plain = ISO8601DateFormatter()
    plain.formatOptions = [.withInternetDateTime]
    return plain.date(from: raw)!
}

/// 静态节点测试工厂。
func networkAdsTestNode(
    id: String = "node-1",
    source: ProxyNodeSource = .ipfoxy,
    host: String = "203.0.113.10",
    port: Int = 1080,
    proto: String = "SOCKS5",
    countryCode: String? = "TW",
    countryName: String? = "台湾",
    ipType: ProxyNodeIPType = .staticISP,
    expiresAt: Date = networkAdsDate("2026-12-20T08:00:00.000Z"),
    username: String? = "user",
    password: String? = "pass",
    credentialURI: String? = nil,
    credentialUnavailable: Bool = false,
    status: ProxyNodeStatus = .active,
    vendorMissing: Bool = false,
    lastSyncedAt: Date = networkAdsDate("2026-12-01T08:00:00.000Z")
) -> ProxyNode {
    ProxyNode(
        id: id,
        providerProxyID: "provider-\(id)",
        source: source,
        host: host,
        publicIP: nil,
        port: port,
        proto: proto,
        countryCode: countryCode,
        countryName: countryName,
        areaID: nil,
        ipType: ipType,
        ipVersion: "IPv4",
        autoExtend: false,
        boughtAt: networkAdsDate("2026-11-01T08:00:00.000Z"),
        expiresAt: expiresAt,
        lastRenewedAt: nil,
        username: username,
        password: password,
        credentialURI: credentialURI,
        remark: nil,
        credentialUnavailable: credentialUnavailable,
        status: status,
        assignedUserName: "孙伟",
        assignedAt: networkAdsDate("2026-11-01T08:00:00.000Z"),
        vendorMissing: vendorMissing,
        lastSyncedAt: lastSyncedAt
    )
}

/// 猎豹广告账户测试工厂。
func networkAdsTestAdAccount(
    id: String = "ad-1",
    accountID: String = "2709967836064258",
    accountName: String = "YN-QS-02",
    accountSource: AdAccountSource = .selfOwned,
    freeze: Int? = nil,
    spendCap: String = "1000.00",
    amountSpent: String = "400.00",
    availableBalance: String? = "600.00",
    sevenDayAverage: String? = "10.00",
    sustainableDays: Int? = 60,
    lowBalance: Bool = false,
    balanceAlertThreshold: Double = 30,
    vendorMissing: Bool = false
) -> AdAccount {
    AdAccount(
        id: id,
        accountID: accountID,
        accountName: accountName,
        accountSource: accountSource,
        companyCN: "千树文化",
        accountStatus: 1,
        accountStatusText: "正常",
        freeze: freeze,
        disableReason: 0,
        spendCap: spendCap,
        amountSpent: amountSpent,
        dailySpendLimit: "200.00",
        disabledTransferAmount: "0.00",
        availableBalance: availableBalance,
        sevenDayAverage: sevenDayAverage,
        sustainableDays: sustainableDays,
        lowBalance: lowBalance,
        balanceAlertThreshold: balanceAlertThreshold,
        vendorMissing: vendorMissing,
        createdTime: networkAdsDate("2026-11-01T08:00:00.000Z"),
        vendorUpdatedAt: networkAdsDate("2026-12-01T08:00:00.000Z"),
        lastSyncedAt: networkAdsDate("2026-12-01T08:05:00.000Z")
    )
}

/// 静态续费测试工厂。
func networkAdsTestRenewal(
    id: String = "renewal-1",
    version: Int = 1,
    renewalNo: String = "SR/20261201-0001",
    status: ProxyNodeRenewalStatus = .pending,
    paymentQr: NetworkAdsMedia? = nil,
    payment: ProxyNodeRenewalPayment? = nil
) -> ProxyNodeRenewal {
    ProxyNodeRenewal(
        id: id,
        version: version,
        renewalNo: renewalNo,
        status: status,
        node: ProxyNodeRenewalNode(
            id: "node-1",
            source: .ipfoxy,
            providerProxyID: "provider-1",
            host: "203.0.113.10",
            port: 1080,
            proto: "VLESS",
            countryCode: "TW",
            countryName: "台湾",
            ipType: "STATIC_ISP",
            ipVersion: "IPv4",
            expiresAt: networkAdsDate("2026-12-20T08:00:00.000Z")
        ),
        applicant: NetworkAdsPerson(id: "u-1", name: "孙伟", avatarURL: nil),
        submittedAt: "2026-12-01T08:00:00.000Z",
        paymentQr: paymentQr,
        payment: payment,
        reject: nil,
        withdrawnAt: nil,
        void: nil
    )
}

/// 可续费节点测试工厂。
func networkAdsTestEligibleNode(
    id: String = "node-1",
    host: String = "203.0.113.10",
    port: Int = 1080,
    expiresAt: Date = networkAdsDate("2026-12-20T08:00:00.000Z")
) -> EligibleProxyNode {
    EligibleProxyNode(
        id: id,
        source: .ipfoxy,
        providerProxyID: "provider-\(id)",
        host: host,
        port: port,
        proto: "VLESS",
        countryCode: "TW",
        countryName: "台湾",
        ipType: "STATIC_ISP",
        ipVersion: "IPv4",
        expiresAt: expiresAt
    )
}

/// 广告充值测试工厂。
func networkAdsTestRecharge(
    id: String = "recharge-1",
    version: Int = 1,
    rechargeNo: String = "AR/20261201-0001",
    status: AdvertisingRechargeStatus = .pending,
    accountType: AdvertisingAccountType = .personal,
    adAccountName: String = "YN-QS-02",
    adAccountNo: String = "2709967836064258",
    rechargeAmount: String = "500.00",
    rechargeCurrency: AdvertisingCurrency = .cny,
    remark: String? = nil,
    paymentQr: NetworkAdsMedia? = nil,
    payment: AdvertisingRechargePayment? = nil
) -> AdvertisingRecharge {
    AdvertisingRecharge(
        id: id,
        version: version,
        rechargeNo: rechargeNo,
        status: status,
        accountType: accountType,
        adAccountName: adAccountName,
        adAccountNo: adAccountNo,
        rechargeAmount: rechargeAmount,
        rechargeCurrency: rechargeCurrency,
        remark: remark,
        applicant: NetworkAdsPerson(id: "u-1", name: "孙伟", avatarURL: nil),
        submittedAt: "2026-12-01T08:00:00.000Z",
        paymentQr: paymentQr,
        payment: payment,
        reject: nil,
        withdrawnAt: nil,
        void: nil
    )
}

/// 可直接挂载闭包的网络与广告服务替身。
final class FakeNetworkAdsServing: NetworkAdsServing, @unchecked Sendable {
    var proxyNodesHandler: (() async throws -> ProxyNodeList)?
    var adAccountsHandler: (() async throws -> [AdAccount])?
    var renewalsHandler: ((ProxyNodeRenewalQuery) async throws -> ProxyNodeRenewalPage)?
    var renewalDetailHandler: ((String) async throws -> ProxyNodeRenewal)?
    var renewalQRHandler: ((String) async throws -> Data)?
    var renewalProofHandler: ((String) async throws -> Data)?
    var eligibleNodesHandler: (() async throws -> [EligibleProxyNode])?
    var createRenewalHandler: ((String, String) async throws -> ProxyNodeRenewalMutationResult)?
    var withdrawRenewalHandler: ((String, Int) async throws -> ProxyNodeRenewalMutationResult)?
    var rechargesHandler: ((AdvertisingRechargeQuery) async throws -> AdvertisingRechargePage)?
    var rechargeDetailHandler: ((String) async throws -> AdvertisingRecharge)?
    var rechargeQRHandler: ((String) async throws -> Data)?
    var rechargeProofHandler: ((String) async throws -> Data)?
    var createRechargeHandler: ((AdvertisingRechargeCreateInput, String) async throws -> AdvertisingRechargeMutationResult)?
    var uploadQRHandler: ((Data, String, String) async throws -> NetworkAdsMediaUpload)?
    var withdrawRechargeHandler: ((String, Int) async throws -> AdvertisingRechargeMutationResult)?

    private(set) var proxyNodesCallCount = 0
    private(set) var adAccountsCallCount = 0
    private(set) var renewalQueries: [ProxyNodeRenewalQuery] = []
    private(set) var renewalDetailIDs: [String] = []
    private(set) var eligibleNodesCallCount = 0
    private(set) var createRenewalCalls: [(proxyNodeID: String, requestKey: String)] = []
    private(set) var withdrawRenewalCalls: [(id: String, expectedVersion: Int)] = []
    private(set) var rechargeQueries: [AdvertisingRechargeQuery] = []
    private(set) var rechargeDetailIDs: [String] = []
    private(set) var createRechargeCalls: [(input: AdvertisingRechargeCreateInput, requestKey: String)] = []
    private(set) var uploadQRCalls: [(fileName: String, mimeType: String, byteCount: Int)] = []
    private(set) var withdrawRechargeCalls: [(id: String, expectedVersion: Int)] = []

    func proxyNodes() async throws -> ProxyNodeList {
        proxyNodesCallCount += 1
        if let proxyNodesHandler { return try await proxyNodesHandler() }
        return ProxyNodeList(items: [], serverNow: Date(), lastSyncedAt: nil)
    }

    func adAccounts() async throws -> [AdAccount] {
        adAccountsCallCount += 1
        if let adAccountsHandler { return try await adAccountsHandler() }
        return []
    }

    func proxyNodeRenewals(query: ProxyNodeRenewalQuery) async throws -> ProxyNodeRenewalPage {
        renewalQueries.append(query)
        if let renewalsHandler { return try await renewalsHandler(query) }
        return ProxyNodeRenewalPage(items: [], page: query.page, pageSize: query.pageSize, total: 0, statusCounts: ProxyNodeRenewalStatusCounts(counts: [:]))
    }

    func proxyNodeRenewalDetail(id: String) async throws -> ProxyNodeRenewal {
        renewalDetailIDs.append(id)
        if let renewalDetailHandler { return try await renewalDetailHandler(id) }
        return networkAdsTestRenewal(id: id)
    }

    func proxyNodeRenewalQRData(id: String) async throws -> Data {
        if let renewalQRHandler { return try await renewalQRHandler(id) }
        return Data()
    }

    func proxyNodeRenewalProofData(id: String) async throws -> Data {
        if let renewalProofHandler { return try await renewalProofHandler(id) }
        return Data()
    }

    func eligibleProxyNodes() async throws -> [EligibleProxyNode] {
        eligibleNodesCallCount += 1
        if let eligibleNodesHandler { return try await eligibleNodesHandler() }
        return []
    }

    func createProxyNodeRenewal(proxyNodeID: String, requestKey: String) async throws -> ProxyNodeRenewalMutationResult {
        createRenewalCalls.append((proxyNodeID, requestKey))
        if let createRenewalHandler { return try await createRenewalHandler(proxyNodeID, requestKey) }
        return ProxyNodeRenewalMutationResult(id: "renewal-new", version: 1, renewalNo: "SR/NEW", status: .pending)
    }

    func withdrawProxyNodeRenewal(id: String, expectedVersion: Int) async throws -> ProxyNodeRenewalMutationResult {
        withdrawRenewalCalls.append((id, expectedVersion))
        if let withdrawRenewalHandler { return try await withdrawRenewalHandler(id, expectedVersion) }
        return ProxyNodeRenewalMutationResult(id: id, version: expectedVersion + 1, renewalNo: "SR/1", status: .withdrawn)
    }

    func advertisingRecharges(query: AdvertisingRechargeQuery) async throws -> AdvertisingRechargePage {
        rechargeQueries.append(query)
        if let rechargesHandler { return try await rechargesHandler(query) }
        return AdvertisingRechargePage(items: [], page: query.page, pageSize: query.pageSize, total: 0, statusCounts: AdvertisingRechargeStatusCounts(counts: [:]))
    }

    func advertisingRechargeDetail(id: String) async throws -> AdvertisingRecharge {
        rechargeDetailIDs.append(id)
        if let rechargeDetailHandler { return try await rechargeDetailHandler(id) }
        return networkAdsTestRecharge(id: id)
    }

    func advertisingRechargeQRData(id: String) async throws -> Data {
        if let rechargeQRHandler { return try await rechargeQRHandler(id) }
        return Data()
    }

    func advertisingRechargeProofData(id: String) async throws -> Data {
        if let rechargeProofHandler { return try await rechargeProofHandler(id) }
        return Data()
    }

    func createAdvertisingRecharge(
        input: AdvertisingRechargeCreateInput,
        requestKey: String
    ) async throws -> AdvertisingRechargeMutationResult {
        createRechargeCalls.append((input, requestKey))
        if let createRechargeHandler { return try await createRechargeHandler(input, requestKey) }
        return AdvertisingRechargeMutationResult(id: "recharge-new", version: 1, rechargeNo: "AR/NEW", status: .pending)
    }

    func uploadAdvertisingRechargeQR(
        data: Data,
        fileName: String,
        mimeType: String
    ) async throws -> NetworkAdsMediaUpload {
        uploadQRCalls.append((fileName, mimeType, data.count))
        if let uploadQRHandler { return try await uploadQRHandler(data, fileName, mimeType) }
        return NetworkAdsMediaUpload(mediaAssetID: "media-new", fileName: fileName)
    }

    func withdrawAdvertisingRecharge(
        id: String,
        expectedVersion: Int
    ) async throws -> AdvertisingRechargeMutationResult {
        withdrawRechargeCalls.append((id, expectedVersion))
        if let withdrawRechargeHandler { return try await withdrawRechargeHandler(id, expectedVersion) }
        return AdvertisingRechargeMutationResult(id: id, version: expectedVersion + 1, rechargeNo: "AR/1", status: .withdrawn)
    }
}

/// 网络与广告 TokenStoring 测试替身。
final class NetworkAdsTestTokenStore: TokenStoring, @unchecked Sendable {
    let token: String?

    init(token: String? = "token-1") {
        self.token = token
    }

    func read() throws -> String? { token }
    func save(_ token: String) throws {}
    func delete() throws {}
}
