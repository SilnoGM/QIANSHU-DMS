import Community
import Foundation
import Observation

/// 帖子发布/编辑页面模型：加载原帖、草稿脏标记、字数/图片校验与提交。
///
/// 富文本以服务端白名单 HTML 保存；编辑器维护同一份 HTML 绑定，
/// 提交时同时发送由 HTML 提取的纯文本 `content` 与 `contentHtml`，以服务端净化结果为准。
@MainActor
@Observable
final class CommunityPostEditorModel {
    let postID: String?
    let maxTitleLength = 120
    let maxImageCount = 10

    private(set) var category: CommunityCategory
    private(set) var title = ""
    private(set) var html = ""
    private(set) var isLoadingPost = false
    private(set) var loadErrorMessage: String?
    private(set) var isSubmitting = false
    private(set) var isUploadingImage = false
    private(set) var titleError: String?
    private(set) var contentError: String?
    private(set) var bannerMessage: String?
    private(set) var didLoad = false

    private var originalCategory: CommunityCategory
    private var originalTitle = ""
    private var originalHTML = ""

    private let service: (any CommunityServing)?
    private let onUnauthorized: @MainActor () -> Void

    init(
        postID: String?,
        initialCategory: CommunityCategory,
        service: (any CommunityServing)?,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.postID = postID
        self.category = initialCategory
        self.originalCategory = initialCategory
        self.service = service
        self.onUnauthorized = onUnauthorized
    }

    /// 是否编辑已有帖子。
    var isEditing: Bool {
        postID != nil
    }

    /// 纯文本正文（服务端 `content` 字段）。
    var plainText: String {
        CommunityContentCodec.plainText(fromHTML: html)
    }

    /// 正文字符数（按 Unicode scalar 计数）。
    var contentScalarCount: Int {
        CommunityContentCodec.scalarCount(plainText)
    }

