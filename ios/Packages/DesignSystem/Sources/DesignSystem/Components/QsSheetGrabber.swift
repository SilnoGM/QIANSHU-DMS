import SwiftUI

/// 统一底部抽屉顶部拖拽指示条（替代系统 grabber）。
///
/// 系统 `.presentationDragIndicator(.visible)` 的纵向位置由 iOS 固定在贴顶约 5–6pt 且无法调整，
/// 视觉上过于贴近 Sheet 顶边。统一规范为自绘 36×5pt 胶囊：`titanium2 @ 0.45` 填充，
/// 距 Sheet 顶边 12pt（含自身占位共 17pt），水平居中且固定不随内容滚动，不参与命中与朗读。
///
/// 使用约定：抽屉页面设置 `.presentationDragIndicator(.hidden)`，在固定顶部放置 `QsSheetGrabber()`，
/// 其下方内容与指示条保持 `AppSpacing.md`（12pt）间距，使正文从 Sheet 顶边约 29pt 开始；
/// 自适应高度 detent 计算时需额外叠加 `QsSheetGrabber.occupiedHeight`。
public struct QsSheetGrabber: View {
    /// 指示条胶囊距 Sheet 顶边的统一留白。
    public static let topSpacing: CGFloat = 12

    /// 指示条胶囊尺寸（36×5pt）。
    public static let size = CGSize(width: 36, height: 5)

    /// 指示条顶部区域占用总高度（顶部留白 + 胶囊高度），供自适应 detent 叠加。
    public static let occupiedHeight: CGFloat = topSpacing + size.height

    public init() {}

    public var body: some View {
        Capsule()
            .fill(AppColor.titanium2.opacity(0.45))
            .frame(width: Self.size.width, height: Self.size.height)
            .frame(maxWidth: .infinity)
            .padding(.top, Self.topSpacing)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}
