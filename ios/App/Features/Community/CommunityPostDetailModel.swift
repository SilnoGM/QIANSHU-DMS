import Community
import Foundation
import Observation

/// 帖子详情页面模型：帖子、富文本解析结果、点赞、评论树、置顶与相邻帖子。
///
/// 评论写操作成功后重新加载第一页，保持服务端置顶与热度排序权威；
/// 加载失败区分首屏错误与操作错误；401 统一交给 AppSession 登出。
@MainActor
@Observable
final class CommunityPostDetailModel {
    let postID: String
    let categoryContext: CommunityCategory?
    let canManageCommunity: Bool
    let commentPageSize = 20

    private(set) var post: CommunityPost?
    private(set) var document: CommunityContentDocument?
    private(set) var neighbors = CommunityPostNeighbors(previous: nil, next: nil)
    private(set) var isLoading = false
    private(set) var isRefreshing = false
    private(set) var loadErrorMessage: String?
    private(set) var actionErrorMessage: String?
    private(set) var isLiking = false
    private(set) var isDeletingPost = false

    private(set) var comments: [CommunityComment] = []
    private(set) var commentSort: CommunityCommentSort = .time
    private(set) var rootTotal = 0
    private(set) var commentTotal = 0
    private(set) var isLoadingComments = false
    private(set) var isLoadingMoreComments = false
    private(set) var commentsErrorMessage: String?
    private(set) var commentsActionErrorMessage: String?
    private(set) var pinningCommentID: String?
    private(set) var deletingCommentID: String?
    private(set) var isSubmittingComment = false
    private(set) var hasLoaded = false

    private let service: (any CommunityServing)?
    private let onUnauthorized: @MainActor () -> Void
    private var commentPage = 0
    private var hasRecordedView = false
    private var loadGeneration = 0
    private var commentLoadGeneration = 0

    init(
        postID: String,
        categoryContext: CommunityCategory?,
        canManageCommunity: Bool,
        service: (any CommunityServing)?,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.postID = postID
        self.categoryContext = categoryContext
        self.canManageCommunity = canManageCommunity
        self.service = service
        self.onUnauthorized = onUnauthorized
    }

    /// 是否还有更多根评论。
    var hasMoreComments: Bool {
        comments.count < rootTotal
    }

    /// 是否可以置顶该评论：仅根评论，且为贴文作者或拥有社群管理权限。
    func canPin(_ comment: CommunityComment) -> Bool {
        comment.depth == 0 && ((post?.isOwn ?? false) || canManageCommunity)
    }

    /// 是否可以删除该评论：本人或社群管理员。
    func canDelete(_ comment: CommunityComment) -> Bool {
        comment.isOwn || canManageCommunity
    }

    /// 是否允许回复：服务端最大深度 5。
    func canReply(_ comment: CommunityComment) -> Bool {
        comment.depth < 5
    }

    /// 加载帖子、评论与相邻帖子；已有帖子时作为刷新，保留内容避免闪烁。
    func load() async {
        loadGeneration += 1
        let generation = loadGeneration
        guard let service else {
            loadErrorMessage = "登录服务尚未配置"
            return
        }
        if post == nil {
            isLoading = true
        }
        else {
            isRefreshing = true
        }
        loadErrorMessage = nil
        actionErrorMessage = nil
        defer {
            if generation == loadGeneration {
                isLoading = false
                isRefreshing = false
            }
        }
        do {
            let loaded = try await service.getPost(id: postID)
            guard generation == loadGeneration, !Task.isCancelled else {
                return
            }
            post = loaded
            document = CommunityContentCodec.parse(
                html: loaded.contentHtml,
                fallbackPlainText: loaded.content
            )
            hasLoaded = true
        }
        catch is CancellationError {
            return
        }
        catch let error as CommunityError {
            guard generation == loadGeneration else {
                return
            }
            if error.isUnauthorized {
                onUnauthorized()
                return
            }
            if post == nil {
                loadErrorMessage = error.isNotFound ? "贴文不存在或已被隐藏" : error.userMessage
            }
            else {
                actionErrorMessage = error.userMessage
            }
            return
        }
        catch {
            guard generation == loadGeneration else {
                return
            }
            if post == nil {
                loadErrorMessage = "贴文加载失败，请稍后重试"
            }
            else {
                actionErrorMessage = "贴文加载失败，请稍后重试"
            }
            return
        }

        if !hasRecordedView {
            hasRecordedView = true
            Task { [weak self] in
                await self?.recordView()
            }
        }
        await loadComments(reset: true)
        await loadNeighbors()
    }

