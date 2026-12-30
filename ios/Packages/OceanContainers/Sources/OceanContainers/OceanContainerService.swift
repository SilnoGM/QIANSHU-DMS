import Auth
import Foundation
import Networking


/// 海运柜次领域错误：统一网络、登录状态、权限与未配置错误，供页面区分 404 与普通失败。
public enum OceanContainerError: Error, Sendable, Equatable {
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

    /// 可直接展示的文案。
    public var userMessage: String {
        switch self {
        case .network(.api(let response)):
            if response.statusCode == 401 {
                return "登录已失效，请重新登录"
            }
            if response.statusCode == 403 {
                return "当前账号没有查看海运柜次的权限"
            }
            return response.message
        case .network(let error):
            return error.userMessage
        case .missingToken:
            return "登录已失效，请重新登录"
        case .storage:
            return "无法读取登录状态，请重试"
        case .notConfigured:
            return "海运柜次服务暂不可用，请稍后重试"
        }
    }

    /// 是否登录失效。
    public var isUnauthorized: Bool {
        switch self {
        case .missingToken: true
        default: apiError?.statusCode == 401
        }
    }

    /// 明细或柜次不存在/不可见（404）。
    public var isNotFound: Bool {
        apiError?.statusCode == 404
    }

    /// 当前账号缺少操作权限（403）。
    public var isForbidden: Bool {
        apiError?.statusCode == 403
    }

    /// 状态/版本冲突或幂等载荷冲突（409）。
    public var isConflict: Bool {
        apiError?.statusCode == 409
    }

    /// 写操作是否结果未知（传输失败、响应解码失败或服务端 5xx，服务端可能已成功落库）。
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

private typealias OceanContainerDto = Components.Schemas.OperationsOceanContainerDto
private typealias OceanContainerLineDto = Components.Schemas.OperationsOceanContainerLineDto
private typealias OceanContainerAllLineDto = Components.Schemas.OperationsOceanContainerAllLineDto

/// 海运柜次服务协议：个人/全部柜次列表、明细列表与详情，以及本人明细修改与撤销。
///
/// 读接口 `scope` 由调用方按列表返回的 `dataScope` 显式传入：SELF 走个人接口，
/// ALL 走全部接口（个人页在 ALL 数据范围与全部柜次页均使用全部接口）；
/// 写接口始终走个人接口，仅允许操作归属当前用户的明细。
public protocol OceanContainersServing: Sendable {
    /// 按模式分页查询海运柜次列表。
    func list(mode: OceanContainerListMode, query: OceanContainerQuery) async throws -> OceanContainerPage
    /// 按范围分页查询某柜次的装柜明细。
    func items(
        containerID: String,
        page: Int,
        pageSize: Int,
        scope: OceanContainerDataScope
    ) async throws -> OceanContainerLinePage
    /// 按范围读取某条装柜明细详情（每次打开抽屉都重新请求）。
    func lineDetail(
        containerID: String,
        lineID: String,
        scope: OceanContainerDataScope
    ) async throws -> OceanContainerLine
    /// 修改本人明细的收件人信息或代收金额（幂等键随请求携带）。
    func changeLine(
        containerID: String,
        lineID: String,
        requestKey: String,
        expectedVersion: Int,
        intent: OceanContainerChangeIntent
    ) async throws -> OceanContainerChangeResult
    /// 撤销本人明细的某次修改（幂等键随请求携带）。
    func undoLineChange(
        containerID: String,
        lineID: String,
        changeID: String,
        requestKey: String,
        expectedVersion: Int
    ) async throws -> OceanContainerChangeResult
}

/// 海运柜次服务实现：token 读取、DTO 映射、写请求输入构造与错误归一化。
public struct OceanContainerService: OceanContainersServing, Sendable {
    let api: any OceanContainersAPI
    let tokenStore: any TokenStoring

    public init(api: any OceanContainersAPI, tokenStore: any TokenStoring) {
        self.api = api
        self.tokenStore = tokenStore
    }

