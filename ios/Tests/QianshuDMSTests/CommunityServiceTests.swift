import Auth
import Community
import Foundation
import Networking
import Testing

@Suite("CommunityService")
struct CommunityServiceTests {
    /// 筛选条件映射到服务端参数，DTO 字段正确映射，且携带本地 token。
    @Test
    func listPostsMapsFilterAndDTO() async throws {
        let api = FakeCommunityAPI()
        let dto = makePostDTO()
        api.listResponse = CommunityPostPageResponse(items: [dto], page: 2, pageSize: 20, total: 41)
        let service = CommunityService(api: api, tokenStore: CommunityTestTokenStore(token: "mobile-token"))

        let page = try await service.listPosts(filter: .category(.tips), page: 2, pageSize: 20)

        #expect(api.listInput?.token == "mobile-token")
        #expect(api.listInput?.category == .tips)
        #expect(api.listInput?.featured == nil)
        #expect(api.listInput?.page == 2)
        #expect(api.listInput?.pageSize == 20)
        #expect(page.total == 41)
        #expect(page.items.first?.title == "示例标题")
        #expect(page.items.first?.author.displayName == "超级管理员")
        #expect(page.items.first?.category == .tips)
        #expect(page.items.first?.isOwn == true)

        _ = try await service.listPosts(filter: .featured, page: 1, pageSize: 10)
        #expect(api.listInput?.category == nil)
        #expect(api.listInput?.featured == true)

        _ = try await service.listPosts(filter: .all, page: 1, pageSize: 10)
        #expect(api.listInput?.category == nil)
        #expect(api.listInput?.featured == nil)
    }

    /// 未登录或缺少 token 时立即抛出 missingToken，不发起请求。
    @Test
    func missingTokenFailsWithoutCallingAPI() async {
        let api = FakeCommunityAPI()
        let service = CommunityService(api: api, tokenStore: CommunityTestTokenStore())
        do {
            _ = try await service.listPosts(filter: .all, page: 1, pageSize: 20)
            Issue.record("Expected missing token")
        }
        catch let error as CommunityError {
            #expect(error == .missingToken)
            #expect(error.isUnauthorized)
            #expect(error.userMessage == "登录已失效，请重新登录")
        }
        catch {
            Issue.record("Unexpected error: \(error)")
        }
        #expect(api.listCallCount == 0)
    }

    /// 评论树映射嵌套回复与被回复人；相邻帖子和创建/更新参数正确透传。
    @Test
    func mapsCommentsNeighborsAndWritePayloads() async throws {
        let api = FakeCommunityAPI()
        let service = CommunityService(api: api, tokenStore: CommunityTestTokenStore(token: "token"))
        let reply = makeCommentDTO(id: "c2", depth: 1, parentID: "c1", replyToName: "张三")
        api.commentsResponse = CommunityCommentPageResponse(
            items: [makeCommentDTO(id: "c1", depth: 0, parentID: nil, replyToName: nil, replies: [reply])],
            page: 1,
            pageSize: 20,
            rootTotal: 1,
            total: 2
        )

        let page = try await service.listComments(postID: "post-1", page: 1, pageSize: 20, sort: .hot)
        #expect(api.commentsInput?.sort == .hot)
        #expect(page.items.first?.replies.first?.replyTo?.displayName == "张三")
        #expect(page.rootTotal == 1)
        #expect(page.total == 2)

        api.neighborsResponse = CommunityPostNeighborsResponse(
            previous: .init(value1: makePostDTO(id: "post-0")),
            next: nil
        )
        let neighbors = try await service.neighbors(postID: "post-1", category: .experience)
        #expect(api.neighborsInput?.category == .experience)
        #expect(neighbors.previous?.id == "post-0")
        #expect(neighbors.next == nil)

        api.createResponse = makePostDTO()
        _ = try await service.createPost(category: .experience, title: "标题", content: "正文", contentHTML: "  <p>正文</p>  ")
        #expect(api.createInput?.category == .experience)
        #expect(api.createInput?.contentHTML == "  <p>正文</p>  ")

        _ = try await service.createPost(category: .chatter, title: "标题", content: "正文", contentHTML: "   ")
        #expect(api.createInput?.contentHTML == nil)

        api.updateResponse = makePostDTO()
        _ = try await service.updatePost(id: "post-1", category: .industryNews, title: "新标题", content: "新正文", contentHTML: "<p>新正文</p>")
        #expect(api.updateInput?.id == "post-1")
        #expect(api.updateInput?.category == .industryNews)
        #expect(api.updateInput?.contentHTML == "<p>新正文</p>")
    }

