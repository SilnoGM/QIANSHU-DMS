import Auth
import Community
import DesignSystem
import SwiftUI

/// 社群 Tab 根视图：持有独立 NavigationStack，信息流为根页面，
/// 详情与发布/编辑为压栈子页面；压栈后隐藏底部主导航，返回根页面恢复。
struct CommunityTabView: View {
    let session: AppSession
    let context: AuthContext
    @Binding var isBottomBarHidden: Bool

    @State private var model: CommunityFeedModel
    @State private var path: [CommunityRoute] = []
    @State private var detailRefreshToken = UUID()

    init(
        session: AppSession,
        context: AuthContext,
        isBottomBarHidden: Binding<Bool>
    ) {
        self.session = session
        self.context = context
        self._isBottomBarHidden = isBottomBarHidden
        _model = State(initialValue: CommunityFeedModel(
            service: session.community,
            onUnauthorized: { @MainActor in
                session.handleCommunitySessionExpiry()
            }
        ))
    }

    var body: some View {
        NavigationStack(path: $path) {
            CommunityFeedScreen(
                model: model,
                imageStore: session.communityImages,
                onCreate: { openEditor(postID: nil, initialCategory: model.filter.categoryContext ?? .experience) },
                onOpenPost: { post in
                    path.append(.detail(postID: post.id, categoryContext: model.filter.categoryContext))
                },
                onEditPost: { postID in
                    openEditor(postID: postID, initialCategory: nil)
                }
            )
            .navigationDestination(for: CommunityRoute.self) { route in
                destination(for: route)
            }
        }
        .onChange(of: path.isEmpty) { _, isEmpty in
            isBottomBarHidden = !isEmpty
        }
        .onAppear {
            isBottomBarHidden = !path.isEmpty
        }
    }

    @ViewBuilder
    private func destination(for route: CommunityRoute) -> some View {
        switch route {
        case .detail(let postID, let categoryContext):
            CommunityPostDetailView(
                session: session,
                imageStore: session.communityImages,
                postID: postID,
                categoryContext: categoryContext,
                refreshToken: detailRefreshToken,
                canManageCommunity: context.permissions.contains("community:manage"),
                onEdit: { id in
                    openEditor(postID: id, initialCategory: nil)
                },
                onDeleted: { id in
                    model.removePost(id: id)
                    path.removeAll()
                },
                onChanged: { post in
                    model.applyUpdatedPost(post)
                },
                onOpenPost: { post, context in
                    path.append(.detail(postID: post.id, categoryContext: context))
                }
            )

        case .editor(let postID, let initialCategory):
            CommunityPostEditorView(
                session: session,
                postID: postID,
                initialCategory: initialCategory,
                imageStore: session.communityImages,
                onSaved: { saved in
                    handleSavedPost(saved, wasEditing: postID != nil)
                }
            )
        }
    }

    private func openEditor(postID: String?, initialCategory: CommunityCategory?) {
        path.append(.editor(postID: postID, initialCategory: initialCategory ?? .experience))
    }

    private func handleSavedPost(_ post: CommunityPost, wasEditing: Bool) {
        if wasEditing {
            model.applyUpdatedPost(post)
            detailRefreshToken = UUID()
            if !path.isEmpty {
                path.removeLast()
            }
        }
        else {
            model.applyUpdatedPost(post, isNew: true)
            path = [.detail(postID: post.id, categoryContext: post.category)]
        }
    }
}

/// 社群导航路由。
enum CommunityRoute: Hashable {
    case detail(postID: String, categoryContext: CommunityCategory?)
    case editor(postID: String?, initialCategory: CommunityCategory)
}

/// 社群信息流页面：玻璃顶栏 + 横向筛选 + 卡片列表 + 分页/空/错状态。
private struct CommunityFeedScreen: View {
    let model: CommunityFeedModel
    let imageStore: CommunityImageStore
    let onCreate: () -> Void
    let onOpenPost: (CommunityPost) -> Void
    let onEditPost: (String) -> Void

    @State private var deleteTarget: CommunityPost?
    @State private var isShowingDeleteDialog = false

