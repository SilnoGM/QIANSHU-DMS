import Foundation
import HTTPTypes
import OpenAPIRuntime

/// 当前用户个人资料与头像接口契约，供 `Auth` 包通过协议注入并做测试替身。
public protocol ProfileAPI: Sendable {
    /// 查询当前登录用户的资料（邮箱、手机号、别名、头像地址）。
    func currentProfile(token: String) async throws -> UserProfileResponse

    /// 读取当前用户头像内容；`avatarURL` 必须是当前 API 同源的资料头像地址。
    func avatarData(token: String, avatarURL: String) async throws -> Data
}

extension MobileAuthAPIClient: ProfileAPI {
    public func currentProfile(token: String) async throws -> UserProfileResponse {
        let output = try await send(token: token) { client in
            try await client.profileGet(.init())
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

    public func avatarData(token: String, avatarURL: String) async throws -> Data {
        guard let assetID = ProfileAvatarURLResolver.assetID(from: avatarURL, baseURL: baseURL) else {
            throw NetworkError.invalidAvatarURL
        }
        let output = try await send(token: token) { client in
            try await client.profileAvatarContent(.init(path: .init(id: assetID)))
        }
        switch output {
        case .ok(let response):
            let body: HTTPBody
            switch response.body {
            case .jpeg(let payload):
                body = payload
            case .png(let payload):
                body = payload
            case .imageWebp(let payload):
                body = payload
            }
            do {
                return try await Data(collecting: body, upTo: Self.maxAvatarBytes)
            }
            catch {
                throw NetworkError.decoding
            }
        case .notModified:
            throw NetworkError.invalidResponse(statusCode: 304)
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

    /// 头像内容体积上限：与服务端头像上传限制保持一致，避免异常响应占用过多内存。
    private static let maxAvatarBytes = 10 * 1024 * 1024 + 1
}

/// 头像地址解析：只接受与当前 API 同源的 `/api/profile/avatars/{uuid}/content`。
///
/// 与 Web 端 `parseAvatarContentUrl` 口径一致：拒绝外部域名、URL 凭据、查询串与
/// 片段；外部兜底头像地址不发起请求，由界面回退到首字头像。
enum ProfileAvatarURLResolver {
    static func assetID(from avatarURL: String, baseURL: URL) -> String? {
        let trimmed = avatarURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return nil
        }
        let resolved: URL?
        if trimmed.hasPrefix("/") {
            resolved = URL(string: trimmed, relativeTo: baseURL)?.absoluteURL
        }
        else {
            resolved = URL(string: trimmed)
        }
        guard
            let url = resolved,
            let scheme = url.scheme?.lowercased(),
            scheme == baseURL.scheme?.lowercased(),
            let host = url.host,
            let baseHost = baseURL.host,
            host.lowercased() == baseHost.lowercased(),
            url.port == baseURL.port,
            url.user == nil,
            url.password == nil,
            url.query == nil,
            url.fragment == nil
        else {
            return nil
        }

        let prefix = "/api/profile/avatars/"
        let suffix = "/content"
        let path = url.path
        guard path.hasPrefix(prefix), path.hasSuffix(suffix) else {
            return nil
        }
        let assetID = String(path.dropFirst(prefix.count).dropLast(suffix.count))
        guard !assetID.contains("/"), UUID(uuidString: assetID) != nil else {
            return nil
        }
        return assetID
    }
}
