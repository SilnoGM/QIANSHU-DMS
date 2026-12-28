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

    /// Phase 2 写操作：表外收款携带 CSRF 与幂等键，取消订单走 PATCH 并携带取消载荷。
    @Test
    func writeOperationsSendCSRFAndPayloads() async throws {
        let errorBody = Data(#"{"code":"VALIDATION_FAILED","message":"参数错误","requestId":"req_1"}"#.utf8)
        let transport = SalesOrdersStubTransport(body: errorBody)
        transport.status = .unprocessableContent
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)

        _ = try? await client.submitSalesOrderReceiptRequest(
            token: "mobile-token",
            salesOrderID: "order-1",
            idempotencyKey: "key-1",
            input: SalesOrderReceiptRequestInput(
                paymentType: .balance,
                amount: "1200.00",
                receivedAt: Date(timeIntervalSince1970: 1_800_000_000),
                paymentMethod: "BANK_TRANSFER",
                remark: "尾款",
                voucherMediaAssetID: "asset-v"
            )
        )
        #expect(transport.lastRequest?.method == .post)
        #expect(transport.lastRequest?.path?.contains("/api/sales-orders/order-1/receipt-requests") == true)
        #expect(transport.lastRequest?.headerFields[HTTPField.Name("X-Qianshu-CSRF")!] == "1")
        #expect(transport.lastRequest?.headerFields[HTTPField.Name("Idempotency-Key")!] == "key-1")
        #expect(transport.lastRequest?.headerFields[.authorization] == "Bearer mobile-token")
        let receiptJSON = try #require(
            JSONSerialization.jsonObject(with: transport.lastBody ?? Data()) as? [String: Any]
        )
        #expect(receiptJSON["paymentType"] as? String == "BALANCE")
        #expect(receiptJSON["amount"] as? String == "1200.00")
        #expect((receiptJSON["voucher"] as? [String: Any])?["mediaAssetId"] as? String == "asset-v")
        #expect(receiptJSON["receivedAt"] is String)

        _ = try? await client.updateSalesOrderStatus(
            token: "mobile-token",
            salesOrderID: "order-1",
            toStatus: .cancelled,
            reason: "客户取消"
        )
        #expect(transport.lastRequest?.method == .patch)
        #expect(transport.lastRequest?.path?.contains("/api/sales-orders/order-1/order-status") == true)
        #expect(transport.lastRequest?.headerFields[HTTPField.Name("X-Qianshu-CSRF")!] == "1")
        let orderStatusJSON = try #require(
            JSONSerialization.jsonObject(with: transport.lastBody ?? Data()) as? [String: Any]
        )
        #expect(orderStatusJSON["toStatus"] as? String == "CANCELLED")
        #expect(orderStatusJSON["reason"] as? String == "客户取消")

        _ = try? await client.cancelSalesOrderReceiptRequest(
            token: "mobile-token",
            salesOrderID: "order-1",
            requestID: "request-1",
            input: SalesOrderReceiptCancelInput(expectedVersion: 2, reason: "重复提交")
        )
        #expect(transport.lastRequest?.method == .post)
        #expect(transport.lastRequest?.path?.contains("/receipt-requests/request-1/cancel") == true)
        let cancelJSON = try #require(
            JSONSerialization.jsonObject(with: transport.lastBody ?? Data()) as? [String: Any]
        )
        #expect((cancelJSON["expectedVersion"] as? NSNumber)?.intValue == 2)
        #expect(cancelJSON["reason"] as? String == "重复提交")
    }

    /// 上传请求手工 multipart：mediaType → purpose → file 顺序、真实 MIME 与文件名清洗。
    @Test
    func temporaryDocumentUploadBuildsMultipartRequest() throws {
        let request = try SalesOrderDocumentUploadRequest.make(
            baseURL: baseURL,
            metadata: metadata,
            token: "mobile-token",
            data: Data("image-bytes".utf8),
            fileName: "签收单\r\n.jpg",
            mimeType: "image/jpeg",
            purpose: .deliveryReceipt,
            boundary: "Boundary"
        )
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString.hasSuffix("/api/sales-orders/document-uploads") == true)
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer mobile-token")
        #expect(request.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "multipart/form-data; boundary=Boundary")
        let body = String(data: try #require(request.httpBody), encoding: .utf8) ?? ""
        let mediaRange = try #require(body.range(of: "name=\"mediaType\""))
        let purposeRange = try #require(body.range(of: "name=\"purpose\""))
        let fileRange = try #require(body.range(of: "name=\"file\""))
        #expect(mediaRange.lowerBound < purposeRange.lowerBound)
        #expect(purposeRange.lowerBound < fileRange.lowerBound)
        #expect(body.contains("DELIVERY_RECEIPT"))
        #expect(body.contains("Content-Type: image/jpeg"))
        #expect(body.contains("filename=\"签收单.jpg\""))
        #expect(!body.contains("\r\nContent-Type: application/octet-stream"))

        #expect(throws: NetworkError.self) {
            _ = try SalesOrderDocumentUploadRequest.make(
                baseURL: baseURL,
                metadata: metadata,
                token: "mobile-token",
                data: Data([1]),
                fileName: "bad.pdf",
                mimeType: "application/pdf",
                purpose: .paymentVoucher
            )
        }
    }
}

private final class SalesOrdersStubTransport: ClientTransport, @unchecked Sendable {
    var status: HTTPResponse.Status = .ok
    var body: Data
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
            lastBody = try? await Data(collecting: body, upTo: 1_024 * 1_024)
        }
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
