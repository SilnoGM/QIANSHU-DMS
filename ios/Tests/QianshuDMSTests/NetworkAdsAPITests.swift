import Foundation
import Networking
import Testing

@Suite("NetworkAdsAPI")
struct NetworkAdsAPITests {
    private let baseURL = URL(string: "https://test.invalid")!
    private let metadata = ClientMetadata(clientVersion: "0.2.0", contractVersion: "2.2.15")

    @Test
    func renewalCreateAndWithdrawBuildStrictJSONRequests() throws {
        let create = try NetworkAdsProxyNodeRenewalWriteRequest.makeCreate(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            proxyNodeID: "node-uuid",
            requestKey: "00000000-0000-4000-8000-000000000001"
        )
        #expect(create.httpMethod == "POST")
        #expect(create.url?.path == "/api/proxy-node-renewals")
        #expect(create.value(forHTTPHeaderField: "Idempotency-Key") == "00000000-0000-4000-8000-000000000001")
        #expect(create.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        #expect(create.value(forHTTPHeaderField: "Authorization") == "Bearer token-1")
        let createBodyData = try #require(create.httpBody)
        let createBody = try #require(try JSONSerialization.jsonObject(with: createBodyData) as? [String: Any])
        #expect(Set(createBody.keys) == Set(["proxyNodeId"]))
        #expect(createBody["proxyNodeId"] as? String == "node-uuid")

        let withdraw = try NetworkAdsProxyNodeRenewalWriteRequest.makeWithdraw(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            id: "renewal-1",
            expectedVersion: 7
        )
        #expect(withdraw.httpMethod == "POST")
        #expect(withdraw.url?.path == "/api/proxy-node-renewals/renewal-1/withdrawals")
        #expect(withdraw.value(forHTTPHeaderField: "Idempotency-Key") == nil)
        #expect(withdraw.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        let withdrawBodyData = try #require(withdraw.httpBody)
        let withdrawBody = try #require(try JSONSerialization.jsonObject(with: withdrawBodyData) as? [String: Any])
        #expect(Set(withdrawBody.keys) == Set(["expectedVersion"]))
        #expect(withdrawBody["expectedVersion"] as? Int == 7)
    }