    /// 详情页刷新（例如从编辑页返回或从相邻帖子进入）。
    func reloadAfterEdit() async {
        await load()
    }

    /// 点赞/取消点赞：乐观更新，失败回滚并提示。
    func toggleLike() async {
        guard
            let service,
            !isLiking,
            var current = post
        else {
            return
        }
        let original = current
        let targetLiked = !current.likedByMe
        isLiking = true
        actionErrorMessage = nil
        current.likedByMe = targetLiked
        current.likeCount = max(0, original.likeCount + (targetLiked ? 1 : -1))
        post = current
        defer { isLiking = false }

        do {
            let result = try await service.setLike(postID: postID, liked: targetLiked)
            if var latest = post {
                latest.likedByMe = result.liked
                latest.likeCount = result.likeCount
                post = latest
            }
        }
        catch is CancellationError {
            post = original
        }
        catch let error as CommunityError {
            post = original
            if error.isUnauthorized {
                onUnauthorized()
                return
            }
            actionErrorMessage = error.userMessage
        }
        catch {
            post = original
            actionErrorMessage = "点赞失败，请稍后重试"
        }
    }

    /// 删除本人帖子；成功返回 true，由页面回退到社群列表。
    func deletePost() async -> Bool {
        guard let service, !isDeletingPost else {
            return false
        }
        isDeletingPost = true
        actionErrorMessage = nil
        defer { isDeletingPost = false }
        do {
            try await service.deletePost(id: postID)
            return true
        }
        catch let error as CommunityError {
            if error.isNotFound {
                return true
            }
            if error.isUnauthorized {
                onUnauthorized()
                return false
            }
            actionErrorMessage = error.userMessage
            return false
        }
        catch is CancellationError {
            return false
        }
        catch {
            actionErrorMessage = "删除失败，请稍后重试"
            return false
        }
    }

    /// 切换评论排序：清空旧列表并重新拉取第一页。
    func setCommentSort(_ sort: CommunityCommentSort) async {
        guard sort != commentSort else {
            return
        }
        commentSort = sort
        comments = []
        commentPage = 0
        rootTotal = 0
        await loadComments(reset: true)
    }

    /// 加载下一页根评论。
    func loadMoreComments() async {
        guard hasMoreComments, !isLoadingMoreComments, !isLoadingComments else {
            return
        }
        await loadComments(reset: false)
    }

