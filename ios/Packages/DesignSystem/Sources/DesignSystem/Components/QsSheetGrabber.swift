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
///
/// 动效：抽屉首次呈现延迟 400ms（待系统 Sheet 上滑动效基本落定）播放一次「拉伸 → 回缩 → 弹回」三阶段关键帧动画，
/// 仅缩放内部胶囊（不触发布局与 detent 变化）；Reduce Motion 时保持静态。
public struct QsSheetGrabber: View {
    /// 指示条胶囊距 Sheet 顶边的统一留白。
    public static let topSpacing: CGFloat = 12

    /// 指示条胶囊尺寸（36×5pt）。
    public static let size = CGSize(width: 36, height: 5)

    /// 指示条顶部区域占用总高度（顶部留白 + 胶囊高度），供自适应 detent 叠加。
    public static let occupiedHeight: CGFloat = topSpacing + size.height

    /// 抽屉呈现后等待系统 Sheet 上滑动效基本落定再播放，确保用户看到完整动效。
    private static let playDelay: Duration = .milliseconds(400)

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var playToken = 0

    public init() {}

    public var body: some View {
        Capsule()
            .fill(AppColor.titanium2.opacity(0.45))
            .frame(width: Self.size.width, height: Self.size.height)
            .keyframeAnimator(initialValue: GrabberPose(), trigger: playToken) { content, pose in
                content.scaleEffect(x: pose.scaleX, y: pose.scaleY)
            } keyframes: { _ in
                // 拉伸：水平拉长并轻微压扁，略带橡皮筋手感。
                KeyframeTrack(\.scaleX) {
                    LinearKeyframe(1.75, duration: 0.14, timingCurve: .easeOut)
                    LinearKeyframe(0.78, duration: 0.12, timingCurve: .easeInOut)
                    SpringKeyframe(
                        1.0,
                        duration: 0.36,
                        spring: .init(response: 0.36, dampingRatio: 0.64)
                    )
                }
                KeyframeTrack(\.scaleY) {
                    LinearKeyframe(0.90, duration: 0.14, timingCurve: .easeOut)
                    LinearKeyframe(1.10, duration: 0.12, timingCurve: .easeInOut)
                    SpringKeyframe(
                        1.0,
                        duration: 0.36,
                        spring: .init(response: 0.36, dampingRatio: 0.64)
                    )
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, Self.topSpacing)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
            .task {
                guard !reduceMotion else {
                    return
                }
                try? await Task.sleep(for: Self.playDelay)
                guard !Task.isCancelled, !reduceMotion else {
                    return
                }
                playToken += 1
            }
    }
}

/// 指示条关键帧动画的可动画属性。
private struct GrabberPose {
    var scaleX: CGFloat = 1
    var scaleY: CGFloat = 1
}
