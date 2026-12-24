import Community
import DesignSystem
import Observation
import SwiftUI
import UIKit

/// 编辑器块样式；与社区正文块模型对应。
enum CommunityEditorBlockStyle: String, Sendable {
    case paragraph
    case heading2
    case heading3
    case quote
    case bulletList
    case orderedList
}

/// 编辑器工具栏动作。
enum CommunityEditorAction: Sendable {
    case toggleBold
    case toggleItalic
    case toggleStrikethrough
    case setBlock(CommunityEditorBlockStyle)
}

/// SwiftUI 工具栏与 UIKit 文本编辑器之间的桥接状态。
@MainActor
@Observable
final class CommunityRichTextEditorBridge {
    weak var coordinator: CommunityRichTextCoordinator?
    var isBold = false
    var isItalic = false
    var isStrikethrough = false
    var blockStyle: CommunityEditorBlockStyle = .paragraph
    var hasSelection = false

    func perform(_ action: CommunityEditorAction) {
        coordinator?.apply(action)
    }

    func setLink(_ urlString: String) {
        coordinator?.applyLink(urlString)
    }

    func insertImage(assetID: String, alt: String?) {
        coordinator?.insertImage(assetID: assetID, alt: alt)
    }
}

private extension NSAttributedString.Key {
    static let qsBlockStyle = NSAttributedString.Key("com.qianshu.community.blockStyle")
    static let qsBold = NSAttributedString.Key("com.qianshu.community.bold")
    static let qsItalic = NSAttributedString.Key("com.qianshu.community.italic")
    static let qsStrike = NSAttributedString.Key("com.qianshu.community.strike")
}

/// 正文图片附件：携带服务端媒体资产 ID，用于序列化回 `data-community-asset-id`。
final class CommunityEditorImageAttachment: NSTextAttachment {
    let assetID: String
    let alt: String?

    init(assetID: String, alt: String?, image: UIImage? = nil) {
        self.assetID = assetID
        self.alt = alt
        super.init(data: nil, ofType: nil)
        self.image = image ?? Self.placeholderImage()
        self.bounds = Self.bounds(for: self.image ?? Self.placeholderImage())
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    static func placeholderImage() -> UIImage {
        let size = CGSize(width: 220, height: 120)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { context in
            UIColor(AppColor.tile).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.preferredFont(forTextStyle: .footnote),
                .foregroundColor: UIColor(AppColor.titanium),
            ]
            let text = NSAttributedString(string: "图片", attributes: attributes)
            let textSize = text.size()
            text.draw(at: CGPoint(
                x: (size.width - textSize.width) / 2,
                y: (size.height - textSize.height) / 2
            ))
        }
    }

    static func bounds(for image: UIImage) -> CGRect {
        let maxWidth: CGFloat = 280
        let maxHeight: CGFloat = 220
        guard image.size.width > 0, image.size.height > 0 else {
            return CGRect(x: 0, y: 0, width: 220, height: 120)
        }
        let scale = min(maxWidth / image.size.width, maxHeight / image.size.height, 1)
        return CGRect(
            x: 0,
            y: 0,
            width: floor(image.size.width * scale),
            height: floor(image.size.height * scale)
        )
    }
}


/// 列表前导标记附件：iOS UITextView 不渲染 NSTextList，使用附件自行绘制 • / 1.
final class CommunityListMarkerAttachment: NSTextAttachment {
    let ordered: Bool
    let number: Int

    init(ordered: Bool, number: Int) {
        self.ordered = ordered
        self.number = number
        super.init(data: nil, ofType: nil)
        self.image = Self.image(ordered: ordered, number: number)
        self.bounds = CGRect(x: 0, y: -3, width: 24, height: 20)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private static func image(ordered: Bool, number: Int) -> UIImage {
        let size = CGSize(width: 24, height: 20)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in
            let text = ordered ? "\(number)." : "•"
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.preferredFont(forTextStyle: .callout),
                .foregroundColor: UIColor(AppColor.titanium),
            ]
            let string = NSAttributedString(string: text, attributes: attributes)
            let textSize = string.size()
            let x: CGFloat = ordered ? max(0, size.width - textSize.width - 2) : 6
            string.draw(at: CGPoint(x: x, y: (size.height - textSize.height) / 2))
        }
    }
}

/// 原生富文本编辑器（UITextView 封装）：支持粗体、斜体、删除线、H2/H3、列表、引用、链接与图片。
///
/// 使用自定义属性保存内联样式与块样式，避免依赖字体特征反推；序列化统一交给
/// `CommunityContentCodec` 输出服务端白名单 HTML。外部 `html` 变化时才重建文本，
/// 用户输入不会触发光标重置。
struct CommunityRichTextEditor: UIViewRepresentable {
    @Binding var html: String
    let isDisabled: Bool
    let bridge: CommunityRichTextEditorBridge
    let loadImage: @Sendable (String) async -> UIImage?

    func makeCoordinator() -> CommunityRichTextCoordinator {
        CommunityRichTextCoordinator(self)
    }

