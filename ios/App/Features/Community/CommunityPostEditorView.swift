import Community
import DesignSystem
import PhotosUI
import SwiftUI
import UIKit

/// 帖子发布/编辑页面：分类 chip、标题、原生富文本编辑区、图片上传与未保存返回确认。
struct CommunityPostEditorView: View {
    let session: AppSession
    let postID: String?
    let initialCategory: CommunityCategory
    let imageStore: CommunityImageStore
    let onSaved: (CommunityPost) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var model: CommunityPostEditorModel
    @State private var bridge = CommunityRichTextEditorBridge()
    @State private var isShowingDiscard = false
    @State private var isShowingLinkPrompt = false
    @State private var linkInput = ""
    @State private var photoPickerItem: PhotosPickerItem?
    @State private var isLoadingPhoto = false
    @State private var localNotice: String?
    @FocusState private var isTitleFocused: Bool

    init(
        session: AppSession,
        postID: String?,
        initialCategory: CommunityCategory,
        imageStore: CommunityImageStore,
        onSaved: @escaping (CommunityPost) -> Void
    ) {
        self.session = session
        self.postID = postID
        self.initialCategory = initialCategory
        self.imageStore = imageStore
        self.onSaved = onSaved
        _model = State(initialValue: CommunityPostEditorModel(
            postID: postID,
            initialCategory: initialCategory,
            service: session.community,
            onUnauthorized: { @MainActor in
                session.handleSessionExpiry()
            }
        ))
    }