    /// 网络错误归一化为 CommunityError，并保留业务码/401/409/404 判定。
    @Test
    func mapsNetworkErrors() async throws {
        let api = FakeCommunityAPI()
        let service = CommunityService(api: api, tokenStore: CommunityTestTokenStore(token: "token"))
        api.getError = NetworkError.api(APIErrorResponse(
            statusCode: 401,
            code: "AUTHENTICATION_REQUIRED",
            message: "需要登录"
        ))

        do {
            _ = try await service.getPost(id: "post-1")
            Issue.record("Expected error")
        }
        catch let error as CommunityError {
            #expect(error.isUnauthorized)
            #expect(error.userMessage == "登录已失效，请重新登录")
            #expect(error.apiError?.code == "AUTHENTICATION_REQUIRED")
        }

        api.getError = NetworkError.api(APIErrorResponse(
            statusCode: 409,
            code: "COMMUNITY_POST_STATE_CHANGED",
            message: "贴文状态已变化"
        ))
        do {
            _ = try await service.getPost(id: "post-1")
            Issue.record("Expected error")
        }
        catch let error as CommunityError {
            #expect(error.isConflict)
            #expect(error.userMessage == "贴文状态已变化")
        }
    }

    /// 图片上传与读取透传 token、文件名、MIME 与资产 ID。
    @Test
    func forwardsImageUploadAndRead() async throws {
        let api = FakeCommunityAPI()
        let service = CommunityService(api: api, tokenStore: CommunityTestTokenStore(token: "token"))
        api.uploadResponse = CommunityPostImageUploadResponse(mediaAssetId: "asset-1", fileName: "图.png")
        api.imageData = Data([0x89, 0x50, 0x4E, 0x47])

        let upload = try await service.uploadImage(data: Data([1, 2]), fileName: "图.png", mimeType: "image/png")
        #expect(upload.mediaAssetId == "asset-1")
        #expect(api.uploadInput?.mimeType == "image/png")
        #expect(api.uploadInput?.fileName == "图.png")
        #expect(api.uploadInput?.data == Data([1, 2]))

        let data = try await service.imageData(assetID: "asset-1")
        #expect(data == Data([0x89, 0x50, 0x4E, 0x47]))
        #expect(api.imageInput?.token == "token")
        #expect(api.imageInput?.assetID == "asset-1")
    }
}

private final class CommunityTestTokenStore: TokenStoring, @unchecked Sendable {
    private var token: String?

    init(token: String? = nil) {
        self.token = token
    }

    func read() throws -> String? { token }
    func save(_ token: String) throws { self.token = token }
    func delete() throws { token = nil }
}

private final class FakeCommunityAPI: CommunityAPI, @unchecked Sendable {
    var listResponse = CommunityPostPageResponse(items: [], page: 1, pageSize: 20, total: 0)
    var createResponse: CommunityPostResponse?
    var getResponse: CommunityPostResponse?
    var getError: NetworkError?
    var updateResponse: CommunityPostResponse?
    var neighborsResponse = CommunityPostNeighborsResponse(previous: nil, next: nil)
    var commentsResponse = CommunityCommentPageResponse(items: [], page: 1, pageSize: 20, rootTotal: 0, total: 0)
    var commentResponse: CommunityCommentResponse?
    var uploadResponse: CommunityPostImageUploadResponse?
    var imageData: Data?
    var listCallCount = 0
    private(set) var listInput: (token: String, category: CommunityCategoryValue?, featured: Bool?, page: Int, pageSize: Int)?
    private(set) var createInput: (category: CommunityCategoryValue, title: String, content: String, contentHTML: String?)?
    private(set) var updateInput: (id: String, category: CommunityCategoryValue, title: String, content: String, contentHTML: String?)?
    private(set) var commentsInput: (postID: String, page: Int, pageSize: Int, sort: CommunityCommentSortValue)?
    private(set) var neighborsInput: (id: String, category: CommunityCategoryValue?)?
    private(set) var uploadInput: (token: String, data: Data, fileName: String, mimeType: String)?
    private(set) var imageInput: (token: String, assetID: String)?

