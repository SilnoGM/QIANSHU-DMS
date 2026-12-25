import Foundation
import HTTPTypes
import Networking
import OpenAPIRuntime
import Testing

@testable import Networking

@Suite("HomeAPIClient")
struct HomeAPIClientTests {
    private let baseURL = URL(string: "https://test.invalid")!
    private let metadata = ClientMetadata(clientVersion: "0.0.2", contractVersion: "2.2.13")

    /// 公告接口：GET 路径、Bearer 注入与响应解码。
    @Test
    func activeAnnouncementsRequestsEndpointWithBearer() async throws {
        let transport = HomeStubTransport(body: Data(#"{"items":[]}"#.utf8))
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)

        let response = try await client.activeAnnouncements(token: "mobile-token")

        #expect(response.items.isEmpty)
        #expect(transport.lastRequest?.method == .get)
        #expect(transport.lastRequest?.path?.contains("/api/announcements/active") == true)
        #expect(transport.lastRequest?.headerFields[.authorization] == "Bearer mobile-token")
    }

    /// 出单日历：查询参数 month/date 与响应解码。
    @Test
    func orderCalendarSendsMonthAndDateQuery() async throws {
        let body = Data("""
        {
          "month": "2026-12",
          "currencyCode": "TWD",
          "summary": {
            "orderCount": 2,
            "salesAmount": "123456.00",
            "averageOrderValue": "61728.00",
            "salesAmountYearOverYearPercent": "12.3",
            "salesAmountMonthOverMonthPercent": "-5.6",
            "salesAmountPreviousMonthSamePeriodPercent": null
          },
          "days": [{"date": "2026-12-03", "orderCount": 2, "salesAmount": "123456.00"}],
          "dayComparisons": [{
            "date": "2026-12-03",
            "previousDayDate": "2026-12-02",
            "salesAmountDayOverDayPercent": "12.34",
            "previousMonthSameDayDate": "2026-11-03",
            "salesAmountPreviousMonthSameDayPercent": "-5.60"
          }],
          "selectedDate": "2026-12-03",
          "todayComparison": null,
          "orders": [{
            "id": "00000000-0000-4000-8000-000000000501",
            "orderNo": "SO/20261203-0001",
            "issuerName": "张三",
            "issuerAvatarUrl": null,
            "customerName": "王小明",
            "occurredAt": "2026-12-03T06:00:00.000Z",
            "amount": "80000.00"
          }]
        }
        """.utf8)
        let transport = HomeStubTransport(body: body)
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)

        let response = try await client.orderCalendar(token: "token", month: "2026-12", date: "2026-12-03")

        #expect(response.month == "2026-12")
        #expect(response.summary.orderCount == 2)
        #expect(response.days.first?.date == "2026-12-03")
        #expect(response.dayComparisons.first?.previousMonthSameDayDate == "2026-11-03")
        #expect(response.orders.first?.issuerName == "张三")
        #expect(transport.lastRequest?.method == .get)
        let path = transport.lastRequest?.path ?? ""
        #expect(path.contains("/api/sales-orders/calendar"))
        #expect(path.contains("month=2026-12"))
        #expect(path.contains("date=2026-12-03"))
        #expect(transport.lastRequest?.headerFields[.authorization] == "Bearer token")
    }

    /// 排行榜：period 与 limit 查询参数透传、响应解码。
    @Test
    func leaderboardSendsPeriodAndLimitQuery() async throws {
        let body = Data("""
        {
          "period": "YEAR",
          "periodStart": "2026-01-01",
          "periodEnd": "2026-12-31",
          "currencyCode": "TWD",
          "participantCount": 0,
          "teamTotalAmount": "0.00",
          "items": [],
          "currentUser": null
        }
        """.utf8)
        let transport = HomeStubTransport(body: body)
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)

        let response = try await client.leaderboard(token: "token", period: .year, limit: 12)

        #expect(response.period == .year)
        #expect(response.teamTotalAmount == "0.00")
        let path = transport.lastRequest?.path ?? ""
        #expect(path.contains("/api/sales-performance/leaderboard"))
        #expect(path.contains("period=YEAR"))
        #expect(path.contains("limit=12"))
    }

    /// 自助目标更新：PUT + CSRF 头，nil 字段按契约省略（不触碰已锁定周期）。
    @Test
    func updateOwnTargetsSendsPutWithCSRFAndOmitsNilField() async throws {
        let body = Data("""
        {
          "monthStart": "2026-12-01",
          "yearStart": "2026-01-01",
          "monthly": null,
          "annual": null,
          "monthlyAchievedAmount": "0.00",
          "annualAchievedAmount": "0.00",
          "monthlyProgressPercent": null,
          "annualProgressPercent": null,
          "isParticipant": true,
          "shouldPromptMonthly": true,
          "monthlySelfEditable": true,
          "annualSelfEditable": true,
          "pendingTargetUpdate": null
        }
        """.utf8)
        let transport = HomeStubTransport(body: body)
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)

        let response = try await client.updateOwnTargets(
            token: "token",
            monthlyTargetAmount: "500000",
            annualTargetAmount: nil
        )

        #expect(response.isParticipant)
        #expect(response.shouldPromptMonthly)
        #expect(transport.lastRequest?.method == .put)
        #expect(transport.lastRequest?.path?.contains("/api/sales-performance/targets/self") == true)
        #expect(transport.lastRequest?.headerFields[HTTPField.Name("X-Qianshu-CSRF")!] == "1")
        let requestJSON = try #require(
            transport.lastBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        )
        #expect(requestJSON["monthlyTargetAmount"] as? String == "500000")
        #expect(requestJSON["annualTargetAmount"] == nil)
    }

    /// 目标通知确认：POST + CSRF 头 + version 请求体，204 无响应体视为成功。
    @Test
    func acknowledgeTargetNoticeSendsVersionWithCSRF() async throws {
        let transport = HomeStubTransport(body: Data())
        transport.status = .noContent
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)

        try await client.acknowledgeTargetNotice(token: "token", version: 2)

        #expect(transport.lastRequest?.method == .post)
        #expect(transport.lastRequest?.path?.contains("/api/sales-performance/targets/notice/acknowledge") == true)
        #expect(transport.lastRequest?.headerFields[HTTPField.Name("X-Qianshu-CSRF")!] == "1")
        let requestJSON = try #require(
            transport.lastBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        )
        #expect(requestJSON["version"] as? Int == 2)
    }

    /// 目标通知查询：响应中 null notice 正确解码为 nil。
    @Test
    func targetNoticeDecodesNullNotice() async throws {
        let transport = HomeStubTransport(body: Data(#"{"notice":null}"#.utf8))
        let client = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata, transport: transport)

        let response = try await client.targetNotice(token: "token")

        #expect(response.notice == nil)
        #expect(transport.lastRequest?.path?.contains("/api/sales-performance/targets/notice") == true)
    }
}

private final class HomeStubTransport: ClientTransport, @unchecked Sendable {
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
            lastBody = try? await Data(collecting: body, upTo: 1_000_000)
        }
        var headers = HTTPFields()
        headers[.contentType] = "application/json; charset=utf-8"
        headers[HTTPField.Name("X-Request-Id")!] = "req_test"
        return (HTTPResponse(status: status, headerFields: headers), HTTPBody(self.body))
    }
}