    /// 发布评论/回复；成功返回 nil，失败返回可展示文案。
    func submitComment(content: String, parentCommentID: String?) async -> String? {
        guard let service, !isSubmittingComment else {
            return nil
        }
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return "评论内容不能为空"
        }
        guard CommunityContentCodec.scalarCount(trimmed) <= 1000 else {
            return "评论不能超过 1000 个字符"
        }
        isSubmittingComment = true
        commentsActionErrorMessage = nil
        defer { isSubmittingComment = false }
        do {
            _ = try await service.createComment(
                postID: postID,
                content: trimmed,
                parentCommentID: parentCommentID
            )
            commentPage = 0
            await loadComments(reset: true)
            return nil
        }
        catch is CancellationError {
            return nil
        }
        catch let error as CommunityError {
            if error.isUnauthorized {
                onUnauthorized()
                return error.userMessage
            }
            return error.userMessage
        }
        catch {
            return "评论发布失败，请稍后重试"
        }
    }

    /// 删除评论；成功返回 true，页面据此关闭确认弹窗。
    func deleteComment(_ comment: CommunityComment) async -> Bool {
        guard let service, deletingCommentID == nil else {
            return false
        }
        deletingCommentID = comment.id
        commentsActionErrorMessage = nil
        defer { deletingCommentID = nil }
        do {
            try await service.deleteComment(id: comment.id)
            commentPage = 0
            await loadComments(reset: true)
            return true
        }
        catch let error as CommunityError {
            if error.isUnauthorized {
                onUnauthorized()
                return false
            }
            if error.isNotFound {
                commentPage = 0
                await loadComments(reset: true)
                return true
            }
            commentsActionErrorMessage = error.userMessage
            return false
        }
        catch is CancellationError {
            return false
        }
        catch {
            commentsActionErrorMessage = "评论删除失败，请稍后重试"
            return false
        }
    }

    /// 置顶/取消置顶根评论；成功后重新加载第一页保持排序权威。
    func togglePinComment(_ comment: CommunityComment) async {
        guard let service, canPin(comment), pinningCommentID == nil else {
            return
        }
        pinningCommentID = comment.id
        commentsActionErrorMessage = nil
        defer { pinningCommentID = nil }
        do {
            try await service.setCommentPinned(
                postID: postID,
                commentID: comment.id,
                pinned: !comment.isPinned
            )
            commentPage = 0
            await loadComments(reset: true)
        }
        catch let error as CommunityError {
            if error.isUnauthorized {
                onUnauthorized()
                return
            }
            commentsActionErrorMessage = error.userMessage
        }
        catch is CancellationError {
            return
        }
        catch {
            commentsActionErrorMessage = "置顶操作失败，请稍后重试"
        }
    }

    /// 重新加载第一页评论（错误重试）。
    func reloadComments() async {
        commentPage = 0
        await loadComments(reset: true)
    }

    /// 关闭帖子操作错误横幅。
    func dismissActionError() {
        actionErrorMessage = nil
    }

    /// 关闭评论操作错误横幅。
    func dismissCommentsActionError() {
        commentsActionErrorMessage = nil
    }

    private func loadComments(reset: Bool) async {
        guard let service else {
            return
        }
        let targetSort = commentSort
        let nextPage = reset ? 1 : commentPage + 1
        if reset {
            commentLoadGeneration += 1
            isLoadingComments = true
            isLoadingMoreComments = false
            commentsErrorMessage = nil
        }
        else {
            guard !isLoadingMoreComments, hasMoreComments else {
                return
            }
            isLoadingMoreComments = true
        }
        let generation = commentLoadGeneration
        defer {
            if generation == commentLoadGeneration {
                if reset {
                    isLoadingComments = false
                }
                else {
                    isLoadingMoreComments = false
                }
            }
        }
        do {
            let page = try await service.listComments(
                postID: postID,
                page: nextPage,
                pageSize: commentPageSize,
                sort: targetSort
            )
            guard generation == commentLoadGeneration, targetSort == commentSort, !Task.isCancelled else {
                return
            }
            if reset {
                comments = page.items
            }
            else {
                comments = deduplicatedRoots(comments + page.items)
            }
            commentPage = page.page
            rootTotal = page.rootTotal
            commentTotal = page.total
            if post != nil {
                post?.commentCount = page.total
            }
        }
        catch is CancellationError {
            return
        }
        catch let error as CommunityError {
            guard generation == commentLoadGeneration else {
                return
            }
            if error.isUnauthorized {
                onUnauthorized()
                return
            }
            if reset {
                commentsErrorMessage = error.userMessage
            }
            else {
                commentsActionErrorMessage = error.userMessage
            }
        }
        catch {
            guard generation == commentLoadGeneration else {
                return
            }
            if reset {
                commentsErrorMessage = "评论加载失败，请稍后重试"
            }
            else {
                commentsActionErrorMessage = "加载更多评论失败，请稍后重试"
            }
        }
    }

    private func loadNeighbors() async {
        guard let service else {
            return
        }
        do {
            neighbors = try await service.neighbors(
                postID: postID,
                category: categoryContext
            )
        }
        catch is CancellationError {
            return
        }
        catch let error as CommunityError {
            if error.isUnauthorized {
                onUnauthorized()
                return
            }
            neighbors = CommunityPostNeighbors(previous: nil, next: nil)
        }
        catch {
            neighbors = CommunityPostNeighbors(previous: nil, next: nil)
        }
    }

    private func recordView() async {
        guard let service else {
            return
        }
        do {
            let result = try await service.recordView(postID: postID)
            if post != nil {
                post?.viewCount = result.viewCount
            }
        }
        catch let error as CommunityError {
            if error.isUnauthorized {
                onUnauthorized()
            }
        }
        catch {
            // 阅读数上报失败不阻塞详情阅读。
        }
    }

    private func deduplicatedRoots(_ items: [CommunityComment]) -> [CommunityComment] {
        var seen = Set<String>()
        return items.filter { seen.insert($0.id).inserted }
    }
}