    func makeUIView(context: Context) -> UITextView {
        let textView = UITextView()
        // 使用 TextKit 1 布局管理器，保证 NSTextList 列表标记与附件图片渲染一致。
        _ = textView.layoutManager
        textView.delegate = context.coordinator
        textView.backgroundColor = .clear
        textView.textColor = UIColor(AppColor.ink)
        textView.textContainerInset = UIEdgeInsets(
            top: AppSpacing.md,
            left: AppSpacing.md,
            bottom: AppSpacing.md,
            right: AppSpacing.md
        )
        textView.textContainer.lineFragmentPadding = 0
        textView.isScrollEnabled = true
        textView.alwaysBounceVertical = true
        textView.showsVerticalScrollIndicator = false
        textView.showsHorizontalScrollIndicator = false
        textView.keyboardDismissMode = .interactive
        textView.isEditable = !isDisabled
        textView.isSelectable = true
        textView.autocorrectionType = .default
        textView.autocapitalizationType = .sentences
        textView.accessibilityLabel = "正文"
        context.coordinator.textView = textView
        context.coordinator.bridge = bridge
        bridge.coordinator = context.coordinator
        context.coordinator.setText(html)
        return textView
    }

    func updateUIView(_ uiView: UITextView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.bridge = bridge
        bridge.coordinator = context.coordinator
        uiView.isEditable = !isDisabled
        if isDisabled {
            uiView.resignFirstResponder()
        }
        if html != context.coordinator.lastEmittedHTML {
            context.coordinator.setText(html)
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 320, height: proposal.height ?? 300)
    }
}

/// UIKit 编辑器协调器：负责富文本属性切换、外部 HTML 加载、输入序列化与图片附件加载。
@MainActor
final class CommunityRichTextCoordinator: NSObject, UITextViewDelegate {
    var parent: CommunityRichTextEditor
    weak var textView: UITextView?
    weak var bridge: CommunityRichTextEditorBridge?
    private(set) var lastEmittedHTML = ""
    private var isApplyingContent = false
    private var imageLoadTasks: [String: Task<Void, Never>] = [:]

    init(_ parent: CommunityRichTextEditor) {
        self.parent = parent
    }

    // MARK: - 外部内容加载与序列化

    /// 从外部 HTML 重建编辑器内容（初始加载/编辑页回填/重置）。
    func setText(_ html: String) {
        guard let textView else {
            return
        }
        isApplyingContent = true
        defer { isApplyingContent = false }
        let document = CommunityContentCodec.parse(html: html, fallbackPlainText: "")
        let attributed = attributedString(from: document)
        textView.textStorage.setAttributedString(attributed)
        // 记录外部传入的原始 HTML，避免服务端排版差异导致 updateUIView 反复重建内容与重置光标。
        lastEmittedHTML = html
        if attributed.length > 0 {
            let end = attributed.length
            textView.selectedRange = NSRange(location: end, length: 0)
        }
        else {
            textView.selectedRange = NSRange(location: 0, length: 0)
            textView.typingAttributes = attributes(
                blockStyle: .paragraph,
                bold: false,
                italic: false,
                strike: false,
                link: nil
            )
        }
        textView.invalidateIntrinsicContentSize()
        textView.layoutIfNeeded()
        syncBridgeState()
    }

    private func attributedString(from document: CommunityContentDocument) -> NSAttributedString {
        let output = NSMutableAttributedString()
        for block in document.blocks {
            switch block {
            case .paragraph(let runs):
                appendRuns(runs, blockStyle: .paragraph, to: output)
                appendNewline(blockStyle: .paragraph, to: output)

            case .heading(let level, let runs):
                let style: CommunityEditorBlockStyle = level == 2 ? .heading2 : .heading3
                appendRuns(runs, blockStyle: style, to: output)
                appendNewline(blockStyle: style, to: output)

            case .quote(let runs):
                appendRuns(runs, blockStyle: .quote, to: output)
                appendNewline(blockStyle: .quote, to: output)

            case .bulletList(let items):
                for (index, item) in items.enumerated() {
                    appendListMarker(ordered: false, number: index + 1, blockStyle: .bulletList, to: output)
                    appendRuns(item, blockStyle: .bulletList, to: output)
                    appendNewline(blockStyle: .bulletList, to: output)
                }

            case .orderedList(let items):
                for (index, item) in items.enumerated() {
                    appendListMarker(ordered: true, number: index + 1, blockStyle: .orderedList, to: output)
                    appendRuns(item, blockStyle: .orderedList, to: output)
                    appendNewline(blockStyle: .orderedList, to: output)
                }

            case .image(let assetID, let alt):
                let attachment = CommunityEditorImageAttachment(assetID: assetID, alt: alt)
                var attrs = attributes(
                    blockStyle: .paragraph,
                    bold: false,
                    italic: false,
                    strike: false,
                    link: nil
                )
                attrs[.attachment] = attachment
                output.append(NSAttributedString(string: "\u{FFFC}", attributes: attrs))
                appendNewline(blockStyle: .paragraph, to: output)
                startLoadingImage(for: attachment)
            }
        }
        // 移除最后一个换行，避免空尾段；文本为空时不保留任何字符。
        if output.length > 0, output.string.hasSuffix("\n") {
            output.deleteCharacters(in: NSRange(location: output.length - 1, length: 1))
        }
        return output
    }

