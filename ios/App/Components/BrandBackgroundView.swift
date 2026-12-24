import DesignSystem
import SwiftUI

/// 身份与账号页面的浅色品牌背景：在系统分组背景上叠加低透明度品牌色弧形。
///
/// 所有颜色由语义令牌解析，亮暗外观自动适配；`intensity` 控制装饰强度，
/// 登录页使用完整强度，个人中心等页面使用弱化版本避免干扰卡片阅读。
struct BrandBackgroundView: View {
    var intensity: Double = 1

    var body: some View {
        ZStack {
            AppColor.groupedBackground

            GeometryReader { proxy in
                let width = proxy.size.width
                let height = proxy.size.height

                ZStack {
                    Circle()
                        .fill(AppColor.brand.opacity(0.10 * intensity))
                        .frame(width: width * 1.2, height: width * 1.2)
                        .position(x: width * 0.92, y: height * 0.02)

                    Capsule()
                        .fill(AppColor.brand.opacity(0.07 * intensity))
                        .frame(width: width * 1.55, height: height * 0.28)
                        .rotationEffect(.degrees(-24))
                        .position(x: width * 0.62, y: height * 0.16)

                    Capsule()
                        .fill(AppColor.brand.opacity(0.05 * intensity))
                        .frame(width: width * 1.35, height: height * 0.24)
                        .rotationEffect(.degrees(18))
                        .position(x: width * 0.30, y: height * 0.38)
                }
                .blur(radius: 16)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
        .ignoresSafeArea()
    }
}
