import DesignSystem
import Networking
import PhotosUI
import SwiftUI
import UIKit

/// 销售订单写操作本地图片准备结果（上传数据、文件名、MIME 与本地预览）。
struct SalesOrderPreparedImage {
    let data: Data
    let fileName: String
    let mimeType: String
    let image: UIImage
}

/// 图片准备失败（携带用户可读文案）。
struct SalesOrderImagePreparationError: Error {
    let message: String

    init(_ message: String) {
        self.message = message
    }
}

/// 销售订单签收单/收款凭证图片准备：支持格式原样上传；HEIC 等转 JPEG 并逐级压缩到 10 MiB 内。
enum SalesOrderImagePreparation {
    static let maxBytes = SalesOrderDocumentUploadRequest.maxUploadBytes

    static func prepare(_ original: Data) throws -> SalesOrderPreparedImage {
        if let detected = detectMimeType(original), original.count <= maxBytes, let image = UIImage(data: original) {
            let ext: String
            switch detected {
            case "image/png": ext = "png"
            case "image/webp": ext = "webp"
            default: ext = "jpg"
            }
            return SalesOrderPreparedImage(
                data: original,
                fileName: "sales-order-\(UUID().uuidString.prefix(8).lowercased()).\(ext)",
                mimeType: detected,
                image: image
            )
        }
        guard let image = UIImage(data: original) else {
            throw SalesOrderImagePreparationError("所选图片格式无法识别，仅支持 JPEG、PNG、WebP")
        }
        for quality in [0.85, 0.7, 0.55, 0.4, 0.25] {
            if let data = image.jpegData(compressionQuality: quality), data.count <= maxBytes {
                return SalesOrderPreparedImage(
                    data: data,
                    fileName: "sales-order-\(UUID().uuidString.prefix(8).lowercased()).jpg",
                    mimeType: "image/jpeg",
                    image: image
                )
            }
        }
        throw SalesOrderImagePreparationError("图片压缩后仍超过 10 MiB，请换一张图片")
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
           bytes[8] == 0x57, bytes[9] == 0x45, bytes[10] == 0x42, bytes[11] == 0x50 {
            return "image/webp"
        }
        return nil
    }
}

/// 销售订单写操作自适应高度底部抽屉：固定标题区 + 独立滚动内容 + 吸底操作栏。
struct SalesOrderActionSheetScaffold<Content: View, Footer: View>: View {
    private let title: String
    private let subtitle: String?
    private let isCloseDisabled: Bool
    private let maxContentHeight: CGFloat
    private let maxSheetHeight: CGFloat
    private let onClose: () -> Void
    private let content: Content
    private let footer: Footer

    @State private var headerHeight: CGFloat = 110
    @State private var contentHeight: CGFloat = 320
    @State private var footerHeight: CGFloat = 76
    /// 延迟到布局完成后再提交给系统的高度；异步详情从加载态切到内容后直接同步改
    /// detent 会被 SwiftUI 丢弃，改为下一轮主线程更新才能稳定撑开抽屉。
    @State private var detentHeight: CGFloat = 506

    init(
        title: String,
        subtitle: String? = nil,
        isCloseDisabled: Bool = false,
        maxContentHeight: CGFloat = 520,
        maxSheetHeight: CGFloat = 760,
        onClose: @escaping () -> Void,
        @ViewBuilder content: () -> Content,
        @ViewBuilder footer: () -> Footer
    ) {
        self.title = title
        self.subtitle = subtitle
        self.isCloseDisabled = isCloseDisabled
        self.maxContentHeight = maxContentHeight
        self.maxSheetHeight = maxSheetHeight
        self.onClose = onClose
        self.content = content()
        self.footer = footer()
    }

    private var visibleContentHeight: CGFloat {
        min(max(contentHeight, 1), maxContentHeight)
    }

    private var sheetHeight: CGFloat {
        min(headerHeight + visibleContentHeight + footerHeight, maxSheetHeight)
    }

    var body: some View {
        ZStack {
            AirBackground()

            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    QsSheetGrabber()
                    QsSheetHeader(
                        title: title,
                        subtitle: subtitle,
                        isCloseDisabled: isCloseDisabled,
                        onClose: onClose
                    )
                }
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.height
                } action: { newValue in
                    if abs(newValue - headerHeight) > 0.5 {
                        headerHeight = newValue
                    }
                }

                ScrollView {
                    content
                        .onGeometryChange(for: CGFloat.self) { proxy in
                            proxy.size.height
                        } action: { newValue in
                            if abs(newValue - contentHeight) > 0.5 {
                                contentHeight = newValue
                            }
                        }
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .frame(height: visibleContentHeight)

                footer
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.height
                    } action: { newValue in
                        if abs(newValue - footerHeight) > 0.5 {
                            footerHeight = newValue
                        }
                    }
            }
        }
        .onChange(of: sheetHeight, initial: true) { _, newHeight in
            Task { @MainActor in
                await Task.yield()
                guard abs(detentHeight - newHeight) > 0.5 else { return }
                detentHeight = newHeight
            }
        }
        .presentationDetents([.height(detentHeight)])
        .presentationDragIndicator(.hidden)
        .interactiveDismissDisabled(isCloseDisabled)
    }
}

/// 销售订单写操作多行文本框：tile 表面、聚焦品牌绿描边、超限危险红描边。
struct SalesOrderActionTextArea: View {
    let placeholder: String
    @Binding var text: String
    let maxLength: Int
    var minHeight: CGFloat = 96
    var isDisabled: Bool = false

    @FocusState private var isFocused: Bool

