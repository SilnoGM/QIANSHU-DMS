import DesignSystem
import SwiftUI

/// 登录页品牌图标，复用正式 App 图标视觉。
///
/// 系统只负责桌面图标的圆角裁切，页内展示需自行裁切圆角并补轻边框，
/// 否则白色图标在亮色分组背景上边界不明显。
struct BrandMarkView: View {
    var size: CGFloat = 64

    var body: some View {
        Image("BrandMark")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            // 与 iOS 系统图标圆角比例保持一致（约 22%）。
            .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                    .strokeBorder(AppColor.separator.opacity(0.6), lineWidth: 0.5)
            }
            .accessibilityHidden(true)
    }
}
