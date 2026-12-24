import Community
import Foundation
import Testing

@Suite("CommunityContentCodec")
struct CommunityContentCodecTests {
    private let assetID = "00000000-0000-4000-8000-000000000001"

    /// 解析服务端白名单 HTML：内联样式、标题、列表、引用、图片拆分与非法图片过滤。
    @Test
    func parsesRichHTMLIntoBlocks() {
        let html = """
        <p>普通 <strong>加粗</strong> <em>斜体</em> <s>删除</s> <a href="https://example.com/a?x=1&amp;y=2">链接</a><br />换行 &amp; 实体</p>
        <h2>二级标题</h2>
        <ul><li>条目一</li><li>条目二</li></ul>
        <ol><li>第一步</li></ol>
        <blockquote><p>引用内容</p></blockquote>
        <p>图片前<img data-community-asset-id="\(assetID)" alt="示意图" /><br />图片后</p>
        <img data-community-asset-id="not-a-uuid" />
        <p>尾段</p>
        """
        let document = CommunityContentCodec.parse(html: html)

        #expect(document.blocks.count == 9)
        guard case .paragraph(let firstRuns) = document.blocks[0] else {
            Issue.record("Expected first block paragraph")
            return
        }
        #expect(firstRuns.contains { $0.text == "加粗" && $0.isBold && !$0.isItalic })
        #expect(firstRuns.contains { $0.text == "斜体" && $0.isItalic && !$0.isBold })
        #expect(firstRuns.contains { $0.text == "删除" && $0.isStrikethrough })
        #expect(firstRuns.contains { $0.text == "链接" && $0.link == "https://example.com/a?x=1&y=2" })
        #expect(firstRuns.map(\.text).joined() == "普通 加粗 斜体 删除 链接\n换行 & 实体")

        #expect(document.blocks[1] == .heading(level: 2, [CommunityInlineRun(text: "二级标题")]))
        #expect(document.blocks[2] == .bulletList([[CommunityInlineRun(text: "条目一")], [CommunityInlineRun(text: "条目二")]]))
        #expect(document.blocks[3] == .orderedList([[CommunityInlineRun(text: "第一步")]]))
        #expect(document.blocks[4] == .quote([CommunityInlineRun(text: "引用内容")]))
        #expect(document.blocks[5] == .paragraph([CommunityInlineRun(text: "图片前")]))
        #expect(document.blocks[6] == .image(assetID: assetID, alt: "示意图"))
        #expect(document.blocks[7] == .paragraph([CommunityInlineRun(text: "图片后")]))
        #expect(document.blocks[8] == .paragraph([CommunityInlineRun(text: "尾段")]))
    }

    /// 序列化往返保持块级结构、内联样式、链接与图片资产 ID，并过滤非法链接/图片。
    @Test
    func serializesAndRoundTripsDocument() {
        let document = CommunityContentDocument(blocks: [
            .paragraph([
                CommunityInlineRun(text: "前"),
                CommunityInlineRun(text: "粗斜", isBold: true, isItalic: true),
                CommunityInlineRun(text: "链接", link: "https://example.com"),
                CommunityInlineRun(text: "非法链接", link: "javascript:alert(1)"),
            ]),
            .heading(level: 3, [CommunityInlineRun(text: "小标题")]),
            .quote([CommunityInlineRun(text: "引用\n第二行")]),
            .bulletList([[CommunityInlineRun(text: "一")], [CommunityInlineRun(text: "二")]]),
            .orderedList([[CommunityInlineRun(text: "甲")]]),
            .image(assetID: assetID, alt: "图\"片"),
            .image(assetID: "invalid", alt: nil),
        ])

        let html = CommunityContentCodec.html(from: document)
        #expect(!html.contains("javascript:"))
        #expect(!html.contains("invalid"))
        #expect(html.contains("data-community-asset-id=\"\(assetID)\""))
        #expect(html.contains("&quot;"))

        let reparsed = CommunityContentCodec.parse(html: html)
        #expect(reparsed.blocks.count == 6)
        guard case .paragraph(let runs) = reparsed.blocks[0] else {
            Issue.record("Expected paragraph")
            return
        }
        #expect(runs.contains { $0.text == "粗斜" && $0.isBold && $0.isItalic })
        #expect(runs.contains { $0.text == "链接" && $0.link == "https://example.com" })
        #expect(runs.contains { $0.text == "非法链接" && $0.link == nil })
        #expect(reparsed.blocks[1] == .heading(level: 3, [CommunityInlineRun(text: "小标题")]))
        #expect(reparsed.blocks[2] == .quote([CommunityInlineRun(text: "引用\n第二行")]))
        #expect(reparsed.blocks[5] == .image(assetID: assetID, alt: "图\"片"))
    }

    /// 纯文本提取对齐服务端：忽略图片、合并三个以上换行并去掉首尾空白。
    @Test
    func extractsPlainTextLikeServer() {
        let html = "<p>第一行<br />第二行</p><p><br /></p><p>段落</p><ul><li>项一</li><li>项二</li></ul><img data-community-asset-id=\"\(assetID)\" />"
        let plain = CommunityContentCodec.plainText(fromHTML: html)
        #expect(plain == "第一行\n第二行\n\n段落\n项一\n项二")
        #expect(CommunityContentCodec.normalizePlainText("\n\n a \n\n\n b \n\n") == "a \n\n b")
    }

    /// HTML 为空或解析不出内容时回退纯文本；按 code point 计数并与扩展字素区别。
    @Test
    func fallsBackToPlainTextAndCountsScalars() {
        let fallback = CommunityContentCodec.parse(html: "<p></p>", fallbackPlainText: "  纯文本\n第二行  ")
        #expect(fallback.blocks == [.paragraph([CommunityInlineRun(text: "纯文本\n第二行")])])

        let fromPlain = CommunityContentCodec.document(fromPlainText: "第一行\n第二行")
        #expect(CommunityContentCodec.html(from: fromPlain) == "<p>第一行<br />第二行</p>")
        #expect(CommunityContentCodec.plainText(from: fromPlain) == "第一行\n第二行")

        #expect(CommunityContentCodec.scalarCount("🇨🇳") == 2)
        #expect(CommunityContentCodec.scalarCount("汉字") == 2)
    }

    /// 实体与未知标签处理：支持数字实体与常见命名实体，非法协议链接按纯文本保留。
    @Test
    func decodesEntitiesAndDropsUnsafeLinks() {
        let html = "<p>&#20320;&#22909; &mdash; &laquo;引用&raquo; <a href=\"http://example.com\">ok</a> <a href=\"ftp://x\">no</a></p>"
        let document = CommunityContentCodec.parse(html: html)
        guard case .paragraph(let runs) = document.blocks.first else {
            Issue.record("Expected paragraph")
            return
        }
        #expect(runs.map(\.text).joined() == "你好 — «引用» ok no")
        #expect(runs.first { $0.text == "ok" }?.link == "http://example.com")
        #expect(runs.first { $0.text == "no" }?.link == nil)
    }
}
