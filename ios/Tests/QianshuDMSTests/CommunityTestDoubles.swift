import Community
import Foundation

final class FakeCommunityService: CommunityServing, @unchecked Sendable {
    var listHandler: ((CommunityPostFilter, Int, Int) async throws -> CommunityPostPage)?
    var listResponse = CommunityPostPage(items: [], page: 1, pageSize: 20, total: 0)
    var listError: CommunityError?
    private(set) var listCalls: [(filter: CommunityPostFilter, page: Int, pageSize: Int)] = []

    var postResponse: CommunityPost?
    var postError: CommunityError?
    private(set) var getPostCalls: [String] = []

    var createResponse: CommunityPost?
    var createError: CommunityError?
    private(set) var createInput: (category: CommunityCategory, title: String, content: String, contentHTML: String?)?

    var updateResponse: CommunityPost?
    var updateError: CommunityError?
    private(set) var updateInput: (id: String, category: CommunityCategory, title: String, content: String, contentHTML: String?)?

    var deleteError: CommunityError?
    private(set) var deletedPostIDs: [String] = []

    var likeHandler: ((String, Bool) async throws -> CommunityLikeResult)?
    private(set) var likeCalls: [(id: String, liked: Bool)] = []

    var viewResponse = CommunityViewResult(counted: true, viewCount: 11)
    var viewError: CommunityError?
    private(set) var viewCalls: [String] = []

    var neighborsResponse = CommunityPostNeighbors(previous: nil, next: nil)
    var neighborsError: CommunityError?
    private(set) var neighborsCalls: [(id: String, category: CommunityCategory?)] = []

    var commentsHandler: ((String, Int, Int, CommunityCommentSort) async throws -> CommunityCommentPage)?
    var commentsResponse = CommunityCommentPage(items: [], page: 1, pageSize: 20, rootTotal: 0, total: 0)
    var commentsError: CommunityError?
    private(set) var commentsCalls: [(postID: String, page: Int, pageSize: Int, sort: CommunityCommentSort)] = []

    var createCommentError: CommunityError?
    private(set) var createCommentInput: (postID: String, content: String, parentCommentID: String?)?

    var pinError: CommunityError?
    private(set) var pinCalls: [(postID: String, commentID: String, pinned: Bool)] = []

    var deleteCommentError: CommunityError?
    private(set) var deletedCommentIDs: [String] = []

    var uploadResponse = CommunityPostImageUploadResult(mediaAssetId: "00000000-0000-4000-8000-000000000009", fileName: "image.png")
    var uploadError: CommunityError?
    private(set) var uploadInput: (data: Data, fileName: String, mimeType: String)?

    var imageData = Data([0x89, 0x50, 0x4E, 0x47])
    var imageError: CommunityError?
    private(set) var imageCalls: [String] = []

    func listPosts(filter: CommunityPostFilter, page: Int, pageSize: Int) async throws -> CommunityPostPage {
        listCalls.append((filter, page, pageSize))
        if let listHandler {
            return try await listHandler(filter, page, pageSize)
        }
        if let listError {
            throw listError
        }
        return listResponse
    }

    func getPost(id: String) async throws -> CommunityPost {
        getPostCalls.append(id)
        if let postError {
            throw postError
        }
        if let postResponse {
            return postResponse
        }
        throw CommunityError.network(.transport)
    }

    func createPost(
        category: CommunityCategory,
        title: String,
        content: String,
        contentHTML: String?
    ) async throws -> CommunityPost {
        createInput = (category, title, content, contentHTML)
        if let createError {
            throw createError
        }
        return createResponse ?? makeCommunityPost(category: category, title: title)
    }

    func updatePost(
        id: String,
        category: CommunityCategory,
        title: String,
        content: String,
        contentHTML: String?
    ) async throws -> CommunityPost {
        updateInput = (id, category, title, content, contentHTML)
        if let updateError {
            throw updateError
        }
        return updateResponse ?? makeCommunityPost(id: id, category: category, title: title)
    }

    func deletePost(id: String) async throws {
        if let deleteError {
            throw deleteError
        }
        deletedPostIDs.append(id)
    }

