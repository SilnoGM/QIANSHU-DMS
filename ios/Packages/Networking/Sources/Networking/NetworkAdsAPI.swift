import Foundation
import HTTPTypes
import OpenAPIRuntime

/// 网络与广告网络协议：静态节点、猎豹广告户、静态续费与广告充值的本人接口。
///
/// 读取走生成客户端；写接口手工构造严格 JSON/multipart，写请求统一带 CSRF 头，
/// 创建申请额外携带 `Idempotency-Key`，撤回携带 `expectedVersion`。
public protocol NetworkAdsAPI: Sendable {
    /// 查询我的静态节点列表（`proxy_nodes_list_mine`）。
    func listMyProxyNodes(token: String) async throws -> NetworkAdsProxyNodeListResponse

    /// 查询我的猎豹广告账户列表（`ad_accounts_list_mine`）。
    func listMyAdAccounts(token: String) async throws -> NetworkAdsAdAccountListResponse

    /// 查询我的静态续费列表（`proxy_node_renewals_list_self`）。
    func listSelfProxyNodeRenewals(
        token: String,
        status: NetworkAdsProxyNodeRenewalStatusFilter,
        keyword: String?,
        page: Int,
        pageSize: Int
    ) async throws -> NetworkAdsProxyNodeRenewalPageResponse

    /// 查询我的静态续费详情（`proxy_node_renewals_get_self`）。
    func getSelfProxyNodeRenewal(token: String, id: String) async throws -> NetworkAdsProxyNodeRenewalResponse

    /// 读取我的静态续费收款码（`proxy_node_renewals_get_qr_self`）。
    func proxyNodeRenewalQRData(token: String, id: String) async throws -> Data

    /// 读取我的静态续费付款凭证（`proxy_node_renewals_get_payment_proof_self`）。
    func proxyNodeRenewalProofData(token: String, id: String) async throws -> Data

    /// 查询可提交续费的本人节点（`proxy_node_renewals_list_eligible_nodes`）。
    func listEligibleProxyNodes(token: String) async throws -> [NetworkAdsEligibleProxyNodeResponse]

    /// 创建静态续费申请（`proxy_node_renewals_create`）。
    func createProxyNodeRenewal(
        token: String,
        proxyNodeID: String,
        requestKey: String
    ) async throws -> NetworkAdsProxyNodeRenewalMutationAck

    /// 撤回静态续费申请（`proxy_node_renewals_withdraw`）。
    func withdrawProxyNodeRenewal(
        token: String,
        id: String,
        expectedVersion: Int
    ) async throws -> NetworkAdsProxyNodeRenewalMutationAck

    /// 查询我的广告充值列表（`advertising_recharges_list_self`）。
    func listSelfAdvertisingRecharges(
        token: String,
        status: NetworkAdsAdvertisingRechargeStatusFilter,
        keyword: String?,
        page: Int,
        pageSize: Int
    ) async throws -> NetworkAdsAdvertisingRechargePageResponse

    /// 查询我的广告充值详情（`advertising_recharges_get_self`）。
    func getSelfAdvertisingRecharge(token: String, id: String) async throws -> NetworkAdsAdvertisingRechargeResponse

    /// 读取我的广告充值收款码（`advertising_recharges_get_qr_self`）。
    func advertisingRechargeQRData(token: String, id: String) async throws -> Data

    /// 读取我的广告充值付款凭证（`advertising_recharges_get_payment_proof_self`）。
    func advertisingRechargeProofData(token: String, id: String) async throws -> Data

    /// 创建广告充值申请（`advertising_recharges_create`）。
    func createAdvertisingRecharge(
        token: String,
        input: NetworkAdsAdvertisingRechargeCreateInput,
        requestKey: String
    ) async throws -> NetworkAdsAdvertisingRechargeMutationAck

    /// 上传广告充值收款码（`advertising_recharges_upload_qr`，multipart）。
    func uploadAdvertisingRechargeQR(
        token: String,
        data: Data,
        fileName: String,
        mimeType: String
    ) async throws -> NetworkAdsMediaUploadAck

    /// 撤回广告充值申请（`advertising_recharges_withdraw`）。
    func withdrawAdvertisingRecharge(
        token: String,
        id: String,
        expectedVersion: Int
    ) async throws -> NetworkAdsAdvertisingRechargeMutationAck
}

