import Community
import DesignSystem
import SwiftUI

/// 社群正文原生富文本渲染：按服务端白名单块模型排版，不使用 WebView。
///
/// 段落/标题/列表/引用使用 AttributedString 内联样式（粗体、斜体、删除线、链接），
/// 正文图片走 Bearer 鉴权图片组件并支持点击全屏查看。
struct CommunityRichContentView: View {
    let document: CommunityContentDocument
    let imageStore: CommunityImageStore

    @State private var selectedImage: CommunityImageSelection?

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            ForEach(Array(document.blocks.enumerated()), id: \.offset) { _, block in
                blockView(block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fullScreenCover(item: $selectedImage) { selection in
            CommunityImageViewer(assetID: selection.id, imageStore: imageStore)
        }
    }

    @ViewBuilder
    private func blockView(_ block: CommunityContentBlock) -> some View {
        switch block {
        case .paragraph(let runs):
            paragraphView(runs, font: AppTypography.body)

        case .heading(let level, let runs):
            paragraphView(runs, font: level == 2 ? AppTypography.pageTitle : AppTypography.sectionTitle)
                .padding(.top, AppSpacing.xs)
                .accessibilityAddTraits(.isHeader)

        case .quote(let runs):
            HStack(alignment: .top, spacing: AppSpacing.md) {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(AppColor.brand.opacity(0.55))
                    .frame(width: 3)
                    .accessibilityHidden(true)

                paragraphView(runs, font: AppTypography.body, color: AppColor.titanium)
            }
            .padding(AppSpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AppColor.tile, in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous))

        case .bulletList(let items):
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    listRow(marker: "•", runs: item, index: index)
                }
            }

        case .orderedList(let items):
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    listRow(marker: "\(index + 1).", runs: item, index: index)
                }
            }

        case .image(let assetID, let alt):
            CommunityImageView(
                assetID: assetID,
                alt: alt,
                imageStore: imageStore
            ) { id in
                selectedImage = CommunityImageSelection(id: id)
            }
        }
    }

    private func paragraphView(
        _ runs: [CommunityInlineRun],
        font: Font,
        color: Color = AppColor.ink
    ) -> some View {
        Text(attributedText(runs, baseFont: font, baseColor: color))
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func listRow(
        marker: String,
        runs: [CommunityInlineRun],
        index: Int
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            Text(marker)
                .font(AppTypography.body.monospacedDigit())
                .foregroundStyle(AppColor.titanium)
                .frame(minWidth: 20, alignment: .trailing)
                .accessibilityHidden(true)

            paragraphView(runs, font: AppTypography.body)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(marker) \(runs.map(\.text).joined())")
    }

    private func attributedText(
        _ runs: [CommunityInlineRun],
        baseFont: Font,
        baseColor: Color
    ) -> AttributedString {
        var output = AttributedString()
        for run in runs {
            var part = AttributedString(run.text)
            var font = baseFont
            if run.isBold {
                font = font.bold()
            }
            if run.isItalic {
                font = font.italic()
            }
            part.font = font
            part.foregroundColor = baseColor
            if run.isStrikethrough {
                part.strikethroughStyle = .single
            }
            if let link = run.link, let url = URL(string: link) {
                part.link = url
                part.foregroundColor = AppColor.brand
                part.underlineStyle = .single
            }
            output.append(part)
        }
        return output
    }
}

/// 正文图片全屏查看的全屏项。
struct CommunityImageSelection: Identifiable {
    let id: String
}
