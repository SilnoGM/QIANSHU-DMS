import Community
import Foundation
import SwiftUI
import Testing
import UIKit

@testable import QianshuDMS

@Suite("CommunityRichTextEditor 序列化")
@MainActor
struct CommunityRichTextEditorTests {
    private let assetID = "22222222-2222-4222-8222-222222222222"

    private func makeCoordinator() -> (CommunityRichTextCoordinator, UITextView) {
        let bridge = CommunityRichTextEditorBridge()
        let view = CommunityRichTextEditor(
            html: .constant(""),
            isDisabled: false,
            bridge: bridge,
            loadImage: { _ in nil }
        )
        let coordinator = CommunityRichTextCoordinator(view)
        let textView = UITextView()
        coordinator.textView = textView
        coordinator.bridge = bridge
        textView.delegate = coordinator
        bridge.coordinator = coordinator
        return (coordinator, textView)
    }

    /// 富文本回填后再序列化应保留标题、内联样式、链接、列表、引用与图片。
    @Test
    func roundTripsRichContentThroughTextView() throws {
        let html = """
        <p>普通 <strong>加粗</strong> <em>斜体</em> <s>删除</s> <a href="https://example.com/a">链接</a><br />换行</p>
        <h2>二级标题</h2>
        <h3>三级标题</h3>
        <blockquote><p>引用内容</p></blockquote>
        <ul><li>条目一</li><li>条目二</li></ul>
        <ol><li>第一步</li><li>第二步</li></ol>
        <img data-community-asset-id="\(assetID)" alt="示意图" />
        """
        let (coordinator, textView) = makeCoordinator()
        coordinator.setText(html)
        let output = coordinator.currentHTML()

        #expect(output.contains("<strong>加粗</strong>"))
        #expect(output.contains("<em>斜体</em>"))
        #expect(output.contains("<s>删除</s>"))
        #expect(output.contains("<a href=\"https://example.com/a\">链接</a>"))
        #expect(output.contains("<h2>二级标题</h2>"))
        #expect(output.contains("<h3>三级标题</h3>"))
        #expect(output.contains("<blockquote><p>引用内容</p></blockquote>"))
        #expect(output.contains("<ul><li>条目一</li><li>条目二</li></ul>"))
        #expect(output.contains("<ol><li>第一步</li><li>第二步</li></ol>"))
        #expect(output.contains("<img data-community-asset-id=\"\(assetID)\" alt=\"示意图\" />"))
        #expect(CommunityContentCodec.plainText(fromHTML: output).contains("普通 加粗 斜体 删除 链接\n换行"))
        #expect(textView.textStorage.length > 0)
    }

    /// 工具栏切换块样式后序列化结果同步更新，并保留列表标记不写入正文。
    @Test
    func toolbarBlockStyleAndBoldSerializeCorrectly() {
        let (coordinator, textView) = makeCoordinator()
        coordinator.setText("<p>第一段</p><p>第二段</p>")

        // 光标放在第二段。
        let secondParagraphLocation = (textView.text as NSString).range(of: "第二段").location
        textView.selectedRange = NSRange(location: secondParagraphLocation, length: 0)
        coordinator.apply(.setBlock(.heading2))
        #expect(coordinator.currentHTML().contains("<h2>第二段</h2>"))

        coordinator.apply(.setBlock(.bulletList))
        let htmlAfterList = coordinator.currentHTML()
        #expect(htmlAfterList.contains("<ul><li>第二段</li></ul>"))
        #expect(!htmlAfterList.contains("•"))

        coordinator.apply(.setBlock(.paragraph))
        let textRange = (textView.text as NSString).range(of: "第二段")
        textView.selectedRange = textRange
        coordinator.apply(.toggleBold)
        coordinator.apply(.setBlock(.bulletList))
        coordinator.textViewDidChange(textView)
        let html = coordinator.currentHTML()
        #expect(html == "<p>第一段</p><ul><li><strong>第二段</strong></li></ul>")
    }

    /// 空正文切换块样式后输入文字应使用该样式并正确序列化。
    @Test
    func emptyDocumentTypingUsesSelectedBlockStyle() {
        let (coordinator, textView) = makeCoordinator()
        coordinator.setText("")
        coordinator.apply(.setBlock(.heading3))
        textView.insertText("标题文字")
        coordinator.textViewDidChange(textView)
        #expect(coordinator.currentHTML() == "<h3>标题文字</h3>")
    }

    /// 选中文字应用/移除链接与插入图片附件均能正确序列化，无选区时不修改文本。
    @Test
    func linkAndImageInsertionSerializeSafely() {
        let (coordinator, textView) = makeCoordinator()
        coordinator.setText("<p>访问官网</p>")
        let range = (textView.text as NSString).range(of: "官网")
        textView.selectedRange = range
        coordinator.applyLink("https://example.com/docs")
        #expect(coordinator.currentHTML().contains("<a href=\"https://example.com/docs\">官网</a>"))

        coordinator.applyLink("javascript:alert(1)")
        #expect(!coordinator.currentHTML().contains("javascript:"))

        coordinator.applyLink("")
        #expect(!coordinator.currentHTML().contains("<a "))

        textView.selectedRange = NSRange(location: textView.textStorage.length, length: 0)
        coordinator.insertImage(assetID: assetID, alt: "图片")
        let html = coordinator.currentHTML()
        #expect(html.contains("<img data-community-asset-id=\"\(assetID)\" alt=\"图片\" />"))
        #expect(CommunityContentCodec.plainText(fromHTML: html) == "访问官网")
    }
}
