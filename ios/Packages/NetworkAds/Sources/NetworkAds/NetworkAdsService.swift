import Auth
import CoreKit
import Foundation
import Networking

/// 网络与广告领域错误：统一网络、登录状态、权限、未配置与存储错误。
public enum NetworkAdsError: Error, Sendable, Equatable {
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

    /// 可直接展示的文案；优先展示服务端中文业务提示。
    public var userMessage: String {
        switch self {
        case .network(.api(let response)):
            if response.statusCode == 401 {
                return "登录已失效，请重新登录"
            }
            let message = response.message.trimmingCharacters(in: .whitespacesAndNewlines)
            if !message.isEmpty {
                return message
            }
            return response.statusCode == 403 ? "当前账号没有执行该操作的权限" : "操作失败，请稍后重试"
        case .network(let error):
            return error.userMessage
        case .missingToken:
            return "登录已失效，请重新登录"
        case .storage:
            return "无法读取登录状态，请重试"
        case .notConfigured:
            return "网络与广告服务暂不可用，请稍后重试"
        }
    }

    /// 是否登录失效。
    public var isUnauthorized: Bool {
        switch self {
        case .missingToken: true
        default: apiError?.statusCode == 401
        }
    }

    /// 记录不存在或不可见（404）。
    public var isNotFound: Bool {
        apiError?.statusCode == 404
    }

    /// 缺少操作权限（403）。
    public var isForbidden: Bool {
        apiError?.statusCode == 403
    }

    /// 状态/幂等冲突（409）。
    public var isConflict: Bool {
        apiError?.statusCode == 409
    }

    /// 写操作是否结果未知（传输失败、响应解码失败或服务端 5xx）。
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

/// 网络与广告服务协议：四类本人接口与运营侧写操作。
public protocol NetworkAdsServing: Sendable {
    func proxyNodes() async throws -> ProxyNodeList
    func adAccounts() async throws -> [AdAccount]
    func proxyNodeRenewals(query: ProxyNodeRenewalQuery) async throws -> ProxyNodeRenewalPage
    func proxyNodeRenewalDetail(id: String) async throws -> ProxyNodeRenewal
    func proxyNodeRenewalQRData(id: String) async throws -> Data
    func proxyNodeRenewalProofData(id: String) async throws -> Data
    func eligibleProxyNodes() async throws -> [EligibleProxyNode]
    func createProxyNodeRenewal(proxyNodeID: String, requestKey: String) async throws -> ProxyNodeRenewalMutationResult
    func withdrawProxyNodeRenewal(id: String, expectedVersion: Int) async throws -> ProxyNodeRenewalMutationResult
    func advertisingRecharges(query: AdvertisingRechargeQuery) async throws -> AdvertisingRechargePage
    func advertisingRechargeDetail(id: String) async throws -> AdvertisingRecharge
    func advertisingRechargeQRData(id: String) async throws -> Data
    func advertisingRechargeProofData(id: String) async throws -> Data
    func createAdvertisingRecharge(input: AdvertisingRechargeCreateInput, requestKey: String) async throws -> AdvertisingRechargeMutationResult
    func uploadAdvertisingRechargeQR(data: Data, fileName: String, mimeType: String) async throws -> NetworkAdsMediaUpload
    func withdrawAdvertisingRecharge(id: String, expectedVersion: Int) async throws -> AdvertisingRechargeMutationResult
}

/// 网络与广告服务实现：token 读取、DTO 映射与错误归一化。
public struct NetworkAdsService: NetworkAdsServing, Sendable {
    let api: any NetworkAdsAPI
    let tokenStore: any TokenStoring

    public init(api: any NetworkAdsAPI, tokenStore: any TokenStoring) {
        self.api = api
        self.tokenStore = tokenStore
    }

    public func proxyNodes() async throws -> ProxyNodeList {
        try await perform { token in
            let response = try await api.listMyProxyNodes(token: token)
            return ProxyNodeList(
                items: response.items.map(Self.mapProxyNode),
                serverNow: response.serverNow,
                lastSyncedAt: response.lastSyncedAt
            )
        }
    }

    public func adAccounts() async throws -> [AdAccount] {
        try await perform { token in
            let response = try await api.listMyAdAccounts(token: token)
            return response.list.map(Self.mapAdAccount)
        }
    }

    public func proxyNodeRenewals(query: ProxyNodeRenewalQuery) async throws -> ProxyNodeRenewalPage {
        try await perform { token in
            let response = try await api.listSelfProxyNodeRenewals(
                token: token,
                status: query.statusFilter.queryValue,
                keyword: query.keyword,
                page: query.page,
                pageSize: query.pageSize
            )
            var counts: [ProxyNodeRenewalStatus: Int] = [:]
            for item in response.statusCounts {
                if let status = ProxyNodeRenewalStatus(rawValue: item.status.rawValue) {
                    counts[status] = item.count
                }
            }
            return ProxyNodeRenewalPage(
                items: response.items.map(Self.mapRenewal),
                page: Int(response.page),
                pageSize: Int(response.pageSize),
                total: Int(response.total),
                statusCounts: ProxyNodeRenewalStatusCounts(counts: counts)
            )
        }
    }

