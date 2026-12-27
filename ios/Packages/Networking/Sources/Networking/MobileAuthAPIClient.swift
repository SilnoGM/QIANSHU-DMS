import Foundation
import OpenAPIRuntime
import OpenAPIURLSession

/// 移动端鉴权接口契约，供 `Auth` 包通过协议注入并做测试替身。
public protocol MobileAuthAPI: Sendable {
    func login(username: String, password: String) async throws -> MobileAuthSessionResponse
    func me(token: String) async throws -> AuthContextResponse
    func logout(token: String) async throws
    func logoutAll(token: String) async throws
    func changePassword(
        token: String,
        currentPassword: String?,
        newPassword: String
    ) async throws -> MobileAuthSessionResponse
}

/// 基于生成 OpenAPI 客户端的移动端鉴权实现。
///
/// 每次调用按当前 token 构造短生命周期中间件，令牌不保存在长期客户端中；
/// 服务端 `ApiError` 统一转换为 `NetworkError.api`，未知传输异常收敛为固定错误。
public struct MobileAuthAPIClient: MobileAuthAPI, Sendable {
    let baseURL: URL
    private let transport: any ClientTransport
    let metadata: ClientMetadata
    let uploadSession: URLSession

    public init(
        baseURL: URL,
        metadata: ClientMetadata,
        session: URLSession = .shared
    ) {
        self.baseURL = baseURL
        self.metadata = metadata
        self.transport = URLSessionTransport(configuration: .init(session: session))
        self.uploadSession = session
    }

    public init(
        baseURL: URL,
        metadata: ClientMetadata,
        transport: any ClientTransport
    ) {
        self.baseURL = baseURL
        self.metadata = metadata
        self.transport = transport
        self.uploadSession = .shared
    }

    public func login(username: String, password: String) async throws -> MobileAuthSessionResponse {
        let output = try await send { client in
            try await client.mobileAuthLogin(
                .init(body: .json(.init(username: username, password: password)))
            )
        }
        switch output {
        case .ok(let response):
            return try response.body.json
        case .badRequest(let response):
            throw apiError(statusCode: 400, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .conflict(let response):
            throw apiError(statusCode: 409, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .tooManyRequests(let response):
            throw apiError(statusCode: 429, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .serviceUnavailable(let response):
            throw apiError(statusCode: 503, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    public func me(token: String) async throws -> AuthContextResponse {
        let output = try await send(token: token) { client in
            try await client.mobileAuthMe(.init())
        }
        switch output {
        case .ok(let response):
            return try response.body.json
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .serviceUnavailable(let response):
            throw apiError(statusCode: 503, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    public func logout(token: String) async throws {
        let output = try await send(token: token) { client in
            try await client.mobileAuthLogout(.init())
        }
        switch output {
        case .noContent:
            return
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .serviceUnavailable(let response):
            throw apiError(statusCode: 503, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    public func logoutAll(token: String) async throws {
        let output = try await send(token: token) { client in
            try await client.mobileAuthLogoutAll(.init())
        }
        switch output {
        case .noContent:
            return
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .conflict(let response):
            throw apiError(statusCode: 409, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .serviceUnavailable(let response):
            throw apiError(statusCode: 503, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    public func changePassword(
        token: String,
        currentPassword: String?,
        newPassword: String
    ) async throws -> MobileAuthSessionResponse {
        let output = try await send(token: token) { client in
            try await client.mobileAuthPasswordChange(
                .init(body: .json(.init(
                    currentPassword: currentPassword,
                    newPassword: newPassword
                )))
            )
        }
        switch output {
        case .ok(let response):
            return try response.body.json
        case .badRequest(let response):
            throw apiError(statusCode: 400, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .conflict(let response):
            throw apiError(statusCode: 409, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .tooManyRequests(let response):
            throw apiError(statusCode: 429, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .serviceUnavailable(let response):
            throw apiError(statusCode: 503, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    private func makeClient(token: String? = nil) -> Client {
        // 服务端 ISO 8601 时间带毫秒；运行时默认解码器不带小数秒，会导致登录响应
        // 被误判为网络传输失败，因此显式启用带小数秒的日期转码。
        let configuration = OpenAPIRuntime.Configuration(
            dateTranscoder: .iso8601WithFractionalSeconds
        )
        return Client(
            serverURL: baseURL,
            configuration: configuration,
            transport: transport,
            middlewares: [
                RequestHeadersMiddleware(
                    authorizationToken: token,
                    metadata: metadata
                ),
            ]
        )
    }

    func send<T>(
        token: String? = nil,
        _ operation: (Client) async throws -> T
    ) async throws -> T {
        do {
            return try await operation(makeClient(token: token))
        }
        catch is CancellationError {
            throw CancellationError()
        }
        catch let error as URLError where error.code == .cancelled {
            // URLSession 任务被取消时抛出 URLError.cancelled，而非 Swift CancellationError；
            // 必须归一化为取消，否则搜索防抖切换会被上层误判为网络异常。
            throw CancellationError()
        }
        catch let error as NetworkError {
            throw error
        }
        catch {
            if Self.isCancellation(error) {
                throw CancellationError()
            }
            // 底层 URLSession/解析异常可能包含请求细节，统一收敛为固定传输错误。
            throw NetworkError.transport
        }
    }

    /// 识别任务取消、URLError.cancelled、OpenAPI `ClientError` 包装及 NSError 嵌套中的取消错误。
    ///
    /// 生成客户端可能把底层传输错误包进 `ClientError.underlyingError`；只判断顶层类型会漏掉取消，
    /// 最终被误收敛为 `NetworkError.transport`。
    private static func isCancellation(_ error: Error) -> Bool {
        if Task.isCancelled {
            return true
        }
        if error is CancellationError {
            return true
        }
        if let urlError = error as? URLError, urlError.code == .cancelled {
            return true
        }
        if let clientError = error as? ClientError {
            return isCancellation(clientError.underlyingError)
        }
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled {
            return true
        }
        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? Error {
            return isCancellation(underlying)
        }
        return false
    }

    func apiError(
        statusCode: Int,
        payload: Components.Schemas.ApiError?,
        requestId: String?
    ) -> NetworkError {
        NetworkError.api(APIErrorResponse(
            statusCode: statusCode,
            code: payload?.code ?? "HTTP_\(statusCode)",
            message: payload?.message ?? "请求失败，请稍后重试",
            fieldErrors: payload?.fieldErrors?.additionalProperties ?? [:],
            requestId: payload?.requestId ?? requestId
        ))
    }
}
