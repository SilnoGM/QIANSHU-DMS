import Auth
import CoreKit
import DesignSystem
import SwiftUI

/// 首页 Tab：air mesh + 自定义玻璃顶栏 + 真实账号权限 Hero 卡 + 后续内容空态。
///
/// 当前为正式导航壳版本，公告、业绩与常用入口等待业务接口接入后补充；
/// 页面仅使用登录/恢复会话拿到的 `AuthContext`，不发起网络请求，不放置模拟数据。
struct HomeTabView: View {
    let session: AppSession
    let context: AuthContext

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var isShowingProfile = false

    private var displayName: String {
        let trimmed = context.user.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? context.user.username : trimmed
    }

    private var dateCaption: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M 月 d 日 EEEE"
        let date = formatter.string(from: Date())
        return "\(date) · \(session.configuration.environment.displayName)环境"
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AirBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: AppSpacing.sectionGap) {
                        heroCard
                        homeEmptyState
                    }
                    .padding(.horizontal, AppSpacing.pageHorizontal)
                    .padding(.top, AppSpacing.lg)
                    .padding(.bottom, AppSpacing.xxl)
                }
                .scrollEdgeEffectStyle(.soft, for: .top)
                .safeAreaBar(edge: .top, spacing: 0) {
                    GlassPageHeader(caption: dateCaption, title: "首页") {
                        QsGlassIconButton(
                            systemImage: "person.crop.circle",
                            accessibilityLabel: "个人中心"
                        ) {
                            isShowingProfile = true
                        }
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $isShowingProfile) {
                PersonalCenterView(session: session, context: context)
            }
        }
    }

    /// 数据 Hero 卡：使用真实账号与权限数据，不虚构业绩指标。
    private var heroCard: some View {
        QsContentCard(
            padding: AppSpacing.cardPaddingHero,
            cornerRadius: AppRadius.cardHero
        ) {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                heroHeader

                QsHeroNumber(
                    caption: "已授权权限",
                    value: "\(context.permissions.count)",
                    unit: "项"
                )

                HStack(spacing: AppSpacing.md) {
                    QsStatTile(
                        "当前环境",
                        value: session.configuration.environment.displayName,
                        cornerRadius: AppRadius.innerTileLarge
                    )
                    QsStatTile(
                        "权限项",
                        value: "\(context.permissions.count)",
                        cornerRadius: AppRadius.innerTileLarge
                    )
                }
            }
        }
    }

    /// 大字号下把环境胶囊换到姓名下方，避免姓名/用户名被挤压截断。
    @ViewBuilder
    private var heroHeader: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                greetingBlock
                EnvironmentBadge(environment: session.configuration.environment)
            }
        }
        else {
            HStack(alignment: .center, spacing: AppSpacing.md) {
                greetingBlock
                Spacer(minLength: AppSpacing.sm)
                EnvironmentBadge(environment: session.configuration.environment)
            }
        }
    }

    private var greetingBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("你好，\(displayName)")
                .font(AppTypography.accountName)
                .foregroundStyle(AppColor.ink)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            Text("@\(context.user.username)")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var homeEmptyState: some View {
        QsEmptyState(
            title: "首页内容将在后续版本提供",
            message: "公告、业绩与常用入口将在数据接口接入后展示。",
            systemImage: "house"
        )
    }
}