    func setLike(postID: String, liked: Bool) async throws -> CommunityLikeResult {
        likeCalls.append((postID, liked))
        if let likeHandler {
            return try await likeHandler(postID, liked)
        }
        return CommunityLikeResult(liked: liked, likeCount: liked ? 1 : 0)
    }

    func recordView(postID: String) async throws -> CommunityViewResult {
        viewCalls.append(postID)
        if let viewError {
            throw viewError
        }
        return viewResponse
    }

    func neighbors(
        postID: String,
        category: CommunityCategory?
    ) async throws -> CommunityPostNeighbors {
        neighborsCalls.append((postID, category))
        if let neighborsError {
            throw neighborsError
        }
        return neighborsResponse
    }

    func listComments(
        postID: String,
        page: Int,
        pageSize: Int,
        sort: CommunityCommentSort
    ) async throws -> CommunityCommentPage {
        commentsCalls.append((postID, page, pageSize, sort))
        if let commentsHandler {
            return try await commentsHandler(postID, page, pageSize, sort)
        }
        if let commentsError {
            throw commentsError
        }
        return commentsResponse
    }

    func createComment(
        postID: String,
        content: String,
        parentCommentID: String?
    ) async throws -> CommunityComment {
        createCommentInput = (postID, content, parentCommentID)
        if let createCommentError {
            throw createCommentError
        }
        return makeCommunityComment(id: "new-comment", content: content)
    }

    func setCommentPinned(postID: String, commentID: String, pinned: Bool) async throws {
        pinCalls.append((postID, commentID, pinned))
        if let pinError {
            throw pinError
        }
    }

    func deleteComment(id: String) async throws {
        if let deleteCommentError {
            throw deleteCommentError
        }
        deletedCommentIDs.append(id)
    }

    func uploadImage(
        data: Data,
        fileName: String,
        mimeType: String
    ) async throws -> CommunityPostImageUploadResult {
        uploadInput = (data, fileName, mimeType)
        if let uploadError {
            throw uploadError
        }
        return uploadResponse
    }

    func imageData(assetID: String) async throws -> Data {
        imageCalls.append(assetID)
        if let imageError {
            throw imageError
        }
        return imageData
    }
}

func makeCommunityPost(
    id: String = "00000000-0000-4000-8000-000000000101",
    authorName: String = "超级管理员",
    category: CommunityCategory = .experience,
    title: String = "示例标题",
    content: String = "示例正文",
    contentHTML: String? = "<p>示例正文</p>",
    isFeatured: Bool = false,
    publishedAt: Date = Date(timeIntervalSince1970: 1_767_225_600),
    editedAt: Date? = nil,
    viewCount: Int = 10,
    likeCount: Int = 2,
    commentCount: Int = 1,
    likedByMe: Bool = false,
    isOwn: Bool = true
) -> CommunityPost {
    CommunityPost(
        id: id,
        author: CommunityAuthor(id: "user-1", displayName: authorName, avatarUrl: nil),
        category: category,
        title: title,
        content: content,
        contentHtml: contentHTML,
        isFeatured: isFeatured,
        publishedAt: publishedAt,
        updatedAt: publishedAt,
        editedAt: editedAt,
        viewCount: viewCount,
        likeCount: likeCount,
        commentCount: commentCount,
        likedByMe: likedByMe,
        isOwn: isOwn
    )
}

func makeCommunityComment(
    id: String = "00000000-0000-4000-8000-000000000201",
    postID: String = "00000000-0000-4000-8000-000000000101",
    depth: Int = 0,
    parentID: String? = nil,
    content: String = "评论内容",
    isOwn: Bool = false,
    isPinned: Bool = false,
    replies: [CommunityComment] = []
) -> CommunityComment {
    CommunityComment(
        id: id,
        postId: postID,
        parentId: parentID,
        rootId: depth == 0 ? nil : "root",
        depth: depth,
        author: CommunityAuthor(id: "user-2", displayName: "评论者", avatarUrl: nil),
        replyTo: parentID == nil ? nil : CommunityAuthor(id: "user-1", displayName: "被回复人", avatarUrl: nil),
        content: content,
        createdAt: Date(timeIntervalSince1970: 1_767_225_600),
        isOwn: isOwn,
        isPinned: isPinned,
        replies: replies
    )
}