    func listCommunityPosts(token: String, category: CommunityCategoryValue?, featured: Bool?, page: Int, pageSize: Int) async throws -> CommunityPostPageResponse {
        listCallCount += 1
        listInput = (token, category, featured, page, pageSize)
        return listResponse
    }

    func createCommunityPost(token: String, category: CommunityCategoryValue, title: String, content: String, contentHTML: String?) async throws -> CommunityPostResponse {
        createInput = (category, title, content, contentHTML)
        return createResponse ?? makePostDTO()
    }

    func getCommunityPost(token: String, id: String) async throws -> CommunityPostResponse {
        if let getError {
            throw getError
        }
        return getResponse ?? makePostDTO(id: id)
    }

    func updateCommunityPost(token: String, id: String, category: CommunityCategoryValue, title: String, content: String, contentHTML: String?) async throws -> CommunityPostResponse {
        updateInput = (id, category, title, content, contentHTML)
        return updateResponse ?? makePostDTO(id: id)
    }

    func deleteCommunityPost(token: String, id: String) async throws {}

    func setCommunityPostLike(token: String, id: String, liked: Bool) async throws -> CommunityLikeResultResponse {
        CommunityLikeResultResponse(liked: liked, likeCount: 1)
    }

    func recordCommunityPostView(token: String, id: String) async throws -> CommunityViewResultResponse {
        CommunityViewResultResponse(counted: true, viewCount: 1)
    }

    func communityPostNeighbors(token: String, id: String, category: CommunityCategoryValue?) async throws -> CommunityPostNeighborsResponse {
        neighborsInput = (id, category)
        return neighborsResponse
    }

    func listCommunityComments(token: String, postID: String, page: Int, pageSize: Int, sort: CommunityCommentSortValue) async throws -> CommunityCommentPageResponse {
        commentsInput = (postID, page, pageSize, sort)
        return commentsResponse
    }

    func createCommunityComment(token: String, postID: String, content: String, parentCommentID: String?) async throws -> CommunityCommentResponse {
        commentResponse ?? makeCommentDTO(id: "c-new", depth: 0, parentID: parentCommentID, replyToName: nil)
    }

    func setCommunityCommentPinned(token: String, postID: String, commentID: String, pinned: Bool) async throws {}

    func deleteCommunityComment(token: String, commentID: String) async throws {}

    func uploadCommunityImage(token: String, data: Data, fileName: String, mimeType: String) async throws -> CommunityPostImageUploadResponse {
        uploadInput = (token, data, fileName, mimeType)
        return uploadResponse ?? CommunityPostImageUploadResponse(mediaAssetId: "asset-1", fileName: fileName)
    }

    func communityImageData(token: String, assetID: String) async throws -> Data {
        imageInput = (token, assetID)
        return imageData ?? Data()
    }
}

private func makePostDTO(id: String = "post-1") -> CommunityPostResponse {
    CommunityPostResponse(
        id: id,
        author: CommunityPostAuthorResponse(id: "user-1", displayName: "超级管理员", avatarUrl: "/api/profile/avatars/00000000-0000-4000-8000-000000000001/content"),
        category: .tips,
        title: "示例标题",
        content: "示例正文",
        contentHtml: "<p>示例正文</p>",
        isFeatured: true,
        publishedAt: Date(timeIntervalSince1970: 1_767_225_600),
        updatedAt: Date(timeIntervalSince1970: 1_767_225_600),
        editedAt: nil,
        viewCount: 3,
        likeCount: 2,
        commentCount: 1,
        likedByMe: false,
        isOwn: true
    )
}

private func makeCommentDTO(
    id: String,
    depth: Int,
    parentID: String?,
    replyToName: String?,
    replies: [CommunityCommentResponse] = []
) -> CommunityCommentResponse {
    CommunityCommentResponse(
        id: id,
        postId: "post-1",
        parentId: parentID,
        rootId: depth == 0 ? nil : "c1",
        depth: depth,
        author: CommunityPostAuthorResponse(id: "user-1", displayName: "评论者", avatarUrl: nil),
        replyTo: replyToName.map {
            CommunityCommentResponse.ReplyToPayload(value1: CommunityPostAuthorResponse(id: "user-2", displayName: $0, avatarUrl: nil))
        },
        content: "评论内容",
        createdAt: Date(timeIntervalSince1970: 1_767_225_600),
        isOwn: false,
        isPinned: depth == 0,
        replies: replies
    )
}
