import Foundation

/// 正文内联样式片段；渲染、编辑器与 HTML 序列化共用同一模型。
public struct CommunityInlineRun: Sendable, Equatable {
    public var text: String
    public var isBold: Bool
    public var isItalic: Bool
    public var isStrikethrough: Bool
    public var link: String?

    public init(
        text: String,
        isBold: Bool = false,
        isItalic: Bool = false,
        isStrikethrough: Bool = false,
        link: String? = nil
    ) {
        self.text = text
        self.isBold = isBold
        self.isItalic = isItalic
        self.isStrikethrough = isStrikethrough
        self.link = link
    }
}

/// 正文块模型：与 Web 富文本白名单一一对应。
public enum CommunityContentBlock: Sendable, Equatable {
    case paragraph([CommunityInlineRun])
    case heading(level: Int, [CommunityInlineRun])
    case quote([CommunityInlineRun])
    case bulletList([[CommunityInlineRun]])
    case orderedList([[CommunityInlineRun]])
    case image(assetID: String, alt: String?)
}

/// 结构化正文文档。
public struct CommunityContentDocument: Sendable, Equatable {
    public var blocks: [CommunityContentBlock]

    public init(blocks: [CommunityContentBlock] = []) {
        self.blocks = blocks
    }

    /// 是否包含任意文字或图片块。
    public var isEmpty: Bool {
        blocks.isEmpty
    }
}

/// 社群富文本 HTML 白名单解析、序列化与纯文本提取。
///
/// 服务端已用 sanitize-html 净化正文，这里仍只接受服务端允许的标签与属性，
/// 不信任 HTML 中的任意图片 `src`：图片只识别 `data-community-asset-id` 的 UUID。
public enum CommunityContentCodec {
    /// 服务端正文字符上限（按 Unicode code point 计数）。
    public static let maxContentLength = 5000
    /// 服务端正文图片数量上限。
    public static let maxImageCount = 10

