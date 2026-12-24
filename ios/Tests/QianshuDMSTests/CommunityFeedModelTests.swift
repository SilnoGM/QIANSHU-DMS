import Community
import Foundation
import Networking
import Testing

@testable import QianshuDMS

@Suite("CommunityFeedModel")
@MainActor
struct CommunityFeedModelTests {
    @Test
    func initialLoadUsesSelectedFilterAndDeduplicatesPages() async {
        let service = FakeCommunityService()
        let first = makeCommunityPost(id: "p1", title: "第一篇")
        let second = makeCommunityPost(id: "p2", title: "第二篇")
        let third = makeCommunityPost(id: "p3", title: "第三篇")
        service.listHandler = { _, page, _ in
            if page == 1 {
                return CommunityPostPage(items: [first, second], page: 1, pageSize: 20, total: 3)
            }
            return CommunityPostPage(items: [second, third], page: 2, pageSize: 20, total: 3)
        }
        let model = CommunityFeedModel(service: service, onUnauthorized: {})

        await model.loadInitialIfNeeded()
        #expect(model.posts.map(\.id) == ["p1", "p2"])
        #expect(model.hasMore)
        #expect(model.filter == .all)
        #expect(service.listCalls.first?.filter == .all)
        #expect(service.listCalls.first?.page == 1)

        await model.loadMoreIfNeeded(after: first)
        #expect(service.listCalls.count == 1)

        await model.loadMoreIfNeeded(after: second)
        #expect(model.posts.map(\.id) == ["p1", "p2", "p3"])
        #expect(!model.hasMore)

        // 已加载后不再重复首屏请求。
        await model.loadInitialIfNeeded()
        #expect(service.listCalls.count == 2)
    }

    @Test
    func filterSelectionMapsFeaturedAndCategory() async throws {
        let service = FakeCommunityService()
        let model = CommunityFeedModel(service: service, onUnauthorized: {})
        await model.loadInitialIfNeeded()

        model.selectFilter(.featured)
        try await Task.sleep(for: .milliseconds(30))
        #expect(service.listCalls.last?.filter == .featured)

        model.selectFilter(.category(.tips))
        try await Task.sleep(for: .milliseconds(30))
        #expect(service.listCalls.last?.filter == .category(.tips))
    }

    @Test
    func likeOptimisticallyUpdatesAndRollsBackOnFailure() async {
        let service = FakeCommunityService()
        let post = makeCommunityPost(id: "p1", likeCount: 2, likedByMe: false)
        service.listResponse = CommunityPostPage(items: [post], page: 1, pageSize: 20, total: 1)
        service.likeHandler = { _, _ in
            throw CommunityError.network(.transport)
        }
        let model = CommunityFeedModel(service: service, onUnauthorized: {})
        await model.loadInitialIfNeeded()

        await model.toggleLike(post)
        #expect(model.posts.first?.likedByMe == false)
        #expect(model.posts.first?.likeCount == 2)
        #expect(model.actionErrorMessage == "网络异常，请检查后重试")

        service.likeHandler = { _, liked in
            CommunityLikeResult(liked: liked, likeCount: 5)
        }
        await model.toggleLike(model.posts[0])
        #expect(model.posts.first?.likedByMe == true)
        #expect(model.posts.first?.likeCount == 5)
    }

    @Test
    func unauthorizedLikeTriggersSessionExpiry() async {
        let service = FakeCommunityService()
        let post = makeCommunityPost(id: "p1")
        service.listResponse = CommunityPostPage(items: [post], page: 1, pageSize: 20, total: 1)
        service.likeHandler = { _, _ in
            throw CommunityError.network(.api(APIErrorResponse(
                statusCode: 401,
                code: "AUTHENTICATION_REQUIRED",
                message: "需要登录"
            )))
        }
        var expired = false
        let model = CommunityFeedModel(service: service) { expired = true }
        await model.loadInitialIfNeeded()

        await model.toggleLike(post)
        #expect(expired)
        #expect(model.posts.first?.likedByMe == false)
    }

    @Test
    func deleteAndUpdatedPostRemoveFromMatchingFilter() async {
        let service = FakeCommunityService()
        let post = makeCommunityPost(id: "p1", category: .tips)
        let second = makeCommunityPost(id: "p2", category: .tips)
        service.listResponse = CommunityPostPage(items: [post, second], page: 1, pageSize: 20, total: 2)
        let model = CommunityFeedModel(service: service, onUnauthorized: {})
        await model.loadInitialIfNeeded()

        await model.deletePost(post)
        #expect(model.posts.map(\.id) == ["p2"])
        #expect(service.deletedPostIDs == ["p1"])

        service.listResponse = CommunityPostPage(items: [second], page: 1, pageSize: 20, total: 1)
        model.selectFilter(.category(.tips))
        try? await Task.sleep(for: .milliseconds(30))
        let filtered = makeCommunityPost(id: "p2", category: .chatter)
        model.applyUpdatedPost(filtered)
        #expect(model.posts.isEmpty)

        let created = makeCommunityPost(id: "p3", category: .tips)
        model.applyUpdatedPost(created, isNew: true)
        #expect(model.posts.map(\.id) == ["p3"])
        #expect(model.total == 1)
    }
}
