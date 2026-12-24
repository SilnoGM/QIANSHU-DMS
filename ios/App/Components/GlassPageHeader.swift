import DesignSystem
import SwiftUI

/// 主页面自定义玻璃顶栏：左侧 caption + 大标题，右侧允许放 44pt 玻璃圆真实入口。
///
/// 顶栏不绘制背景与分割线，配合 ScrollView 的 `.scrollEdgeEffectStyle(.soft, for: .top)`
/// 与 `.safeAreaBar(edge: .top)` 使用，使内容从玻璃层下方滚动穿过。
struct GlassPageHeader<Trailing: View>: View {
    private let caption: String?
    private let title: String
    private let trailing: Trailing

    init(
        caption: String? = nil,
        title: String,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.caption = caption
        self.title = title
        self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: AppSpacing.md) {
            VStack(alignment: .leading, spacing: 2) {
                if let caption, !caption.isEmpty {
                    Text(caption)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text(title)
                    .font(AppTypography.largeTitle)
                    .foregroundStyle(AppColor.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityAddTraits(.isHeader)

            Spacer(minLength: AppSpacing.sm)

            trailing
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.xs)
        .padding(.bottom, AppSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension GlassPageHeader where Trailing == EmptyView {
    /// 无右侧操作的主页面顶栏。
    init(caption: String? = nil, title: String) {
        self.init(caption: caption, title: title) {
            EmptyView()
        }
    }
}

/// 压栈页自定义玻璃顶栏：左侧 44pt 返回玻璃圆，右侧可选操作。
///
/// 页面需隐藏系统导航栏；返回动作调用方注入，确保同时保留滑动返回与 VoiceOver 返回语义。
struct GlassBackBar<Trailing: View>: View {
    private let backLabel: String
    private let onBack: () -> Void
    private let trailing: Trailing

    init(
        backLabel: String = "返回",
        onBack: @escaping () -> Void,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.backLabel = backLabel
        self.onBack = onBack
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: AppSpacing.sm) {
            QsGlassIconButton(
                systemImage: "chevron.left",
                accessibilityLabel: backLabel,
                action: onBack
            )

            Spacer(minLength: 0)

            trailing
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.vertical, AppSpacing.sm)
        .frame(maxWidth: .infinity)
    }
}

extension GlassBackBar where Trailing == EmptyView {
    /// 无右侧操作的返回顶栏。
    init(backLabel: String = "返回", onBack: @escaping () -> Void) {
        self.init(backLabel: backLabel, onBack: onBack) {
            EmptyView()
        }
    }
}
