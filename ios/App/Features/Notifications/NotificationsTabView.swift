import DesignSystem
import SwiftUI

/// 通知 Tab 的正式壳占位页：站内通知接口接入前展示空态。
///
/// Tab 角标由 `NotificationBadgeStore` 统一驱动，当前未读数为 0 时不显示角标。
struct NotificationsTabView: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                QsEmptyState(
                    title: "暂无通知",
                    message: "站内通知将在后续版本接入。",
                    systemImage: "bell"
                )
                .padding(.top, AppSpacing.xxl)
                .padding(.horizontal, AppSpacing.pageHorizontal)
            }
            .background(AppColor.groupedBackground)
            .navigationTitle("通知")
            .navigationBarTitleDisplayMode(.large)
        }
    }
}