    public func proxyNodeRenewalDetail(id: String) async throws -> ProxyNodeRenewal {
        try await perform { token in
            Self.mapRenewal(try await api.getSelfProxyNodeRenewal(token: token, id: id))
        }
    }

    public func proxyNodeRenewalQRData(id: String) async throws -> Data {
        try await perform { token in
            try await api.proxyNodeRenewalQRData(token: token, id: id)
        }
    }

    public func proxyNodeRenewalProofData(id: String) async throws -> Data {
        try await perform { token in
            try await api.proxyNodeRenewalProofData(token: token, id: id)
        }
    }

    public func eligibleProxyNodes() async throws -> [EligibleProxyNode] {
        try await perform { token in
            let response = try await api.listEligibleProxyNodes(token: token)
            return response.map(Self.mapEligibleNode)
        }
    }

    public func createProxyNodeRenewal(proxyNodeID: String, requestKey: String) async throws -> ProxyNodeRenewalMutationResult {
        try await perform { token in
            let ack = try await api.createProxyNodeRenewal(token: token, proxyNodeID: proxyNodeID, requestKey: requestKey)
            guard let status = ProxyNodeRenewalStatus(rawValue: ack.status) else {
                throw NetworkError.decoding
            }
            return ProxyNodeRenewalMutationResult(id: ack.id, version: ack.version, renewalNo: ack.renewalNo, status: status)
        }
    }

    public func withdrawProxyNodeRenewal(id: String, expectedVersion: Int) async throws -> ProxyNodeRenewalMutationResult {
        try await perform { token in
            let ack = try await api.withdrawProxyNodeRenewal(token: token, id: id, expectedVersion: expectedVersion)
            guard let status = ProxyNodeRenewalStatus(rawValue: ack.status) else {
                throw NetworkError.decoding
            }
            return ProxyNodeRenewalMutationResult(id: ack.id, version: ack.version, renewalNo: ack.renewalNo, status: status)
        }
    }

    public func advertisingRecharges(query: AdvertisingRechargeQuery) async throws -> AdvertisingRechargePage {
        try await perform { token in
            let response = try await api.listSelfAdvertisingRecharges(
                token: token,
                status: query.statusFilter.queryValue,
                keyword: query.keyword,
                page: query.page,
                pageSize: query.pageSize
            )
            var counts: [AdvertisingRechargeStatus: Int] = [:]
            for item in response.statusCounts {
                if let status = AdvertisingRechargeStatus(rawValue: item.status.rawValue) {
                    counts[status] = item.count
                }
            }
            return AdvertisingRechargePage(
                items: response.items.map(Self.mapRecharge),
                page: Int(response.page),
                pageSize: Int(response.pageSize),
                total: Int(response.total),
                statusCounts: AdvertisingRechargeStatusCounts(counts: counts)
            )
        }
    }

    public func advertisingRechargeDetail(id: String) async throws -> AdvertisingRecharge {
        try await perform { token in
            Self.mapRecharge(try await api.getSelfAdvertisingRecharge(token: token, id: id))
        }
    }

    public func advertisingRechargeQRData(id: String) async throws -> Data {
        try await perform { token in
            try await api.advertisingRechargeQRData(token: token, id: id)
        }
    }

    public func advertisingRechargeProofData(id: String) async throws -> Data {
        try await perform { token in
            try await api.advertisingRechargeProofData(token: token, id: id)
        }
    }

    public func createAdvertisingRecharge(
        input: AdvertisingRechargeCreateInput,
        requestKey: String
    ) async throws -> AdvertisingRechargeMutationResult {
        try await perform { token in
            let ack = try await api.createAdvertisingRecharge(
                token: token,
                input: input.networkInput,
                requestKey: requestKey
            )
            guard let status = AdvertisingRechargeStatus(rawValue: ack.status) else {
                throw NetworkError.decoding
            }
            return AdvertisingRechargeMutationResult(id: ack.id, version: ack.version, rechargeNo: ack.rechargeNo, status: status)
        }
    }

    public func uploadAdvertisingRechargeQR(
        data: Data,
        fileName: String,
        mimeType: String
    ) async throws -> NetworkAdsMediaUpload {
        try await perform { token in
            let ack = try await api.uploadAdvertisingRechargeQR(
                token: token,
                data: data,
                fileName: fileName,
                mimeType: mimeType
            )
            return NetworkAdsMediaUpload(mediaAssetID: ack.mediaAssetId, fileName: ack.fileName)
        }
    }

