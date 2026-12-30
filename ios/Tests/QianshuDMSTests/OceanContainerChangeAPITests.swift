import Foundation
import Networking
import Testing

@Suite("OceanContainerChangeAPI")
struct OceanContainerChangeAPITests {
    private let baseURL = URL(string: "https://test.invalid")!
    private let metadata = ClientMetadata(clientVersion: "0.2.0", contractVersion: "2.2.15")

    @Test
    func recipientChangeBodyContainsOnlyRecipientFieldsAndExplicitNulls() throws {
        let request = try OceanContainerChangeWriteRequest.makeChange(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            containerID: "c1",
            itemID: "i1",
            input: OceanContainerChangeRequestInput(
                requestKey: "00000000-0000-4000-8000-000000000001",
                expectedVersion: 3,
                kind: .recipient,
                recipientName: "张三",
                recipientPhone: nil,
                recipientAddress: "新地址",
                remark: nil
            )
        )
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path == "/api/operations/ocean-containers/c1/items/i1/changes")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer token-1")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(request.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        #expect(request.value(forHTTPHeaderField: "X-Contract-Version") == "2.2.15")
        #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == nil)
        let body = try #require(decodeBody(request))
        #expect(Set(body.keys) == Set([
            "requestKey",
            "kind",
            "expectedVersion",
            "notificationConfirmed",
            "recipientName",
            "recipientPhone",
            "recipientAddress",
            "remark",
        ]))
        #expect(body["requestKey"] as? String == "00000000-0000-4000-8000-000000000001")
        #expect(body["kind"] as? String == "RECIPIENT")
        #expect(body["expectedVersion"] as? Int == 3)
        #expect(body["notificationConfirmed"] as? Bool == true)
        #expect(body["recipientName"] as? String == "张三")
        #expect(body["recipientPhone"] is NSNull)
        #expect(body["recipientAddress"] as? String == "新地址")
        #expect(body["remark"] is NSNull)
        #expect(body["codAmountTwd"] == nil)
    }

    @Test
    func codChangeBodyContainsOnlyCodAmountAndExplicitNullForClear() throws {
        let request = try OceanContainerChangeWriteRequest.makeChange(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            containerID: "c1",
            itemID: "i1",
            input: OceanContainerChangeRequestInput(
                requestKey: "00000000-0000-4000-8000-000000000002",
                expectedVersion: 4,
                kind: .cod,
                recipientName: "不应发送",
                recipientPhone: "不应发送",
                recipientAddress: "不应发送",
                remark: "不应发送",
                codAmountTwd: nil
            )
        )
        let body = try #require(decodeBody(request))
        #expect(Set(body.keys) == Set([
            "requestKey",
            "kind",
            "expectedVersion",
            "notificationConfirmed",
            "codAmountTwd",
        ]))
        #expect(body["kind"] as? String == "COD")
        #expect(body["expectedVersion"] as? Int == 4)
        #expect(body["notificationConfirmed"] as? Bool == true)
        #expect(body["codAmountTwd"] is NSNull)
        #expect(body["recipientName"] == nil)
        #expect(body["recipientPhone"] == nil)
        #expect(body["recipientAddress"] == nil)
        #expect(body["remark"] == nil)

        let zeroRequest = try OceanContainerChangeWriteRequest.makeChange(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            containerID: "c1",
            itemID: "i1",
            input: OceanContainerChangeRequestInput(
                requestKey: "00000000-0000-4000-8000-000000000003",
                expectedVersion: 4,
                kind: .cod,
                codAmountTwd: "0.00"
            )
        )
        let zeroBody = try #require(decodeBody(zeroRequest))
        #expect(zeroBody["codAmountTwd"] as? String == "0.00")
    }

    @Test
    func undoBodyContainsOnlyRequestKeyAndExpectedVersion() throws {
        let request = try OceanContainerChangeWriteRequest.makeUndo(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            containerID: "c1",
            itemID: "i1",
            changeID: "ch1",
            input: OceanContainerUndoRequestInput(
                requestKey: "00000000-0000-4000-8000-000000000004",
                expectedVersion: 5
            )
        )
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path == "/api/operations/ocean-containers/c1/items/i1/changes/ch1/undo")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer token-1")
        #expect(request.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        let body = try #require(decodeBody(request))
        #expect(Set(body.keys) == Set(["requestKey", "expectedVersion"]))
        #expect(body["requestKey"] as? String == "00000000-0000-4000-8000-000000000004")
        #expect(body["expectedVersion"] as? Int == 5)
    }

    private func decodeBody(_ request: URLRequest) -> [String: Any]? {
        guard let data = request.httpBody else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }
}
