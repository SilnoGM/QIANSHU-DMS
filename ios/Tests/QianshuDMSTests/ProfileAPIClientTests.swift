import Foundation
import HTTPTypes
import Networking
import OpenAPIRuntime
import Testing

@Suite("ProfileAPIClient")
struct ProfileAPIClientTests {
    /// 查询资料时携带 Bearer，并解码邮箱、手机号、别名与头像地址。
    @Test
    func currentProfileDecodesFieldsAndInjectsHeaders() async throws {
        let body = Data("""
        {
          "userId": "00000000-0000-4000-8000-000000000001",
          "email": "ops@example.com",
          "mobileE164": "+8613800138000",
          "avatarUrl": "/api/profile/avatars/00000000-0000-4000-8000-000000000001/content",
          "issuerPrefix": "李华",
          "createdAt": "2026-12-23T09:12:18.476Z",
          "updatedAt": "2026-12-23T09:12:18.476Z"
        }
        """.utf8)
        let transport = ProfileStubTransport(body: body)
        let client = MobileAuthAPIClient(
            baseURL: URL(string: "https://test.invalid")!,
            metadata: ClientMetadata(clientVersion: "0.0.2", contractVersion: "2.2.13"),
            transport: transport
        )

        let profile = try await client.currentProfile(token: "mobile-token")

        #expect(profile.email == "ops@example.com")
        #expect(profile.mobileE164 == "+8613800138000")
        #expect(profile.issuerPrefix == "李华")
        #expect(profile.avatarUrl == "/api/profile/avatars/00000000-0000-4000-8000-000000000001/content")
        #expect(transport.lastRequest?.headerFields[.authorization] == "Bearer mobile-token")
        #expect(transport.lastRequest?.path == "/api/profile")
    }

    /// 头像读取只接受同源资料头像地址，并返回二进制内容。
    @Test
    func avatarDataValidatesURLAndReturnsBytes() async throws {
        let assetID = "00000000-0000-4000-8000-000000000001"
        let transport = ProfileStubTransport(
            body: Data([0x89, 0x50, 0x4E, 0x47]),
            contentType: "image/png"
        )
        let client = MobileAuthAPIClient(
            baseURL: URL(string: "https://test.invalid")!,
            metadata: ClientMetadata(clientVersion: "0.0.2", contractVersion: "2.2.13"),
            transport: transport
        )

        let data = try await client.avatarData(
            token: "mobile-token",
            avatarURL: "https://test.invalid/api/profile/avatars/\(assetID)/content"
        )

        #expect(data == Data([0x89, 0x50, 0x4E, 0x47]))
        #expect(transport.lastRequest?.path == "/api/profile/avatars/\(assetID)/content")
        #expect(transport.lastRequest?.headerFields[.authorization] == "Bearer mobile-token")
    }

    /// 外部域名、查询串与非法资源地址必须在本地拒绝，不发起网络请求。
    @Test
    func avatarDataRejectsNonSameOriginURLs() async throws {
        let transport = ProfileStubTransport(body: Data(), contentType: "image/png")
        let client = MobileAuthAPIClient(
            baseURL: URL(string: "https://test.invalid")!,
            metadata: ClientMetadata(clientVersion: "0.0.2", contractVersion: "2.2.13"),
            transport: transport
        )
        let invalidURLs = [
            "https://evil.example.com/api/profile/avatars/00000000-0000-4000-8000-000000000001/content",
            "https://test.invalid/api/profile/avatars/00000000-0000-4000-8000-000000000001/content?x=1",
            "https://test.invalid/api/profile/avatars/not-a-uuid/content",
            "https://user:pass@test.invalid/api/profile/avatars/00000000-0000-4000-8000-000000000001/content",
            "https://test.invalid/api/other/path",
        ]
        for url in invalidURLs {
            do {
                _ = try await client.avatarData(token: "mobile-token", avatarURL: url)
                Issue.record("Expected invalid avatar URL: \(url)")
            }
            catch let error as NetworkError {
                #expect(error == .invalidAvatarURL)
            }
            catch {
                Issue.record("Unexpected error: \(error)")
            }
        }
        #expect(transport.requestCount == 0)
    }
}

private final class ProfileStubTransport: ClientTransport, @unchecked Sendable {
    var status: HTTPResponse.Status = .ok
    var body: Data
    var contentType: String
    private(set) var lastRequest: HTTPRequest?
    private(set) var requestCount = 0

    init(body: Data, contentType: String = "application/json; charset=utf-8") {
        self.body = body
        self.contentType = contentType
    }

    func send(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String
    ) async throws -> (HTTPResponse, HTTPBody?) {
        requestCount += 1
        lastRequest = request
        var headers = HTTPFields()
        headers[.contentType] = contentType
        headers[HTTPField.Name("Cache-Control")!] = "private, no-store"
        headers[HTTPField.Name("X-Request-Id")!] = "req_test"
        return (HTTPResponse(status: status, headerFields: headers), HTTPBody(self.body))
    }
}
