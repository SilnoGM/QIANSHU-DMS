import Foundation
import HTTPTypes

/// 我的静态节点列表响应（`proxy_nodes_list_mine`）。
public typealias NetworkAdsProxyNodeListResponse = Components.Schemas.ProxyNodeListDto
/// 我的猎豹广告户列表响应（`ad_accounts_list_mine`）。
public typealias NetworkAdsAdAccountListResponse = Components.Schemas.AdAccountListDto
/// 我的静态续费分页响应（`proxy_node_renewals_list_self`）。
public typealias NetworkAdsProxyNodeRenewalPageResponse = Components.Schemas.ProxyNodeRenewalPageDto
/// 静态续费详情响应（`proxy_node_renewals_get_self`）。
public typealias NetworkAdsProxyNodeRenewalResponse = Components.Schemas.ProxyNodeRenewalDto
/// 静态续费可选节点响应（`proxy_node_renewals_list_eligible_nodes`）。
public typealias NetworkAdsEligibleProxyNodeResponse = Components.Schemas.EligibleProxyNodeDto
/// 我的广告充值分页响应（`advertising_recharges_list_self`）。
public typealias NetworkAdsAdvertisingRechargePageResponse = Components.Schemas.AdvertisingRechargePageDto
/// 广告充值详情响应（`advertising_recharges_get_self`）。
public typealias NetworkAdsAdvertisingRechargeResponse = Components.Schemas.AdvertisingRechargeDto

/// 静态续费状态筛选（与契约 `status` 查询参数对齐）。
public enum NetworkAdsProxyNodeRenewalStatusFilter: String, Sendable, Equatable, CaseIterable {
    case all = "ALL"
    case pendingPaymentCode = "PENDING_PAYMENT_CODE"
    case pending = "PENDING"
    case completed = "COMPLETED"
    case rejected = "REJECTED"
    case withdrawn = "WITHDRAWN"
    case voided = "VOIDED"
}

/// 广告充值状态筛选（与契约 `status` 查询参数对齐）。
public enum NetworkAdsAdvertisingRechargeStatusFilter: String, Sendable, Equatable, CaseIterable {
    case all = "ALL"
    case pending = "PENDING"
    case pendingPaymentCode = "PENDING_PAYMENT_CODE"
    case paid = "PAID"
    case rejected = "REJECTED"
    case withdrawn = "WITHDRAWN"
    case voided = "VOIDED"
}

/// 广告充值账户类型。
public enum NetworkAdsAdvertisingRechargeAccountType: String, Sendable, Equatable, CaseIterable {
    case personal = "PERSONAL"
    case nonPersonal = "NON_PERSONAL"
}

/// 广告充值币种（仅美元与人民币）。
public enum NetworkAdsAdvertisingRechargeCurrency: String, Sendable, Equatable, CaseIterable {
    case cny = "CNY"
    case usd = "USD"
}

/// 创建广告充值请求输入。
///
/// 非个人户不携带 `paymentQrMediaAssetId`，备注空白时不携带 `remark`，以匹配服务端
/// 严格字段白名单与跨字段校验。
public struct NetworkAdsAdvertisingRechargeCreateInput: Sendable, Equatable {
    public let accountType: NetworkAdsAdvertisingRechargeAccountType
    public let adAccountName: String
    public let adAccountNo: String
    public let rechargeAmount: String
    public let rechargeCurrency: NetworkAdsAdvertisingRechargeCurrency
    public let paymentQrMediaAssetID: String?
    public let remark: String?

    public init(
        accountType: NetworkAdsAdvertisingRechargeAccountType,
        adAccountName: String,
        adAccountNo: String,
        rechargeAmount: String,
        rechargeCurrency: NetworkAdsAdvertisingRechargeCurrency,
        paymentQrMediaAssetID: String? = nil,
        remark: String? = nil
    ) {
        self.accountType = accountType
        self.adAccountName = adAccountName
        self.adAccountNo = adAccountNo
        self.rechargeAmount = rechargeAmount
        self.rechargeCurrency = rechargeCurrency
        self.paymentQrMediaAssetID = paymentQrMediaAssetID
        self.remark = remark
    }
}

/// 静态续费创建/撤回响应最小确认；服务端返回完整 DTO，额外字段忽略。
public struct NetworkAdsProxyNodeRenewalMutationAck: Decodable, Sendable, Equatable {
    public let id: String
    public let version: Int
    public let renewalNo: String
    public let status: String

    public init(id: String, version: Int, renewalNo: String, status: String) {
        self.id = id
        self.version = version
        self.renewalNo = renewalNo
        self.status = status
    }
}

/// 广告充值创建/撤回响应最小确认。
public struct NetworkAdsAdvertisingRechargeMutationAck: Decodable, Sendable, Equatable {
    public let id: String
    public let version: Int
    public let rechargeNo: String
    public let status: String

    public init(id: String, version: Int, rechargeNo: String, status: String) {
        self.id = id
        self.version = version
        self.rechargeNo = rechargeNo
        self.status = status
    }
}

/// 广告充值收款码上传响应。
public struct NetworkAdsMediaUploadAck: Decodable, Sendable, Equatable {
    public let mediaAssetId: String
    public let fileName: String

