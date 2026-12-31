import Foundation

/// 我的资金账户响应（`fund_accounts_get_self`，未开户时 `account == nil`）。
public typealias FundSelfAccountResponse = Components.Schemas.FundSelfAccountResponseDto
/// 我的资金流水分页响应（`fund_transactions_list_self`）。
public typealias FundSelfTransactionPageResponse = Components.Schemas.FundSelfTransactionPageDto
/// 我的提款申请分页响应（`fund_withdrawals_list_self`）。
public typealias FundWithdrawalPageResponse = Components.Schemas.FundWithdrawalPageDto
/// 提款申请详情响应（`fund_withdrawals_get_self`）。
public typealias FundWithdrawalResponse = Components.Schemas.FundWithdrawalDto

/// 提款状态筛选（与契约 `status` 查询参数对齐）。
public enum FundWithdrawalStatusFilterValue: String, Sendable, Equatable, CaseIterable {
    /// 全部。
    case all = "ALL"
    /// 审核中。
    case pending = "PENDING"
    /// 已通过。
    case approved = "APPROVED"
    /// 已拒绝。
    case rejected = "REJECTED"
}

/// 创建提款申请响应最小确认（服务端返回完整 DTO，额外字段忽略）。
public struct FundWithdrawalMutationAck: Decodable, Sendable, Equatable {
    /// 提款申请标识。
    public let id: String
    /// 提款编号。
    public let withdrawalNo: String
    /// 最新状态原文。
    public let status: String
    /// 最新版本号。
    public let version: Int

    public init(id: String, withdrawalNo: String, status: String, version: Int) {
        self.id = id
        self.withdrawalNo = withdrawalNo
        self.status = status
        self.version = version
    }
}

/// 创建提款申请显式 JSON 请求构造器。
///
/// 服务端只接受 `{ amount }` 单一字段并强制 `Idempotency-Key` 头；复用订单写请求工厂
/// 统一注入 Bearer、CSRF 与契约头。
public enum FundWithdrawalWriteRequest {
    /// 构造创建提款申请请求（POST `api/fund-withdrawals`）。
    public static func makeCreate(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        amount: String,
        requestKey: String
    ) throws -> URLRequest {
        try SalesOrderWriteRequest.make(
            method: "POST",
            path: "api/fund-withdrawals",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            idempotencyKey: requestKey,
            body: ["amount": amount]
        )
    }
}
