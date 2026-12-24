import SwiftUI

/// 全局空气背景：3×3 `MeshGradient`，冷色在上、`air` 居中、暖银与薄荷在底部两角。
///
/// 所有页面（登录、改密、个人中心、四 Tab、空态/加载/错误）统一使用本背景；
/// 开启 Reduce Transparency 时退回纯色 `air`，避免额外透明层影响可读性。
public struct AirBackground: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    public init() {}

    public var body: some View {
        ZStack {
            AppColor.air

            if !reduceTransparency {
                MeshGradient(
                    width: 3,
                    height: 3,
                    points: [
                        SIMD2<Float>(0, 0), SIMD2<Float>(0.5, 0), SIMD2<Float>(1, 0),
                        SIMD2<Float>(0, 0.5), SIMD2<Float>(0.5, 0.5), SIMD2<Float>(1, 0.5),
                        SIMD2<Float>(0, 1), SIMD2<Float>(0.5, 1), SIMD2<Float>(1, 1),
                    ],
                    colors: [
                        AppColor.airIce, AppColor.airIce, AppColor.airIce,
                        AppColor.air, AppColor.air, AppColor.air,
                        AppColor.airSilver, AppColor.air, AppColor.airMint,
                    ]
                )
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
