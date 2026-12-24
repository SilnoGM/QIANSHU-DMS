import Community
import Foundation
import Networking
import Testing

@testable import QianshuDMS

@Suite("CommunityPostDetailModel")
@MainActor
struct CommunityPostDetailModelTests {
    @Test
    func loadFetchesPostCommentsNeighborsAndRecordsView() async {
        let service = FakeCommunityService()
        let post = makeCommunityPost(id: "post-1", viewCount: 3, commentCount: 0)
        service.postResponse = post
        service.commentsResponse = CommunityCommentPage(
            items: [makeCommunityComment(id: "c1", isPinned: true)],
            page: 1,
            pageSize: 20,
            rootTotal: 1,
            total: 2
        )
        service.neighborsResponse = CommunityPostNeighbors(
            previous: makeCommunityPost(id: "post-0"),
            next: nil
        )
        let model = CommunityPostDetailModel(
            postID: "post-1",
            categoryContext: .tips,
            canManageCommunity: false,
            service: service,
            onUnauthorized: {}
        )

        await model.load()
        await Task.yield()
        await Task.yield()

        #expect(model.post?.id == "post-1")
        #expect(model.document?.blocks.isEmpty == false)
        #expect(model.comments.count == 1)
        #expect(model.commentTotal == 2)
        #expect(model.post?.commentCount == 2)
        #expect(model.neighbors.previous?.id == "post-0")
        #expect(service.neighborsCalls.first?.category == .tips)
        #expect(service.viewCalls == ["post-1"])
    }

    @Test
    func permissionRulesMatchServer() async {
        let service = FakeCommunityService()
        service.postResponse = makeCommunityPost(id: "post-1", isOwn: false)
        let model = CommunityPostDetailModel(
            postID: "post-1",
            categoryContext: nil,
            canManageCommunity: false,
            service: service,
            onUnauthorized: {}
        )
        await model.load()
        let root = makeCommunityComment(depth: 0, isOwn: false)
        let reply = makeCommunityComment(depth: 1, isOwn: true)

        #expect(!model.canPin(root))
        #expect(!model.canDelete(root))
        #expect(model.canDelete(reply))
        #expect(model.canReply(makeCommunityComment(depth: 4)))
        #expect(!model.canReply(makeCommunityComment(depth: 5)))

        let manager = CommunityPostDetailModel(
            postID: "post-1",
            categoryContext: nil,
            canManageCommunity: true,
            service: service,
            onUnauthorized: {}
        )
        await manager.load()
        #expect(manager.canPin(root))
        #expect(manager.canDelete(root))
    }

    @Test
    func commentSortAndLoadMoreUseServerPages() async {
        let service = FakeCommunityService()
        service.postResponse = makeCommunityPost(id: "post-1")
        let root1 = makeCommunityComment(id: "c1")
        let root2 = makeCommunityComment(id: "c2")
        service.commentsHandler = { _, page, _, sort in
            if sort == .hot {
                return CommunityCommentPage(items: [root2, root1], page: 1, pageSize: 20, rootTotal: 2, total: 2)
            }
            if page == 1 {
                return CommunityCommentPage(items: [root1], page: 1, pageSize: 20, rootTotal: 2, total: 2)
            }
            return CommunityCommentPage(items: [root2], page: 2, pageSize: 20, rootTotal: 2, total: 2)
        }
        let model = CommunityPostDetailModel(
            postID: "post-1",
            categoryContext: nil,
            canManageCommunity: false,
            service: service,
            onUnauthorized: {}
        )
        await model.load()
        #expect(model.comments.map(\.id) == ["c1"])
        #expect(model.hasMoreComments)

        await model.loadMoreComments()
        #expect(model.comments.map(\.id) == ["c1", "c2"])
        #expect(!model.hasMoreComments)

        await model.setCommentSort(.hot)
        #expect(model.commentSort == .hot)
        #expect(model.comments.map(\.id) == ["c2", "c1"])
        #expect(service.commentsCalls.last?.sort == .hot)
    }

    @Test
    func submitCommentReloadsAndErrorsKeepState() async {
        let service = FakeCommunityService()
        service.postResponse = makeCommunityPost(id: "post-1")
        service.commentsResponse = CommunityCommentPage(items: [], page: 1, pageSize: 20, rootTotal: 0, total: 0)
        service.createCommentError = CommunityError.network(.api(APIErrorResponse(
            statusCode: 422,
            code: "COMMUNITY_POST_INVALID",
            message: "评论内容无效"
        )))
        let model = CommunityPostDetailModel(
            postID: "post-1",
            categoryContext: nil,
            canManageCommunity: false,
            service: service,
            onUnauthorized: {}
        )
        await model.load()

        let failure = await model.submitComment(content: "hello", parentCommentID: "c1")
        #expect(failure == "评论内容无效")
        #expect(service.createCommentInput?.parentCommentID == "c1")

        service.createCommentError = nil
        let success = await model.submitComment(content: "hello", parentCommentID: "c1")
        #expect(success == nil)
        #expect(service.createCommentInput?.content == "hello")

        #expect(await model.submitComment(content: "   ", parentCommentID: nil) == "评论内容不能为空")
    }

    @Test
    func deletePostHandlesNotFoundAsDeletedAndUnauthorized() async {
        let service = FakeCommunityService()
        service.postResponse = makeCommunityPost(id: "post-1")
        service.deleteError = CommunityError.network(.api(APIErrorResponse(
            statusCode: 404,
            code: "COMMUNITY_POST_NOT_FOUND",
            message: "帖子不存在"
        )))
        let model = CommunityPostDetailModel(
            postID: "post-1",
            categoryContext: nil,
            canManageCommunity: false,
            service: service,
            onUnauthorized: {}
        )
        #expect(await model.deletePost() == true)

        var expired = false
        let unauthorizedModel = CommunityPostDetailModel(
            postID: "post-1",
            categoryContext: nil,
            canManageCommunity: false,
            service: service,
            onUnauthorized: { expired = true }
        )
        service.deleteError = CommunityError.network(.api(APIErrorResponse(
            statusCode: 401,
            code: "AUTHENTICATION_REQUIRED",
            message: "需要登录"
        )))
        #expect(await unauthorizedModel.deletePost() == false)
        #expect(expired)
    }
}
