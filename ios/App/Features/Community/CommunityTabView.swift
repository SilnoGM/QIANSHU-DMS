import DesignSystem
import SwiftUI

/// 社群 Tab 的正式壳占位页：帖子列表与详情接口接入前展示空态。
struct CommunityTabView: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                QsEmptyState(
                    title: "暂无社群内容",
                    message: "帖子列表与详情将在后续版本接入。",
                    systemImage: "bubble.left.and.bubble.right"
                )
                .padding(.top, AppSpacing.xxl)
                .padding(.horizontal, AppSpacing.pageHorizontal)
            }
            .background(AppColor.groupedBackground)
            .navigationTitle("社群")
            .navigationBarTitleDisplayMode(.large)
        }
    }
}
