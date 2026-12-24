import DesignSystem
import SwiftUI

/// 品牌图标视图，仅使用项目自有 BrandMark 资产，不使用 Apple 或其他第三方素材。
///
/// 系统只负责桌面图标的圆角裁切，页内展示需自行裁切连续圆角并补 hair 描边，
/// 否则白色图标在 air 背景上边界不明显。
struct BrandMarkView: View {
    var size: CGFloat = 64

    var body: some View {
        Image("BrandMark")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            // 与 iOS 系统图标圆角比例保持一致（约 24%）。
            .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                    .strokeBorder(AppColor.hair, lineWidth: 0.5)
            }
            .shadow(color: AppColor.cardShadow, radius: 18, x: 0, y: 8)
            .accessibilityHidden(true)
    }
}
