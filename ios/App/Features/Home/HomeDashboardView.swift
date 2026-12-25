import Auth
import DesignSystem
import Home
import SwiftUI

/// 首页主体：单列纵向滚动四区块（公告 → 业绩目标 → 出单日历 → 业绩排行榜）。
///
/// 各区块独立加载、错误与无权限，互不阻塞；下拉刷新顺序重拉当前有权限的区块，
/// 目标强制弹窗与管理员调整确认由 `SalesTargetGateModel` 在 `MainShellView` 级呈现。
struct HomeDashboardView: View {
    let context: AuthContext
    let gate: SalesTargetGateModel
    let announcementModel: AnnouncementBoardModel
    let calendarModel: OrderCalendarModel
    let leaderboardModel: LeaderboardModel
    let imageStore: CommunityImageStore

    private var canReadPerformance: Bool {
        context.permissions.contains("sales-performance:read")
    }

    private var canViewTeamPerformance: Bool {
        context.permissions.contains("sales-performance:read-team")
    }

    private var canReadSalesOrders: Bool {
        context.permissions.contains("sales-orders:read")
    }

    var body: some View {
        ScrollView {
            VStack(spacing: AppSpacing.cardGap) {
                HomeAnnouncementCard(model: announcementModel)

                SalesTargetCard(
                    gate: gate,
                    canRead: canReadPerformance,
                    canViewTeam: canViewTeamPerformance
                )

                if canReadSalesOrders {
                    OrderCalendarCard(model: calendarModel, imageStore: imageStore)
                }
                else {
                    HomeNoPermissionCard(
                        title: "出单日历",
                        message: "当前账号没有查看出单日历的权限"
                    )
                }

                if canReadPerformance {
                    LeaderboardCard(model: leaderboardModel, imageStore: imageStore)
                }
                else {
                    HomeNoPermissionCard(
                        title: "业绩排行榜",
                        message: "当前账号没有查看业绩排行榜的权限"
                    )
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
            // 主壳底部是浮空玻璃导航胶囊，未计入滚动视图安全区；底部额外留出胶囊高度与呼吸空间，
            // 保证滚动到底时排行榜页脚不被底栏遮挡。
            .padding(.bottom, AppSpacing.xxl + AppControlSize.glassCircle)
        }
        .scrollIndicators(.hidden)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .refreshable {
            await refreshAll()
        }
    }

    /// 下拉刷新：按顺序刷新公告与有权限的数据块；单块失败只在各自卡片内展示错误。
    private func refreshAll() async {
        await announcementModel.refresh()
        if canReadPerformance {
            await gate.refreshTargets(showLoading: false, presentGate: true)
        }
        if canReadSalesOrders {
            await calendarModel.refresh()
        }
        if canReadPerformance {
            await leaderboardModel.refresh()
        }
    }
}

/// 无权限区块占位卡：保持区块标题与 Web 一致的提示文案。
private struct HomeNoPermissionCard: View {
    let title: String
    let message: String

    var body: some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact) {
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                HomeCardHeader(title: title)
                HomeCardStateView(systemImage: "shield.slash", title: message)
            }
        }
    }
}
