import Community
import Foundation
import Observation

/// 社群信息流页面模型：管理筛选、分页、刷新、点赞、删除与错误状态。
///
/// 只通过 `CommunityServing` 调用接口；筛选切换会取消旧请求并丢弃过期响应，
/// 写操作采用乐观更新并在失败时回滚；401 通过 `onUnauthorized` 交给 AppSession 统一登出。
@MainActor
@Observable
final class CommunityFeedModel {
    let pageSize = 20

    private(set) var filter: CommunityPostFilter = .all
    private(set) var posts: [CommunityPost] = []
    private(set) var total = 0
    private(set) var isInitialLoading = false
    private(set) var isRefreshing = false
    private(set) var isLoadingMore = false
    private(set) var errorMessage: String?
    private(set) var loadMoreErrorMessage: String?
    private(set) var actionErrorMessage: String?
    private(set) var likingIDs: Set<String> = []
    private(set) var deletingIDs: Set<String> = []

    private let service: (any CommunityServing)?
    private let onUnauthorized: @MainActor () -> Void
    private var currentPage = 1
    private var loadTask: Task<Void, Never>?
    private var requestGeneration = 0
    private var hasLoaded = false

    init(
        service: (any CommunityServing)?,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.service = service
        self.onUnauthorized = onUnauthorized
    }

    /// 是否还有下一页。
    var hasMore: Bool {
        posts.count < total
    }

    /// 首次进入时加载；加载成功后不再重复加载。
    func loadInitialIfNeeded() async {
        guard !hasLoaded else {
            return
        }
        await refresh()
    }

    /// 下拉刷新：保留当前列表避免闪烁，失败时在列表顶部展示错误。
    func refresh() async {
        loadTask?.cancel()
        requestGeneration += 1
        let generation = requestGeneration
        let targetFilter = filter
        guard let service else {
            errorMessage = "登录服务尚未配置"
            hasLoaded = true
            return
        }
        if posts.isEmpty {
            isInitialLoading = true
        }
        else {
            isRefreshing = true
        }
        errorMessage = nil
        loadMoreErrorMessage = nil
        defer {
            if generation == requestGeneration {
                isInitialLoading = false
                isRefreshing = false
            }
        }
        do {
            let page = try await service.listPosts(filter: targetFilter, page: 1, pageSize: pageSize)
            guard generation == requestGeneration, targetFilter == filter, !Task.isCancelled else {
                return
            }
            posts = deduplicated(page.items)
            total = page.total
            currentPage = page.page
            hasLoaded = true
        }
        catch is CancellationError {
            return
        }
        catch let error as CommunityError {
            guard generation == requestGeneration else {
                return
            }
            if error.isUnauthorized {
                onUnauthorized()
                return
            }
            if posts.isEmpty {
                errorMessage = error.userMessage
            }
            else {
                actionErrorMessage = error.userMessage
            }
            hasLoaded = true
        }
        catch {
            guard generation == requestGeneration else {
                return
            }
            if posts.isEmpty {
                errorMessage = "社群帖子加载失败，请稍后重试"
            }
            else {
                actionErrorMessage = "社群帖子加载失败，请稍后重试"
            }
            hasLoaded = true
        }
    }

    /// 切换筛选项：取消旧请求、清空旧列表并回到顶部重新加载。
    func selectFilter(_ next: CommunityPostFilter) {
        guard next != filter else {
            return
        }
        filter = next
        posts = []
        total = 0
        currentPage = 1
        errorMessage = nil
        loadMoreErrorMessage = nil
        actionErrorMessage = nil
        isInitialLoading = true
        loadTask?.cancel()
        requestGeneration += 1
        let generation = requestGeneration
        let targetFilter = next
        loadTask = Task { [weak self] in
            guard let self else {
                return
            }
            await self.loadPageOne(filter: targetFilter, generation: generation, showSkeleton: true)
        }
    }

    /// 滚动到列表末尾时加载下一页；失败后保持当前页以便重试。
    func loadMoreIfNeeded(after post: CommunityPost) async {
        guard post.id == posts.last?.id else {
            return
        }
        await loadMore()
    }

    /// 加载下一页。
    func loadMore() async {
        guard
            let service,
            !isLoadingMore,
            !isInitialLoading,
            !isRefreshing,
            hasMore
        else {
            return
        }
        let generation = requestGeneration
        let targetFilter = filter
        let nextPage = currentPage + 1
        isLoadingMore = true
        loadMoreErrorMessage = nil
        defer {
            if generation == requestGeneration {
                isLoadingMore = false
            }
        }
        do {
            let page = try await service.listPosts(filter: targetFilter, page: nextPage, pageSize: pageSize)
            guard generation == requestGeneration, targetFilter == filter, !Task.isCancelled else {
                return
            }
            let merged = deduplicated(posts + page.items)
            posts = merged
            total = page.total
            currentPage = page.page
        }
        catch is CancellationError {
            return
        }
        catch let error as CommunityError {
            guard generation == requestGeneration else {
                return
            }
            if error.isUnauthorized {
                onUnauthorized()
                return
            }
            loadMoreErrorMessage = error.userMessage
        }
        catch {
            guard generation == requestGeneration else {
                return
            }
            loadMoreErrorMessage = "加载更多失败，请稍后重试"
        }
    }

