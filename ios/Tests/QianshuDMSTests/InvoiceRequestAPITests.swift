import Foundation
import Networking
import Testing

@Suite("InvoiceRequestAPI")
struct InvoiceRequestAPITests {
    private let baseURL = URL(string: "https://test.invalid")!
    private let metadata = ClientMetadata(clientVersion: "0.2.0", contractVersion: "2.2.15")

    @Test
    func createBuildsStrictPayloadWithIdempotencyAndExplicitNulls() throws {
        let request = try InvoiceRequestWriteRequest.makeCreate(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            input: InvoiceRequestFormInput(
                buyerName: "测试公司",
                buyerTaxID: "12345678",
                invoiceRemark: nil,
                internalRemark: "内部备注",
                salesOrderID: nil,
                recipientName: "陈先生",
                recipientPhone: "0912345678",
                recipientAddress: "测试地址",
                lines: [
                    InvoiceRequestLineInput(productName: "设备", quantity: 2, unitPrice: "100"),
                ],
                totalAmount: nil,
                duplicateAcknowledged: false
            ),
            requestKey: "00000000-0000-4000-8000-000000000001"
        )
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path == "/api/invoice-requests")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer token-1")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(request.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        #expect(request.value(forHTTPHeaderField: "X-Contract-Version") == "2.2.15")
        #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == "00000000-0000-4000-8000-000000000001")

        let body = try #require(decodeBody(request))
        #expect(Set(body.keys) == Set([
            "buyerName",
            "buyerTaxId",
            "invoiceRemark",
            "internalRemark",
            "salesOrderId",
            "recipientName",
            "recipientPhone",
            "recipientAddress",
            "lines",
        ]))
        #expect(body["buyerName"] as? String == "测试公司")
        #expect(body["buyerTaxId"] as? String == "12345678")
        #expect(body["invoiceRemark"] is NSNull)
        #expect(body["internalRemark"] as? String == "内部备注")
        #expect(body["salesOrderId"] is NSNull)
        #expect(body["totalAmount"] == nil)
        #expect(body["duplicateAcknowledged"] == nil)
        let lines = try #require(body["lines"] as? [[String: Any]])
        #expect(lines.count == 1)
        #expect(Set(lines[0].keys) == Set(["productName", "quantity", "unitPrice"]))
        #expect(lines[0]["productName"] as? String == "设备")
        #expect(lines[0]["quantity"] as? Int == 2)
        #expect(lines[0]["unitPrice"] as? String == "100")
    }

    @Test
    func createIncludesTotalAndDuplicateAcknowledgedWhenSet() throws {
        let request = try InvoiceRequestWriteRequest.makeCreate(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            input: InvoiceRequestFormInput(
                buyerName: "测试公司",
                buyerTaxID: "00000000",
                invoiceRemark: "发票备注",
                internalRemark: nil,
                salesOrderID: "so-1",
                recipientName: "陈先生",
                recipientPhone: "0912345678",
                recipientAddress: "测试地址",
                lines: [
                    InvoiceRequestLineInput(productName: "设备", quantity: 1, unitPrice: "30"),
                ],
                totalAmount: "31",
                duplicateAcknowledged: true
            ),
            requestKey: "00000000-0000-4000-8000-000000000002"
        )
        let body = try #require(decodeBody(request))
        #expect(body["invoiceRemark"] as? String == "发票备注")
        #expect(body["salesOrderId"] as? String == "so-1")
        #expect(body["totalAmount"] as? String == "31")
        #expect(body["duplicateAcknowledged"] as? Bool == true)
    }

    @Test
    func resubmitSendsExpectedVersionWithoutIdempotencyKey() throws {
        let request = try InvoiceRequestWriteRequest.makeResubmit(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            id: "req-1",
            input: InvoiceRequestFormInput(
                buyerName: "测试公司",
                buyerTaxID: "12345678",
                invoiceRemark: nil,
                internalRemark: nil,
                salesOrderID: nil,
                recipientName: "陈先生",
                recipientPhone: "0912345678",
                recipientAddress: "测试地址",
                lines: [
                    InvoiceRequestLineInput(productName: "设备", quantity: 1, unitPrice: "30"),
                ],
                totalAmount: "31",
                duplicateAcknowledged: false
            ),
            expectedVersion: 3
        )
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path == "/api/invoice-requests/req-1/resubmissions")
        #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == nil)
        let body = try #require(decodeBody(request))
        #expect(body["expectedVersion"] as? Int == 3)
        #expect(body["totalAmount"] as? String == "31")
        #expect(body["duplicateAcknowledged"] == nil)
    }

    @Test
    func linkSalesOrderSendsNullableIdAndExpectedVersion() throws {
        let clearRequest = try InvoiceRequestWriteRequest.makeLinkSalesOrder(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            id: "req-1",
            salesOrderID: nil,
            expectedVersion: 4
        )
        #expect(clearRequest.httpMethod == "PATCH")
        #expect(clearRequest.url?.path == "/api/invoice-requests/req-1/sales-order")
        let clearBody = try #require(decodeBody(clearRequest))
        #expect(Set(clearBody.keys) == Set(["salesOrderId", "expectedVersion"]))
        #expect(clearBody["salesOrderId"] is NSNull)
        #expect(clearBody["expectedVersion"] as? Int == 4)

        let linkRequest = try InvoiceRequestWriteRequest.makeLinkSalesOrder(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            id: "req-1",
            salesOrderID: "so-1",
            expectedVersion: 5
        )
        let linkBody = try #require(decodeBody(linkRequest))
        #expect(linkBody["salesOrderId"] as? String == "so-1")
        #expect(linkBody["expectedVersion"] as? Int == 5)
    }

    @Test
    func mutationAckDecodesMinimalFieldsIgnoringExtras() throws {
        let json = """
        {"id":"req-1","invoiceNo":"INV/1","status":"PENDING_REVIEW","version":2,"buyerName":"extra"}
        """
        let ack = try JSONDecoder().decode(InvoiceRequestMutationAck.self, from: Data(json.utf8))
        #expect(ack == InvoiceRequestMutationAck(
            id: "req-1",
            invoiceNo: "INV/1",
            status: "PENDING_REVIEW",
            version: 2
        ))
    }

    private func decodeBody(_ request: URLRequest) -> [String: Any]? {
        guard let data = request.httpBody else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }
}
