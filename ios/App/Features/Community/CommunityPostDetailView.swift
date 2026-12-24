import Community
import DesignSystem
import SwiftUI

/// 社群帖子详情：富文本正文、点赞、评论树、评论输入 Sheet 与上一篇/下一篇。
///
/// 作为社群 Tab 导航栈中的压栈页面，自定义玻璃返回圆 + 边缘右滑返回；
/// 进入后底部主导航隐藏（由 CommunityTabView 统一控制），底部仅保留写评论与点赞操作条。
struct CommunityPostDetailView: View {
    let session: AppSession
    let imageStore: CommunityImageStore
    let postID: String
    let refreshToken: UUID
    let canManageCommunity: Bool
    let onEdit: (String) -> Void
    let onDeleted: (String) -> Void
    let onChanged: (CommunityPost) -> Void
    let onOpenPost: (CommunityPost, CommunityCategory?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var model: CommunityPostDetailModel
    @State private var composerContext: CommunityCommentComposerContext?
    @State private var isShowingDeletePost = false
    @State private var commentToDelete: CommunityComment?
    @State private var isShowingDeleteComment = false

    init(
        session: AppSession,
        imageStore: CommunityImageStore,
        postID: String,
        categoryContext: CommunityCategory?,
        refreshToken: UUID,
        canManageCommunity: Bool,
        onEdit: @escaping (String) -> Void,
        onDeleted: @escaping (String) -> Void,
        onChanged: @escaping (CommunityPost) -> Void,
        onOpenPost: @escaping (CommunityPost, CommunityCategory?) -> Void
    ) {
        self.session = session
        self.imageStore = imageStore
        self.postID = postID
        self.refreshToken = refreshToken
        self.canManageCommunity = canManageCommunity
        self.onEdit = onEdit
        self.onDeleted = onDeleted
        self.onChanged = onChanged
        self.onOpenPost = onOpenPost
        _model = State(initialValue: CommunityPostDetailModel(
            postID: postID,
            categoryContext: categoryContext,
            canManageCommunity: canManageCommunity,
            service: session.community,
            onUnauthorized: { @MainActor in
                session.handleCommunitySessionExpiry()
            }
        ))
    }

    var body: some View {
        ZStack {
            AirBackground()

            content
        }
        .safeAreaBar(edge: .top, spacing: 0) {
            topBar
        }
        .safeAreaBar(edge: .bottom, spacing: 0) {
            if model.post != nil {
                bottomActionBar
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .qsEnablesInteractivePopGesture()
        .task(id: refreshToken) {
            await model.load()
        }
        .onChange(of: model.post) { _, updated in
            if let updated {
                onChanged(updated)
            }
        }
        .sheet(item: $composerContext) { context in
            CommunityCommentComposerSheet(replyTarget: context.replyTarget) { content in
                await model.submitComment(content: content, parentCommentID: context.replyTarget?.id)
            }
        }
        .qsConfirmationDialog(
            isPresented: $isShowingDeletePost,
            title: "删除帖子？",
            message: "删除后该帖子将从社群中移除且无法恢复。",
            confirmTitle: "删除帖子",
            isDestructive: true
        ) {
            Task {
                if await model.deletePost() {
                    onDeleted(postID)
                }
            }
        }
        .qsConfirmationDialog(
            isPresented: $isShowingDeleteComment,
            title: "删除评论？",
            message: "删除后，该评论下的全部回复也会一并删除，且无法恢复。",
            confirmTitle: "删除评论",
            isDestructive: true
        ) {
            guard let target = commentToDelete else {
                return
            }
            Task {
                _ = await model.deleteComment(target)
                commentToDelete = nil
            }
        }
    }

    private var topBar: some View {
        GlassBackBar(backLabel: "返回", onBack: { dismiss() }) {
            if model.post?.isOwn == true {
                Menu {
                    Button {
                        onEdit(postID)
                    } label: {
                        Label("编辑帖子", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        isShowingDeletePost = true
                    } label: {
                        Label("删除帖子", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(AppColor.ink)
                        .frame(
                            width: AppControlSize.glassCircle,
                            height: AppControlSize.glassCircle
                        )
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .qsGlassCircle(interactive: true)
                .accessibilityLabel("帖子更多操作")
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if model.isLoading, model.post == nil {
            ScrollView {
                QsLoadingView("正在加载帖子…")
                    .frame(maxWidth: .infinity)
                    .padding(.top, 120)
            }
            .scrollIndicators(.hidden)
            .scrollEdgeEffectStyle(.soft, for: .top)
        }
        else if let error = model.loadErrorMessage, model.post == nil {
            ScrollView {
                QsEmptyState(
                    title: "无法打开帖子",
                    message: error,
                    systemImage: "exclamationmark.triangle",
                    actionTitle: "重新加载"
                ) {
                    Task {
                        await model.load()
                    }
                }
                .padding(.top, 80)
            }
            .scrollIndicators(.hidden)
            .scrollEdgeEffectStyle(.soft, for: .top)
        }
        else if let post = model.post {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.xl) {
                    if let actionError = model.actionErrorMessage {
                        QsErrorBanner(actionError, onDismiss: { model.dismissActionError() })
                    }

                    articleCard(post)
                    commentsSection(post)
                    neighborsSection(post)
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.sm)
                .padding(.bottom, AppSpacing.xxl)
            }
            .scrollIndicators(.hidden)
            .scrollEdgeEffectStyle(.soft, for: .top)
        }
        else {
            Color.clear
        }
    }

    private func articleCard(_ post: CommunityPost) -> some View {
        QsContentCard(padding: AppSpacing.cardPaddingHero) {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                tagsRow(post)

                Text(post.title)
                    .font(AppTypography.pageTitle)
                    .foregroundStyle(AppColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)

                authorRow(post)

                Rectangle()
                    .fill(AppColor.hair)
                    .frame(height: 0.5)

                if let document = model.document, !document.isEmpty {
                    CommunityRichContentView(document: document, imageStore: imageStore)
                }
                else if !post.content.isEmpty {
                    Text(post.content)
                        .font(AppTypography.body)
                        .foregroundStyle(AppColor.ink)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Rectangle()
                    .fill(AppColor.hair)
                    .frame(height: 0.5)

                statsRow(post)
            }
        }
    }

    @ViewBuilder
    private func tagsRow(_ post: CommunityPost) -> some View {
        HStack(spacing: AppSpacing.sm) {
            if post.isFeatured {
                HStack(spacing: AppSpacing.xs) {
                    Image(systemName: "star.fill")
                        .font(AppTypography.captionSmall)
                        .foregroundStyle(AppColor.warning)
                        .accessibilityHidden(true)
                    QsStatusTag("精选", tone: .warning)
                }
            }
            QsStatusTag(post.category.title, tone: CommunityFormat.categoryTone(post.category))
            if post.isOwn {
                QsStatusTag("我的", tone: .success)
            }
            Spacer(minLength: 0)
        }
    }

    private func authorRow(_ post: CommunityPost) -> some View {
        HStack(alignment: .center, spacing: AppSpacing.md) {
            CommunityAvatarView(author: post.author, imageStore: imageStore, size: 36)

            VStack(alignment: .leading, spacing: 2) {
                Text(post.author.displayName)
                    .font(AppTypography.secondary.weight(.semibold))
                    .foregroundStyle(AppColor.ink)
                    .lineLimit(1)

                Text("发布于 \(CommunityFormat.timestamp(post.publishedAt))\(post.editedAt == nil ? "" : " · 已编辑")")
                    .font(AppTypography.captionSmall)
                    .foregroundStyle(AppColor.titanium2Text)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
    }

    private func statsRow(_ post: CommunityPost) -> some View {
        HStack(spacing: AppSpacing.lg) {
            Label("\(post.viewCount) 阅读", systemImage: "eye")
            Label("\(displayCommentCount) 评论", systemImage: "bubble.left")
            Spacer(minLength: 0)
        }
        .font(AppTypography.caption)
        .foregroundStyle(AppColor.titanium)
        .labelStyle(.titleAndIcon)
    }

    private var displayCommentCount: Int {
        model.commentTotal > 0 ? model.commentTotal : (model.post?.commentCount ?? 0)
    }

    private func commentsSection(_ post: CommunityPost) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            HStack(alignment: .center, spacing: AppSpacing.md) {
                HStack(spacing: AppSpacing.sm) {
                    Text("评论")
                        .font(AppTypography.sectionTitle)
                        .foregroundStyle(AppColor.ink)
                    Text("\(displayCommentCount)")
                        .font(AppTypography.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(AppColor.brand)
                        .padding(.horizontal, AppSpacing.sm)
                        .padding(.vertical, 2)
                        .background(AppColor.brandWash, in: Capsule())
                }

                Spacer(minLength: 0)

                QsSegmentedCapsule(
                    options: CommunityCommentSort.allCases.map {
                        QsSegmentedOption(title: $0.title, value: $0)
                    },
                    selection: Binding(
                        get: { model.commentSort },
                        set: { next in
                            Task {
                                await model.setCommentSort(next)
                            }
                        }
                    )
                )
                .frame(maxWidth: 180)
            }

            if let error = model.commentsActionErrorMessage {
                QsErrorBanner(error, onDismiss: { model.dismissCommentsActionError() })
            }

            if model.isLoadingComments, model.comments.isEmpty {
                commentsStateCard {
                    ProgressView()
                        .tint(AppColor.brand)
                    Text("评论加载中…")
                        .font(AppTypography.secondary)
                        .foregroundStyle(AppColor.titanium)
                }
            }
            else if let error = model.commentsErrorMessage, model.comments.isEmpty {
                commentsStateCard {
                    QsErrorBanner(error, onRetry: {
                        Task {
                            await model.reloadComments()
                        }
                    })
                }
            }
            else if model.comments.isEmpty {
                commentsStateCard {
                    VStack(spacing: AppSpacing.sm) {
                        Image(systemName: "bubble.left.and.bubble.right")
                            .font(.system(size: 22, weight: .medium))
                            .foregroundStyle(AppColor.brand)
                            .accessibilityHidden(true)
                        Text("还没有评论")
                            .font(AppTypography.accountName)
                            .foregroundStyle(AppColor.ink)
                        Text("成为第一个参与讨论的人")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, AppSpacing.xl)
                }
            }
            else {
                QsContentCard(padding: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(model.comments.enumerated()), id: \.element.id) { index, comment in
                            CommunityCommentItemView(
                                comment: comment,
                                postIsOwn: post.isOwn,
                                canManage: canManageCommunity,
                                imageStore: imageStore,
                                pinningCommentID: model.pinningCommentID,
                                deletingCommentID: model.deletingCommentID,
                                canPin: { model.canPin($0) },
                                canDelete: { model.canDelete($0) },
                                canReply: { model.canReply($0) },
                                onReply: { target in
                                    composerContext = CommunityCommentComposerContext(replyTarget: target)
                                },
                                onDelete: { target in
                                    commentToDelete = target
                                    isShowingDeleteComment = true
                                },
                                onPin: { target in
                                    Task {
                                        await model.togglePinComment(target)
                                    }
                                }
                            )
                            .padding(.horizontal, AppSpacing.lg)
                            .padding(.vertical, AppSpacing.md)

                            if index < model.comments.count - 1 {
                                Rectangle()
                                    .fill(AppColor.hair)
                                    .frame(height: 0.5)
                                    .padding(.horizontal, AppSpacing.lg)
                            }
                        }

                        if model.hasMoreComments {
                            Button {
                                Task {
                                    await model.loadMoreComments()
                                }
                            } label: {
                                HStack(spacing: AppSpacing.sm) {
                                    if model.isLoadingMoreComments {
                                        ProgressView()
                                            .controlSize(.small)
                                            .tint(AppColor.titanium)
                                    }
                                    else {
                                        Image(systemName: "chevron.down")
                                            .font(AppTypography.caption.weight(.semibold))
                                            .accessibilityHidden(true)
                                    }
                                    Text(model.isLoadingMoreComments ? "加载中…" : "查看更多评论")
                                        .font(AppTypography.secondary.weight(.medium))
                                        .foregroundStyle(AppColor.brand)
                                }
                                .frame(maxWidth: .infinity, minHeight: AppControlSize.minimumTouchTarget)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(model.isLoadingMoreComments)
                            .padding(.horizontal, AppSpacing.lg)
                            .padding(.bottom, AppSpacing.sm)
                        }
                    }
                }
            }
        }
    }

    private func commentsStateCard<Content: View>(
        @ViewBuilder content: () -> Content
    ) -> some View {
        QsContentCard(padding: AppSpacing.lg) {
            content()
        }
    }

    @ViewBuilder
    private func neighborsSection(_ post: CommunityPost) -> some View {
        if model.neighbors.previous != nil || model.neighbors.next != nil {
            QsContentCard(padding: 0) {
                VStack(spacing: 0) {
                    if let previous = model.neighbors.previous {
                        neighborButton(label: "上一篇", title: previous.title, icon: "chevron.left") {
                            onOpenPost(previous, model.categoryContext)
                        }
                        if model.neighbors.next != nil {
                            Rectangle()
                                .fill(AppColor.hair)
                                .frame(height: 0.5)
                                .padding(.horizontal, AppSpacing.lg)
                        }
                    }
                    if let next = model.neighbors.next {
                        neighborButton(label: "下一篇", title: next.title, icon: "chevron.right") {
                            onOpenPost(next, model.categoryContext)
                        }
                    }
                }
            }
        }
    }

    private func neighborButton(
        label: String,
        title: String,
        icon: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: AppSpacing.md) {
                Image(systemName: icon)
                    .font(AppTypography.caption.weight(.semibold))
                    .foregroundStyle(AppColor.titanium)
                    .frame(width: 18)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(label)
                        .font(AppTypography.caption.weight(.medium))
                        .foregroundStyle(AppColor.titanium)
                    Text(title)
                        .font(AppTypography.secondary.weight(.medium))
                        .foregroundStyle(AppColor.ink)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, AppSpacing.lg)
            .padding(.vertical, AppSpacing.md)
            .frame(minHeight: AppControlSize.minimumTouchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(label)：\(title)")
    }

    private var bottomActionBar: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    composerContext = CommunityCommentComposerContext(replyTarget: nil)
                } label: {
                    HStack(spacing: AppSpacing.sm) {
                        Image(systemName: "bubble.left.and.pencil")
                            .font(.system(size: 16, weight: .medium))
                            .accessibilityHidden(true)
                        Text("写评论…")
                            .font(AppTypography.secondary.weight(.medium))
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(AppColor.ink)
                    .padding(.horizontal, AppSpacing.lg)
                    .frame(maxWidth: .infinity, minHeight: AppControlSize.secondaryButtonHeight)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .qsGlassCapsule(interactive: true)
                .accessibilityLabel("写评论")

                Button {
                    Task {
                        await model.toggleLike()
                    }
                } label: {
                    HStack(spacing: AppSpacing.xs) {
                        Image(systemName: model.post?.likedByMe == true ? "heart.fill" : "heart")
                            .font(.system(size: 16, weight: .semibold))
                            .accessibilityHidden(true)
                        Text("\(model.post?.likeCount ?? 0)")
                            .font(AppTypography.secondary.weight(.semibold).monospacedDigit())
                            .contentTransition(.numericText())
                    }
                    .foregroundStyle(model.post?.likedByMe == true ? AppColor.brand : AppColor.ink)
                    .padding(.horizontal, AppSpacing.lg)
                    .frame(minHeight: AppControlSize.secondaryButtonHeight)
                    .background(
                        model.post?.likedByMe == true ? AppColor.brandWash : Color.clear,
                        in: Capsule()
                    )
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .qsGlassCapsule(interactive: true)
                .disabled(model.isLiking)
                .accessibilityLabel(model.post?.likedByMe == true ? "取消点赞" : "点赞")
                .accessibilityValue("\(model.post?.likeCount ?? 0) 个赞")
                .accessibilityAddTraits(model.post?.likedByMe == true ? .isSelected : [])
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.vertical, AppSpacing.sm)
        }
    }
}
