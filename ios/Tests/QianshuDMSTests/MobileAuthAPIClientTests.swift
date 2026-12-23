import Foundation
import HTTPTypes
import Networking
import OpenAPIRuntime
import Testing

@Suite("MobileAuthAPIClient")
struct MobileAuthAPIClientTests {
    /// 验证登录响应中的带毫秒 ISO 8601 时间可正确解码，并核对请求头注入。
    @Test
    func loginDecodesFractionalSecondDatesAndInjectsHeaders() async throws {
        let body = Data("""
        {
          "user": {
            "id": "user-1",
            "username": "operator",
            "displayName": "运营测试",
            "mustChangePassword": false
          },
          "permissions": ["sales-orders:read"],
          "session": {
            "createdAt": "2026-12-23T09:12:18.476Z",
            "lastActivityAt": "2026-12-23T09:12:18.476Z",
            "idleExpiresAt": "2026-12-25T09:12:18.476Z",
            "absoluteExpiresAt": "2027-01-22T09:12:18.476Z"
          },
          "token": "test-token",
          "tokenType": "Bearer"
        }
        """.utf8)
        let transport = StubTransport(body: body)
        let client = MobileAuthAPIClient(
            baseURL: URL(string: "https://test.invalid")!,
            metadata: ClientMetadata(clientVersion: "0.0.1", contractVersion: "2.2.13"),
            transport: transport
        )

        let response = try await client.login(username: "operator", password: "password")

        #expect(response.user.username == "operator")
        #expect(response.tokenType == .bearer)
        #expect(response.session.createdAt.timeIntervalSince1970 > 0)
        #expect(transport.lastRequest?.headerFields[.authorization] == nil)
        #expect(transport.lastRequest?.headerFields[HTTPField.Name("X-Client-Version")!] == "0.0.1")
        #expect(transport.lastRequest?.headerFields[HTTPField.Name("X-Client-Platform")!] == "iOS")
        #expect(transport.lastRequest?.headerFields[HTTPField.Name("X-Contract-Version")!] == "2.2.13")
    }

    /// 验证受保护操作携带 Authorization Bearer 头。
    @Test
    func meInjectsBearerTokenAndMapsAPIError() async throws {
        let contextBody = Data("""
        {
          "user": {
            "id": "user-1",
            "username": "operator",
            "displayName": "运营测试",
            "mustChangePassword": false
          },
          "permissions": [],
          "session": {
            "createdAt": "2026-12-23T09:12:18.476Z",
            "lastActivityAt": "2026-12-23T09:12:18.476Z",
            "idleExpiresAt": "2026-12-25T09:12:18.476Z",
            "absoluteExpiresAt": "2027-01-22T09:12:18.476Z"
          }
        }
        """.utf8)
        let transport = StubTransport(body: contextBody)
        let client = MobileAuthAPIClient(
            baseURL: URL(string: "https://test.invalid")!,
            metadata: ClientMetadata(clientVersion: "0.0.1", contractVersion: "2.2.13"),
            transport: transport
        )

        _ = try await client.me(token: "mobile-token")
        #expect(transport.lastRequest?.headerFields[.authorization] == "Bearer mobile-token")

        transport.status = .unauthorized
        transport.body = Data("""
        {
          "code": "AUTHENTICATION_REQUIRED",
          "message": "需要登录",
          "requestId": "req_test"
        }
        """.utf8)
        do {
            _ = try await client.me(token: "expired-token")
            Issue.record("Expected API error")
        }
        catch let error as NetworkError {
            guard case .api(let response) = error else {
                Issue.record("Expected API error, got \(error)")
                return
            }
            #expect(response.statusCode == 401)
            #expect(response.code == "AUTHENTICATION_REQUIRED")
            #expect(response.message == "需要登录")
        }
    }
}

private final class StubTransport: ClientTransport, @unchecked Sendable {
    var status: HTTPResponse.Status = .ok
    var body: Data
    private(set) var lastRequest: HTTPRequest?

    init(body: Data) {
        self.body = body
    }

    func send(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String
    ) async throws -> (HTTPResponse, HTTPBody?) {
        lastRequest = request
        var headers = HTTPFields()
        headers[.contentType] = "application/json; charset=utf-8"
        headers[HTTPField.Name("Cache-Control")!] = "private, no-store"
        headers[HTTPField.Name("X-Request-Id")!] = "req_test"
        return (HTTPResponse(status: status, headerFields: headers), HTTPBody(self.body))
    }
}
