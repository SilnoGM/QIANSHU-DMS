import Foundation
import HTTPTypes
import OpenAPIRuntime

/// 个人财务网络协议：本人资金账户、本人流水、本人提款列表/详情/付款截图与提款申请创建。
///
/// 所有接口均按会话身份强制归属，客户端不传 userId/accountId；读取走生成客户端，
/// 提款创建手工构造严格 JSON 请求并携带 `Idempotency-Key`。
public protocol FundAccountsAPI: Sendable {
    /// 查询我的资金账户（`fund_accounts_get_self`；未开户返回 nil）。
    func getSelfFundAccount(token: String) async throws -> FundSelfAccountResponse

    /// 查询我的资金流水（`fund_transactions_list_self`）。
    func listSelfFundTransactions(
        token: String,
        keyword: String?,
        page: Int,
        pageSize: Int
    ) async throws -> FundSelfTransactionPageResponse

    /// 查询我的提款申请列表（`fund_withdrawals_list_self`）。
    func listSelfFundWithdrawals(
        token: String,
        status: FundWithdrawalStatusFilterValue?,
        page: Int,
        pageSize: Int
    ) async throws -> FundWithdrawalPageResponse

    /// 查询我的提款申请详情（`fund_withdrawals_get_self`）。
    func getSelfFundWithdrawal(
        token: String,
        id: String
    ) async throws -> FundWithdrawalResponse

    /// 读取我的提款申请付款截图（`fund_withdrawals_get_payment_proof_self`）。
    func fundWithdrawalPaymentProofData(
        token: String,
        id: String
    ) async throws -> Data

    /// 创建提款申请（`fund_withdrawals_create`，带幂等键）。
    func createFundWithdrawal(
        token: String,
        amount: String,
        requestKey: String
    ) async throws -> FundWithdrawalMutationAck
}

extension MobileAuthAPIClient: FundAccountsAPI {
    /// 查询我的资金账户。
    public func getSelfFundAccount(token: String) async throws -> FundSelfAccountResponse {
        let output = try await send(token: token) { client in
            try await client.fundAccountsGetSelf(.init())
        }
        switch output {
        case .ok(let response):
            return try response.body.json
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .forbidden(let response):
            throw apiError(statusCode: 403, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    /// 查询我的资金流水。
    public func listSelfFundTransactions(
        token: String,
        keyword: String?,
        page: Int,
        pageSize: Int
    ) async throws -> FundSelfTransactionPageResponse {
        let output = try await send(token: token) { client in
            try await client.fundTransactionsListSelf(.init(query: .init(
                page: page,
                pageSize: pageSize,
                direction: nil,
                occurredFrom: nil,
                occurredTo: nil,
                postingTypeId: nil,
                keyword: keyword,
                sortBy: nil,
                sortOrder: nil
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

    /// 查询我的提款申请列表。
    public func listSelfFundWithdrawals(
        token: String,
        status: FundWithdrawalStatusFilterValue?,
        page: Int,
        pageSize: Int
    ) async throws -> FundWithdrawalPageResponse {
        let output = try await send(token: token) { client in
            try await client.fundWithdrawalsListSelf(.init(query: .init(
                page: Double(page),
                pageSize: Double(pageSize),
                status: status.map(Self.fundWithdrawalStatusPayload)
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

    /// 查询我的提款申请详情。
    public func getSelfFundWithdrawal(
        token: String,
        id: String
    ) async throws -> FundWithdrawalResponse {
        let output = try await send(token: token) { client in
            try await client.fundWithdrawalsGetSelf(.init(path: .init(id: id)))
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

    /// 读取我的提款申请付款截图。
    public func fundWithdrawalPaymentProofData(
        token: String,
        id: String
    ) async throws -> Data {
        let output = try await send(token: token) { client in
            try await client.fundWithdrawalsGetPaymentProofSelf(.init(path: .init(id: id)))
        }
        switch output {
        case .ok(let response):
            let body: HTTPBody
            switch response.body {
            case .jpeg(let payload), .png(let payload), .imageWebp(let payload):
                body = payload
            }
            return try await Self.collect(body, upTo: 16 * 1024 * 1024)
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

    /// 创建提款申请。
    public func createFundWithdrawal(
        token: String,
        amount: String,
        requestKey: String
    ) async throws -> FundWithdrawalMutationAck {
        let request = try FundWithdrawalWriteRequest.makeCreate(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            amount: amount,
            requestKey: requestKey
        )
        return try await sendSalesOrderWrite(request, as: FundWithdrawalMutationAck.self)
    }

    private static func fundWithdrawalStatusPayload(
        _ value: FundWithdrawalStatusFilterValue
    ) -> Operations.FundWithdrawalsListSelf.Input.Query.StatusPayload {
        switch value {
        case .all: .all
        case .pending: .pending
        case .approved: .approved
        case .rejected: .rejected
        }
    }
}