    public func withdrawAdvertisingRecharge(
        id: String,
        expectedVersion: Int
    ) async throws -> AdvertisingRechargeMutationResult {
        try await perform { token in
            let ack = try await api.withdrawAdvertisingRecharge(token: token, id: id, expectedVersion: expectedVersion)
            guard let status = AdvertisingRechargeStatus(rawValue: ack.status) else {
                throw NetworkError.decoding
            }
            return AdvertisingRechargeMutationResult(id: ack.id, version: ack.version, rechargeNo: ack.rechargeNo, status: status)
        }
    }

    // MARK: - DTO 映射

    private static func mapProxyNode(_ dto: Components.Schemas.ProxyNodeDto) -> ProxyNode {
        ProxyNode(
            id: dto.id,
            providerProxyID: dto.providerProxyId,
            source: ProxyNodeSource(rawValue: dto.source.rawValue) ?? .ipfoxy,
            host: dto.host,
            publicIP: dto.publicIp,
            port: dto.port,
            proto: dto._protocol.rawValue,
            countryCode: dto.countryCode,
            countryName: dto.countryName,
            areaID: dto.areaId,
            ipType: ProxyNodeIPType(rawValue: dto.ipType.rawValue) ?? .manual,
            ipVersion: dto.ipVersion,
            autoExtend: dto.autoExtend,
            boughtAt: dto.boughtAt,
            expiresAt: dto.expiresAt,
            lastRenewedAt: dto.lastRenewedAt,
            username: dto.username,
            password: dto.password,
            credentialURI: dto.credentialUri,
            remark: dto.remark,
            credentialUnavailable: dto.credentialUnavailable,
            status: ProxyNodeStatus(rawValue: dto.status.rawValue) ?? .expired,
            assignedUserName: dto.assignedUser?.value1.displayName,
            assignedAt: dto.assignedAt,
            vendorMissing: dto.vendorMissing,
            lastSyncedAt: dto.lastSyncedAt
        )
    }

    private static func mapAdAccount(_ dto: Components.Schemas.AdAccountDto) -> AdAccount {
        AdAccount(
            id: dto.id,
            accountID: dto.accountId,
            accountName: dto.accountName,
            accountSource: AdAccountSource(rawValue: dto.accountSource.rawValue) ?? .selfOwned,
            companyCN: dto.companyCn,
            accountStatus: dto.accountStatus,
            accountStatusText: dto.accountStatusText,
            freeze: dto.freeze,
            disableReason: dto.disableReason,
            spendCap: dto.spendCap,
            amountSpent: dto.amountSpent,
            dailySpendLimit: dto.dailySpendLimit,
            disabledTransferAmount: dto.disabledTransferAmount,
            availableBalance: dto.availableBalance,
            sevenDayAverage: dto.sevenDayAverage,
            sustainableDays: dto.sustainableDays,
            lowBalance: dto.lowBalance,
            balanceAlertThreshold: dto.balanceAlertThreshold,
            vendorMissing: dto.vendorMissing,
            createdTime: dto.createdTime,
            vendorUpdatedAt: dto.vendorUpdatedAt,
            lastSyncedAt: dto.lastSyncedAt
        )
    }

    private static func mapPerson(_ dto: Components.Schemas.ProxyNodeRenewalPersonDto) -> NetworkAdsPerson {
        NetworkAdsPerson(id: dto.id, name: dto.name, avatarURL: dto.avatarUrl)
    }

    private static func mapMedia(_ dto: Components.Schemas.ProxyNodeRenewalMediaDto) -> NetworkAdsMedia {
        NetworkAdsMedia(mediaAssetID: dto.mediaAssetId, fileName: dto.fileName, uploadedAt: dto.uploadedAt)
    }

