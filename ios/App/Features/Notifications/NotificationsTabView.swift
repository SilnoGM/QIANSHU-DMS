import DesignSystem
import SwiftUI

/// 通知 Tab 的正式壳占位页：air mesh + 玻璃顶栏 + 玻璃圆空态。
///
/// Tab 角标由 `NotificationBadgeStore` 统一驱动，当前未读数为 0 时不显示角标。
struct NotificationsTabView: View {
    var body: some View {
        NavigationStack {
            ZStack {
                AirBackground()

                ScrollView {
                    QsEmptyState(
                        title: "暂无通知",
                        message: "站内通知将在后续版本接入。",
                        systemImage: "bell"
                    )
                    .padding(.top, AppSpacing.xxl)
                    .padding(.horizontal, AppSpacing.pageHorizontal)
                }
                .scrollIndicators(.hidden)
                .scrollEdgeEffectStyle(.soft, for: .top)
                .safeAreaBar(edge: .top, spacing: 0) {
                    GlassPageHeader(title: "通知")
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }
}