    /// 标题字符数。
    var titleScalarCount: Int {
        CommunityContentCodec.scalarCount(title.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// 当前正文图片数量。
    var imageCount: Int {
        html.components(separatedBy: "data-community-asset-id=").count - 1
    }

    /// 是否存在未保存变更（编辑页用于返回确认）。
    var hasUnsavedChanges: Bool {
        category != originalCategory
            || title != originalTitle
            || html != originalHTML
    }

    /// 是否可以继续插入正文图片。
    var canAddImage: Bool {
        imageCount < maxImageCount && !isUploadingImage && !isSubmitting && !isLoadingPost
    }

    /// 首次进入时加载（编辑页拉取原帖并校验作者身份）。
    func loadIfNeeded() async {
        guard !didLoad else {
            return
        }
        guard let postID else {
            didLoad = true
            return
        }
        guard let service else {
            loadErrorMessage = "登录服务尚未配置"
            return
        }
        isLoadingPost = true
        loadErrorMessage = nil
        defer { isLoadingPost = false }
        do {
            let post = try await service.getPost(id: postID)
            guard post.isOwn else {
                loadErrorMessage = "只能编辑自己的帖子"
                return
            }
            let loadedHTML: String
            if let contentHTML = post.contentHtml, !contentHTML.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                loadedHTML = contentHTML
            }
            else {
                loadedHTML = CommunityContentCodec.html(
                    from: CommunityContentCodec.document(fromPlainText: post.content)
                )
            }
            category = post.category
            title = post.title
            html = loadedHTML
            originalCategory = post.category
            originalTitle = post.title
            originalHTML = loadedHTML
            didLoad = true
        }
        catch let error as CommunityError {
            if error.isUnauthorized {
                onUnauthorized()
                return
            }
            loadErrorMessage = error.isNotFound ? "帖子不存在或已被隐藏" : error.userMessage
        }
        catch is CancellationError {
            return
        }
        catch {
            loadErrorMessage = "帖子加载失败，请稍后重试"
        }
    }

    /// 更新分类并清除关联校验错误。
    func updateCategory(_ value: CommunityCategory) {
        category = value
    }

    /// 更新标题；仅在用户修改时清除标题错误。
    func updateTitle(_ value: String) {
        title = value
        if titleError != nil {
            titleError = nil
        }
    }

    /// 更新正文 HTML；仅在用户修改时清除正文错误。
    func updateHTML(_ value: String) {
        html = value
        if contentError != nil {
            contentError = nil
        }
    }

    /// 关闭顶部错误横幅。
    func dismissBanner() {
        bannerMessage = nil
    }

    /// 上传正文图片并返回媒体资产 ID；失败返回 nil 并在 Banner 展示原因。
    func uploadImage(data: Data, fileName: String, mimeType: String) async -> String? {
        guard let service, !isUploadingImage else {
            return nil
        }
        guard imageCount < maxImageCount else {
            bannerMessage = "正文最多包含 \(maxImageCount) 张图片"
            return nil
        }
        guard ["image/jpeg", "image/png", "image/webp"].contains(mimeType) else {
            bannerMessage = "仅支持 JPEG、PNG、WebP 图片"
            return nil
        }
        guard !data.isEmpty, data.count <= 5 * 1024 * 1024 else {
            bannerMessage = "正文图片不得超过 5 MiB"
            return nil
        }
        isUploadingImage = true
        bannerMessage = nil
        defer { isUploadingImage = false }
        do {
            let result = try await service.uploadImage(
                data: data,
                fileName: fileName,
                mimeType: mimeType
            )
            return result.mediaAssetId
        }
        catch let error as CommunityError {
            if error.isUnauthorized {
                onUnauthorized()
                return nil
            }
            bannerMessage = error.userMessage
            return nil
        }
        catch is CancellationError {
            return nil
        }
        catch {
            bannerMessage = "图片上传失败，请稍后重试"
            return nil
        }
    }

    /// 本地校验：标题/正文必填、长度上限与图片数量。
    func validate() -> Bool {
        titleError = nil
        contentError = nil
        var valid = true
        let normalizedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if normalizedTitle.isEmpty {
            titleError = "请输入标题"
            valid = false
        }
        else if CommunityContentCodec.scalarCount(normalizedTitle) > maxTitleLength {
            titleError = "标题不能超过 \(maxTitleLength) 个字符"
            valid = false
        }
        let text = plainText.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            contentError = "请输入正文"
            valid = false
        }
        else if CommunityContentCodec.scalarCount(text) > CommunityContentCodec.maxContentLength {
            contentError = "正文不能超过 \(CommunityContentCodec.maxContentLength) 个字符"
            valid = false
        }
        else if imageCount > maxImageCount {
            contentError = "正文最多包含 \(maxImageCount) 张图片"
            valid = false
        }
        return valid
    }

    /// 提交创建/更新；成功返回服务端规范化后的帖子，失败保留输入并返回 nil。
    func submit() async -> CommunityPost? {
        guard !isSubmitting, !isUploadingImage, validate() else {
            return nil
        }
        guard let service else {
            bannerMessage = "登录服务尚未配置"
            return nil
        }
        let normalizedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedText = plainText.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedHTML = html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : html
        isSubmitting = true
        bannerMessage = nil
        defer { isSubmitting = false }
        do {
            let post: CommunityPost
            if let postID {
                post = try await service.updatePost(
                    id: postID,
                    category: category,
                    title: normalizedTitle,
                    content: normalizedText,
                    contentHTML: normalizedHTML
                )
            }
            else {
                post = try await service.createPost(
                    category: category,
                    title: normalizedTitle,
                    content: normalizedText,
                    contentHTML: normalizedHTML
                )
            }
            originalCategory = category
            originalTitle = title
            originalHTML = html
            return post
        }
        catch let error as CommunityError {
            if error.isUnauthorized {
                onUnauthorized()
                return nil
            }
            let fields = error.fieldErrors
            if let titleMessages = fields["title"], let first = titleMessages.first {
                titleError = first
            }
            if let contentMessages = fields["content"] ?? fields["contentHtml"], let first = contentMessages.first {
                contentError = first
            }
            if titleError == nil, contentError == nil {
                bannerMessage = error.userMessage
            }
            else if error.isConflict {
                bannerMessage = error.userMessage
            }
            return nil
        }
        catch is CancellationError {
            return nil
        }
        catch {
            bannerMessage = "保存失败，请稍后重试"
            return nil
        }
    }
}