    var body: some View {
        ZStack {
            AirBackground()

            // 标题、筛选条与列表分区固定：滚动内容不会透到顶栏/筛选条后方产生重影。
            VStack(spacing: 0) {
                GlassPageHeader(title: "社群") {
                    publishButton
                }

                CommunityFilterBar(selected: model.filter) { filter in
                    model.selectFilter(filter)
                }

                ScrollView {
                    LazyVStack(spacing: AppSpacing.cardGap) {
                        feedContent
                    }
                    .padding(.top, AppSpacing.md)
                    .padding(.bottom, AppSpacing.xxl)
                }
                .scrollIndicators(.hidden)
                .refreshable {
                    await model.refresh()
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            await model.loadInitialIfNeeded()
        }
        .qsConfirmationDialog(
            isPresented: $isShowingDeleteDialog,
            title: "删除帖子？",
            message: deleteTarget.map { "「\($0.title)」删除后将从社群中移除且无法恢复。" }
                ?? "删除后该帖子将从社群中移除且无法恢复。",
            confirmTitle: "删除帖子",
            isDestructive: true
        ) {
            guard let target = deleteTarget else {
                return
            }
            Task {
                await model.deletePost(target)
                deleteTarget = nil
            }
        }
    }

    private var publishButton: some View {
        Button(action: onCreate) {
            HStack(spacing: AppSpacing.xs) {
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .semibold))
                    .accessibilityHidden(true)
                Text("发布")
                    .font(AppTypography.secondary.weight(.semibold))
            }
            .foregroundStyle(AppColor.brand)
            .padding(.horizontal, AppSpacing.md)
            .frame(minHeight: AppControlSize.glassCircle)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .qsGlassCapsule(interactive: true)
        .accessibilityLabel("发布帖子")
    }

    @ViewBuilder
    private var feedContent: some View {
        if let actionError = model.actionErrorMessage {
            QsErrorBanner(actionError, onDismiss: { model.dismissActionError() })
                .padding(.horizontal, AppSpacing.pageHorizontal)
        }

        if model.isInitialLoading, model.posts.isEmpty {
            VStack(spacing: AppSpacing.cardGap) {
                ForEach(0..<4, id: \.self) { _ in
                    CommunityPostCardSkeleton()
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
        }
        else if let error = model.errorMessage, model.posts.isEmpty {
            QsEmptyState(
                title: "无法加载社群帖子",
                message: error,
                systemImage: "exclamationmark.triangle",
                actionTitle: "重试"
            ) {
                Task {
                    await model.refresh()
                }
            }
            .padding(.top, 72)
        }
        else if model.posts.isEmpty {
            QsEmptyState(
                title: emptyTitle,
                message: "发布第一条分享吧",
                systemImage: "bubble.left.and.bubble.right",
                actionTitle: "发布帖子",
                action: onCreate
            )
            .padding(.top, 72)
        }
        else {
            ForEach(model.posts) { post in
                CommunityPostCard(
                    post: post,
                    imageStore: imageStore,
                    onOpen: {
                        onOpenPost(post)
                    },
                    onToggleLike: {
                        Task {
                            await model.toggleLike(post)
                        }
                    },
                    onEdit: post.isOwn ? { onEditPost(post.id) } : nil,
                    onRequestDelete: post.isOwn ? {
                        deleteTarget = post
                        isShowingDeleteDialog = true
                    } : nil
                )
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .task {
                    await model.loadMoreIfNeeded(after: post)
                }
            }

            listFooter
        }
    }

    /// 列表底部：懒加载中 / 加载失败重试 / 全部加载完成提示。
    /// 底部保留适度留白，滚动到底时最后一张卡片与结束提示贴近悬浮底部导航上方。
    @ViewBuilder
    private var listFooter: some View {
        if model.isLoadingMore {
            HStack(spacing: AppSpacing.sm) {
                ProgressView()
                    .controlSize(.small)
                    .tint(AppColor.titanium)
                Text("加载更多…")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, AppSpacing.md)
            .padding(.bottom, AppSpacing.xxl + AppSpacing.sm)
            .accessibilityLabel("正在加载更多帖子")
        }
        else if let loadMoreError = model.loadMoreErrorMessage {
            QsErrorBanner(loadMoreError, onRetry: {
                model.clearLoadMoreError()
                Task {
                    await model.loadMore()
                }
            })
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.bottom, AppSpacing.xxl + AppSpacing.sm)
        }
        else if !model.hasMore {
            Text("已经加载全部帖子～")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .frame(maxWidth: .infinity)
                .padding(.vertical, AppSpacing.md)
                .padding(.bottom, AppSpacing.xxl + AppSpacing.sm)
                .accessibilityLabel("已经加载全部帖子")
        }
    }

    private var emptyTitle: String {
        switch model.filter {
        case .all:
            "还没有帖子"
        case .featured:
            "还没有精选帖子"
        case .category:
            "这个分类还没有贴文"
        }
    }
}