    var body: some View {
        ZStack {
            AirBackground()

            content
        }
        .safeAreaBar(edge: .top, spacing: 0) {
            GlassBackBar(backLabel: "返回", onBack: handleBack)
        }
        .safeAreaBar(edge: .bottom, spacing: 0) {
            if model.loadErrorMessage == nil, !model.isLoadingPost {
                submitBar
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .task {
            await model.loadIfNeeded()
        }
        .onChange(of: photoPickerItem) { _, item in
            guard let item else {
                return
            }
            Task {
                await handlePhotoSelection(item)
            }
        }
        .sheet(isPresented: $isShowingLinkPrompt) {
            linkPromptSheet
        }
        .qsConfirmationDialog(
            isPresented: $isShowingDiscard,
            title: "放弃编辑？",
            message: "当前修改尚未保存，返回后将丢失。",
            confirmTitle: "放弃编辑",
            isDestructive: true
        ) {
            dismiss()
        }
    }

    @ViewBuilder
    private var content: some View {
        if model.isLoadingPost {
            ScrollView {
                QsLoadingView("正在加载帖子…")
                    .frame(maxWidth: .infinity)
                    .padding(.top, 120)
            }
            .scrollIndicators(.hidden)
            .scrollEdgeEffectStyle(.soft, for: .top)
        }
        else if let loadError = model.loadErrorMessage {
            ScrollView {
                QsEmptyState(
                    title: "无法编辑帖子",
                    message: loadError,
                    systemImage: "exclamationmark.triangle",
                    actionTitle: "返回"
                ) {
                    dismiss()
                }
                .padding(.top, 80)
            }
            .scrollIndicators(.hidden)
            .scrollEdgeEffectStyle(.soft, for: .top)
        }
        else {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.xl) {
                    Text(model.isEditing ? "编辑帖子" : "发布帖子")
                        .font(AppTypography.largeTitle)
                        .foregroundStyle(AppColor.ink)
                        .accessibilityAddTraits(.isHeader)

                    noticeBanner

                    QsContentCard(padding: AppSpacing.cardPaddingHero) {
                        VStack(alignment: .leading, spacing: AppSpacing.xl) {
                            categorySection
                            titleField
                            bodyEditorSection
                        }
                    }
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.sm)
                .padding(.bottom, AppSpacing.xxl)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollIndicators(.hidden)
            .scrollEdgeEffectStyle(.soft, for: .top)
        }
    }

    @ViewBuilder
    private var noticeBanner: some View {
        if let localNotice {
            QsErrorBanner(localNotice, onDismiss: { self.localNotice = nil })
        }
        else if let banner = model.bannerMessage {
            QsErrorBanner(banner, onDismiss: { model.dismissBanner() })
        }
    }

    private var categorySection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            Text("分类")
                .font(AppTypography.fieldLabel)
                .foregroundStyle(AppColor.ink)

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: AppSpacing.sm),
                    GridItem(.flexible(), spacing: AppSpacing.sm),
                ],
                spacing: AppSpacing.sm
            ) {
                ForEach(CommunityCategory.allCases, id: \.self) { category in
                    categoryButton(category)
                }
            }
        }
    }

    private func categoryButton(_ category: CommunityCategory) -> some View {
        let isSelected = model.category == category
        return Button {
            model.updateCategory(category)
        } label: {
            HStack(spacing: AppSpacing.xs) {
                Text(category.title)
                    .font(AppTypography.secondary.weight(.medium))
                    .lineLimit(1)
                Spacer(minLength: 0)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .accessibilityHidden(true)
                }
            }
            .foregroundStyle(isSelected ? AppColor.brand : AppColor.ink)
            .padding(.horizontal, AppSpacing.md)
            .frame(minHeight: AppControlSize.minimumTouchTarget)
            .background(
                isSelected ? AppColor.brandWash : AppColor.tile,
                in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                    .strokeBorder(isSelected ? AppColor.brandBorder : AppColor.hair, lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(model.isSubmitting)
        .accessibilityLabel(category.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var titleField: some View {
        QsTextField(
            "标题",
            text: Binding(
                get: { model.title },
                set: { model.updateTitle($0) }
            ),
            placeholder: "一句话概括这条帖子",
            helperText: "\(model.titleScalarCount) / \(model.maxTitleLength)",
            errorMessage: model.titleError,
            isDisabled: model.isSubmitting,
            submitLabel: .next,
            focus: $isTitleFocused
        )
    }

    private var bodyEditorSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text("正文")
                .font(AppTypography.fieldLabel)
                .foregroundStyle(AppColor.ink)

            VStack(spacing: 0) {
                CommunityEditorToolbar(
                    bridge: bridge,
                    isDisabled: model.isSubmitting || model.isLoadingPost,
                    canAddImage: model.canAddImage,
                    isLoadingImage: model.isUploadingImage || isLoadingPhoto,
                    photoPickerItem: $photoPickerItem,
                    onLinkTap: {
                        linkInput = ""
                        isShowingLinkPrompt = true
                    }
                )

                Rectangle()
                    .fill(AppColor.hair)
                    .frame(height: 0.5)

                ZStack(alignment: .topLeading) {
                    CommunityRichTextEditor(
                        html: Binding(
                            get: { model.html },
                            set: { model.updateHTML($0) }
                        ),
                        isDisabled: model.isSubmitting || model.isLoadingPost,
                        bridge: bridge,
                        loadImage: { @Sendable assetID in
                            await imageStore.loadImage(assetID: assetID)
                            return await MainActor.run {
                                imageStore.image(for: assetID)
                            }
                        }
                    )
                    .frame(height: 300)

                    if model.html.isEmpty {
                        Text("输入正文…")
                            .font(AppTypography.body)
                            .foregroundStyle(AppColor.titanium2Text)
                            .padding(.leading, AppSpacing.md + 2)
                            .padding(.top, AppSpacing.md + 2)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
            }
            .background(
                AppColor.tile,
                in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                    .strokeBorder(model.contentError == nil ? AppColor.hair : AppColor.destructiveBorder, lineWidth: 1)
            }

            HStack(alignment: .center, spacing: AppSpacing.md) {
                if model.isUploadingImage || isLoadingPhoto {
                    HStack(spacing: AppSpacing.xs) {
                        ProgressView()
                            .controlSize(.mini)
                            .tint(AppColor.titanium)
                        Text("图片上传中…")
                            .font(AppTypography.captionSmall)
                            .foregroundStyle(AppColor.titanium)
                    }
                }
                Spacer(minLength: 0)
                Text("\(model.imageCount) / \(model.maxImageCount) 图")
                    .font(AppTypography.captionData)
                    .foregroundStyle(AppColor.titanium2Text)
                Text("\(model.contentScalarCount) / \(CommunityContentCodec.maxContentLength)")
                    .font(AppTypography.captionData)
                    .foregroundStyle(
                        model.contentScalarCount > CommunityContentCodec.maxContentLength
                            ? AppColor.destructive
                            : AppColor.titanium2Text
                    )
            }

            if let contentError = model.contentError {
                QsInlineError(contentError)
            }
        }
    }

    private var linkPromptSheet: some View {
        ZStack {
            AirBackground()

            VStack(spacing: 0) {
                QsSheetGrabber()

                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    Text("插入链接")
                        .font(AppTypography.pageTitle)
                        .foregroundStyle(AppColor.ink)

                    Text("对已选中的文字应用 http 或 https 链接；输入空内容可移除链接。")
                        .font(AppTypography.secondary)
                        .foregroundStyle(AppColor.titanium)
                        .fixedSize(horizontal: false, vertical: true)

                    QsTextField(
                        "链接地址",
                        text: $linkInput,
                        placeholder: "https://",
                        leadingSystemImage: "link",
                        submitLabel: .done
                    )

                    Spacer(minLength: 0)

                    HStack(spacing: AppSpacing.md) {
                        QsSecondaryButton("取消") {
                            isShowingLinkPrompt = false
                        }
                        QsPrimaryButton("应用链接") {
                            applyLink()
                        }
                    }
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.md)
                .padding(.bottom, AppSpacing.xl)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.hidden)
    }

    private var submitBar: some View {
        QsPrimaryButton(
            model.isEditing ? "保存修改" : "发布帖子",
            isLoading: model.isSubmitting,
            isDisabled: model.isSubmitting || model.isUploadingImage || isLoadingPhoto
        ) {
            submit()
        }
        .padding(.horizontal, AppSpacing.cardPaddingHero)
        .padding(.vertical, AppSpacing.sm)
    }

    private func handleBack() {
        if model.hasUnsavedChanges, !model.isSubmitting {
            isShowingDiscard = true
        }
        else if !model.isSubmitting {
            dismiss()
        }
    }

    private func applyLink() {
        let trimmed = linkInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            guard
                let url = URL(string: trimmed),
                let scheme = url.scheme?.lowercased(),
                scheme == "http" || scheme == "https"
            else {
                localNotice = "链接必须使用 http 或 https"
                isShowingLinkPrompt = false
                return
            }
        }
        bridge.setLink(trimmed)
        isShowingLinkPrompt = false
    }

    private func submit() {
        guard !model.isSubmitting, !model.isUploadingImage, !isLoadingPhoto else {
            return
        }
        Task {
            if let saved = await model.submit() {
                onSaved(saved)
            }
            else if model.titleError != nil {
                isTitleFocused = true
            }
        }
    }

    @MainActor
    private func handlePhotoSelection(_ item: PhotosPickerItem) async {
        defer {
            photoPickerItem = nil
            isLoadingPhoto = false
        }
        isLoadingPhoto = true
        localNotice = nil
        do {
            guard let original = try await item.loadTransferable(type: Data.self) else {
                localNotice = "无法读取所选图片，请重试"
                return
            }
            let prepared = try Self.prepareImageUpload(original)
            let assetID = await model.uploadImage(
                data: prepared.data,
                fileName: prepared.fileName,
                mimeType: prepared.mimeType
            )
            if let assetID {
                bridge.insertImage(assetID: assetID, alt: prepared.fileName)
            }
        }
        catch let error as PhotoPreparationError {
            localNotice = error.message
        }
        catch is CancellationError {
            return
        }
        catch {
            localNotice = "无法读取所选图片，请重试"
        }
    }

    /// 将相册数据准备为服务端接受的 JPEG/PNG/WebP：已支持的格式原样上传，
    /// HEIC/HEIF 等格式本地转码为 JPEG（必要时降低质量直到 5 MiB 内）。
    private static func prepareImageUpload(_ original: Data) throws -> PreparedImage {
        let maxBytes = 5 * 1024 * 1024
        if let detected = detectMimeType(original), original.count <= maxBytes {
            let ext: String
            switch detected {
            case "image/png": ext = "png"
            case "image/webp": ext = "webp"
            default: ext = "jpg"
            }
            return PreparedImage(
                data: original,
                fileName: "image-\(UUID().uuidString.prefix(8).lowercased()).\(ext)",
                mimeType: detected
            )
        }
        guard let image = UIImage(data: original) else {
            throw PhotoPreparationError(message: "所选图片格式无法识别，仅支持 JPEG、PNG、WebP")
        }
        for quality in [0.85, 0.7, 0.55, 0.4, 0.25] {
            if let data = image.jpegData(compressionQuality: quality), data.count <= maxBytes {
                return PreparedImage(
                    data: data,
                    fileName: "image-\(UUID().uuidString.prefix(8).lowercased()).jpg",
                    mimeType: "image/jpeg"
                )
            }
        }
        throw PhotoPreparationError(message: "图片压缩后仍超过 5 MiB，请换一张图片")
    }

    private static func detectMimeType(_ data: Data) -> String? {
        let bytes = [UInt8](data.prefix(12))
        if bytes.count >= 3, bytes[0] == 0xFF, bytes[1] == 0xD8, bytes[2] == 0xFF {
            return "image/jpeg"
        }
        if bytes.count >= 8, bytes[0] == 0x89, bytes[1] == 0x50, bytes[2] == 0x4E, bytes[3] == 0x47 {
            return "image/png"
        }
        if bytes.count >= 12,
           bytes[0] == 0x52, bytes[1] == 0x49, bytes[2] == 0x46, bytes[3] == 0x46,
           bytes[8] == 0x57, bytes[9] == 0x45, bytes[10] == 0x42, bytes[11] == 0x50
        {
            return "image/webp"
        }
        return nil
    }
}

private struct PreparedImage {
    let data: Data
    let fileName: String
    let mimeType: String
}

private struct PhotoPreparationError: Error {
    let message: String
}

/// 编辑器格式工具栏：横向滚动图标按钮，选中样式用品牌绿浅底表达。
private struct CommunityEditorToolbar: View {
    let bridge: CommunityRichTextEditorBridge
    let isDisabled: Bool
    let canAddImage: Bool
    let isLoadingImage: Bool
    @Binding var photoPickerItem: PhotosPickerItem?
    let onLinkTap: () -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: AppSpacing.xs) {
                inlineButton(icon: "bold", label: "加粗", isActive: bridge.isBold) {
                    bridge.perform(.toggleBold)
                }
                inlineButton(icon: "italic", label: "斜体", isActive: bridge.isItalic) {
                    bridge.perform(.toggleItalic)
                }
                inlineButton(icon: "strikethrough", label: "删除线", isActive: bridge.isStrikethrough) {
                    bridge.perform(.toggleStrikethrough)
                }

                divider

                textButton("H2", label: "二级标题", isActive: bridge.blockStyle == .heading2) {
                    bridge.perform(.setBlock(.heading2))
                }
                textButton("H3", label: "三级标题", isActive: bridge.blockStyle == .heading3) {
                    bridge.perform(.setBlock(.heading3))
                }
                textButton("正文", label: "正文段落", isActive: bridge.blockStyle == .paragraph) {
                    bridge.perform(.setBlock(.paragraph))
                }

                divider

                inlineButton(icon: "list.bullet", label: "无序列表", isActive: bridge.blockStyle == .bulletList) {
                    bridge.perform(.setBlock(.bulletList))
                }
                inlineButton(icon: "list.number", label: "有序列表", isActive: bridge.blockStyle == .orderedList) {
                    bridge.perform(.setBlock(.orderedList))
                }
                inlineButton(icon: "text.quote", label: "引用", isActive: bridge.blockStyle == .quote) {
                    bridge.perform(.setBlock(.quote))
                }

                divider

                inlineButton(
                    icon: "link",
                    label: "插入链接",
                    isActive: false,
                    isButtonDisabled: isDisabled || !bridge.hasSelection
                ) {
                    onLinkTap()
                }

                PhotosPicker(
                    selection: $photoPickerItem,
                    matching: .images,
                    photoLibrary: .shared()
                ) {
                    Group {
                        if isLoadingImage {
                            ProgressView()
                                .controlSize(.small)
                                .tint(AppColor.titanium)
                        }
                        else {
                            Image(systemName: "photo.on.rectangle")
                                .font(.system(size: 16, weight: .medium))
                        }
                    }
                    .foregroundStyle(canAddImage ? AppColor.ink : AppColor.titanium2)
                    .frame(
                        width: AppControlSize.minimumTouchTarget,
                        height: AppControlSize.minimumTouchTarget
                    )
                    .contentShape(Rectangle())
                }
                .disabled(isDisabled || !canAddImage)
                .accessibilityLabel("插入图片")
            }
            .padding(.horizontal, AppSpacing.xs)
        }
        .scrollIndicators(.hidden)
        .frame(height: 48)
    }

    private var divider: some View {
        Rectangle()
            .fill(AppColor.hair)
            .frame(width: 1, height: 22)
            .padding(.horizontal, 2)
            .accessibilityHidden(true)
    }

    private func inlineButton(
        icon: String,
        label: String,
        isActive: Bool,
        isButtonDisabled: Bool? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(isActive ? AppColor.brand : AppColor.ink)
                .frame(
                    width: AppControlSize.minimumTouchTarget,
                    height: AppControlSize.minimumTouchTarget
                )
                .background(
                    isActive ? AppColor.brandWash : Color.clear,
                    in: RoundedRectangle(cornerRadius: AppRadius.small, style: .continuous)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled((isButtonDisabled ?? false) || isDisabled)
        .opacity((isButtonDisabled ?? false) || isDisabled ? 0.45 : 1)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    private func textButton(
        _ title: String,
        label: String,
        isActive: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(AppTypography.caption.weight(.semibold))
                .foregroundStyle(isActive ? AppColor.brand : AppColor.ink)
                .padding(.horizontal, AppSpacing.sm)
                .frame(minWidth: AppControlSize.minimumTouchTarget, minHeight: AppControlSize.minimumTouchTarget)
                .background(
                    isActive ? AppColor.brandWash : Color.clear,
                    in: RoundedRectangle(cornerRadius: AppRadius.small, style: .continuous)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.45 : 1)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}
