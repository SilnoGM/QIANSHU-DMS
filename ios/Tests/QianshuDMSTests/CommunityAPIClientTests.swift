import Foundation
import HTTPTypes
import Networking
import OpenAPIRuntime
import Testing

@testable import Networking

@Suite("CommunityAPIClient")
struct CommunityAPIClientTests {
    private let baseURL = URL(string: "https://test.invalid")!
    private let metadata = ClientMetadata(clientVersion: "0.0.2", contractVersion: "2.2.13")

    @Test
    func listPostsDecodesResponseAndInjectsBearer() async throws {
        let body = Data("""
        {
          "items": [{
            "id": "00000000-0000-4000-8000-000000000101",
            "author": {"id": "u1", "displayName": "超级管理员", "avatarUrl": null},
            "category": "EXPERIENCE",
            "title": "标题",
            "content": "正文",
            "contentHtml": "<p>正文</p>",
            "isFeatured": false,
            "publishedAt": "2026-12-24T08:00:00.000Z",
            "updatedAt": "2026-12-24T08:00:00.000Z",
            "editedAt": null,
            "viewCount": 1,
            "likeCount": 2,
            "commentCount": 3,
            "likedByMe": true,
            "isOwn": false
          }],
          "page": 1,
          "pageSize": 20,
          "total": 1
        }
        """.utf8)
        let transport = CommunityStubTransport(body: body)
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)

        let page = try await client.listCommunityPosts(
            token: "mobile-token",
            category: .tips,
            featured: nil,
            page: 1,
            pageSize: 20
        )

        #expect(page.items.first?.title == "标题")
        #expect(page.items.first?.category == .experience)
        #expect(transport.lastRequest?.headerFields[.authorization] == "Bearer mobile-token")
        #expect(transport.lastRequest?.path?.contains("/api/community/posts") == true)
    }

    @Test
    func createPostSendsCSRFHeaderAndMapsAPIError() async throws {
        let transport = CommunityStubTransport(body: Data("""
        {
          "code": "COMMUNITY_POST_INVALID",
          "message": "正文不能为空",
          "requestId": "req_test"
        }
        """.utf8))
        transport.status = .unprocessableContent
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)

        do {
            _ = try await client.createCommunityPost(
                token: "mobile-token",
                category: .experience,
                title: "标题",
                content: "正文",
                contentHTML: "<p>正文</p>"
            )
            Issue.record("Expected API error")
        }
        catch let error as NetworkError {
            guard case .api(let response) = error else {
                Issue.record("Expected API error, got \(error)")
                return
            }
            #expect(response.statusCode == 422)
            #expect(response.code == "COMMUNITY_POST_INVALID")
            #expect(response.message == "正文不能为空")
        }
        #expect(transport.lastRequest?.headerFields[HTTPField.Name("X-Qianshu-CSRF")!] == "1")
    }

    @Test
    func imageContentRejectsInvalidAssetIDWithoutRequest() async {
        let transport = CommunityStubTransport(body: Data())
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)
        do {
            _ = try await client.communityImageData(token: "token", assetID: "not-a-uuid")
            Issue.record("Expected invalid asset error")
        }
        catch let error as NetworkError {
            #expect(error == .invalidCommunityImageID)
        }
        catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    @Test
    func imageUploadRequestBuildsMultipartWithDeclaredMIMEBeforeFile() throws {
        let data = Data([0x89, 0x50, 0x4E, 0x47])
        let request = try CommunityImageUploadRequest.make(
            baseURL: baseURL,
            metadata: metadata,
            token: "mobile-token",
            data: data,
            fileName: "图 \"片.png",
            mimeType: "image/png",
            boundary: "BOUNDARY"
        )
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path == "/api/community/post-images")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer mobile-token")
        #expect(request.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "multipart/form-data; boundary=BOUNDARY")
        #expect(request.value(forHTTPHeaderField: "X-Client-Platform") == "iOS")

        let body = try #require(request.httpBody)
        let text = String(decoding: body, as: UTF8.self)
        let mediaIndex = try #require(text.range(of: "name=\"mediaType\""))
        let fileIndex = try #require(text.range(of: "name=\"file\""))
        #expect(mediaIndex.lowerBound < fileIndex.lowerBound)
        #expect(text.contains("Content-Type: image/png"))
        #expect(!text.contains("\"图 \\\"片.png\""))
        #expect(text.contains("IMAGE"))
        #expect(body.range(of: data) != nil)
        #expect(text.hasSuffix("--BOUNDARY--\r\n"))
    }

    @Test
    func imageUploadRejectsUnsupportedMIMEAndOversizeData() {
        #expect(throws: NetworkError.self) {
            _ = try CommunityImageUploadRequest.make(
                baseURL: baseURL,
                metadata: metadata,
                token: "token",
                data: Data([1]),
                fileName: "a.gif",
                mimeType: "image/gif"
            )
        }
        #expect(throws: NetworkError.self) {
            _ = try CommunityImageUploadRequest.make(
                baseURL: baseURL,
                metadata: metadata,
                token: "token",
                data: Data(repeating: 0, count: 5 * 1024 * 1024 + 1),
                fileName: "a.png",
                mimeType: "image/png"
            )
        }
    }

    /// 手工 multipart 上传通过注入的 URLSession 发出，携带鉴权/契约头并解码 DTO；错误响应映射为 APIError。
    @Test
    func uploadImageUsesURLSessionWithDeclaredMIMEAndMapsError() async throws {
        UploadURLProtocolStub.state.reset(status: 201, body: Data("""
        {"mediaAssetId":"33333333-3333-4333-8333-333333333333","fileName":"photo.png"}
        """.utf8))
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [UploadURLProtocolStub.self]
        let session = URLSession(configuration: configuration)
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, session: session)

        let result = try await client.uploadCommunityImage(
            token: "mobile-token",
            data: Data([0x89, 0x50, 0x4E, 0x47]),
            fileName: "photo.png",
            mimeType: "image/png"
        )
        #expect(result.mediaAssetId == "33333333-3333-4333-8333-333333333333")
        let request = try #require(UploadURLProtocolStub.state.lastRequest)
        #expect(request.url?.path == "/api/community/post-images")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer mobile-token")
        #expect(request.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        #expect(request.value(forHTTPHeaderField: "Content-Type")?.hasPrefix("multipart/form-data; boundary=") == true)
        let body = String(decoding: try #require(UploadURLProtocolStub.state.lastBody), as: UTF8.self)
        #expect(body.contains("Content-Type: image/png"))
        #expect(try #require(body.range(of: "name=\"mediaType\"")).lowerBound < #require(body.range(of: "name=\"file\"")).lowerBound)

        UploadURLProtocolStub.state.reset(
            status: 422,
            body: Data("""
            {"code":"COMMUNITY_POST_IMAGE_INVALID","message":"仅支持 JPEG、PNG、WebP 图片","requestId":"req_bad"}
            """.utf8)
        )
        do {
            _ = try await client.uploadCommunityImage(
                token: "mobile-token",
                data: Data([1]),
                fileName: "a.png",
                mimeType: "image/png"
            )
            Issue.record("Expected upload API error")
        }
        catch let error as NetworkError {
            guard case .api(let response) = error else {
                Issue.record("Expected API error, got \(error)")
                return
            }
            #expect(response.statusCode == 422)
            #expect(response.code == "COMMUNITY_POST_IMAGE_INVALID")
        }
    }
}

