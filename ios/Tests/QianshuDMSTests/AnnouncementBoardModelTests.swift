import Foundation
import Home
import Networking
import Testing

@testable import QianshuDMS

@Suite("AnnouncementBoardModel")
@MainActor
struct AnnouncementBoardModelTests {
    /// 首次进入加载一次；成功后再次调用不重复请求。
    @Test
    func loadsOnceAndCachesAnnouncements() async {
        let service = FakeHomeService()
        service.announcementsResult = [
            makeAnnouncementItem(id: "a1"),
            makeAnnouncementItem(id: "a2", title: "第二条", theme: .blue),
        ]
        let model = AnnouncementBoardModel(service: service, onUnauthorized: {})

        await model.loadInitialIfNeeded()
        #expect(model.items.map(\.id) == ["a1", "a2"])
        #expect(model.errorMessage == nil)
        #expect(!model.isLoading)

        await model.loadInitialIfNeeded()
        #expect(service.announcementCalls == 1)
    }

    /// 首次失败显示错误；重试成功后清理错误并填充列表。
    @Test
    func failureShowsErrorAndRetryRecovers() async {
        let service = FakeHomeService()
        service.announcementsError = .network(.transport)
        let model = AnnouncementBoardModel(service: service, onUnauthorized: {})

        await model.loadInitialIfNeeded()
        #expect(model.items.isEmpty)
        #expect(model.errorMessage == "网络异常，请检查后重试")
        #expect(!model.isLoading)

        service.announcementsError = nil
        service.announcementsResult = [makeAnnouncementItem()]
        await model.retry()
        #expect(model.items.count == 1)
        #expect(model.errorMessage == nil)
        #expect(service.announcementCalls == 2)
    }

    /// 刷新失败保留已有公告并给出错误提示；成功后替换列表。
    @Test
    func refreshKeepsItemsOnFailure() async {
        let service = FakeHomeService()
        service.announcementsResult = [makeAnnouncementItem(id: "a1")]
        let model = AnnouncementBoardModel(service: service, onUnauthorized: {})
        await model.loadInitialIfNeeded()

        service.announcementsError = .network(.transport)
        await model.refresh()
        #expect(model.items.map(\.id) == ["a1"])
        #expect(model.errorMessage == "网络异常，请检查后重试")

        service.announcementsError = nil
        service.announcementsResult = [makeAnnouncementItem(id: "a2")]
        await model.refresh()
        #expect(model.items.map(\.id) == ["a2"])
        #expect(model.errorMessage == nil)
    }

    /// 401 触发统一登出回调，不展示普通错误文案。
    @Test
    func unauthorizedTriggersSessionExpiry() async {
        let service = FakeHomeService()
        service.announcementsError = .network(.api(APIErrorResponse(
            statusCode: 401,
            code: "AUTHENTICATION_REQUIRED",
            message: "需要登录"
        )))
        var expired = false
        let model = AnnouncementBoardModel(service: service, onUnauthorized: { expired = true })

        await model.loadInitialIfNeeded()
        #expect(expired)
        #expect(model.errorMessage == nil)
    }

    /// 未注入服务时返回配置错误，不崩溃。
    @Test
    func missingServiceShowsConfigurationError() async {
        let model = AnnouncementBoardModel(service: nil, onUnauthorized: {})
        await model.loadInitialIfNeeded()
        #expect(model.errorMessage == "登录服务尚未配置")
    }

    /// 公告 CTA 仅允许 http(s) 链接；站内路径与其他协议不展示。
    @Test
    func announcementLinkOnlyOpensHTTPSURLs() {
        #expect(HomeAnnouncementCard.openableURL("https://example.com/notice")?.absoluteString == "https://example.com/notice")
        #expect(HomeAnnouncementCard.openableURL(" http://example.com ")?.absoluteString == "http://example.com")
        #expect(HomeAnnouncementCard.openableURL("/notifications") == nil)
        #expect(HomeAnnouncementCard.openableURL("//evil.example.com") == nil)
        #expect(HomeAnnouncementCard.openableURL("javascript:alert(1)") == nil)
        #expect(HomeAnnouncementCard.openableURL("mailto:a@b.com") == nil)
        #expect(HomeAnnouncementCard.openableURL(nil) == nil)
        #expect(HomeAnnouncementCard.openableURL("  ") == nil)
    }
}