    /// 点赞/取消点赞：先乐观更新，失败回滚并给出可访问错误提示。
    func toggleLike(_ post: CommunityPost) async {
        guard
            let service,
            !likingIDs.contains(post.id),
            let index = posts.firstIndex(where: { $0.id == post.id })
        else {
            return
        }
        let original = posts[index]
        let targetLiked = !original.likedByMe
        likingIDs.insert(post.id)
        actionErrorMessage = nil
        posts[index].likedByMe = targetLiked
        posts[index].likeCount = max(0, original.likeCount + (targetLiked ? 1 : -1))
        defer { likingIDs.remove(post.id) }

        do {
            let result = try await service.setLike(postID: post.id, liked: targetLiked)
            guard let updatedIndex = posts.firstIndex(where: { $0.id == post.id }) else {
                return
            }
            posts[updatedIndex].likedByMe = result.liked
            posts[updatedIndex].likeCount = result.likeCount
        }
        catch is CancellationError {
            restorePost(original)
        }
        catch let error as CommunityError {
            restorePost(original)
            if error.isUnauthorized {
                onUnauthorized()
                return
            }
            actionErrorMessage = error.userMessage
        }
        catch {
            restorePost(original)
            actionErrorMessage = "点赞失败，请稍后重试"
        }
    }

    /// 删除本人帖子：成功后从列表移除；404 视为已不存在同样移除。
    func deletePost(_ post: CommunityPost) async {
        guard let service, !deletingIDs.contains(post.id) else {
            return
        }
        deletingIDs.insert(post.id)
        actionErrorMessage = nil
        defer { deletingIDs.remove(post.id) }
        do {
            try await service.deletePost(id: post.id)
            removePost(id: post.id)
        }
        catch let error as CommunityError {
            if error.isNotFound {
                removePost(id: post.id)
                return
            }
            if error.isUnauthorized {
                onUnauthorized()
                return
            }
            actionErrorMessage = error.userMessage
        }
        catch is CancellationError {
            return
        }
        catch {
            actionErrorMessage = "删除失败，请稍后重试"
        }
    }

    /// 从详情返回时同步帖子数据；分类/精选状态不再匹配当前筛选时从列表移除。
    func applyUpdatedPost(_ post: CommunityPost, isNew: Bool = false) {
        if isNew {
            guard matchesFilter(post) else {
                return
            }
            if let index = posts.firstIndex(where: { $0.id == post.id }) {
                posts[index] = post
            }
            else {
                posts.insert(post, at: 0)
                total += 1
            }
            return
        }
        guard let index = posts.firstIndex(where: { $0.id == post.id }) else {
            return
        }
        if matchesFilter(post) {
            posts[index] = post
        }
        else {
            posts.remove(at: index)
            total = max(0, total - 1)
        }
    }

    /// 详情页删除成功后从列表移除。
    func removePost(id: String) {
        guard let index = posts.firstIndex(where: { $0.id == id }) else {
            return
        }
        posts.remove(at: index)
        total = max(0, total - 1)
    }

    /// 关闭顶部操作错误横幅。
    func dismissActionError() {
        actionErrorMessage = nil
    }

    /// 清空当前加载的下一页错误，供重试。
    func clearLoadMoreError() {
        loadMoreErrorMessage = nil
    }

    private func loadPageOne(
        filter targetFilter: CommunityPostFilter,
        generation: Int,
        showSkeleton: Bool
    ) async {
        guard let service else {
            errorMessage = "登录服务尚未配置"
            isInitialLoading = false
            return
        }
        if showSkeleton {
            isInitialLoading = true
        }
        errorMessage = nil
        defer {
            if generation == requestGeneration {
                isInitialLoading = false
            }
        }
        do {
            let page = try await service.listPosts(filter: targetFilter, page: 1, pageSize: pageSize)
            guard generation == requestGeneration, targetFilter == filter, !Task.isCancelled else {
                return
            }
            posts = deduplicated(page.items)
            total = page.total
            currentPage = page.page
            hasLoaded = true
        }
        catch is CancellationError {
            return
        }
        catch let error as CommunityError {
            guard generation == requestGeneration else {
                return
            }
            if error.isUnauthorized {
                onUnauthorized()
                return
            }
            errorMessage = error.userMessage
            hasLoaded = true
        }
        catch {
            guard generation == requestGeneration else {
                return
            }
            errorMessage = "社群帖子加载失败，请稍后重试"
            hasLoaded = true
        }
    }

    private func restorePost(_ original: CommunityPost) {
        guard let index = posts.firstIndex(where: { $0.id == original.id }) else {
            return
        }
        posts[index] = original
    }

    private func matchesFilter(_ post: CommunityPost) -> Bool {
        switch filter {
        case .all:
            return true
        case .featured:
            return post.isFeatured
        case .category(let category):
            return post.category == category
        }
    }

    private func deduplicated(_ items: [CommunityPost]) -> [CommunityPost] {
        var seen = Set<String>()
        return items.filter { seen.insert($0.id).inserted }
    }
}
