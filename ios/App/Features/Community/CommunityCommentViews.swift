import Community
import DesignSystem
import SwiftUI

/// 评论区单条评论及嵌套回复；深度 ≥ 3 的回复拍平不再继续缩进，避免手机宽度被挤压。
struct CommunityCommentItemView: View {
    let comment: CommunityComment
    let postIsOwn: Bool
    let canManage: Bool
    let imageStore: CommunityImageStore
    let pinningCommentID: String?
    let deletingCommentID: String?
    let canPin: (CommunityComment) -> Bool
    let canDelete: (CommunityComment) -> Bool
    let canReply: (CommunityComment) -> Bool
    let onReply: (CommunityComment) -> Void
    let onDelete: (CommunityComment) -> Void
    let onPin: (CommunityComment) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            header
            contentBlock
            actionsRow

            if !comment.replies.isEmpty {
                repliesBlock
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: AppSpacing.sm) {
            CommunityAvatarView(
                author: comment.author,
                imageStore: imageStore,
                size: comment.depth == 0 ? 36 : 28
            )

            Text(comment.author.displayName)
                .font(AppTypography.caption.weight(.semibold))
                .foregroundStyle(AppColor.ink)
                .lineLimit(1)

            if comment.isPinned {
                QsStatusTag("置顶", tone: .success)
            }

            if comment.isOwn {
                QsStatusTag("我的", tone: .success)
            }

            Spacer(minLength: 0)

            Text(CommunityFormat.relativeTime(comment.createdAt))
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
                .lineLimit(1)
        }
    }

    private var contentBlock: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            if let replyTo = comment.replyTo {
                HStack(spacing: AppSpacing.xs) {
                    Text("回复")
                    Text("@\(replyTo.displayName)")
                        .foregroundStyle(AppColor.brand)
                }
                .font(AppTypography.caption.weight(.medium))
                .foregroundStyle(AppColor.titanium)
            }

            Text(comment.content)
                .font(AppTypography.body)
                .foregroundStyle(AppColor.ink)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .padding(.leading, comment.depth == 0 ? 44 : 36)
    }

    private var actionsRow: some View {
        HStack(spacing: AppSpacing.xs) {
            if canReply(comment) {
                actionButton("回复", tone: AppColor.titanium) {
                    onReply(comment)
                }
            }

            if canPin(comment) {
                actionButton(
                    comment.isPinned ? "取消置顶" : "置顶",
                    tone: AppColor.brand,
                    isLoading: pinningCommentID == comment.id
                ) {
                    onPin(comment)
                }
            }

            if canDelete(comment) {
                actionButton(
                    "删除",
                    tone: AppColor.destructive,
                    isLoading: deletingCommentID == comment.id
                ) {
                    onDelete(comment)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.leading, comment.depth == 0 ? 44 : 36)
    }

    private func actionButton(
        _ title: String,
        tone: Color,
        isLoading: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Group {
                if isLoading {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(tone)
                }
                else {
                    Text(title)
                        .font(AppTypography.caption.weight(.medium))
                        .foregroundStyle(tone)
                }
            }
            .padding(.horizontal, AppSpacing.sm)
            .frame(minWidth: 44, minHeight: AppControlSize.minimumTouchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isLoading)
        .accessibilityLabel(title)
    }

    private var repliesBlock: some View {
        let indents = comment.depth < 3
        return VStack(alignment: .leading, spacing: AppSpacing.md) {
            ForEach(comment.replies) { reply in
                CommunityCommentItemView(
                    comment: reply,
                    postIsOwn: postIsOwn,
                    canManage: canManage,
                    imageStore: imageStore,
                    pinningCommentID: pinningCommentID,
                    deletingCommentID: deletingCommentID,
                    canPin: canPin,
                    canDelete: canDelete,
                    canReply: canReply,
                    onReply: onReply,
                    onDelete: onDelete,
                    onPin: onPin
                )
            }
        }
        .padding(.leading, indents ? AppSpacing.md : 0)
        .padding(.top, AppSpacing.xs)
        .overlay(alignment: .leading) {
            if indents {
                Rectangle()
                    .fill(AppColor.hair)
                    .frame(width: 2)
                    .padding(.vertical, AppSpacing.xs)
            }
        }
    }
}

/// 评论输入 Sheet 的调用上下文：nil 表示新评论，否则为回复目标。
struct CommunityCommentComposerContext: Identifiable {
    let replyTarget: CommunityComment?

    var id: String {
        replyTarget?.id ?? "new-comment"
    }
}

/// 评论/回复半屏输入 Sheet，发布中禁用关闭与输入，失败保留文本并展示错误。
struct CommunityCommentComposerSheet: View {
    let replyTarget: CommunityComment?
    let onSubmit: (String) async -> String?

    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var isSubmitting = false
    @State private var errorMessage: String?
    @FocusState private var isFocused: Bool

    private var scalarCount: Int {
        CommunityContentCodec.scalarCount(text)
    }

    private var canSubmit: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && scalarCount <= 1000
            && !isSubmitting
    }

    var body: some View {
        ZStack {
            AirBackground()

            VStack(spacing: 0) {
                QsSheetGrabber()

                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    header
                    composer
                    errorBanner
                    Spacer(minLength: 0)
                    QsPrimaryButton(
                        "发布评论",
                        isLoading: isSubmitting,
                        isDisabled: !canSubmit
                    ) {
                        submit()
                    }
                }
                .padding(.top, AppSpacing.md)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.bottom, AppSpacing.lg)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.hidden)
        .interactiveDismissDisabled(isSubmitting)
        .onAppear {
            isFocused = true
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: AppSpacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(AppTypography.pageTitle)
                    .foregroundStyle(AppColor.ink)

                if let replyTarget {
                    Text("回复 @\(replyTarget.author.displayName)")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)

            QsGlassIconButton(
                systemImage: "xmark",
                accessibilityLabel: "关闭评论输入",
                isDisabled: isSubmitting
            ) {
                dismiss()
            }
        }
    }

    private var title: String {
        replyTarget == nil ? "写评论" : "回复评论"
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            TextEditor(text: $text)
                .font(AppTypography.body)
                .foregroundStyle(AppColor.ink)
                .scrollContentBackground(.hidden)
                .scrollIndicators(.hidden)
                .focused($isFocused)
                .disabled(isSubmitting)
                .frame(minHeight: 130)
                .padding(AppSpacing.md)
                .background(
                    AppColor.tile,
                    in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                        .strokeBorder(AppColor.hair, lineWidth: 0.75)
                }
                .accessibilityLabel(replyTarget == nil ? "评论内容" : "回复内容")

            HStack {
                Spacer(minLength: 0)
                Text("\(scalarCount) / 1000")
                    .font(AppTypography.captionData)
                    .foregroundStyle(scalarCount > 1000 ? AppColor.destructive : AppColor.titanium2Text)
            }
        }
    }

    @ViewBuilder
    private var errorBanner: some View {
        if let errorMessage {
            QsErrorBanner(errorMessage, onDismiss: { self.errorMessage = nil })
        }
    }

    private func submit() {
        guard canSubmit else {
            return
        }
        let content = text
        isSubmitting = true
        errorMessage = nil
        Task {
            let failure = await onSubmit(content)
            isSubmitting = false
            if let failure {
                errorMessage = failure
            }
            else {
                text = ""
                dismiss()
            }
        }
    }
}
