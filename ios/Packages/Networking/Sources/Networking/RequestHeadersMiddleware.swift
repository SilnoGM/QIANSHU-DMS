import Foundation
import HTTPTypes
import OpenAPIRuntime

/// 为每次请求注入 Bearer 令牌与客户端元数据，不记录令牌内容。
struct RequestHeadersMiddleware: ClientMiddleware {
    let authorizationToken: String?
    let metadata: ClientMetadata

    func intercept(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String,
        next: @Sendable (HTTPRequest, HTTPBody?, URL) async throws -> (HTTPResponse, HTTPBody?)
    ) async throws -> (HTTPResponse, HTTPBody?) {
        var request = request
        if let authorizationToken, !authorizationToken.isEmpty {
            request.headerFields[.authorization] = "Bearer \(authorizationToken)"
        }
        request.headerFields[HTTPField.Name("X-Client-Version")!] = metadata.clientVersion
        request.headerFields[HTTPField.Name("X-Client-Platform")!] = metadata.platform
        request.headerFields[HTTPField.Name("X-Contract-Version")!] = metadata.contractVersion
        return try await next(request, body, baseURL)
    }
}
