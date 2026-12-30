import Foundation

/// 海运柜次明细修改提交输入（服务端按严格字段白名单解析）。
///
/// RECIPIENT 仅携带四个收件人字段（可为 null 显式清空）；COD 仅携带 `codAmountTwd`（null 表示清空）。
/// `notificationConfirmed` 恒为 true（调用方已确认复制修改并发送到顺联航群）。
public struct OceanContainerChangeRequestInput: Sendable, Equatable {
    /// 本次修改的幂等标识（小写 UUID v4；未知结果重试复用）。
    public let requestKey: String
    /// 读取到的明细版本号。
    public let expectedVersion: Int
    /// 修改类型。
    public let kind: OceanContainerChangeKindValue
    /// 收件人姓名（仅 RECIPIENT）。
    public let recipientName: String?
    /// 收件人电话（仅 RECIPIENT）。
    public let recipientPhone: String?
    /// 收件地址（仅 RECIPIENT）。
    public let recipientAddress: String?
    /// 备注（仅 RECIPIENT）。
    public let remark: String?
    /// 新代收金额（仅 COD；nil 表示清空）。
    public let codAmountTwd: String?

    public init(
        requestKey: String,
        expectedVersion: Int,
        kind: OceanContainerChangeKindValue,
        recipientName: String? = nil,
        recipientPhone: String? = nil,
        recipientAddress: String? = nil,
        remark: String? = nil,
        codAmountTwd: String? = nil
    ) {
        self.requestKey = requestKey
        self.expectedVersion = expectedVersion
        self.kind = kind
        self.recipientName = recipientName
        self.recipientPhone = recipientPhone
        self.recipientAddress = recipientAddress
        self.remark = remark
        self.codAmountTwd = codAmountTwd
    }
}

/// 海运柜次明细撤销输入。
public struct OceanContainerUndoRequestInput: Sendable, Equatable {
    /// 本次撤销的幂等标识（小写 UUID v4；未知结果重试复用）。
    public let requestKey: String
    /// 变更后明细的最新版本号。
    public let expectedVersion: Int

    public init(requestKey: String, expectedVersion: Int) {
        self.requestKey = requestKey
        self.expectedVersion = expectedVersion
    }
}

/// 海运柜次修改/撤销显式 JSON 请求构造器。
///
/// 服务端严格拒绝跨类型字段（如 COD 携带收件人字段），因此按类型仅写入对应字段，
/// 且显式 null 用于清空；撤销只携带 requestKey 与 expectedVersion。
public enum OceanContainerChangeWriteRequest {
    /// 构造修改装柜明细请求（POST `.../items/{itemId}/changes`）。
    public static func makeChange(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        containerID: String,
        itemID: String,
        input: OceanContainerChangeRequestInput
    ) throws -> URLRequest {
        var body: [String: Any] = [
            "requestKey": input.requestKey,
            "kind": input.kind.rawValue,
            "expectedVersion": input.expectedVersion,
            "notificationConfirmed": true,
        ]
        switch input.kind {
        case .recipient:
            body["recipientName"] = input.recipientName ?? NSNull()
            body["recipientPhone"] = input.recipientPhone ?? NSNull()
            body["recipientAddress"] = input.recipientAddress ?? NSNull()
            body["remark"] = input.remark ?? NSNull()
        case .cod:
            body["codAmountTwd"] = input.codAmountTwd ?? NSNull()
        }
        return try SalesOrderWriteRequest.make(
            method: "POST",
            path: "api/operations/ocean-containers/\(containerID)/items/\(itemID)/changes",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            body: body
        )
    }

    /// 构造撤销装柜明细修改请求（POST `.../changes/{changeId}/undo`）。
    public static func makeUndo(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        containerID: String,
        itemID: String,
        changeID: String,
        input: OceanContainerUndoRequestInput
    ) throws -> URLRequest {
        let body: [String: Any] = [
            "requestKey": input.requestKey,
            "expectedVersion": input.expectedVersion,
        ]
        return try SalesOrderWriteRequest.make(
            method: "POST",
            path: "api/operations/ocean-containers/\(containerID)/items/\(itemID)/changes/\(changeID)/undo",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            body: body
        )
    }
}

extension MobileAuthAPIClient {
    /// 提交海运柜次本人明细修改（显式 JSON 请求，解析非 2xx 错误并解码最新个人明细）。
    public func changeOceanContainerItem(
        token: String,
        containerID: String,
        itemID: String,
        input: OceanContainerChangeRequestInput
    ) async throws -> OceanContainerChangeResultResponse {
        let request = try OceanContainerChangeWriteRequest.makeChange(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            containerID: containerID,
            itemID: itemID,
            input: input
        )
        return try await sendSalesOrderWrite(request, as: OceanContainerChangeResultResponse.self)
    }

    /// 撤销海运柜次本人明细的指定变更记录（显式 JSON 请求，失败统一映射为网络错误）。
    public func undoOceanContainerItemChange(
        token: String,
        containerID: String,
        itemID: String,
        changeID: String,
        input: OceanContainerUndoRequestInput
    ) async throws -> OceanContainerChangeResultResponse {
        let request = try OceanContainerChangeWriteRequest.makeUndo(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            containerID: containerID,
            itemID: itemID,
            changeID: changeID,
            input: input
        )
        return try await sendSalesOrderWrite(request, as: OceanContainerChangeResultResponse.self)
    }
}
