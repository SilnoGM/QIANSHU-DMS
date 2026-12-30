import Foundation
import OpenAPIRuntime

/// 海运柜次只读网络协议：个人/全部柜次列表、个人/全部装柜明细列表与详情。
///
/// 全部只读接口走生成客户端；数据范围由服务端判定或由全部接口显式跨人员读取，
/// 客户端不传范围参数。
public protocol OceanContainersAPI: Sendable {
    /// 查询个人范围海运柜次列表（`operations_ocean_containers_list`）。
    func listOceanContainers(
        token: String,
        search: String?,
        page: Int,
        pageSize: Int
    ) async throws -> OceanContainerPageResponse

    /// 查询全部海运柜次列表（`operations_ocean_containers_all_list`）。
    func listAllOceanContainers(
        token: String,
        search: String?,
        page: Int,
        pageSize: Int
    ) async throws -> OceanContainerPageResponse

    /// 查询个人范围装柜明细列表（`operations_ocean_container_items_list`）。
    func oceanContainerItems(
        token: String,
        containerID: String,
        page: Int,
        pageSize: Int
    ) async throws -> OceanContainerLinePageResponse

    /// 查询全部装柜明细列表（`operations_ocean_container_all_items_list`）。
    func oceanContainerAllItems(
        token: String,
        containerID: String,
        page: Int,
        pageSize: Int
    ) async throws -> OceanContainerAllLinePageResponse

    /// 查询个人范围装柜明细详情（`operations_ocean_container_items_get`）。
    func oceanContainerItem(
        token: String,
        containerID: String,
        itemID: String
    ) async throws -> OceanContainerLineResponse

    /// 查询全部装柜明细详情（`operations_ocean_container_all_items_get`）。
    func oceanContainerAllItem(
        token: String,
        containerID: String,
        itemID: String
    ) async throws -> OceanContainerAllLineResponse

    /// 提交装柜明细修改（`operations_ocean_container_items_change`）。
    func changeOceanContainerItem(
        token: String,
        containerID: String,
        itemID: String,
        input: OceanContainerChangeRequestInput
    ) async throws -> OceanContainerChangeResultResponse

    /// 撤销装柜明细修改（`operations_ocean_container_items_undo_change`）。
    func undoOceanContainerItemChange(
        token: String,
        containerID: String,
        itemID: String,
        changeID: String,
        input: OceanContainerUndoRequestInput
    ) async throws -> OceanContainerChangeResultResponse
}

extension MobileAuthAPIClient: OceanContainersAPI {
    public func listOceanContainers(
        token: String,
        search: String?,
        page: Int,
        pageSize: Int
    ) async throws -> OceanContainerPageResponse {
        let output = try await send(token: token) { client in
            try await client.operationsOceanContainersList(.init(query: .init(
                search: search,
                page: Double(page),
                pageSize: Double(pageSize)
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

    public func listAllOceanContainers(
        token: String,
        search: String?,
        page: Int,
        pageSize: Int
    ) async throws -> OceanContainerPageResponse {
        let output = try await send(token: token) { client in
            try await client.operationsOceanContainersAllList(.init(query: .init(
                search: search,
                page: Double(page),
                pageSize: Double(pageSize)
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

    public func oceanContainerItems(
        token: String,
        containerID: String,
        page: Int,
        pageSize: Int
    ) async throws -> OceanContainerLinePageResponse {
        let output = try await send(token: token) { client in
            try await client.operationsOceanContainerItemsList(.init(
                path: .init(id: containerID),
                query: .init(page: Double(page), pageSize: Double(pageSize))
            ))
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

    public func oceanContainerAllItems(
        token: String,
        containerID: String,
        page: Int,
        pageSize: Int
    ) async throws -> OceanContainerAllLinePageResponse {
        let output = try await send(token: token) { client in
            try await client.operationsOceanContainerAllItemsList(.init(
                path: .init(id: containerID),
                query: .init(page: Double(page), pageSize: Double(pageSize))
            ))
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

    public func oceanContainerItem(
        token: String,
        containerID: String,
        itemID: String
    ) async throws -> OceanContainerLineResponse {
        let output = try await send(token: token) { client in
            try await client.operationsOceanContainerItemsGet(.init(path: .init(
                id: containerID,
                itemId: itemID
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

    public func oceanContainerAllItem(
        token: String,
        containerID: String,
        itemID: String
    ) async throws -> OceanContainerAllLineResponse {
        let output = try await send(token: token) { client in
            try await client.operationsOceanContainerAllItemsGet(.init(path: .init(
                id: containerID,
                itemId: itemID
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
}