    /// 解析服务端返回的 HTML，解析结果为空时回退到纯文本正文。
    public static func parse(html: String?, fallbackPlainText: String) -> CommunityContentDocument {
        if let html, !html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let document = parse(html: html)
            if !document.blocks.isEmpty {
                return document
            }
        }
        return document(fromPlainText: fallbackPlainText)
    }

    /// 解析富文本 HTML（仅服务端净化后的白名单标签）。
    public static func parse(html: String) -> CommunityContentDocument {
        let root = CommunityHTMLParser.parse(html)
        let blocks = blocks(from: root.children)
        return CommunityContentDocument(blocks: blocks)
    }

    /// 将纯文本正文转换为段落文档，保留换行。
    public static func document(fromPlainText text: String) -> CommunityContentDocument {
        let normalized = normalizeLineEndings(text)
        let trimmed = normalized.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return CommunityContentDocument()
        }
        return CommunityContentDocument(blocks: [
            .paragraph([CommunityInlineRun(text: trimmed)]),
        ])
    }

    /// 序列化为服务端白名单 HTML；只输出允许的标签与属性。
    public static func html(from document: CommunityContentDocument) -> String {
        document.blocks.compactMap(html(from:)).joined()
    }

    /// 从文档提取纯文本，规则对齐服务端 `prepareCommunityContentHtml`。
    public static func plainText(from document: CommunityContentDocument) -> String {
        var raw = ""
        for block in document.blocks {
            switch block {
            case .paragraph(let runs), .heading(_, let runs), .quote(let runs):
                raw += runs.map(\.text).joined() + "\n"
            case .bulletList(let items), .orderedList(let items):
                for item in items {
                    raw += item.map(\.text).joined() + "\n"
                }
            case .image:
                continue
            }
        }
        return normalizePlainText(raw)
    }

    /// 从 HTML 提取纯文本，规则逐条对齐服务端 `prepareCommunityContentHtml`：
    /// 段落/标题/列表项/引用结束与 `<br>` 转为换行，去掉其余标签并解码实体后规范化。
    public static func plainText(fromHTML html: String) -> String {
        var text = html
        text = replacing(pattern: "(?i)<br\\s*/?>", in: text, with: "\n")
        text = replacing(pattern: "(?i)</(?:p|h2|h3|li|blockquote)\\s*>", in: text, with: "\n")
        text = replacing(pattern: "(?i)<[^>]+>", in: text, with: "")
        text = CommunityHTMLParser.decodeEntities(text)
        return normalizePlainText(text)
    }

    private static func replacing(pattern: String, in value: String, with replacement: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return value
        }
        let range = NSRange(value.startIndex..<value.endIndex, in: value)
        return regex.stringByReplacingMatches(in: value, range: range, withTemplate: replacement)
    }

    /// 规范化正文纯文本：统一换行、合并三个以上连续换行为两个空行并去掉首尾空白。
    public static func normalizePlainText(_ value: String) -> String {
        let normalized = normalizeLineEndings(value)
        var output = ""
        output.reserveCapacity(normalized.count)
        var newlineRun = 0
        for character in normalized {
            if character == "\n" {
                newlineRun += 1
                if newlineRun <= 2 {
                    output.append(character)
                }
            }
            else {
                newlineRun = 0
                output.append(character)
            }
        }
        return output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 按服务端口径统计字符数：Unicode scalar（code point），而非 Swift 扩展字素簇。
    public static func scalarCount(_ value: String) -> Int {
        value.unicodeScalars.count
    }

    /// 正文图片资产 ID 必须是 UUID。
    public static func isValidAssetID(_ value: String) -> Bool {
        UUID(uuidString: value) != nil
    }

    private static func normalizeLineEndings(_ value: String) -> String {
        value.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }

    // MARK: - HTML 序列化

    private static func html(from block: CommunityContentBlock) -> String? {
        switch block {
        case .paragraph(let runs):
            let content = inlineHTML(runs)
            return content.isEmpty ? nil : "<p>\(content)</p>"
        case .heading(let level, let runs):
            let tag = level == 2 ? "h2" : "h3"
            let content = inlineHTML(runs)
            return content.isEmpty ? nil : "<\(tag)>\(content)</\(tag)>"
        case .quote(let runs):
            let content = inlineHTML(runs)
            return content.isEmpty ? nil : "<blockquote><p>\(content)</p></blockquote>"
        case .bulletList(let items):
            let content = items.compactMap { item -> String? in
                let html = inlineHTML(item)
                return html.isEmpty ? nil : "<li>\(html)</li>"
            }.joined()
            return content.isEmpty ? nil : "<ul>\(content)</ul>"
        case .orderedList(let items):
            let content = items.compactMap { item -> String? in
                let html = inlineHTML(item)
                return html.isEmpty ? nil : "<li>\(html)</li>"
            }.joined()
            return content.isEmpty ? nil : "<ol>\(content)</ol>"
        case .image(let assetID, let alt):
            guard isValidAssetID(assetID) else {
                return nil
            }
            let normalizedAlt = (alt ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let altAttribute = normalizedAlt.isEmpty
                ? ""
                : " alt=\"\(escapeHTMLAttribute(String(normalizedAlt.prefix(200))))\""
            return "<img data-community-asset-id=\"\(assetID.lowercased())\"\(altAttribute) />"
        }
    }

    private static func inlineHTML(_ runs: [CommunityInlineRun]) -> String {
        runs.compactMap { run -> String? in
            guard !run.text.isEmpty else {
                return nil
            }
            var html = escapeHTMLText(run.text)
            if let link = run.link, isAllowedLink(link) {
                html = "<a href=\"\(escapeHTMLAttribute(link))\">\(html)</a>"
            }
            if run.isStrikethrough {
                html = "<s>\(html)</s>"
            }
            if run.isItalic {
                html = "<em>\(html)</em>"
            }
            if run.isBold {
                html = "<strong>\(html)</strong>"
            }
            return html
        }.joined()
    }

    private static func escapeHTMLText(_ value: String) -> String {
        var output = ""
        output.reserveCapacity(value.count + 16)
        for character in value {
            switch character {
            case "&": output += "&amp;"
            case "<": output += "&lt;"
            case ">": output += "&gt;"
            case "\"": output += "&quot;"
            case "\n": output += "<br />"
            default: output.append(character)
            }
        }
        return output
    }

    private static func escapeHTMLAttribute(_ value: String) -> String {
        var output = ""
        output.reserveCapacity(value.count + 8)
        for character in value {
            switch character {
            case "&": output += "&amp;"
            case "<": output += "&lt;"
            case ">": output += "&gt;"
            case "\"": output += "&quot;"
            case "\n", "\r": output += " "
            default: output.append(character)
            }
        }
        return output
    }

    private static func isAllowedLink(_ value: String) -> Bool {
        guard let url = URL(string: value), let scheme = url.scheme?.lowercased() else {
            return false
        }
        return scheme == "http" || scheme == "https"
    }

    // MARK: - HTML 解析为块

    private struct InlineState {
        var bold = false
        var italic = false
        var strike = false
        var link: String?
    }

    private enum InlinePiece {
        case run(CommunityInlineRun)
        case image(assetID: String, alt: String?)
    }

    private static func blocks(from children: [HTMLChild]) -> [CommunityContentBlock] {
        var result: [CommunityContentBlock] = []
        for child in children {
            switch child {
            case .text(let value):
                let trimmed = normalizePlainText(value)
                if !trimmed.isEmpty {
                    result.append(.paragraph([CommunityInlineRun(text: trimmed)]))
                }
            case .element(let node):
                result.append(contentsOf: blocks(from: node))
            }
        }
        return result
    }

    private static func blocks(from node: HTMLNode) -> [CommunityContentBlock] {
        switch node.name {
        case "p":
            return textBlocks(from: node.children, state: InlineState(), headingLevel: nil) { runs in
                .paragraph(runs)
            }
        case "h2":
            return textBlocks(from: node.children, state: InlineState(), headingLevel: 2) { runs in
                .heading(level: 2, runs)
            }
        case "h3":
            return textBlocks(from: node.children, state: InlineState(), headingLevel: 3) { runs in
                .heading(level: 3, runs)
            }
        case "blockquote":
            let pieces = inlinePieces(from: node.children, state: InlineState())
            var runs: [CommunityInlineRun] = []
            var images: [CommunityContentBlock] = []
            for piece in pieces {
                switch piece {
                case .run(let run):
                    runs.append(run)
                case .image(let assetID, let alt):
                    images.append(.image(assetID: assetID, alt: alt))
                }
            }
            var result: [CommunityContentBlock] = []
            if let normalized = normalizedRuns(runs) {
                result.append(.quote(normalized))
            }
            result.append(contentsOf: images)
            return result
        case "ul":
            return listBlocks(from: node, ordered: false)
        case "ol":
            return listBlocks(from: node, ordered: true)
        case "img":
            if let image = imageBlock(from: node) {
                return [image]
            }
            return []
        case "strong", "b", "em", "i", "s", "strike", "del", "a", "span":
            let runs = inlineRuns(from: node.children, state: InlineState())
            if let normalized = normalizedRuns(runs) {
                return [.paragraph(normalized)]
            }
            return []
        case "br":
            return []
        default:
            // 服务端白名单外或未知容器：继续解析其子节点，避免丢失正文。
            var result: [CommunityContentBlock] = []
            let hasBlockChildren = node.children.contains { child in
                if case .element(let element) = child {
                    return ["p", "h2", "h3", "ul", "ol", "blockquote", "img"].contains(element.name)
                }
                return false
            }
            if hasBlockChildren {
                result.append(contentsOf: blocks(from: node.children))
            }
            else {
                let runs = inlineRuns(from: node.children, state: InlineState())
                if let normalized = normalizedRuns(runs) {
                    result.append(.paragraph(normalized))
                }
            }
            return result
        }
    }

    /// 处理段落/标题内的文本与图片：遇到图片时把前后文字拆成独立块，保持出现顺序。
    private static func textBlocks(
        from children: [HTMLChild],
        state: InlineState,
        headingLevel: Int?,
        paragraphBuilder: ([CommunityInlineRun]) -> CommunityContentBlock
    ) -> [CommunityContentBlock] {
        let pieces = inlinePieces(from: children, state: state)
        var result: [CommunityContentBlock] = []
        var pendingRuns: [CommunityInlineRun] = []

        func flush() {
            guard let normalized = normalizedRuns(pendingRuns) else {
                pendingRuns = []
                return
            }
            if let headingLevel {
                result.append(.heading(level: headingLevel, normalized))
            }
            else {
                result.append(paragraphBuilder(normalized))
            }
            pendingRuns = []
        }

        for piece in pieces {
            switch piece {
            case .run(let run):
                pendingRuns.append(run)
            case .image(let assetID, let alt):
                flush()
                result.append(.image(assetID: assetID, alt: alt))
            }
        }
        flush()
        return result
    }

    private static func listBlocks(from node: HTMLNode, ordered: Bool) -> [CommunityContentBlock] {
        var items: [[CommunityInlineRun]] = []
        var images: [CommunityContentBlock] = []

        func collectItems(from element: HTMLNode) {
            for child in element.children {
                guard case .element(let item) = child, item.name == "li" else {
                    continue
                }
                let inlineChildren = item.children.filter { child in
                    if case .element(let element) = child {
                        return element.name != "ul" && element.name != "ol"
                    }
                    return true
                }
                let pieces = inlinePieces(from: inlineChildren, state: InlineState())
                var runs: [CommunityInlineRun] = []
                for piece in pieces {
                    switch piece {
                    case .run(let run):
                        runs.append(run)
                    case .image(let assetID, let alt):
                        images.append(.image(assetID: assetID, alt: alt))
                    }
                }
                if let normalized = normalizedRuns(runs) {
                    items.append(normalized)
                }
                // 嵌套列表拍平追加到同一列表，避免手机端无限缩进；渲染仍保持完整文字。
                for nested in item.children {
                    if case .element(let element) = nested, element.name == "ul" || element.name == "ol" {
                        collectItems(from: element)
                    }
                }
            }
        }

        collectItems(from: node)
        var result: [CommunityContentBlock] = []
        if !items.isEmpty {
            result.append(ordered ? .orderedList(items) : .bulletList(items))
        }
        result.append(contentsOf: images)
        return result
    }

    private static func imageBlock(from node: HTMLNode) -> CommunityContentBlock? {
        guard
            let assetID = node.attributes["data-community-asset-id"]?.trimmingCharacters(in: .whitespacesAndNewlines),
            isValidAssetID(assetID)
        else {
            return nil
        }
        let alt = node.attributes["alt"].map { String($0.prefix(200)) }
        return .image(assetID: assetID.lowercased(), alt: alt)
    }

    private static func inlineRuns(from children: [HTMLChild], state: InlineState) -> [CommunityInlineRun] {
        inlinePieces(from: children, state: state).compactMap { piece in
            if case .run(let run) = piece {
                return run
            }
            return nil
        }
    }

    private static func inlinePieces(from children: [HTMLChild], state: InlineState) -> [InlinePiece] {
        var result: [InlinePiece] = []
        for child in children {
            switch child {
            case .text(let value):
                let normalized = normalizeLineEndings(value)
                if !normalized.isEmpty {
                    result.append(.run(CommunityInlineRun(
                        text: normalized,
                        isBold: state.bold,
                        isItalic: state.italic,
                        isStrikethrough: state.strike,
                        link: state.link
                    )))
                }
            case .element(let node):
                var nextState = state
                switch node.name {
                case "br":
                    result.append(.run(CommunityInlineRun(
                        text: "\n",
                        isBold: state.bold,
                        isItalic: state.italic,
                        isStrikethrough: state.strike,
                        link: state.link
                    )))
                case "strong", "b":
                    nextState.bold = true
                    result.append(contentsOf: inlinePieces(from: node.children, state: nextState))
                case "em", "i":
                    nextState.italic = true
                    result.append(contentsOf: inlinePieces(from: node.children, state: nextState))
                case "s", "strike", "del":
                    nextState.strike = true
                    result.append(contentsOf: inlinePieces(from: node.children, state: nextState))
                case "a":
                    if
                        let href = node.attributes["href"]?.trimmingCharacters(in: .whitespacesAndNewlines),
                        isAllowedLink(href)
                    {
                        nextState.link = href
                    }
                    result.append(contentsOf: inlinePieces(from: node.children, state: nextState))
                case "img":
                    if let image = imageBlock(from: node), case .image(let id, let alt) = image {
                        result.append(.image(assetID: id, alt: alt))
                    }
                case "ul", "ol":
                    // 列表由块级解析处理，内联递归中跳过，避免文字重复。
                    continue
                default:
                    result.append(contentsOf: inlinePieces(from: node.children, state: nextState))
                }
            }
        }
        return result
    }

    /// 合并同样式片段并去除首尾空白；全空白返回 nil。
    private static func normalizedRuns(_ runs: [CommunityInlineRun]) -> [CommunityInlineRun]? {
        var merged: [CommunityInlineRun] = []
        for run in runs where !run.text.isEmpty {
            if var last = merged.last,
               last.isBold == run.isBold,
               last.isItalic == run.isItalic,
               last.isStrikethrough == run.isStrikethrough,
               last.link == run.link
            {
                last.text += run.text
                merged[merged.count - 1] = last
            }
            else {
                merged.append(run)
            }
        }
        while let first = merged.first {
            let trimmed = first.text.drop(while: { $0.isWhitespace })
            if trimmed.isEmpty {
                merged.removeFirst()
            }
            else {
                merged[0].text = String(trimmed)
                break
            }
        }
        while let last = merged.last {
            let trimmed = last.text.reversed().drop(while: { $0.isWhitespace }).reversed()
            if trimmed.isEmpty {
                merged.removeLast()
            }
            else {
                merged[merged.count - 1].text = String(trimmed)
                break
            }
        }
        return merged.isEmpty ? nil : merged
    }
}

// MARK: - 轻量 HTML 解析器

private final class HTMLNode {
    let name: String
    var attributes: [String: String]
    var children: [HTMLChild] = []

    init(name: String, attributes: [String: String]) {
        self.name = name
        self.attributes = attributes
    }
}

private enum HTMLChild {
    case text(String)
    case element(HTMLNode)
}

private enum CommunityHTMLParser {
    static func parse(_ html: String) -> HTMLNode {
        let characters = Array(html)
        let root = HTMLNode(name: "#root", attributes: [:])
        var stack: [HTMLNode] = [root]
        var index = 0

        while index < characters.count {
            if characters[index] == "<" {
                if hasPrefix(characters, at: index, prefix: "<!--") {
                    if let end = findSequence(characters, from: index + 4, target: "-->") {
                        index = end + 3
                    }
                    else {
                        break
                    }
                    continue
                }
                guard let closeIndex = findTagEnd(characters, from: index + 1) else {
                    appendText(String(characters[index...]), to: &stack)
                    break
                }
                let tagBody = String(characters[(index + 1)..<closeIndex])
                index = closeIndex + 1
                guard let tag = parseTag(tagBody) else {
                    continue
                }
                if tag.isClosing {
                    if let match = stack.lastIndex(where: { $0.name == tag.name }), match > 0 {
                        stack.removeSubrange(match...)
                    }
                }
                else {
                    let node = HTMLNode(name: tag.name, attributes: tag.attributes)
                    appendChild(.element(node), to: &stack)
                    if !tag.selfClosing && !isVoidTag(tag.name) {
                        stack.append(node)
                    }
                }
            }
            else {
                let nextTag = characters[index...].firstIndex(of: "<") ?? characters.count
                let text = String(characters[index..<nextTag])
                appendText(text, to: &stack)
                index = nextTag
            }
        }
        return root
    }

    private struct ParsedTag {
        let name: String
        let attributes: [String: String]
        let isClosing: Bool
        let selfClosing: Bool
    }

    private static func parseTag(_ body: String) -> ParsedTag? {
        var characters = Array(body.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !characters.isEmpty else {
            return nil
        }
        if characters.first == "!" || characters.first == "?" {
            return nil
        }
        var isClosing = false
        if characters.first == "/" {
            isClosing = true
            characters.removeFirst()
        }
        var selfClosing = false
        while let last = characters.last, last.isWhitespace {
            characters.removeLast()
        }
        if characters.last == "/" {
            selfClosing = true
            characters.removeLast()
        }
        var index = 0
        while index < characters.count, characters[index].isWhitespace {
            index += 1
        }
        var name = ""
        while index < characters.count, !characters[index].isWhitespace, characters[index] != "/" {
            name.append(characters[index])
            index += 1
        }
        guard !name.isEmpty else {
            return nil
        }
        var attributes: [String: String] = [:]
        while index < characters.count {
            while index < characters.count, characters[index].isWhitespace {
                index += 1
            }
            guard index < characters.count else {
                break
            }
            var attrName = ""
            while index < characters.count,
                  !characters[index].isWhitespace,
                  characters[index] != "=",
                  characters[index] != "/"
            {
                attrName.append(characters[index])
                index += 1
            }
            while index < characters.count, characters[index].isWhitespace {
                index += 1
            }
            if attrName.isEmpty {
                index += 1
                continue
            }
            var value = ""
            if index < characters.count, characters[index] == "=" {
                index += 1
                while index < characters.count, characters[index].isWhitespace {
                    index += 1
                }
                if index < characters.count, characters[index] == "\"" || characters[index] == "'" {
                    let quote = characters[index]
                    index += 1
                    var raw = ""
                    while index < characters.count, characters[index] != quote {
                        raw.append(characters[index])
                        index += 1
                    }
                    if index < characters.count {
                        index += 1
                    }
                    value = raw
                }
                else {
                    var raw = ""
                    while index < characters.count,
                          !characters[index].isWhitespace,
                          characters[index] != "/"
                    {
                        raw.append(characters[index])
                        index += 1
                    }
                    value = raw
                }
            }
            attributes[attrName.lowercased()] = decodeEntities(value)
        }
        return ParsedTag(
            name: name.lowercased(),
            attributes: attributes,
            isClosing: isClosing,
            selfClosing: selfClosing
        )
    }

    private static func appendText(_ text: String, to stack: inout [HTMLNode]) {
        guard !stack.isEmpty else {
            return
        }
        let decoded = decodeEntities(text)
        guard !decoded.isEmpty else {
            return
        }
        stack[stack.count - 1].children.append(.text(decoded))
    }

    private static func appendChild(_ child: HTMLChild, to stack: inout [HTMLNode]) {
        guard !stack.isEmpty else {
            return
        }
        stack[stack.count - 1].children.append(child)
    }

    private static func isVoidTag(_ name: String) -> Bool {
        name == "br" || name == "img"
    }

    private static func hasPrefix(_ characters: [Character], at index: Int, prefix: String) -> Bool {
        let prefixChars = Array(prefix)
        guard index + prefixChars.count <= characters.count else {
            return false
        }
        return Array(characters[index..<(index + prefixChars.count)]) == prefixChars
    }

    private static func findSequence(_ characters: [Character], from start: Int, target: String) -> Int? {
        let targetChars = Array(target)
        guard start < characters.count, characters.count >= targetChars.count else {
            return nil
        }
        var index = start
        while index + targetChars.count <= characters.count {
            if Array(characters[index..<(index + targetChars.count)]) == targetChars {
                return index
            }
            index += 1
        }
        return nil
    }

    private static func findTagEnd(_ characters: [Character], from start: Int) -> Int? {
        var index = start
        var quote: Character?
        while index < characters.count {
            let character = characters[index]
            if let activeQuote = quote {
                if character == activeQuote {
                    quote = nil
                }
            }
            else if character == "\"" || character == "'" {
                quote = character
            }
            else if character == ">" {
                return index
            }
            index += 1
        }
        return nil
    }

    fileprivate static func decodeEntities(_ value: String) -> String {
        guard value.contains("&") else {
            return value
        }
        let named: [String: String] = [
            "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'",
            "nbsp": "\u{00A0}", "mdash": "—", "ndash": "–", "hellip": "…",
            "copy": "©", "reg": "®", "laquo": "«", "raquo": "»",
        ]
        var output = ""
        let characters = Array(value)
        var index = 0
        while index < characters.count {
            guard characters[index] == "&",
                  let semicolon = characters[index...].firstIndex(of: ";"),
                  semicolon - index <= 10
            else {
                output.append(characters[index])
                index += 1
                continue
            }
            let entity = String(characters[(index + 1)..<semicolon])
            if entity.hasPrefix("#x") || entity.hasPrefix("#X") {
                if let code = UInt32(entity.dropFirst(2), radix: 16), let scalar = UnicodeScalar(code) {
                    output.append(Character(scalar))
                    index = semicolon + 1
                    continue
                }
            }
            else if entity.hasPrefix("#") {
                if let code = UInt32(entity.dropFirst()), let scalar = UnicodeScalar(code) {
                    output.append(Character(scalar))
                    index = semicolon + 1
                    continue
                }
            }
            else if let replacement = named[entity.lowercased()] {
                output += replacement
                index = semicolon + 1
                continue
            }
            output.append(characters[index])
            index += 1
        }
        return output
    }
}
