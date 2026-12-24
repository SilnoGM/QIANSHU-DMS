import Auth
import DesignSystem
import SwiftUI

/// 业务 Tab 的正式壳占位页：air mesh + 玻璃顶栏 + 真实权限 Hero 卡 + 玻璃圆空态。
///
/// 业务目录与模块页面后续分批接入；当前只展示登录上下文中的真实权限数量，不展示模拟入口。
struct BusinessTabView: View {
    let context: AuthContext

    var body: some View {
        NavigationStack {
            ZStack {
                AirBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: AppSpacing.sectionGap) {
                        permissionCard

                        QsEmptyState(
                            title: "业务模块将在后续版本提供",
                            message: permissionMessage,
                            systemImage: "square.grid.2x2"
                        )
                    }
                    .padding(.horizontal, AppSpacing.pageHorizontal)
                    .padding(.top, AppSpacing.lg)
                    .padding(.bottom, AppSpacing.xxl)
                }
                .scrollIndicators(.hidden)
                .scrollEdgeEffectStyle(.soft, for: .top)
                .safeAreaBar(edge: .top, spacing: 0) {
                    GlassPageHeader(title: "业务")
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var permissionCard: some View {
        QsContentCard(
            padding: AppSpacing.cardPaddingHero,
            cornerRadius: AppRadius.cardHero
        ) {
            QsHeroNumber(
                caption: "已授权权限",
                value: "\(context.permissions.count)",
                unit: "项"
            )
        }
    }

    private var permissionMessage: String {
        context.permissions.isEmpty
            ? "当前账号暂无可用权限，请联系管理员分配。"
            : "当前账号已授权 \(context.permissions.count) 项权限，业务目录与模块页面将在后续版本分批接入。"
    }
}