    private func appendRuns(
        _ runs: [CommunityInlineRun],
        blockStyle: CommunityEditorBlockStyle,
        to output: NSMutableAttributedString
    ) {
        for run in runs {
            // U+2028 表示段内硬换行，与段落分隔 \n 区分，序列化时还原为 <br />。
            let text = run.text
                .replacingOccurrences(of: "\n", with: "\u{2028}")
            guard !text.isEmpty else {
                continue
            }
            let attrs = attributes(
                blockStyle: blockStyle,
                bold: run.isBold,
                italic: run.isItalic,
                strike: run.isStrikethrough,
                link: run.link
            )
            output.append(NSAttributedString(string: text, attributes: attrs))
        }
    }

    private func appendNewline(
        blockStyle: CommunityEditorBlockStyle,
        to output: NSMutableAttributedString
    ) {
        let attrs = attributes(
            blockStyle: blockStyle,
            bold: false,
            italic: false,
            strike: false,
            link: nil
        )
        output.append(NSAttributedString(string: "\n", attributes: attrs))
    }

    private func appendListMarker(
        ordered: Bool,
        number: Int,
        blockStyle: CommunityEditorBlockStyle,
        to output: NSMutableAttributedString
    ) {
        let marker = CommunityListMarkerAttachment(ordered: ordered, number: number)
        var attrs = attributes(
            blockStyle: blockStyle,
            bold: false,
            italic: false,
            strike: false,
            link: nil
        )
        attrs[.attachment] = marker
        output.append(NSAttributedString(string: "\u{FFFC}", attributes: attrs))
    }

    private func attributes(
        blockStyle: CommunityEditorBlockStyle,
        bold: Bool,
        italic: Bool,
        strike: Bool,
        link: String?
    ) -> [NSAttributedString.Key: Any] {
        var attrs: [NSAttributedString.Key: Any] = [
            .qsBlockStyle: blockStyle.rawValue,
            .qsBold: NSNumber(value: bold),
            .qsItalic: NSNumber(value: italic),
            .qsStrike: NSNumber(value: strike),
            .font: font(blockStyle: blockStyle, bold: bold, italic: italic),
            .paragraphStyle: paragraphStyle(for: blockStyle),
        ]
        let color: UIColor
        if blockStyle == .quote {
            color = UIColor(AppColor.titanium)
        }
        else if link != nil {
            color = UIColor(AppColor.brand)
        }
        else {
            color = UIColor(AppColor.ink)
        }
        attrs[.foregroundColor] = color
        if strike {
            attrs[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
            attrs[.strikethroughColor] = color
        }
        if let link, let url = URL(string: link) {
            attrs[.link] = url
            attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue
        }
        return attrs
    }

    private func font(
        blockStyle: CommunityEditorBlockStyle,
        bold: Bool,
        italic: Bool
    ) -> UIFont {
        let base: UIFont
        let isHeading: Bool
        switch blockStyle {
        case .heading2:
            base = UIFont.preferredFont(forTextStyle: .title2)
            isHeading = true
        case .heading3:
            base = UIFont.preferredFont(forTextStyle: .title3)
            isHeading = true
        default:
            base = UIFont.preferredFont(forTextStyle: .callout)
            isHeading = false
        }
        var traits: UIFontDescriptor.SymbolicTraits = []
        if bold || isHeading {
            traits.insert(.traitBold)
        }
        if italic {
            traits.insert(.traitItalic)
        }
        guard !traits.isEmpty, let descriptor = base.fontDescriptor.withSymbolicTraits(traits) else {
            return base
        }
        return UIFont(descriptor: descriptor, size: base.pointSize)
    }

    private func paragraphStyle(for blockStyle: CommunityEditorBlockStyle) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 4
        style.paragraphSpacing = 8
        switch blockStyle {
        case .paragraph:
            break
        case .heading2:
            style.paragraphSpacingBefore = 10
        case .heading3:
            style.paragraphSpacingBefore = 8
        case .quote:
            style.firstLineHeadIndent = 12
            style.headIndent = 12
            style.paragraphSpacingBefore = 6
        case .bulletList, .orderedList:
            style.firstLineHeadIndent = 0
            style.headIndent = 24
        }
        return style
    }

    /// 将当前 attributed string 序列化为服务端白名单 HTML。
    func currentHTML() -> String {
        guard let storage = textView?.textStorage else {
            return ""
        }
        return CommunityContentCodec.html(from: document(from: storage))
    }

