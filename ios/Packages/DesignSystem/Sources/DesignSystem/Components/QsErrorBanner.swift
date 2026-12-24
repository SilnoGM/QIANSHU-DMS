import SwiftUI

/// 表单级错误横幅，用于网络失败、限流或服务端整体错误。
///
/// 使用 Web 危险红低透明度 wash 与可访问 destructive 文本；错误信息保持在页面内稳定展示，
/// 可选提供重试与关闭动作，不默认弹出阻塞式弹窗。
public struct QsErrorBanner: View {
    private let message: String
    private let retryTitle: String
    private let onRetry: (() -> Void)?
    private let onDismiss: (() -> Void)?

    public init(
        _ message: String,
        retryTitle: String = "重试",
        onRetry: (() -> Void)? = nil,
        onDismiss: (() -> Void)? = nil
    ) {
        self.message = message
        self.retryTitle = retryTitle
        self.onRetry = onRetry
        self.onDismiss = onDismiss
    }

    public var body: some View {
        HStack(alignment: .top, spacing: AppSpacing.sm) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.destructive)
                .padding(.top, 2)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                Text(message)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.ink)
                    .fixedSize(horizontal: false, vertical: true)

                if let onRetry {
                    Button(action: onRetry) {
                        Text(retryTitle)
                            .font(AppTypography.caption.weight(.semibold))
                            .foregroundStyle(AppColor.destructive)
                            .frame(minHeight: AppControlSize.minimumTouchTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(retryTitle)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let onDismiss {
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(AppTypography.caption.weight(.semibold))
                        .foregroundStyle(AppColor.titanium)
                        .frame(
                            width: AppControlSize.minimumTouchTarget,
                            height: AppControlSize.minimumTouchTarget
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("关闭提示")
            }
        }
        .padding(AppSpacing.md)
        .background(
            AppColor.destructiveWash,
            in: RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous)
                .strokeBorder(AppColor.destructiveBorder, lineWidth: 1)
        }
    }
}
