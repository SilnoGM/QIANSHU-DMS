import SwiftUI

/// 抽屉吸底操作栏背景：`air` 色纵向柔和渐隐，并延伸覆盖底部安全区。
///
/// 不使用 `surface` 平铺白底：半透明白色叠在 `AirBackground` 网格上会接近纯白，
/// 与蓝灰网格背景形成明显的矩形色块和硬接缝。改用顶部透明 → `air @ 0.94` 的柔和渐隐，
/// 与 Sheet 网格背景自然衔接，底部保持稳定浅灰且在内容滚动时具备遮挡能力。
public struct QsSheetFooterBackdrop: View {
    public init() {}

    public var body: some View {
        LinearGradient(
            stops: [
                .init(color: AppColor.air.opacity(0), location: 0),
                .init(color: AppColor.air.opacity(0.94), location: 0.18),
                .init(color: AppColor.air.opacity(0.96), location: 0.78),
                .init(color: AppColor.air.opacity(0.96), location: 1),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea(edges: .bottom)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