    public func list(
        mode: OceanContainerListMode,
        query: OceanContainerQuery
    ) async throws -> OceanContainerPage {
        let search = query.search.flatMap(OceanContainerLogic.normalizedSearch)
        return try await perform { token in
            let response: OceanContainerPageResponse
            switch mode {
            case .personal:
                response = try await api.listOceanContainers(
                    token: token,
                    search: search,
                    page: query.page,
                    pageSize: query.pageSize
                )
            case .all:
                response = try await api.listAllOceanContainers(
                    token: token,
                    search: search,
                    page: query.page,
                    pageSize: query.pageSize
                )
            }
            return OceanContainerPage(
                dataScope: response.dataScope == .all ? .all : .selfOnly,
                items: response.items.map(Self.mapOverview),
                total: Int(response.total)
            )
        }
    }

    public func items(
        containerID: String,
        page: Int,
        pageSize: Int,
        scope: OceanContainerDataScope
    ) async throws -> OceanContainerLinePage {
        try await perform { token in
            switch scope {
            case .selfOnly:
                let response = try await api.oceanContainerItems(
                    token: token,
                    containerID: containerID,
                    page: page,
                    pageSize: pageSize
                )
                return OceanContainerLinePage(
                    items: response.items.map { Self.mapLine($0, isMine: true) },
                    total: Int(response.total)
                )
            case .all:
                let response = try await api.oceanContainerAllItems(
                    token: token,
                    containerID: containerID,
                    page: page,
                    pageSize: pageSize
                )
                return OceanContainerLinePage(
                    items: response.items.map(Self.mapAllLine),
                    total: Int(response.total)
                )
            }
        }
    }

    public func lineDetail(
        containerID: String,
        lineID: String,
        scope: OceanContainerDataScope
    ) async throws -> OceanContainerLine {
        try await perform { token in
            switch scope {
            case .selfOnly:
                let dto = try await api.oceanContainerItem(
                    token: token,
                    containerID: containerID,
                    itemID: lineID
                )
                return Self.mapLine(dto, isMine: true)
            case .all:
                let dto = try await api.oceanContainerAllItem(
                    token: token,
                    containerID: containerID,
                    itemID: lineID
                )
                return Self.mapAllLine(dto)
            }
        }
    }

    public func changeLine(
        containerID: String,
        lineID: String,
        requestKey: String,
        expectedVersion: Int,
        intent: OceanContainerChangeIntent
    ) async throws -> OceanContainerChangeResult {
        let input: OceanContainerChangeRequestInput
        switch intent {
        case .recipient(let name, let phone, let address, let remark):
            input = OceanContainerChangeRequestInput(
                requestKey: requestKey,
                expectedVersion: expectedVersion,
                kind: .recipient,
                recipientName: name,
                recipientPhone: phone,
                recipientAddress: address,
                remark: remark
            )
        case .cod(let amount):
            input = OceanContainerChangeRequestInput(
                requestKey: requestKey,
                expectedVersion: expectedVersion,
                kind: .cod,
                codAmountTwd: amount
            )
        }
        return try await perform { token in
            let response = try await api.changeOceanContainerItem(
                token: token,
                containerID: containerID,
                itemID: lineID,
                input: input
            )
            return OceanContainerChangeResult(
                line: Self.mapLine(response.line, isMine: true),
                changeID: response.changeId
            )
        }
    }

    public func undoLineChange(
        containerID: String,
        lineID: String,
        changeID: String,
        requestKey: String,
        expectedVersion: Int
    ) async throws -> OceanContainerChangeResult {
        try await perform { token in
            let response = try await api.undoOceanContainerItemChange(
                token: token,
                containerID: containerID,
                itemID: lineID,
                changeID: changeID,
                input: OceanContainerUndoRequestInput(
                    requestKey: requestKey,
                    expectedVersion: expectedVersion
                )
            )
            return OceanContainerChangeResult(
                line: Self.mapLine(response.line, isMine: true),
                changeID: response.changeId
            )
        }
    }

