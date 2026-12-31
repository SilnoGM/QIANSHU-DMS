import Foundation
import Networking
import Testing

@Suite("FundAccountsAPI")
struct FundAccountsAPITests {
    private let baseURL = URL(string: "https://test.invalid")!
    private let metadata = ClientMetadata(clientVersion: "0.2.0", contractVersion: "2.2.15")

    @Test
    func createWithdrawalBuildsStrictPayloadAndHeaders() throws {
        let request = try FundWithdrawalWriteRequest.makeCreate(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            amount: "100.50",
            requestKey: "00000000-0000-4000-8000-000000000001"
        )
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path == "/api/fund-withdrawals")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer token-1")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(request.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        #expect(request.value(forHTTPHeaderField: "X-Contract-Version") == "2.2.15")
        #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == "00000000-0000-4000-8000-000000000001")

        let data = try #require(request.httpBody)
        let body = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Set(body.keys) == Set(["amount"]))
        #expect(body["amount"] as? String == "100.50")
    }

    @Test
    func withdrawalAckDecodesMinimalFieldsIgnoringExtras() throws {
        let json = """
        {"id":"wd-1","version":1,"withdrawalNo":"WD/1","status":"PENDING","userId":"u-1","amount":"100.00"}
        """
        let ack = try JSONDecoder().decode(FundWithdrawalMutationAck.self, from: Data(json.utf8))
        #expect(ack == FundWithdrawalMutationAck(
            id: "wd-1",
            withdrawalNo: "WD/1",
            status: "PENDING",
            version: 1
        ))
    }
}