    @Test
    func rechargeCreateOmitsOptionalKeysWhenAbsent() throws {
        let personal = try NetworkAdsAdvertisingRechargeWriteRequest.makeCreate(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            input: NetworkAdsAdvertisingRechargeCreateInput(
                accountType: .personal,
                adAccountName: "YN-QS-02",
                adAccountNo: "2709967836064258",
                rechargeAmount: "500.00",
                rechargeCurrency: .cny,
                paymentQrMediaAssetID: "media-1",
                remark: "备注"
            ),
            requestKey: "key-1"
        )
        #expect(personal.url?.path == "/api/advertising-recharges")
        #expect(personal.value(forHTTPHeaderField: "Idempotency-Key") == "key-1")
        let personalBodyData = try #require(personal.httpBody)
        let personalBody = try #require(try JSONSerialization.jsonObject(with: personalBodyData) as? [String: Any])
        #expect(Set(personalBody.keys) == Set([
            "accountType", "adAccountName", "adAccountNo", "rechargeAmount", "rechargeCurrency",
            "paymentQrMediaAssetId", "remark",
        ]))
        #expect(personalBody["accountType"] as? String == "PERSONAL")
        #expect(personalBody["rechargeCurrency"] as? String == "CNY")
        #expect(personalBody["paymentQrMediaAssetId"] as? String == "media-1")
        #expect(personalBody["remark"] as? String == "备注")

        let nonPersonal = try NetworkAdsAdvertisingRechargeWriteRequest.makeCreate(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            input: NetworkAdsAdvertisingRechargeCreateInput(
                accountType: .nonPersonal,
                adAccountName: "YN-QS-02",
                adAccountNo: "2709967836064258",
                rechargeAmount: "500.00",
                rechargeCurrency: .usd,
                paymentQrMediaAssetID: nil,
                remark: nil
            ),
            requestKey: "key-2"
        )
        let nonPersonalBodyData = try #require(nonPersonal.httpBody)
        let nonPersonalBody = try #require(try JSONSerialization.jsonObject(with: nonPersonalBodyData) as? [String: Any])
        #expect(Set(nonPersonalBody.keys) == Set([
            "accountType", "adAccountName", "adAccountNo", "rechargeAmount", "rechargeCurrency",
        ]))
        #expect(nonPersonalBody["accountType"] as? String == "NON_PERSONAL")
        #expect(nonPersonalBody["rechargeCurrency"] as? String == "USD")
    }

    @Test
    func rechargeWithdrawAndUploadMultipartFollowContract() throws {
        let withdraw = try NetworkAdsAdvertisingRechargeWriteRequest.makeWithdraw(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            id: "recharge-1",
            expectedVersion: 3
        )
        #expect(withdraw.url?.path == "/api/advertising-recharges/recharge-1/withdrawals")
        let bodyData = try #require(withdraw.httpBody)
        let body = try #require(try JSONSerialization.jsonObject(with: bodyData) as? [String: Any])
        #expect(Set(body.keys) == Set(["expectedVersion"]))
        #expect(body["expectedVersion"] as? Int == 3)

        let image = Data([0xFF, 0xD8, 0xFF, 0xE0])
        let upload = try NetworkAdsAdvertisingRechargeWriteRequest.makeUploadQR(
            baseURL: baseURL,
            metadata: metadata,
            token: "token-1",
            data: image,
            fileName: "qr\r\n.jpg",
            mimeType: "image/jpeg",
            boundary: "BOUNDARY"
        )
        #expect(upload.httpMethod == "POST")
        #expect(upload.url?.path == "/api/advertising-recharges/qr-uploads")
        #expect(upload.value(forHTTPHeaderField: "Content-Type") == "multipart/form-data; boundary=BOUNDARY")
        #expect(upload.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        let multipart = try #require(upload.httpBody)
        let text = String(decoding: multipart.prefix(500), as: UTF8.self)
        let mediaTypeIndex = try #require(text.range(of: "name=\"mediaType\""))
        let fileIndex = try #require(text.range(of: "name=\"file\""))
        #expect(mediaTypeIndex.lowerBound < fileIndex.lowerBound)
        #expect(text.contains("IMAGE"))
        #expect(text.contains("Content-Type: image/jpeg"))
        #expect(!text.contains("\r\n\r\nqr\r\n.jpg"))
        #expect(multipart.range(of: image) != nil)

        #expect(throws: NetworkError.self) {
            _ = try NetworkAdsAdvertisingRechargeWriteRequest.makeUploadQR(
                baseURL: baseURL,
                metadata: metadata,
                token: "token-1",
                data: image,
                fileName: "qr.gif",
                mimeType: "image/gif"
            )
        }
    }

    @Test
    func mutationAcksDecodeMinimalFields() throws {
        let renewal = try JSONDecoder().decode(
            NetworkAdsProxyNodeRenewalMutationAck.self,
            from: Data(#"{"id":"r-1","version":2,"renewalNo":"SR/1","status":"PENDING_PAYMENT_CODE","extra":true}"#.utf8)
        )
        #expect(renewal == NetworkAdsProxyNodeRenewalMutationAck(id: "r-1", version: 2, renewalNo: "SR/1", status: "PENDING_PAYMENT_CODE"))
        let recharge = try JSONDecoder().decode(
            NetworkAdsAdvertisingRechargeMutationAck.self,
            from: Data(#"{"id":"a-1","version":1,"rechargeNo":"AR/1","status":"PAID"}"#.utf8)
        )
        #expect(recharge.status == "PAID")
        let upload = try JSONDecoder().decode(
            NetworkAdsMediaUploadAck.self,
            from: Data(#"{"mediaAssetId":"m-1","fileName":"qr.png","extra":1}"#.utf8)
        )
        #expect(upload == NetworkAdsMediaUploadAck(mediaAssetId: "m-1", fileName: "qr.png"))
    }
}
