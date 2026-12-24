import SwiftUI

/// 字段级或行内错误提示；使用图标与文字共同表达错误，不只依赖颜色。
public struct QsInlineError: View {
    public let message: String

    public init(_ message: String) {
        self.message = message
    }

    public var body: some View {
        if !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                Image(systemName: "exclamationmark.circle.fill")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.destructive)
                    .accessibilityHidden(true)

                Text(message)
                    .font(AppTypography.error)
                    .foregroundStyle(AppColor.destructive)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
            }
            .accessibilityElement(children: .combine)
        }
    }
}
