import Foundation
import HTTPTypes
import Networking
import OpenAPIRuntime
import Testing

@testable import Networking

@Suite("ProductAPIClient")
struct ProductAPIClientTests {
    private let baseURL = URL(string: "https://test.invalid")!
    private let metadata = ClientMetadata(clientVersion: "0.3.0", contractVersion: "2.2.13")

    /// 产品列表：GET 查询参数、Bearer 注入与分页响应解码。
    @Test
    func listProductsSendsQueryAndBearer() async throws {
        let body = Data(#"{"items":[],"page":2,"pageSize":24,"total":41}"#.utf8)
        let transport = ProductStubTransport(body: body)
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)

        let response = try await client.listProducts(
            token: "mobile-token",
            keyword: "电竞椅",
            supplierValue: "SUP_A",
            categoryID: "CAT_1",
            productHeadID: "HEAD_1",
            status: .inactive,
            page: 2,
            pageSize: 24
        )

        #expect(response.total == 41)
        #expect(transport.lastRequest?.method == .get)
        let path = transport.lastRequest?.path ?? ""
        #expect(path.contains("/api/products"))
        #expect(path.contains("keyword="))
        #expect(path.contains("supplierValue=SUP_A"))
        #expect(path.contains("categoryId=CAT_1"))
        #expect(path.contains("productHeadId=HEAD_1"))
        #expect(path.contains("status=INACTIVE"))
        #expect(path.contains("page=2"))
        #expect(path.contains("pageSize=24"))
        #expect(transport.lastRequest?.headerFields[.authorization] == "Bearer mobile-token")
    }

    /// 保存个人别名：PUT 路径、CSRF 头、请求体与响应解码。
    @Test
    func upsertAliasSendsPutWithCSRFAndBody() async throws {
        let body = Data(#"{"productId":"p-1","alias":"新别名","updatedAt":"2026-12-01T08:00:00.000Z"}"#.utf8)
        let transport = ProductStubTransport(body: body)
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)

        let response = try await client.upsertMyProductAlias(
            token: "token",
            productID: "p-1",
            alias: "新别名"
        )

        #expect(response.alias == "新别名")
        #expect(transport.lastRequest?.method == .put)
        #expect(transport.lastRequest?.path?.contains("/api/product-aliases/mine/p-1") == true)
        #expect(transport.lastRequest?.headerFields[HTTPField.Name("X-Qianshu-CSRF")!] == "1")
        #expect(transport.lastRequest?.headerFields[.authorization] == "Bearer token")
        let sentBody = String(data: transport.lastBody ?? Data(), encoding: .utf8) ?? ""
        #expect(sentBody.contains("新别名"))
    }

    /// 读取媒体内容：video/mp4 响应按原始字节返回，用于视频本地播放。
    @Test
    func mediaDataAcceptsVideoResponse() async throws {
        let videoBytes = Data([0x00, 0x00, 0x00, 0x18, 0x66, 0x74, 0x79, 0x70])
        let transport = ProductStubTransport(body: videoBytes)
        transport.contentType = "video/mp4"
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)

        let data = try await client.productMediaData(
            token: "mobile-token",
            productID: "p-1",
            mediaID: "v-1",
            variant: nil
        )

        #expect(data == videoBytes)
        #expect(transport.lastRequest?.method == .get)
        #expect(transport.lastRequest?.path?.contains("/api/products/p-1/media/v-1/content") == true)
        #expect(transport.lastRequest?.headerFields[.authorization] == "Bearer mobile-token")
    }

    /// 清除个人别名：DELETE 携带 CSRF 头并处理 204 响应。
    @Test
    func clearAliasSendsDeleteAndAcceptsNoContent() async throws {
        let transport = ProductStubTransport(body: Data())
        transport.status = .noContent
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)

        try await client.clearMyProductAlias(token: "token", productID: "p-1")

        #expect(transport.lastRequest?.method == .delete)
        #expect(transport.lastRequest?.path?.contains("/api/product-aliases/mine/p-1") == true)
        #expect(transport.lastRequest?.headerFields[HTTPField.Name("X-Qianshu-CSRF")!] == "1")
    }
}

private final class ProductStubTransport: ClientTransport, @unchecked Sendable {
    var status: HTTPResponse.Status = .ok
    var body: Data
    var contentType = "application/json; charset=utf-8"
    private(set) var lastRequest: HTTPRequest?
    private(set) var lastBody: Data?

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
        if let body {
            lastBody = try? await Data(collecting: body, upTo: 1_000_000)
        }
        var headers = HTTPFields()
        headers[.contentType] = contentType
        headers[HTTPField.Name("X-Request-Id")!] = "req_test"
        return (HTTPResponse(status: status, headerFields: headers), HTTPBody(self.body))
    }
}