extension MobileAuthAPIClient: NetworkAdsAPI {
    /// 查询我的静态节点列表。
    public func listMyProxyNodes(token: String) async throws -> NetworkAdsProxyNodeListResponse {
        let output = try await send(token: token) { client in
            try await client.proxyNodesListMine(.init())
        }
        switch output {
        case .ok(let response):
            return try response.body.json
        case .badRequest(let response):
            throw apiError(statusCode: 400, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .forbidden(let response):
            throw apiError(statusCode: 403, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .serviceUnavailable(let response):
            throw apiError(statusCode: 503, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    /// 查询我的猎豹广告账户列表。
    public func listMyAdAccounts(token: String) async throws -> NetworkAdsAdAccountListResponse {
        let output = try await send(token: token) { client in
            try await client.adAccountsListMine(.init())
        }
        switch output {
        case .ok(let response):
            return try response.body.json
        case .badRequest(let response):
            throw apiError(statusCode: 400, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .forbidden(let response):
            throw apiError(statusCode: 403, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    /// 查询我的静态续费列表。
    public func listSelfProxyNodeRenewals(
        token: String,
        status: NetworkAdsProxyNodeRenewalStatusFilter,
        keyword: String?,
        page: Int,
        pageSize: Int
    ) async throws -> NetworkAdsProxyNodeRenewalPageResponse {
        let output = try await send(token: token) { client in
            try await client.proxyNodeRenewalsListSelf(.init(query: .init(
                page: Double(page),
                pageSize: Double(pageSize),
                status: Self.proxyNodeRenewalStatusPayload(status),
                keyword: keyword
            )))
        }
        switch output {
        case .ok(let response):
            return try response.body.json
        case .badRequest(let response):
            throw apiError(statusCode: 400, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .forbidden(let response):
            throw apiError(statusCode: 403, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    /// 查询我的静态续费详情。
    public func getSelfProxyNodeRenewal(token: String, id: String) async throws -> NetworkAdsProxyNodeRenewalResponse {
        let output = try await send(token: token) { client in
            try await client.proxyNodeRenewalsGetSelf(.init(path: .init(id: id)))
        }
        switch output {
        case .ok(let response):
            return try response.body.json
        case .badRequest(let response):
            throw apiError(statusCode: 400, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .forbidden(let response):
            throw apiError(statusCode: 403, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .notFound(let response):
            throw apiError(statusCode: 404, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    /// 读取我的静态续费收款码内容。
    public func proxyNodeRenewalQRData(token: String, id: String) async throws -> Data {
        let output = try await send(token: token) { client in
            try await client.proxyNodeRenewalsGetQrSelf(.init(path: .init(id: id)))
        }
        switch output {
        case .ok(let response):
            switch response.body {
            case .jpeg(let payload), .png(let payload), .imageWebp(let payload):
                return try await Self.collect(payload, upTo: 10 * 1024 * 1024)
            }
        case .badRequest(let response):
            throw apiError(statusCode: 400, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .forbidden(let response):
            throw apiError(statusCode: 403, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .notFound(let response):
            throw apiError(statusCode: 404, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .serviceUnavailable(let response):
            throw apiError(statusCode: 503, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    /// 读取我的静态续费付款凭证内容。
    public func proxyNodeRenewalProofData(token: String, id: String) async throws -> Data {
        let output = try await send(token: token) { client in
            try await client.proxyNodeRenewalsGetPaymentProofSelf(.init(path: .init(id: id)))
        }
        switch output {
        case .ok(let response):
            switch response.body {
            case .jpeg(let payload), .png(let payload), .imageWebp(let payload):
                return try await Self.collect(payload, upTo: 10 * 1024 * 1024)
            }
        case .badRequest(let response):
            throw apiError(statusCode: 400, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .forbidden(let response):
            throw apiError(statusCode: 403, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .notFound(let response):
            throw apiError(statusCode: 404, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .serviceUnavailable(let response):
            throw apiError(statusCode: 503, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    /// 查询可提交续费的本人节点。
    public func listEligibleProxyNodes(token: String) async throws -> [NetworkAdsEligibleProxyNodeResponse] {
        let output = try await send(token: token) { client in
            try await client.proxyNodeRenewalsListEligibleNodes(.init())
        }
        switch output {
        case .ok(let response):
            return try response.body.json
        case .badRequest(let response):
            throw apiError(statusCode: 400, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .forbidden(let response):
            throw apiError(statusCode: 403, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    /// 创建静态续费申请。
    public func createProxyNodeRenewal(
        token: String,
        proxyNodeID: String,
        requestKey: String
    ) async throws -> NetworkAdsProxyNodeRenewalMutationAck {
        let request = try NetworkAdsProxyNodeRenewalWriteRequest.makeCreate(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            proxyNodeID: proxyNodeID,
            requestKey: requestKey
        )
        return try await sendSalesOrderWrite(request, as: NetworkAdsProxyNodeRenewalMutationAck.self)
    }

    /// 撤回静态续费申请。
    public func withdrawProxyNodeRenewal(
        token: String,
        id: String,
        expectedVersion: Int
    ) async throws -> NetworkAdsProxyNodeRenewalMutationAck {
        let request = try NetworkAdsProxyNodeRenewalWriteRequest.makeWithdraw(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            id: id,
            expectedVersion: expectedVersion
        )
        return try await sendSalesOrderWrite(request, as: NetworkAdsProxyNodeRenewalMutationAck.self)
    }

    /// 查询我的广告充值列表。
    public func listSelfAdvertisingRecharges(
        token: String,
        status: NetworkAdsAdvertisingRechargeStatusFilter,
        keyword: String?,
        page: Int,
        pageSize: Int
    ) async throws -> NetworkAdsAdvertisingRechargePageResponse {
        let output = try await send(token: token) { client in
            try await client.advertisingRechargesListSelf(.init(query: .init(
                page: Double(page),
                pageSize: Double(pageSize),
                status: Self.advertisingRechargeStatusPayload(status),
                keyword: keyword
            )))
        }
        switch output {
        case .ok(let response):
            return try response.body.json
        case .badRequest(let response):
            throw apiError(statusCode: 400, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .forbidden(let response):
            throw apiError(statusCode: 403, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    /// 查询我的广告充值详情。
    public func getSelfAdvertisingRecharge(token: String, id: String) async throws -> NetworkAdsAdvertisingRechargeResponse {
        let output = try await send(token: token) { client in
            try await client.advertisingRechargesGetSelf(.init(path: .init(id: id)))
        }
        switch output {
        case .ok(let response):
            return try response.body.json
        case .badRequest(let response):
            throw apiError(statusCode: 400, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .forbidden(let response):
            throw apiError(statusCode: 403, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .notFound(let response):
            throw apiError(statusCode: 404, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    /// 读取我的广告充值收款码内容。
    public func advertisingRechargeQRData(token: String, id: String) async throws -> Data {
        let output = try await send(token: token) { client in
            try await client.advertisingRechargesGetQrSelf(.init(path: .init(id: id)))
        }
        switch output {
        case .ok(let response):
            switch response.body {
            case .jpeg(let payload), .png(let payload), .imageWebp(let payload):
                return try await Self.collect(payload, upTo: 10 * 1024 * 1024)
            }
        case .badRequest(let response):
            throw apiError(statusCode: 400, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .forbidden(let response):
            throw apiError(statusCode: 403, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .notFound(let response):
            throw apiError(statusCode: 404, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .serviceUnavailable(let response):
            throw apiError(statusCode: 503, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    /// 读取我的广告充值付款凭证内容。
    public func advertisingRechargeProofData(token: String, id: String) async throws -> Data {
        let output = try await send(token: token) { client in
            try await client.advertisingRechargesGetPaymentProofSelf(.init(path: .init(id: id)))
        }
        switch output {
        case .ok(let response):
            switch response.body {
            case .jpeg(let payload), .png(let payload), .imageWebp(let payload):
                return try await Self.collect(payload, upTo: 10 * 1024 * 1024)
            }
        case .badRequest(let response):
            throw apiError(statusCode: 400, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .forbidden(let response):
            throw apiError(statusCode: 403, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .notFound(let response):
            throw apiError(statusCode: 404, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .serviceUnavailable(let response):
            throw apiError(statusCode: 503, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    /// 创建广告充值申请。
    public func createAdvertisingRecharge(
        token: String,
        input: NetworkAdsAdvertisingRechargeCreateInput,
        requestKey: String
    ) async throws -> NetworkAdsAdvertisingRechargeMutationAck {
        let request = try NetworkAdsAdvertisingRechargeWriteRequest.makeCreate(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            input: input,
            requestKey: requestKey
        )
        return try await sendSalesOrderWrite(request, as: NetworkAdsAdvertisingRechargeMutationAck.self)
    }

    /// 上传广告充值收款码。
    public func uploadAdvertisingRechargeQR(
        token: String,
        data: Data,
        fileName: String,
        mimeType: String
    ) async throws -> NetworkAdsMediaUploadAck {
        let request = try NetworkAdsAdvertisingRechargeWriteRequest.makeUploadQR(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            data: data,
            fileName: fileName,
            mimeType: mimeType
        )
        return try await sendSalesOrderWrite(request, as: NetworkAdsMediaUploadAck.self)
    }

    /// 撤回广告充值申请。
    public func withdrawAdvertisingRecharge(
        token: String,
        id: String,
        expectedVersion: Int
    ) async throws -> NetworkAdsAdvertisingRechargeMutationAck {
        let request = try NetworkAdsAdvertisingRechargeWriteRequest.makeWithdraw(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            id: id,
            expectedVersion: expectedVersion
        )
        return try await sendSalesOrderWrite(request, as: NetworkAdsAdvertisingRechargeMutationAck.self)
    }

    private static func proxyNodeRenewalStatusPayload(
        _ value: NetworkAdsProxyNodeRenewalStatusFilter
    ) -> Operations.ProxyNodeRenewalsListSelf.Input.Query.StatusPayload {
        switch value {
        case .all: .all
        case .pendingPaymentCode: .pendingPaymentCode
        case .pending: .pending
        case .completed: .completed
        case .rejected: .rejected
        case .withdrawn: .withdrawn
        case .voided: .voided
        }
    }

    private static func advertisingRechargeStatusPayload(
        _ value: NetworkAdsAdvertisingRechargeStatusFilter
    ) -> Operations.AdvertisingRechargesListSelf.Input.Query.StatusPayload {
        switch value {
        case .all: .all
        case .pending: .pending
        case .pendingPaymentCode: .pendingPaymentCode
        case .paid: .paid
        case .rejected: .rejected
        case .withdrawn: .withdrawn
        case .voided: .voided
        }
    }
}
