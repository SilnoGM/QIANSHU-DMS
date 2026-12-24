import Auth
import Foundation
import Networking

/// 社群业务服务协议：视图模型只依赖此协议，便于注入测试替身。
public protocol CommunityServing: Sendable {
    func listPosts(
        filter: CommunityPostFilter,
        page: Int,
        pageSize: Int
    ) async throws -> CommunityPostPage

    func getPost(id: String) async throws -> CommunityPost

    func createPost(
        category: CommunityCategory,
        title: String,
        content: String,
        contentHTML: String?
    ) async throws -> CommunityPost

    func updatePost(
        id: String,
        category: CommunityCategory,
        title: String,
        content: String,
        contentHTML: String?
    ) async throws -> CommunityPost

    func deletePost(id: String) async throws

    func setLike(postID: String, liked: Bool) async throws -> CommunityLikeResult

    func recordView(postID: String) async throws -> CommunityViewResult

    func neighbors(
        postID: String,
        category: CommunityCategory?
    ) async throws -> CommunityPostNeighbors

    func listComments(
        postID: String,
        page: Int,
        pageSize: Int,
        sort: CommunityCommentSort
    ) async throws -> CommunityCommentPage

    func createComment(
        postID: String,
        content: String,
        parentCommentID: String?
    ) async throws -> CommunityComment

    func setCommentPinned(
        postID: String,
        commentID: String,
        pinned: Bool
    ) async throws

    func deleteComment(id: String) async throws

    func uploadImage(
        data: Data,
        fileName: String,
        mimeType: String
    ) async throws -> CommunityPostImageUploadResult

    func imageData(assetID: String) async throws -> Data
}

/// 社群服务实现：负责 token 读取、DTO 映射与错误归一化，不持有页面状态。
public struct CommunityService: CommunityServing, Sendable {
    private let api: any CommunityAPI
    private let tokenStore: any TokenStoring

    public init(api: any CommunityAPI, tokenStore: any TokenStoring) {
        self.api = api
        self.tokenStore = tokenStore
    }

    public func listPosts(
        filter: CommunityPostFilter,
        page: Int,
        pageSize: Int
    ) async throws -> CommunityPostPage {
        let category: CommunityCategoryValue?
        let featured: Bool?
        switch filter {
        case .all:
            category = nil
            featured = nil
        case .featured:
            category = nil
            featured = true
        case .category(let value):
            category = value.apiValue
            featured = nil
        }
        return try await perform { token in
            let response = try await api.listCommunityPosts(
                token: token,
                category: category,
                featured: featured,
                page: page,
                pageSize: pageSize
            )
            return CommunityPostPage(
                items: response.items.map(Self.mapPost),
                page: response.page,
                pageSize: response.pageSize,
                total: response.total
            )
        }
    }

    public func getPost(id: String) async throws -> CommunityPost {
        try await perform { token in
            Self.mapPost(try await api.getCommunityPost(token: token, id: id))
        }
    }

    public func createPost(
        category: CommunityCategory,
        title: String,
        content: String,
        contentHTML: String?
    ) async throws -> CommunityPost {
        try await perform { token in
            let response = try await api.createCommunityPost(
                token: token,
                category: category.apiValue,
                title: title,
                content: content,
                contentHTML: Self.normalizedHTML(contentHTML)
            )
            return Self.mapPost(response)
        }
    }

    public func updatePost(
        id: String,
        category: CommunityCategory,
        title: String,
        content: String,
        contentHTML: String?
    ) async throws -> CommunityPost {
        try await perform { token in
            let response = try await api.updateCommunityPost(
                token: token,
                id: id,
                category: category.apiValue,
                title: title,
                content: content,
                contentHTML: Self.normalizedHTML(contentHTML)
            )
            return Self.mapPost(response)
        }
    }

    public func deletePost(id: String) async throws {
        try await perform { token in
            try await api.deleteCommunityPost(token: token, id: id)
        }
    }

    public func setLike(postID: String, liked: Bool) async throws -> CommunityLikeResult {
        try await perform { token in
            let response = try await api.setCommunityPostLike(token: token, id: postID, liked: liked)
            return CommunityLikeResult(liked: response.liked, likeCount: response.likeCount)
        }
    }

    public func recordView(postID: String) async throws -> CommunityViewResult {
        try await perform { token in
            let response = try await api.recordCommunityPostView(token: token, id: postID)
            return CommunityViewResult(counted: response.counted, viewCount: response.viewCount)
        }
    }

    public func neighbors(
        postID: String,
        category: CommunityCategory?
    ) async throws -> CommunityPostNeighbors {
        try await perform { token in
            let response = try await api.communityPostNeighbors(
                token: token,
                id: postID,
                category: category?.apiValue
            )
            return CommunityPostNeighbors(
                previous: response.previous.map { Self.mapPost($0.value1) },
                next: response.next.map { Self.mapPost($0.value1) }
            )
        }
    }

