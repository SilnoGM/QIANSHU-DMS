import Auth
import CoreKit
import DesignSystem
import SwiftUI
import UIKit

/// 首页 Tab：air mesh + 自定义玻璃顶栏 + 真实账号权限 Hero 卡 + 后续内容空态。
///
/// 当前为正式导航壳版本，公告、业绩与常用入口等待业务接口接入后补充；
/// 页面仅使用登录/恢复会话拿到的 `AuthContext`，不发起网络请求，不放置模拟数据；
/// 首页右上角椭圆玻璃入口显示头像+用户名，点击压栈进入个人中心。
struct HomeTabView: View {
    let session: AppSession
    let context: AuthContext
    @Binding var isBottomBarHidden: Bool

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var isShowingProfile = false
    @State private var avatarImage: UIImage?

    private var displayName: String {
        let trimmed = context.user.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? context.user.username : trimmed
    }

    /// 入口名称宽度：按实际文字宽度显示，最大不超过 5 个汉字的宽度。
    private var profileEntryTextWidth: CGFloat {
        let baseFont = UIFont.systemFont(ofSize: 15, weight: .medium)
        let font = UIFontMetrics(forTextStyle: .subheadline).scaledFont(for: baseFont)
        let attributes: [NSAttributedString.Key: Any] = [.font: font]
        let actualWidth = (displayName as NSString).size(withAttributes: attributes).width
        let maxWidth = (String(repeating: "国", count: 5) as NSString).size(withAttributes: attributes).width
        return ceil(min(actualWidth, maxWidth)) + 1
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
                    GlassPageHeader(title: "首页") {
                        profileEntryButton
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $isShowingProfile) {
                PersonalCenterView(session: session, context: context, showsBackButton: true)
            }
            .onChange(of: isShowingProfile) { _, isPresented in
                // 个人中心是首页子页面：进入时隐藏底部导航，返回首页后恢复。
                isBottomBarHidden = isPresented
            }
            .onAppear {
                isBottomBarHidden = isShowingProfile
            }
            .task {
                await loadAvatar()
            }
        }
    }

    /// 首页右上角椭圆玻璃入口：头像 + 用户名，压栈进入个人中心。
    private var profileEntryButton: some View {
        Button {
            isShowingProfile = true
        } label: {
            HStack(spacing: AppSpacing.xs) {
                AccountAvatarView(
                    displayName: context.user.displayName,
                    username: context.user.username,
                    image: avatarImage,
                    size: 28
                )

                Text(displayName)
                    .font(AppTypography.secondary.weight(.medium))
                    .foregroundStyle(AppColor.ink)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(width: profileEntryTextWidth, alignment: .leading)
            }
            .padding(.leading, AppSpacing.xs)
            .padding(.trailing, AppSpacing.sm)
            .frame(minHeight: 44)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .qsGlassCapsule(interactive: true)
        .accessibilityLabel("我的，\(displayName)")
    }

    /// 读取资料头像用于首页入口；无头像或失败时回退品牌绿首字。
    @MainActor
    private func loadAvatar() async {
        do {
            guard let loaded = try await session.loadProfile(), let avatarURL = loaded.avatarUrl else {
                return
            }
            if let data = try? await session.loadAvatarData(avatarURL: avatarURL), let image = UIImage(data: data) {
                avatarImage = image
            }
        }
        catch {
            // 头像属于增强信息，失败时保留首字头像。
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