    private func document(from storage: NSAttributedString) -> CommunityContentDocument {
        let string = storage.string as NSString
        guard string.length > 0 else {
            return CommunityContentDocument()
        }
        var blocks: [CommunityContentBlock] = []
        var pendingListStyle: CommunityEditorBlockStyle?
        var pendingListItems: [[CommunityInlineRun]] = []

        func flushList() {
            guard !pendingListItems.isEmpty, let style = pendingListStyle else {
                pendingListStyle = nil
                pendingListItems = []
                return
            }
            if style == .orderedList {
                blocks.append(.orderedList(pendingListItems))
            }
            else {
                blocks.append(.bulletList(pendingListItems))
            }
            pendingListStyle = nil
            pendingListItems = []
        }

        func appendTextBlock(_ runs: [CommunityInlineRun], style: CommunityEditorBlockStyle) {
            guard Self.hasVisibleContent(runs) else {
                return
            }
            switch style {
            case .heading2:
                blocks.append(.heading(level: 2, runs))
            case .heading3:
                blocks.append(.heading(level: 3, runs))
            case .quote:
                blocks.append(.quote(runs))
            case .paragraph, .bulletList, .orderedList:
                blocks.append(.paragraph(runs))
            }
        }

        var cursor = 0
        while cursor < string.length {
            let paragraphRange = string.paragraphRange(for: NSRange(location: cursor, length: 0))
            var contentRange = paragraphRange
            if contentRange.length > 0,
               contentRange.location + contentRange.length - 1 < string.length,
               string.character(at: contentRange.location + contentRange.length - 1) == 10
            {
                contentRange.length -= 1
            }
            let style = blockStyle(in: storage, at: contentRange.length > 0 ? contentRange.location : paragraphRange.location)

            var pieces: [(run: CommunityInlineRun?, assetID: String?, alt: String?)] = []
            if contentRange.length > 0 {
                storage.enumerateAttributes(in: contentRange, options: []) { attrs, range, _ in
                    let substring = string.substring(with: range)
                    if attrs[.attachment] is CommunityListMarkerAttachment {
                        // 列表前导标记由块样式恢复，不进入正文文本。
                    }
                    else if let attachment = attrs[.attachment] as? CommunityEditorImageAttachment {
                        pieces.append((nil, attachment.assetID, attachment.alt))
                    }
                    else if !substring.isEmpty {
                        let text = substring.replacingOccurrences(of: "\u{2028}", with: "\n")
                        let bold = (attrs[.qsBold] as? NSNumber)?.boolValue ?? false
                        let italic = (attrs[.qsItalic] as? NSNumber)?.boolValue ?? false
                        let strike = (attrs[.qsStrike] as? NSNumber)?.boolValue ?? false
                        let link: String?
                        if let url = attrs[.link] as? URL {
                            link = url.absoluteString
                        }
                        else if let linkString = attrs[.link] as? String {
                            link = linkString
                        }
                        else {
                            link = nil
                        }
                        pieces.append((
                            CommunityInlineRun(
                                text: text,
                                isBold: bold,
                                isItalic: italic,
                                isStrikethrough: strike,
                                link: link
                            ),
                            nil,
                            nil
                        ))
                    }
                }
            }

            if style == .bulletList || style == .orderedList {
                var itemRuns: [CommunityInlineRun] = []
                var imagesInItem: [(String, String?)] = []
                for piece in pieces {
                    if let run = piece.run {
                        itemRuns.append(run)
                    }
                    else if let assetID = piece.assetID {
                        imagesInItem.append((assetID, piece.alt))
                    }
                }
                if Self.hasVisibleContent(itemRuns) {
                    if pendingListStyle != style {
                        flushList()
                        pendingListStyle = style
                    }
                    pendingListItems.append(itemRuns)
                }
                if !imagesInItem.isEmpty {
                    flushList()
                    for image in imagesInItem {
                        blocks.append(.image(assetID: image.0, alt: image.1))
                    }
                }
            }
            else {
                flushList()
                var currentRuns: [CommunityInlineRun] = []
                for piece in pieces {
                    if let run = piece.run {
                        currentRuns.append(run)
                    }
                    else if let assetID = piece.assetID {
                        appendTextBlock(currentRuns, style: style)
                        currentRuns = []
                        blocks.append(.image(assetID: assetID, alt: piece.alt))
                    }
                }
                appendTextBlock(currentRuns, style: style)
            }

            let next = paragraphRange.location + paragraphRange.length
            if next <= cursor {
                break
            }
            cursor = next
        }
        flushList()
        return CommunityContentDocument(blocks: blocks)
    }