    public func listComments(
        postID: String,
        page: Int,
        pageSize: Int,
        sort: CommunityCommentSort
    ) async throws -> CommunityCommentPage {
        try await perform { token in
            let response = try await api.listCommunityComments(
                token: token,
                postID: postID,
                page: page,
                pageSize: pageSize,
                sort: sort.apiValue
            )
            return CommunityCommentPage(
                items: response.items.map(Self.mapComment),
                page: response.page,
                pageSize: response.pageSize,
                rootTotal: response.rootTotal,
                total: response.total
            )
        }
    }

    public func createComment(
        postID: String,
        content: String,
        parentCommentID: String?
    ) async throws -> CommunityComment {
        try await perform { token in
            let response = try await api.createCommunityComment(
                token: token,
                postID: postID,
                content: content,
                parentCommentID: parentCommentID
            )
            return Self.mapComment(response)
        }
    }

    public func setCommentPinned(
        postID: String,
        commentID: String,
        pinned: Bool
    ) async throws {
        try await perform { token in
            try await api.setCommunityCommentPinned(
                token: token,
                postID: postID,
                commentID: commentID,
                pinned: pinned
            )
        }
    }

    public func deleteComment(id: String) async throws {
        try await perform { token in
            try await api.deleteCommunityComment(token: token, commentID: id)
        }
    }

    public func uploadImage(
        data: Data,
        fileName: String,
        mimeType: String
    ) async throws -> CommunityPostImageUploadResult {
        try await perform { token in
            let response = try await api.uploadCommunityImage(
                token: token,
                data: data,
                fileName: fileName,
                mimeType: mimeType
            )
            return CommunityPostImageUploadResult(
                mediaAssetId: response.mediaAssetId,
                fileName: response.fileName
            )
        }
    }

    public func imageData(assetID: String) async throws -> Data {
        try await perform { token in
            try await api.communityImageData(token: token, assetID: assetID)
        }
    }

    private static func normalizedHTML(_ value: String?) -> String? {
        guard let value else {
            return nil
        }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : value
    }

    /// 统一读取本地 token 并转换错误；取消错误原样抛出，避免筛选切换时被误判为失败。
    private func perform<T>(_ operation: (String) async throws -> T) async throws -> T {
        do {
            guard let token = try tokenStore.read() else {
                throw CommunityError.missingToken
            }
            return try await operation(token)
        }
        catch is CancellationError {
            throw CancellationError()
        }
        catch let error as CommunityError {
            throw error
        }
        catch let error as NetworkError {
            throw CommunityError.network(error)
        }
        catch {
            throw CommunityError.storage
        }
    }

    private static func mapAuthor(_ author: CommunityPostAuthorResponse) -> CommunityAuthor {
        CommunityAuthor(
            id: author.id,
            displayName: normalizedText(author.displayName) ?? "",
            avatarUrl: normalizedText(author.avatarUrl)
        )
    }

    private static func mapPost(_ dto: CommunityPostResponse) -> CommunityPost {
        CommunityPost(
            id: dto.id,
            author: mapAuthor(dto.author),
            category: mapCategory(dto.category),
            title: dto.title,
            content: dto.content,
            contentHtml: normalizedText(dto.contentHtml),
            isFeatured: dto.isFeatured,
            publishedAt: dto.publishedAt,
            updatedAt: dto.updatedAt,
            editedAt: dto.editedAt,
            viewCount: dto.viewCount,
            likeCount: dto.likeCount,
            commentCount: dto.commentCount,
            likedByMe: dto.likedByMe,
            isOwn: dto.isOwn
        )
    }

    private static func mapCategory(_ payload: CommunityPostResponse.CategoryPayload) -> CommunityCategory {
        switch payload {
        case .industryNews: .industryNews
        case .experience: .experience
        case .tips: .tips
        case .chatter: .chatter
        }
    }

    private static func mapComment(_ dto: CommunityCommentResponse) -> CommunityComment {
        CommunityComment(
            id: dto.id,
            postId: dto.postId,
            parentId: dto.parentId,
            rootId: dto.rootId,
            depth: dto.depth,
            author: mapAuthor(dto.author),
            replyTo: dto.replyTo.map { mapAuthor($0.value1) },
            content: dto.content,
            createdAt: dto.createdAt,
            isOwn: dto.isOwn,
            isPinned: dto.isPinned,
            replies: dto.replies.map(mapComment)
        )
    }

    private static func normalizedText(_ value: String?) -> String? {
        guard let value else {
            return nil
        }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
