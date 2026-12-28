import Foundation
import Networking
import Testing

@Suite("SalesOrdersEditingWriteRequests")
struct SalesOrdersEditingAPITests {
    private let baseURL = URL(string: "https://test.invalid")!
    private let metadata = ClientMetadata(clientVersion: "0.2.0", contractVersion: "2.2.13")

    @Test
    func createRequestEncodesExplicitNullsStrictLineKeysAndIdempotency() throws {
        let input = SalesOrderCreateInput(
            orderDate: "2026-12-27",
            currency: .twd,
            customer: SalesOrderCustomerPayload(
                name: "陈先生",
                phone: "0912345678",
                countryRegionID: "country-1",
                provinceStateID: "province-1",
                cityID: "city-1",
                addressDetail: "信义路1号",
                fbName: nil,
                lineName: "chen-line"
            ),
            lines: [
                SalesOrderLinePayload(
                    lineType: .catalog,
                    productID: "product-1",
                    name: nil,
                    description: nil,
                    actualUnitPriceAmount: "1900.00",
                    quantity: 2
                ),
                SalesOrderLinePayload(
                    lineType: .custom,
                    productID: nil,
                    name: "临时产品",
                    description: "加急",
                    actualUnitPriceAmount: "0.00",
                    quantity: 1
                ),
            ],
            agreedTotalAmount: "3800.00",
            depositDueAmount: "0.00",
            balanceDueAmount: "3800.00",
            voucherMediaAssetID: "asset-v",
            remark: nil,
            isReplacementParts: true
        )
        let request = try SalesOrderWriteRequest.makeCreate(
            baseURL: baseURL,
            metadata: metadata,
            token: "mobile-token",
            idempotencyKey: "key-1",
            input: input
        )
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == "https://test.invalid/api/sales-orders")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer mobile-token")
        #expect(request.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == "key-1")
        #expect(request.value(forHTTPHeaderField: "X-Contract-Version") == "2.2.13")
        let body = try #require(request.httpBody)
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["orderDate"] as? String == "2026-12-27")
        #expect(json["currencyCode"] as? String == "TWD")
        #expect(json["isReplacementParts"] as? Bool == true)
        #expect(json["remark"] is NSNull)
        #expect(json["remark"] != nil)
        #expect((json["issuanceVoucher"] as? [String: Any])?["mediaAssetId"] as? String == "asset-v")
        let customer = try #require(json["customer"] as? [String: Any])
        #expect(customer["fbName"] is NSNull)
        #expect(customer["lineName"] as? String == "chen-line")
        let lines = try #require(json["lines"] as? [[String: Any]])
        #expect(lines.count == 2)
        #expect(lines[0]["lineType"] as? String == "CATALOG")
        #expect(lines[0]["productId"] as? String == "product-1")
        #expect(lines[0]["name"] == nil)
        #expect(lines[0]["description"] is NSNull)
        #expect(lines[0]["quantity"] as? NSNumber == 2)
        #expect(lines[1]["lineType"] as? String == "CUSTOM")
        #expect(lines[1]["productId"] == nil)
        #expect(lines[1]["name"] as? String == "临时产品")
        #expect(lines[1]["description"] as? String == "加急")
    }

    @Test
    func infoUpdateRequestAlwaysIncludesRemarkKeyAndNoIdempotencyKey() throws {
        let input = SalesOrderInfoUpdateInput(
            expectedVersion: 4,
            reason: "客户更正电话",
            customer: SalesOrderCustomerPayload(
                name: "陈先生",
                phone: "0988888888",
                countryRegionID: "country-1",
                provinceStateID: "province-1",
                cityID: "city-1",
                addressDetail: "信义路1号",
                fbName: "Chen",
                lineName: nil
            ),
            orderDate: "2026-12-27",
            remark: nil
        )
        let request = try SalesOrderWriteRequest.makeInfoUpdate(
            baseURL: baseURL,
            metadata: metadata,
            token: "mobile-token",
            orderID: "order-1",
            input: input
        )
        #expect(request.httpMethod == "PATCH")
        #expect(request.url?.absoluteString == "https://test.invalid/api/sales-orders/order-1/info")
        #expect(request.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == nil)
        let body = try #require(request.httpBody)
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect((json["expectedVersion"] as? NSNumber)?.intValue == 4)
        #expect(json["reason"] as? String == "客户更正电话")
        #expect(json["remark"] is NSNull)
        #expect(json["remark"] != nil)
        let customer = try #require(json["customer"] as? [String: Any])
        #expect(customer["fbName"] as? String == "Chen")
        #expect(customer["lineName"] is NSNull)
        #expect(customer["countryRegionId"] as? String == "country-1")
    }

    @Test
    func productsUpdateRequestIncludesRemovedLinesAndNullDescriptions() throws {
        let input = SalesOrderProductsUpdateInput(
            expectedVersion: 4,
            reason: "客户调整产品",
            confirmDepositReduction: true,
            existingLines: [
                SalesOrderExistingLineTarget(
                    lineID: "line-1",
                    name: "破碎机",
                    description: nil,
                    actualUnitPriceAmount: "1500.00",
                    desiredQuantity: 2
                ),
                SalesOrderExistingLineTarget(
                    lineID: "line-2",
                    name: "旧配件",
                    description: "移除",
                    actualUnitPriceAmount: "100.00",
                    desiredQuantity: 0
                ),
            ],
            newLines: [
                SalesOrderLinePayload(
                    lineType: .catalog,
                    productID: "product-2",
                    name: nil,
                    description: nil,
                    actualUnitPriceAmount: "200.00",
                    quantity: 1
                ),
            ]
        )
        let request = try SalesOrderWriteRequest.makeProductsUpdate(
            baseURL: baseURL,
            metadata: metadata,
            token: "mobile-token",
            orderID: "order-1",
            input: input
        )
        #expect(request.httpMethod == "PATCH")
        #expect(request.url?.absoluteString == "https://test.invalid/api/sales-orders/order-1/products")
        #expect(request.value(forHTTPHeaderField: "X-Qianshu-CSRF") == "1")
        #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == nil)
        let body = try #require(request.httpBody)
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["confirmDepositReduction"] as? Bool == true)
        let existing = try #require(json["existingLines"] as? [[String: Any]])
        #expect(existing.count == 2)
        #expect(existing[0]["description"] is NSNull)
        #expect(existing[0]["description"] != nil)
        #expect((existing[0]["desiredQuantity"] as? NSNumber)?.intValue == 2)
        #expect((existing[1]["desiredQuantity"] as? NSNumber)?.intValue == 0)
        let newLines = try #require(json["newLines"] as? [[String: Any]])
        #expect(newLines.count == 1)
        #expect(newLines[0]["name"] == nil)
        #expect(newLines[0]["productId"] as? String == "product-2")
        #expect(newLines[0]["description"] is NSNull)
    }
}
