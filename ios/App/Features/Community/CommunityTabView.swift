import DesignSystem
import SwiftUI

/// 社群 Tab 的正式壳占位页：air mesh + 玻璃顶栏 + 玻璃圆空态。
///
/// 帖子列表与详情接口接入前展示空态，不放置模拟帖子或假入口。
struct CommunityTabView: View {
    var body: some View {
        NavigationStack {
            ZStack {
                AirBackground()

                ScrollView {
                    QsEmptyState(
                        title: "暂无社群内容",
                        message: "帖子列表与详情将在后续版本接入。",
                        systemImage: "bubble.left.and.bubble.right"
                    )
                    .padding(.top, AppSpacing.xxl)
                    .padding(.horizontal, AppSpacing.pageHorizontal)
                }
                .scrollEdgeEffectStyle(.soft, for: .top)
                .safeAreaBar(edge: .top, spacing: 0) {
                    GlassPageHeader(caption: "团队交流", title: "社群")
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }
}
