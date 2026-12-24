import SwiftUI

/// 状态标签色调，对齐 Web `status-tag-tone.ts` 的五档语义色板。
public enum QsStatusTagTone: Sendable {
    /// 品牌绿：成功、已完成、可用。
    case success
    /// 琥珀：警告、待处理、临期。
    case warning
    /// Web 危险红：失败、作废、异常。
    case danger
    /// Web 天蓝：中性提示、信息。
    case info
    /// 中性：常规状态、辅助信息。
    case neutral
}

/// 状态标签：对齐 Web 的 `border-*/35 + bg-*/10 + text-*` 浅色胶囊样式。
///
/// 标签只用于小面积状态表达，仍需保证文字可读；不用于大面积背景或主操作按钮。
public struct QsStatusTag: View {
    private let title: String
    private let tone: QsStatusTagTone

    public init(_ title: String, tone: QsStatusTagTone = .neutral) {
        self.title = title
        self.tone = tone
    }

    public var body: some View {
        Text(title)
            .font(AppTypography.caption.weight(.semibold))
            .foregroundStyle(foreground)
            .padding(.horizontal, AppSpacing.sm)
            .padding(.vertical, AppSpacing.xs)
            .background(background, in: Capsule())
            .overlay {
                Capsule()
                    .strokeBorder(border, lineWidth: 1)
            }
            .fixedSize()
            .accessibilityElement(children: .combine)
    }

    /// 标签文字色：亮暗模式均由令牌解析，保证在内容卡表面满足 4.5:1。
    private var foreground: Color {
        switch tone {
        case .success:
            AppColor.brand
        case .warning:
            AppColor.warning
        case .danger:
            AppColor.destructive
        case .info:
            AppColor.info
        case .neutral:
            AppColor.titanium
        }
    }

    /// 标签底色：对齐 Web 的 10% 语义色 wash。
    private var background: Color {
        switch tone {
        case .success:
            AppColor.brandWash
        case .warning:
            AppColor.warningWash
        case .danger:
            AppColor.destructiveWash
        case .info:
            AppColor.infoWash
        case .neutral:
            AppColor.tile
        }
    }

    /// 标签描边：对齐 Web 的 35% 语义色边框；中性标签使用 hair。
    private var border: Color {
        switch tone {
        case .success:
            AppColor.brandBorder
        case .warning:
            AppColor.warningBorder
        case .danger:
            AppColor.destructiveBorder
        case .info:
            AppColor.infoBorder
        case .neutral:
            AppColor.hair
        }
    }
}
