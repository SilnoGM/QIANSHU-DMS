import Foundation
import HTTPTypes
import Networking
import OpenAPIRuntime
import Testing

@Suite("SalesOrdersAPIClient")
struct SalesOrdersAPIClientTests {
    private let baseURL = URL(string: "https://test.invalid")!
    private let metadata = ClientMetadata(clientVersion: "0.2.0", contractVersion: "2.2.13")

    /// 列表搜索：中文关键词经查询参数正确编码，view 与 statusSelection 成对传入。
    @Test
    func listSalesOrdersEncodesChineseKeywordAndViewSelection() async throws {
        let body = Data(#"{"items":[],"summariesByCurrency":[],"page":1,"pageSize":20,"total":0}"#.utf8)
        let transport = SalesOrdersStubTransport(body: body)
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)

        let response = try await client.listSalesOrders(
            token: "mobile-token",
            view: .pending,
            statusSelection: .all,
            keyword: "陈先生",
            currency: .twd,
            issuerUserID: nil,
            paymentStatus: nil,
            orderDateFrom: nil,
            orderDateTo: nil,
            page: 1,
            pageSize: 20
        )

        #expect(response.total == 0)
        #expect(transport.lastRequest?.method == .get)
        let path = transport.lastRequest?.path ?? ""
        #expect(path.contains("/api/sales-orders"))
        #expect(path.contains("view=pending"))
        #expect(path.contains("statusSelection=ALL"))
        #expect(path.contains("keyword="))
        #expect(path.contains("currencyCode=TWD"))
        #expect(transport.lastRequest?.headerFields[.authorization] == "Bearer mobile-token")
    }

    /// URLSession 取消抛出的 URLError.cancelled 必须归一化为 CancellationError，避免搜索防抖误报网络异常。
    @Test
    func cancelledRequestMapsToCancellationError() async throws {
        let client = MobileAuthAPIClient(
            baseURL: baseURL,
            metadata: metadata,
            transport: CancelledSalesOrdersTransport()
        )
        do {
            _ = try await client.listSalesOrders(
                token: "mobile-token",
                view: .pending,
                statusSelection: .all,
                keyword: "陈",
                currency: nil,
                issuerUserID: nil,
                paymentStatus: nil,
                orderDateFrom: nil,
                orderDateTo: nil,
                page: 1,
                pageSize: 20
            )
            Issue.record("应当抛出 CancellationError")
        }
        catch is CancellationError {
            // 预期：取消不是网络异常，调用方据此静默忽略。
        }
        catch {
            Issue.record("应归一化为 CancellationError，实际为 \(error)")
        }
    }
}

private final class SalesOrdersStubTransport: ClientTransport, @unchecked Sendable {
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

private final class CancelledSalesOrdersTransport: ClientTransport, @unchecked Sendable {
    func send(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String
    ) async throws -> (HTTPResponse, HTTPBody?) {
        throw URLError(.cancelled)
    }
}