    // MARK: - DTO 映射

    private static func mapOverview(_ dto: OceanContainerDto) -> OceanContainerOverview {
        OceanContainerOverview(
            id: dto.id,
            containerBatchNo: dto.containerBatchNo,
            containerBatchName: dto.containerBatchName,
            loadingDate: dto.loadingDate,
            warehouseValue: dto.warehouseValue,
            warehouseName: dto.warehouseName,
            itemCount: Int(dto.itemCount),
            myItemCount: Int(dto.myItemCount),
            grossWeightKgTotal: dto.grossWeightKgTotal,
            volumeCaiTotal: dto.volumeCaiTotal
        )
    }

    private static func mapLine(
        _ dto: OceanContainerLineDto,
        isMine: Bool
    ) -> OceanContainerLine {
        OceanContainerLine(
            id: dto.id,
            containerBatchID: dto.containerBatchId,
            lineNumber: Int(dto.lineNumber),
            oceanShippingMarkText: dto.oceanShippingMarkText,
            goodsName: dto.goodsName,
            shippingMark: dto.shippingMark,
            shipmentNo: dto.shipmentNo,
            salesOrderID: dto.salesOrderId,
            salesOrderNo: dto.salesOrderNo,
            purchaseOrderID: dto.purchaseOrderId,
            purchaseOrderNo: dto.purchaseOrderNo,
            recipientName: dto.recipientName,
            recipientPhone: dto.recipientPhone,
            recipientAddress: dto.recipientAddress,
            codAmountTwd: dto.codAmountTwd,
            warehouseReceiptReference: dto.warehouseReceiptReference,
            packageCount: Int(dto.packageCount),
            packageUnit: dto.packageUnit,
            remark: dto.remark,
            version: Int(dto.version),
            grossWeightKg: dto.grossWeightKg,
            lengthCm: dto.lengthCm,
            widthCm: dto.widthCm,
            heightCm: dto.heightCm,
            volumeCai: dto.volumeCai,
            shipmentID: dto.shipmentId,
            isMine: isMine
        )
    }

    private static func mapAllLine(_ dto: OceanContainerAllLineDto) -> OceanContainerLine {
        OceanContainerLine(
            id: dto.id,
            containerBatchID: dto.containerBatchId,
            lineNumber: Int(dto.lineNumber),
            oceanShippingMarkText: dto.oceanShippingMarkText,
            goodsName: dto.goodsName,
            shippingMark: dto.shippingMark,
            shipmentNo: dto.shipmentNo,
            salesOrderID: dto.salesOrderId,
            salesOrderNo: dto.salesOrderNo,
            purchaseOrderID: dto.purchaseOrderId,
            purchaseOrderNo: dto.purchaseOrderNo,
            recipientName: dto.recipientName,
            recipientPhone: dto.recipientPhone,
            recipientAddress: dto.recipientAddress,
            codAmountTwd: dto.codAmountTwd,
            warehouseReceiptReference: dto.warehouseReceiptReference,
            packageCount: Int(dto.packageCount),
            packageUnit: dto.packageUnit,
            remark: dto.remark,
            version: Int(dto.version),
            grossWeightKg: dto.grossWeightKg,
            lengthCm: dto.lengthCm,
            widthCm: dto.widthCm,
            heightCm: dto.heightCm,
            volumeCai: dto.volumeCai,
            shipmentID: dto.shipmentId,
            isMine: dto.mine
        )
    }

    // MARK: - 错误归一化

    private func perform<T>(_ operation: (String) async throws -> T) async throws -> T {
        do {
            guard let token = try tokenStore.read() else {
                throw OceanContainerError.missingToken
            }
            return try await operation(token)
        }
        catch is CancellationError {
            throw CancellationError()
        }
        catch let error as OceanContainerError {
            throw error
        }
        catch let error as NetworkError {
            throw OceanContainerError.network(error)
        }
        catch {
            throw OceanContainerError.storage
        }
    }
}