    private var exceedsLimit: Bool {
        text.unicodeScalars.count > maxLength
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if text.isEmpty {
                Text(placeholder)
                    .font(AppTypography.body)
                    .foregroundStyle(AppColor.titanium2Text)
                    .padding(.horizontal, AppSpacing.md)
                    .padding(.vertical, AppSpacing.md)
                    .allowsHitTesting(false)
            }

            TextEditor(text: $text)
                .font(AppTypography.body)
                .foregroundStyle(AppColor.ink)
                .scrollContentBackground(.hidden)
                .background(Color.clear)
                .focused($isFocused)
                .disabled(isDisabled)
                .padding(.horizontal, AppSpacing.xs)
                .padding(.vertical, AppSpacing.xs)
                .frame(minHeight: minHeight)
        }
        .background(
            AppColor.tile,
            in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                .strokeBorder(
                    exceedsLimit ? AppColor.destructive : (isFocused ? AppColor.brand : AppColor.hair),
                    lineWidth: (isFocused || exceedsLimit) ? 1.5 : 1
                )
        }
        .opacity(isDisabled ? 0.55 : 1)
        .accessibilityLabel(placeholder)
    }
}

/// 字段标签 + 右侧字数统计（超限转危险红）。
struct SalesOrderActionFieldHeader: View {
    let title: String
    let count: Int?
    let maxLength: Int?
    var isRequired: Bool = false

    private var countColor: Color {
        guard let count, let maxLength else {
            return AppColor.titanium2Text
        }
        return count > maxLength ? AppColor.destructive : AppColor.titanium2Text
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            HStack(spacing: AppSpacing.xs) {
                Text(title)
                    .font(AppTypography.fieldLabel)
                    .foregroundStyle(AppColor.ink)
                if isRequired {
                    Text("*")
                        .font(AppTypography.fieldLabel)
                        .foregroundStyle(AppColor.destructive)
                        .accessibilityHidden(true)
                }
            }

            Spacer(minLength: 0)

            if let count, let maxLength {
                Text("\(count)/\(maxLength)")
                    .font(AppTypography.caption.monospacedDigit())
                    .foregroundStyle(countColor)
                    .accessibilityLabel("已输入 \(count) 个字符，最多 \(maxLength) 个")
            }
        }
    }
}

/// 销售订单单据图片选择/上传区域：单张图片，上传中展示进度，上传成功展示缩略图与移除按钮。
struct SalesOrderImageField: View {
    let title: String
    let image: SalesOrderPreparedImage?
    let isUploaded: Bool
    let isUploading: Bool
    let isDisabled: Bool
    let errorMessage: String?
    let onPick: (PhotosPickerItem) async -> Void
    let onRemove: () -> Void

    @State private var pickerItem: PhotosPickerItem?

    private var isLocked: Bool {
        isDisabled || isUploading
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            SalesOrderActionFieldHeader(
                title: title,
                count: nil,
                maxLength: nil,
                isRequired: true
            )

            Text("仅支持 1 张图片（JPEG、PNG、WebP），单张不超过 10 MiB。")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
                .fixedSize(horizontal: false, vertical: true)

            if let image {
                HStack(alignment: .center, spacing: AppSpacing.md) {
                    Image(uiImage: image.image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 64, height: 64)
                        .clipShape(RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                                .strokeBorder(AppColor.hair, lineWidth: 0.75)
                        }
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(image.fileName)
                            .font(AppTypography.secondary.weight(.medium))
                            .foregroundStyle(AppColor.ink)
                            .lineLimit(1)
                            .truncationMode(.middle)

                        if isUploading {
                            HStack(spacing: AppSpacing.xs) {
                                ProgressView()
                                    .controlSize(.mini)
                                    .tint(AppColor.titanium)
                                Text("正在上传…")
                                    .font(AppTypography.caption)
                                    .foregroundStyle(AppColor.titanium)
                            }
                        }
                        else if isUploaded {
                            Text("已上传")
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.brand)
                        }
                        else {
                            Text("等待重新上传")
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.warning)
                        }
                    }

                    Spacer(minLength: 0)

                    Button("移除", role: .destructive) {
                        onRemove()
                    }
                    .font(AppTypography.caption.weight(.medium))
                    .foregroundStyle(AppColor.destructive)
                    .disabled(isLocked)
                    .frame(minHeight: AppControlSize.minimumTouchTarget)
                }
                .padding(AppSpacing.md)
                .background(
                    AppColor.tile,
                    in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                )
            }
            else {
                PhotosPicker(
                    selection: $pickerItem,
                    matching: .images,
                    photoLibrary: .shared()
                ) {
                    HStack(spacing: AppSpacing.sm) {
                        if isUploading {
                            ProgressView()
                                .controlSize(.small)
                                .tint(AppColor.titanium)
                        }
                        else {
                            Image(systemName: "photo.badge.plus")
                                .font(.system(size: 15, weight: .semibold))
                        }
                        Text(isUploading ? "正在准备图片…" : "选择\(title)")
                            .font(AppTypography.secondary.weight(.medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .foregroundStyle(isLocked ? AppColor.titanium2 : AppColor.brand)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(
                        AppColor.surface.opacity(0.6),
                        in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                            .strokeBorder(
                                isLocked ? AppColor.hair : AppColor.brandBorder,
                                style: StrokeStyle(lineWidth: 1, dash: [5, 4])
                            )
                    }
                    .contentShape(Rectangle())
                }
                .disabled(isLocked)
                .accessibilityLabel("选择\(title)")
            }

            if let errorMessage, !errorMessage.isEmpty {
                QsInlineError(errorMessage)
            }
        }
        .task(id: pickerItem) {
            guard let pickerItem else { return }
            await onPick(pickerItem)
            self.pickerItem = nil
        }
    }
}