private final class CommunityStubTransport: ClientTransport, @unchecked Sendable {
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


private final class UploadURLProtocolState: @unchecked Sendable {
    private let lock = NSLock()
    private var status = 201
    private var body = Data()
    private var request: URLRequest?
    private var requestBody: Data?

    func reset(status: Int, body: Data) {
        lock.lock()
        self.status = status
        self.body = body
        self.request = nil
        self.requestBody = nil
        lock.unlock()
    }

    func respond(to request: URLRequest, requestBody: Data?) -> (Int, Data) {
        lock.lock()
        defer { lock.unlock() }
        self.request = request
        self.requestBody = requestBody
        return (status, body)
    }

    var lastRequest: URLRequest? {
        lock.lock()
        defer { lock.unlock() }
        return request
    }

    var lastBody: Data? {
        lock.lock()
        defer { lock.unlock() }
        return requestBody
    }
}

private final class UploadURLProtocolStub: URLProtocol {
    nonisolated(unsafe) static let state = UploadURLProtocolState()

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        let requestBody = Self.readBody(from: request)
        let (status, body) = Self.state.respond(to: request, requestBody: requestBody)
        let response = HTTPURLResponse(
            url: request.url ?? URL(string: "https://test.invalid")!,
            statusCode: status,
            httpVersion: nil,
            headerFields: [
                "Content-Type": "application/json; charset=utf-8",
                "X-Request-Id": "req_upload",
            ]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    /// URLSession 会把 httpBody 转为 httpBodyStream，测试中读取 stream 以核对 multipart 内容。
    private static func readBody(from request: URLRequest) -> Data? {
        if let httpBody = request.httpBody {
            return httpBody
        }
        guard let stream = request.httpBodyStream else {
            return nil
        }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count > 0 {
                data.append(buffer, count: count)
            }
            else {
                break
            }
        }
        return data
    }
}