    public init(mediaAssetId: String, fileName: String) {
        self.mediaAssetId = mediaAssetId
        self.fileName = fileName
    }
}

/// 静态续费显式 JSON 写请求构造器。
public enum NetworkAdsProxyNodeRenewalWriteRequest {
    /// 构造创建静态续费请求（POST，携带幂等键）。
    public static func makeCreate(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        proxyNodeID: String,
        requestKey: String
    ) throws -> URLRequest {
        try SalesOrderWriteRequest.make(
            method: "POST",
            path: "api/proxy-node-renewals",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            idempotencyKey: requestKey,
            body: ["proxyNodeId": proxyNodeID]
        )
    }

    /// 构造撤回静态续费请求（POST，携带乐观锁版本号）。
    public static func makeWithdraw(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        id: String,
        expectedVersion: Int
    ) throws -> URLRequest {
        try SalesOrderWriteRequest.make(
            method: "POST",
            path: "api/proxy-node-renewals/\(id)/withdrawals",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            body: ["expectedVersion": expectedVersion]
        )
    }
}

/// 广告充值显式 JSON / multipart 写请求构造器。
public enum NetworkAdsAdvertisingRechargeWriteRequest {
    public static let maxUploadBytes = 10 * 1024 * 1024
    private static let allowedMimeTypes: Set<String> = ["image/jpeg", "image/png", "image/webp"]

    /// 构造创建广告充值请求（POST，携带幂等键；可选字段按契约省略）。
    public static func makeCreate(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        input: NetworkAdsAdvertisingRechargeCreateInput,
        requestKey: String
    ) throws -> URLRequest {
        var body: [String: Any] = [
            "accountType": input.accountType.rawValue,
            "adAccountName": input.adAccountName,
            "adAccountNo": input.adAccountNo,
            "rechargeAmount": input.rechargeAmount,
            "rechargeCurrency": input.rechargeCurrency.rawValue,
        ]
        if let qr = input.paymentQrMediaAssetID {
            body["paymentQrMediaAssetId"] = qr
        }
        if let remark = input.remark {
            body["remark"] = remark
        }
        return try SalesOrderWriteRequest.make(
            method: "POST",
            path: "api/advertising-recharges",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            idempotencyKey: requestKey,
            body: body
        )
    }

    /// 构造撤回广告充值请求（POST，携带乐观锁版本号）。
    public static func makeWithdraw(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        id: String,
        expectedVersion: Int
    ) throws -> URLRequest {
        try SalesOrderWriteRequest.make(
            method: "POST",
            path: "api/advertising-recharges/\(id)/withdrawals",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            body: ["expectedVersion": expectedVersion]
        )
    }

    /// 构造上传广告充值收款码请求（multipart，`mediaType=IMAGE` 必须在 `file` 前）。
    public static func makeUploadQR(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        data: Data,
        fileName: String,
        mimeType: String,
        boundary: String = "QsNetworkAdsBoundary-\(UUID().uuidString)"
    ) throws -> URLRequest {
        guard allowedMimeTypes.contains(mimeType), data.count <= maxUploadBytes else {
            throw NetworkError.invalidResponse(statusCode: 422)
        }
        var request = URLRequest(url: baseURL.appending(path: "api/advertising-recharges/qr-uploads"))
        request.httpMethod = "POST"
        request.httpBody = multipartBody(data: data, fileName: fileName, mimeType: mimeType, boundary: boundary)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("1", forHTTPHeaderField: "X-Qianshu-CSRF")
        request.setValue(metadata.clientVersion, forHTTPHeaderField: "X-Client-Version")
        request.setValue(metadata.platform, forHTTPHeaderField: "X-Client-Platform")
        request.setValue(metadata.contractVersion, forHTTPHeaderField: "X-Contract-Version")
        return request
    }

    static func multipartBody(data: Data, fileName: String, mimeType: String, boundary: String) -> Data {
        let safeFileName = sanitizeFileName(fileName)
        var body = Data()
        body.reserveCapacity(data.count + 320)
        body.appendString("--\(boundary)\r\n")
        body.appendString("Content-Disposition: form-data; name=\"mediaType\"\r\n")
        body.appendString("Content-Type: text/plain; charset=utf-8\r\n\r\n")
        body.appendString("IMAGE\r\n")
        body.appendString("--\(boundary)\r\n")
        body.appendString("Content-Disposition: form-data; name=\"file\"; filename=\"\(safeFileName)\"\r\n")
        body.appendString("Content-Type: \(mimeType)\r\n\r\n")
        body.append(data)
        body.appendString("\r\n--\(boundary)--\r\n")
        return body
    }

    private static func sanitizeFileName(_ value: String) -> String {
        let cleaned = value.unicodeScalars
            .filter { scalar in
                scalar.value >= 0x20
                    && scalar != "\""
                    && scalar != "\\"
                    && scalar != "/"
                    && scalar != "\r"
                    && scalar != "\n"
            }
            .map(String.init)
            .joined()
        let trimmed = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "advertising-recharge-qr.jpg" : String(trimmed.prefix(160))
    }
}

private extension Data {
    mutating func appendString(_ value: String) {
        append(contentsOf: value.utf8)
    }
}