    private static func hasVisibleContent(_ runs: [CommunityInlineRun]) -> Bool {
        runs.contains { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    private func blockStyle(in storage: NSAttributedString, at location: Int) -> CommunityEditorBlockStyle {
        guard location >= 0, location < storage.length else {
            return .paragraph
        }
        let raw = storage.attribute(.qsBlockStyle, at: location, effectiveRange: nil) as? String
        return raw.flatMap(CommunityEditorBlockStyle.init(rawValue:)) ?? .paragraph
    }

    // MARK: - 用户输入

    func textViewDidChange(_ textView: UITextView) {
        guard !isApplyingContent else {
            return
        }
        ensureCurrentParagraphMarker()
        let html = currentHTML()
        if html != lastEmittedHTML {
            lastEmittedHTML = html
            parent.html = html
        }
        syncBridgeState()
    }

    func textViewDidChangeSelection(_ textView: UITextView) {
        guard !isApplyingContent else {
            return
        }
        syncTypingAttributes()
        syncBridgeState()
    }

    // MARK: - 工具栏动作

    func apply(_ action: CommunityEditorAction) {
        guard let textView, !parent.isDisabled else {
            return
        }
        let storage = textView.textStorage
        switch action {
        case .toggleBold:
            toggleInline(.qsBold, in: textView)
        case .toggleItalic:
            toggleInline(.qsItalic, in: textView)
        case .toggleStrikethrough:
            toggleInline(.qsStrike, in: textView)
        case .setBlock(let style):
            applyBlockStyle(style, to: textView)
        }
        syncBridgeState()
    }

    private func toggleInline(_ key: NSAttributedString.Key, in textView: UITextView) {
        let range = textView.selectedRange
        if range.length == 0 {
            var typing = textView.typingAttributes
            let current = (typing[key] as? NSNumber)?.boolValue ?? false
            typing[key] = NSNumber(value: !current)
            let style = (typing[.qsBlockStyle] as? String).flatMap(CommunityEditorBlockStyle.init(rawValue:)) ?? .paragraph
            let bold = (typing[.qsBold] as? NSNumber)?.boolValue ?? false
            let italic = (typing[.qsItalic] as? NSNumber)?.boolValue ?? false
            let strike = (typing[.qsStrike] as? NSNumber)?.boolValue ?? false
            let link = (typing[.link] as? URL)?.absoluteString
            var updated = attributes(blockStyle: style, bold: bold, italic: italic, strike: strike, link: link)
            updated[.paragraphStyle] = typing[.paragraphStyle] ?? paragraphStyle(for: style)
            textView.typingAttributes = updated
            return
        }
        let storage = textView.textStorage
        var allActive = true
        storage.enumerateAttribute(key, in: range, options: []) { value, _, _ in
            if (value as? NSNumber)?.boolValue != true {
                allActive = false
            }
        }
        let target = !allActive
        storage.beginEditing()
        storage.addAttribute(key, value: NSNumber(value: target), range: range)
        refreshFontsAndColors(in: range, storage: storage)
        storage.endEditing()
        textView.selectedRange = range
        notifyProgrammaticChange()
    }

    private func applyBlockStyle(_ style: CommunityEditorBlockStyle, to textView: UITextView) {
        let storage = textView.textStorage
        let selected = textView.selectedRange
        if storage.length == 0 {
            let bold = (textView.typingAttributes[.qsBold] as? NSNumber)?.boolValue ?? false
            let italic = (textView.typingAttributes[.qsItalic] as? NSNumber)?.boolValue ?? false
            let strike = (textView.typingAttributes[.qsStrike] as? NSNumber)?.boolValue ?? false
            let link = (textView.typingAttributes[.link] as? URL)?.absoluteString
            textView.typingAttributes = attributes(
                blockStyle: style,
                bold: bold,
                italic: italic,
                strike: strike,
                link: link
            )
            return
        }
        let string = storage.string as NSString
        let clamped = NSRange(
            location: min(selected.location, max(0, string.length)),
            length: 0
        )
        let paragraphRange = string.length > 0
            ? string.paragraphRange(for: NSRange(location: min(clamped.location, string.length), length: 0))
            : NSRange(location: 0, length: 0)
        // 选中跨多个段落时，paragraphRange 需包含末段落；使用选中范围计算。
        let effectiveRange: NSRange
        if selected.length > 0 {
            let maxLocation = min(selected.location + selected.length, string.length)
            let endRange = string.paragraphRange(for: NSRange(location: max(0, maxLocation - 1), length: 0))
            effectiveRange = NSRange(
                location: paragraphRange.location,
                length: max(0, endRange.location + endRange.length - paragraphRange.location)
            )
        }
        else {
            effectiveRange = paragraphRange
        }
        guard effectiveRange.length > 0 else {
            return
        }
        let paragraphStyleValue = paragraphStyle(for: style)
        storage.beginEditing()
        storage.addAttribute(.qsBlockStyle, value: style.rawValue, range: effectiveRange)
        storage.addAttribute(.paragraphStyle, value: paragraphStyleValue, range: effectiveRange)
        refreshFontsAndColors(in: effectiveRange, storage: storage, forcedStyle: style)
        let adjustedSelection = syncListMarkers(
            in: effectiveRange,
            forcedStyle: style,
            storage: storage,
            selectedRange: selected
        )
        storage.endEditing()
        textView.selectedRange = adjustedSelection
        // 光标/选择末尾处于同一段时同步 typingAttributes，保证新输入沿用当前块样式。
        if adjustedSelection.length == 0 {
            var typing = textView.typingAttributes
            let bold = (typing[.qsBold] as? NSNumber)?.boolValue ?? false
            let italic = (typing[.qsItalic] as? NSNumber)?.boolValue ?? false
            let strike = (typing[.qsStrike] as? NSNumber)?.boolValue ?? false
            let link = (typing[.link] as? URL)?.absoluteString
            typing = attributes(blockStyle: style, bold: bold, italic: italic, strike: strike, link: link)
            textView.typingAttributes = typing
        }
        notifyProgrammaticChange()
    }


    /// 同步整篇文档的列表前导标记附件：先移除旧标记，再按段落顺序补上 • / 1.；
    /// 同时重排有序列表序号，返回调整后的选区（标记改变字符偏移）。
    private func syncListMarkers(
        in range: NSRange,
        forcedStyle: CommunityEditorBlockStyle?,
        storage: NSTextStorage,
        selectedRange: NSRange
    ) -> NSRange {
        _ = range
        _ = forcedStyle
        guard storage.length > 0 else {
            return selectedRange
        }
        var adjusted = selectedRange
        var existingMarkers: [NSRange] = []
        storage.enumerateAttribute(
            .attachment,
            in: NSRange(location: 0, length: storage.length),
            options: []
        ) { value, subrange, _ in
            if value is CommunityListMarkerAttachment {
                existingMarkers.append(subrange)
            }
        }
        for markerRange in existingMarkers.reversed() {
            storage.deleteCharacters(in: markerRange)
            adjusted = adjustSelection(adjusted, afterDeleting: markerRange)
        }

        var cursor = 0
        var orderedNumber = 0
        var guardCount = 0
        while cursor < storage.length, guardCount < 10000 {
            guardCount += 1
            let string = storage.string as NSString
            let paragraphRange = string.paragraphRange(for: NSRange(location: cursor, length: 0))
            guard paragraphRange.length > 0 else {
                break
            }
            let styleLocation = min(paragraphRange.location, storage.length - 1)
            let style = blockStyle(in: storage, at: styleLocation)
            var inserted = 0
            if style == .orderedList {
                orderedNumber += 1
                insertListMarker(
                    ordered: true,
                    number: orderedNumber,
                    style: style,
                    at: paragraphRange.location,
                    storage: storage
                )
                adjusted = adjustSelection(adjusted, afterInsertingAt: paragraphRange.location, length: 1)
                inserted = 1
            }
            else {
                orderedNumber = 0
                if style == .bulletList {
                    insertListMarker(
                        ordered: false,
                        number: 1,
                        style: style,
                        at: paragraphRange.location,
                        storage: storage
                    )
                    adjusted = adjustSelection(adjusted, afterInsertingAt: paragraphRange.location, length: 1)
                    inserted = 1
                }
            }
            let nextCursor = paragraphRange.location + paragraphRange.length + inserted
            if nextCursor <= cursor {
                break
            }
            cursor = nextCursor
        }
        return adjusted
    }

    private func insertListMarker(
        ordered: Bool,
        number: Int,
        style: CommunityEditorBlockStyle,
        at location: Int,
        storage: NSTextStorage
    ) {
        let marker = CommunityListMarkerAttachment(ordered: ordered, number: number)
        var attrs = attributes(blockStyle: style, bold: false, italic: false, strike: false, link: nil)
        attrs[.attachment] = marker
        storage.insert(
            NSAttributedString(string: "\u{FFFC}", attributes: attrs),
            at: location
        )
    }

    /// 计算某段落在连续有序列表中的序号（1 起）。
    private func orderedNumber(forParagraphAt location: Int, storage: NSTextStorage) -> Int {
        let string = storage.string as NSString
        guard string.length > 0 else {
            return 1
        }
        var count = 0
        var probe = location
        while probe > 0 {
            let previousNewline = string.range(of: "\n", options: .backwards, range: NSRange(location: 0, length: probe))
            let previousStart: Int
            if previousNewline.location == NSNotFound {
                break
            }
            previousStart = string.paragraphRange(for: NSRange(location: max(0, previousNewline.location - 1), length: 0)).location
            if previousStart == probe {
                break
            }
            let style = blockStyle(in: storage, at: min(previousStart, storage.length - 1))
            if style == .orderedList {
                count += 1
                probe = previousStart
            }
            else {
                break
            }
        }
        return count + 1
    }

    private func adjustSelection(_ selection: NSRange, afterDeleting range: NSRange) -> NSRange {
        if range.location >= selection.location + selection.length {
            return selection
        }
        if range.location + range.length <= selection.location {
            return NSRange(location: selection.location - range.length, length: selection.length)
        }
        let overlapEnd = min(selection.location + selection.length, range.location + range.length)
        let removedFromSelection = max(0, overlapEnd - max(selection.location, range.location))
        return NSRange(
            location: min(selection.location, range.location),
            length: max(0, selection.length - removedFromSelection)
        )
    }

    private func adjustSelection(_ selection: NSRange, afterInsertingAt location: Int, length: Int) -> NSRange {
        if location < selection.location || (location == selection.location && selection.length == 0) {
            return NSRange(location: selection.location + length, length: selection.length)
        }
        if location < selection.location + selection.length {
            return NSRange(location: selection.location, length: selection.length + length)
        }
        return selection
    }

    /// 用户输入（例如回车新建段落）后确保当前段落的列表标记与块样式一致。
    private func ensureCurrentParagraphMarker() {
        guard let textView else {
            return
        }
        let storage = textView.textStorage
        let string = storage.string as NSString
        let selection = textView.selectedRange
        if storage.length == 0 {
            return
        }
        var paragraphStart: Int
        var style: CommunityEditorBlockStyle
        if selection.location == string.length, string.length > 0, string.character(at: string.length - 1) == 10 {
            paragraphStart = string.length
            style = (textView.typingAttributes[.qsBlockStyle] as? String)
                .flatMap(CommunityEditorBlockStyle.init(rawValue:)) ?? .paragraph
        }
        else {
            let safeLocation = min(selection.location, max(0, string.length - 1))
            let paragraphRange = string.paragraphRange(for: NSRange(location: safeLocation, length: 0))
            paragraphStart = paragraphRange.location
            style = blockStyle(in: storage, at: safeLocation)
        }
        if paragraphStart < storage.length,
           let attachment = storage.attribute(.attachment, at: paragraphStart, effectiveRange: nil) as? CommunityListMarkerAttachment
        {
            if style == .bulletList || style == .orderedList {
                return
            }
            isApplyingContent = true
            storage.beginEditing()
            storage.deleteCharacters(in: NSRange(location: paragraphStart, length: 1))
            storage.endEditing()
            isApplyingContent = false
            let adjusted = adjustSelection(selection, afterDeleting: NSRange(location: paragraphStart, length: 1))
            textView.selectedRange = adjusted
            return
        }
        guard style == .bulletList || style == .orderedList else {
            return
        }
        let ordered = style == .orderedList
        let number = ordered ? orderedNumber(forParagraphAt: paragraphStart, storage: storage) : 1
        let marker = CommunityListMarkerAttachment(ordered: ordered, number: number)
        var attrs = attributes(blockStyle: style, bold: false, italic: false, strike: false, link: nil)
        attrs[.attachment] = marker
        isApplyingContent = true
        storage.beginEditing()
        storage.insert(NSAttributedString(string: "\u{FFFC}", attributes: attrs), at: paragraphStart)
        storage.endEditing()
        isApplyingContent = false
        textView.selectedRange = adjustSelection(selection, afterInsertingAt: paragraphStart, length: 1)
        var typing = textView.typingAttributes
        let bold = (typing[.qsBold] as? NSNumber)?.boolValue ?? false
        let italic = (typing[.qsItalic] as? NSNumber)?.boolValue ?? false
        let strike = (typing[.qsStrike] as? NSNumber)?.boolValue ?? false
        typing = attributes(blockStyle: style, bold: bold, italic: italic, strike: strike, link: nil)
        textView.typingAttributes = typing
    }

    /// 根据自定义样式属性重算字体与颜色，不改动用户文本内容。
    private func refreshFontsAndColors(
        in range: NSRange,
        storage: NSTextStorage,
        forcedStyle: CommunityEditorBlockStyle? = nil
    ) {
        var updates: [(NSRange, [NSAttributedString.Key: Any])] = []
        storage.enumerateAttributes(in: range, options: []) { attrs, subrange, _ in
            let style = forcedStyle
                ?? (attrs[.qsBlockStyle] as? String).flatMap(CommunityEditorBlockStyle.init(rawValue:))
                ?? .paragraph
            let bold = (attrs[.qsBold] as? NSNumber)?.boolValue ?? false
            let italic = (attrs[.qsItalic] as? NSNumber)?.boolValue ?? false
            let strike = (attrs[.qsStrike] as? NSNumber)?.boolValue ?? false
            let link = (attrs[.link] as? URL)?.absoluteString ?? (attrs[.link] as? String)
            var updated = attrs
            updated[.qsBlockStyle] = style.rawValue
            updated[.font] = font(blockStyle: style, bold: bold, italic: italic)
            let color: UIColor
            if style == .quote {
                color = UIColor(AppColor.titanium)
            }
            else if link != nil {
                color = UIColor(AppColor.brand)
            }
            else {
                color = UIColor(AppColor.ink)
            }
            updated[.foregroundColor] = color
            if strike {
                updated[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
                updated[.strikethroughColor] = color
            }
            else {
                updated.removeValue(forKey: .strikethroughStyle)
                updated.removeValue(forKey: .strikethroughColor)
            }
            if link != nil {
                updated[.underlineStyle] = NSUnderlineStyle.single.rawValue
            }
            else {
                updated.removeValue(forKey: .underlineStyle)
            }
            updates.append((subrange, updated))
        }
        for (subrange, updated) in updates {
            storage.setAttributes(updated, range: subrange)
        }
    }

    func applyLink(_ urlString: String) {
        guard let textView else {
            return
        }
        let storage = textView.textStorage
        let range = textView.selectedRange
        guard range.length > 0,
              range.location + range.length <= storage.length
        else {
            return
        }
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        storage.beginEditing()
        if trimmed.isEmpty {
            storage.removeAttribute(.link, range: range)
            storage.removeAttribute(.underlineStyle, range: range)
        }
        else {
            guard
                let url = URL(string: trimmed),
                let scheme = url.scheme?.lowercased(),
                scheme == "http" || scheme == "https"
            else {
                storage.endEditing()
                return
            }
            storage.addAttribute(.link, value: url, range: range)
            storage.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: range)
        }
        refreshFontsAndColors(in: range, storage: storage)
        storage.endEditing()
        textView.selectedRange = range
        notifyProgrammaticChange()
    }

    func insertImage(assetID: String, alt: String?) {
        guard
            let textView,
            UUID(uuidString: assetID) != nil,
            !parent.isDisabled
        else {
            return
        }
        let storage = textView.textStorage
        let attachment = CommunityEditorImageAttachment(assetID: assetID, alt: alt)
        var attrs = attributes(
            blockStyle: .paragraph,
            bold: false,
            italic: false,
            strike: false,
            link: nil
        )
        attrs[.attachment] = attachment
        let selected = textView.selectedRange
        let string = storage.string as NSString
        let needsLeadingNewline = selected.location > 0
            && selected.location <= string.length
            && string.character(at: selected.location - 1) != 10
        let insertion = NSMutableAttributedString()
        if needsLeadingNewline {
            insertion.append(NSAttributedString(string: "\n", attributes: attributes(
                blockStyle: .paragraph,
                bold: false,
                italic: false,
                strike: false,
                link: nil
            )))
        }
        insertion.append(NSAttributedString(string: "\u{FFFC}", attributes: attrs))
        insertion.append(NSAttributedString(string: "\n", attributes: attributes(
            blockStyle: .paragraph,
            bold: false,
            italic: false,
            strike: false,
            link: nil
        )))
        storage.beginEditing()
        storage.replaceCharacters(in: selected, with: insertion)
        storage.endEditing()
        textView.selectedRange = NSRange(location: selected.location + insertion.length, length: 0)
        startLoadingImage(for: attachment)
        notifyProgrammaticChange()
    }

    private func notifyProgrammaticChange() {
        guard let textView else {
            return
        }
        textViewDidChange(textView)
        textViewDidChangeSelection(textView)
        textView.invalidateIntrinsicContentSize()
    }

    // MARK: - 图片附件加载

    private func startLoadingImage(for attachment: CommunityEditorImageAttachment) {
        guard imageLoadTasks[attachment.assetID] == nil else {
            return
        }
        let loader = parent.loadImage
        let assetID = attachment.assetID
        let task = Task { [weak self, weak attachment] in
            let image = await loader(assetID)
            guard !Task.isCancelled, let self, let attachment, let image else {
                return
            }
            attachment.image = image
            attachment.bounds = CommunityEditorImageAttachment.bounds(for: image)
            self.refreshAttachmentDisplay(attachment)
            self.imageLoadTasks[assetID] = nil
        }
        imageLoadTasks[assetID] = task
    }

    private func refreshAttachmentDisplay(_ attachment: CommunityEditorImageAttachment) {
        guard let textView else {
            return
        }
        let storage = textView.textStorage
        var foundRange: NSRange?
        storage.enumerateAttribute(.attachment, in: NSRange(location: 0, length: storage.length), options: []) { value, range, stop in
            if let candidate = value as? CommunityEditorImageAttachment, candidate === attachment {
                foundRange = range
                stop.pointee = true
            }
        }
        guard let range = foundRange else {
            return
        }
        storage.beginEditing()
        storage.addAttribute(.attachment, value: attachment, range: range)
        storage.endEditing()
        textView.layoutManager.invalidateLayout(forCharacterRange: range, actualCharacterRange: nil)
        textView.layoutManager.invalidateDisplay(forCharacterRange: range)
        textView.setNeedsLayout()
    }

    // MARK: - 选区状态同步

    private func syncTypingAttributes() {
        guard let textView else {
            return
        }
        let range = textView.selectedRange
        if range.length > 0 {
            return
        }
        let storage = textView.textStorage
        let location = range.location
        guard storage.length > 0 else {
            return
        }
        let probeLocation: Int
        if location < storage.length {
            probeLocation = location
        }
        else {
            probeLocation = storage.length - 1
        }
        let style = blockStyle(in: storage, at: probeLocation)
        let attrs = storage.attributes(at: probeLocation, effectiveRange: nil)
        let bold = (attrs[.qsBold] as? NSNumber)?.boolValue ?? false
        let italic = (attrs[.qsItalic] as? NSNumber)?.boolValue ?? false
        let strike = (attrs[.qsStrike] as? NSNumber)?.boolValue ?? false
        let link = (attrs[.link] as? URL)?.absoluteString
        if location == storage.length, (storage.string as NSString).character(at: storage.length - 1) == 10 {
            // 光标在段尾换行后，新段落使用当前块样式的 paragraph 属性。
            var typing = attributes(blockStyle: style, bold: bold, italic: italic, strike: strike, link: link)
            typing[.paragraphStyle] = paragraphStyle(for: style)
            textView.typingAttributes = typing
        }
        else {
            var typing = attributes(blockStyle: style, bold: bold, italic: italic, strike: strike, link: link)
            typing[.paragraphStyle] = attrs[.paragraphStyle] ?? paragraphStyle(for: style)
            textView.typingAttributes = typing
        }
    }

    private func syncBridgeState() {
        guard let textView, let bridge else {
            return
        }
        let storage = textView.textStorage
        let range = textView.selectedRange
        let probe: Int
        if range.length > 0 {
            probe = min(range.location, max(0, storage.length - 1))
        }
        else {
            probe = range.location < storage.length
                ? range.location
                : max(0, storage.length - 1)
        }
        if storage.length == 0 {
            let attrs = textView.typingAttributes
            bridge.isBold = (attrs[.qsBold] as? NSNumber)?.boolValue ?? false
            bridge.isItalic = (attrs[.qsItalic] as? NSNumber)?.boolValue ?? false
            bridge.isStrikethrough = (attrs[.qsStrike] as? NSNumber)?.boolValue ?? false
            bridge.blockStyle = (attrs[.qsBlockStyle] as? String)
                .flatMap(CommunityEditorBlockStyle.init(rawValue:)) ?? .paragraph
            bridge.hasSelection = false
            return
        }
        let attrs = storage.attributes(at: probe, effectiveRange: nil)
        bridge.isBold = (attrs[.qsBold] as? NSNumber)?.boolValue ?? false
        bridge.isItalic = (attrs[.qsItalic] as? NSNumber)?.boolValue ?? false
        bridge.isStrikethrough = (attrs[.qsStrike] as? NSNumber)?.boolValue ?? false
        bridge.blockStyle = blockStyle(in: storage, at: probe)
        bridge.hasSelection = range.length > 0
    }
}