    private static func mapRenewal(_ dto: Components.Schemas.ProxyNodeRenewalDto) -> ProxyNodeRenewal {
        ProxyNodeRenewal(
            id: dto.id,
            version: dto.version,
            renewalNo: dto.renewalNo,
            status: ProxyNodeRenewalStatus(rawValue: dto.status.rawValue) ?? .pending,
            node: ProxyNodeRenewalNode(
                id: dto.node.id,
                source: ProxyNodeSource(rawValue: dto.node.source.rawValue) ?? .ipfoxy,
                providerProxyID: dto.node.providerProxyId,
                host: dto.node.host,
                port: dto.node.port,
                proto: dto.node._protocol.rawValue,
                countryCode: dto.node.countryCode,
                countryName: dto.node.countryName,
                ipType: dto.node.ipType,
                ipVersion: dto.node.ipVersion,
                expiresAt: dto.node.expiresAt
            ),
            applicant: mapPerson(dto.applicant),
            submittedAt: dto.submittedAt,
            paymentQr: dto.paymentQr.map { mapMedia($0.value1) },
            payment: dto.payment.map { payload in
                let payment = payload.value1
                return ProxyNodeRenewalPayment(
                    renewalCostCNY: payment.renewalCostCny,
                    proof: mapMedia(payment.proof),
                    paidAt: payment.paidAt,
                    paidBy: mapPerson(payment.paidBy),
                    fundPostingBatchNo: payment.fundPostingBatchNo
                )
            },
            reject: dto.reject.map { payload in
                let reject = payload.value1
                return ProxyNodeRenewalReject(
                    reviewedAt: reject.reviewedAt,
                    reviewedBy: mapPerson(reject.reviewedBy),
                    reason: reject.reason
                )
            },
            withdrawnAt: dto.withdrawnAt,
            void: dto.void.map { payload in
                let item = payload.value1
                return ProxyNodeRenewalVoid(
                    voidedAt: item.voidedAt,
                    voidedBy: mapPerson(item.voidedBy),
                    reason: item.reason,
                    reversalBatchNo: item.reversalBatchNo
                )
            }
        )
    }

    private static func mapEligibleNode(_ dto: Components.Schemas.EligibleProxyNodeDto) -> EligibleProxyNode {
        EligibleProxyNode(
            id: dto.id,
            source: ProxyNodeSource(rawValue: dto.source.rawValue) ?? .ipfoxy,
            providerProxyID: dto.providerProxyId,
            host: dto.host,
            port: dto.port,
            proto: dto._protocol.rawValue,
            countryCode: dto.countryCode,
            countryName: dto.countryName,
            ipType: dto.ipType,
            ipVersion: dto.ipVersion,
            expiresAt: dto.expiresAt
        )
    }

    private static func mapRechargePerson(_ dto: Components.Schemas.AdvertisingRechargePersonDto) -> NetworkAdsPerson {
        NetworkAdsPerson(id: dto.id, name: dto.name, avatarURL: dto.avatarUrl)
    }

    private static func mapRechargeMedia(_ dto: Components.Schemas.AdvertisingRechargeMediaDto) -> NetworkAdsMedia {
        NetworkAdsMedia(mediaAssetID: dto.mediaAssetId, fileName: dto.fileName, uploadedAt: dto.uploadedAt)
    }

    private static func mapRecharge(_ dto: Components.Schemas.AdvertisingRechargeDto) -> AdvertisingRecharge {
        AdvertisingRecharge(
            id: dto.id,
            version: dto.version,
            rechargeNo: dto.rechargeNo,
            status: AdvertisingRechargeStatus(rawValue: dto.status.rawValue) ?? .pending,
            accountType: AdvertisingAccountType(rawValue: dto.accountType.rawValue) ?? .personal,
            adAccountName: dto.adAccountName,
            adAccountNo: dto.adAccountNo,
            rechargeAmount: dto.rechargeAmount,
            rechargeCurrency: AdvertisingCurrency(rawValue: dto.rechargeCurrency.rawValue) ?? .cny,
            remark: dto.remark,
            applicant: mapRechargePerson(dto.applicant),
            submittedAt: dto.submittedAt,
            paymentQr: dto.paymentQr.map { mapRechargeMedia($0.value1) },
            payment: dto.payment.map { payload in
                let payment = payload.value1
                return AdvertisingRechargePayment(
                    amountCNY: payment.amountCny,
                    proof: mapRechargeMedia(payment.proof),
                    paidAt: payment.paidAt,
                    paidBy: mapRechargePerson(payment.paidBy),
                    fundPostingBatchNo: payment.fundPostingBatchNo
                )
            },
            reject: dto.reject.map { payload in
                let reject = payload.value1
                return AdvertisingRechargeReject(
                    reviewedAt: reject.reviewedAt,
                    reviewedBy: mapRechargePerson(reject.reviewedBy),
                    reason: reject.reason
                )
            },
            withdrawnAt: dto.withdrawnAt,
            void: dto.void.map { payload in
                let item = payload.value1
                return AdvertisingRechargeVoid(
                    voidedAt: item.voidedAt,
                    voidedBy: mapRechargePerson(item.voidedBy),
                    reason: item.reason,
                    reversalBatchNo: item.reversalBatchNo
                )
            }
        )
    }

    // MARK: - 错误归一化

    private func perform<T>(_ operation: (String) async throws -> T) async throws -> T {
        do {
            guard let token = try tokenStore.read() else {
                throw NetworkAdsError.missingToken
            }
            return try await operation(token)
        }
        catch is CancellationError {
            throw CancellationError()
        }
        catch let error as NetworkAdsError {
            throw error
        }
        catch let error as NetworkError {
            throw NetworkAdsError.network(error)
        }
        catch {
            throw NetworkAdsError.storage
        }
    }
}
