import Auth
import CoreKit
import DesignSystem
import SwiftUI

/// 首页 Tab：展示当前账号概况，右上角进入个人中心。
///
/// 当前为正式导航壳版本，公告、业绩与常用入口等待业务接口接入后补充；
/// 页面仅使用登录/恢复会话拿到的 `AuthContext`，不发起网络请求。
struct HomeTabView: View {
    let session: AppSession
    let context: AuthContext

    @State private var isShowingProfile = false

    private var displayName: String {
        let trimmed = context.user.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? context.user.username : trimmed
    }

    private var avatarInitial: String {
        guard let first = displayName.first else {
            return "?"
        }
        return String(first).uppercased()
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.xl) {
                    welcomeHeader
                    placeholderCard
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.sm)
                .padding(.bottom, AppSpacing.xxl)
            }
            .background {
                BrandBackgroundView(intensity: 0.28)
            }
            .navigationTitle("首页")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isShowingProfile = true
                    } label: {
                        Image(systemName: "person.crop.circle")
                            .font(.title3.weight(.medium))
                            .frame(
                                width: AppControlSize.minimumTouchTarget,
                                height: AppControlSize.minimumTouchTarget
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("个人中心")
                }
            }
            .navigationDestination(isPresented: $isShowingProfile) {
                PersonalCenterView(session: session, context: context)
            }
        }
    }

    private var welcomeHeader: some View {
        HStack(spacing: AppSpacing.md) {
            Text(avatarInitial)
                .font(.title2.weight(.semibold))
                .foregroundStyle(AppColor.onBrand)
                .frame(width: 48, height: 48)
                .background(AppColor.brand, in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text("你好，\(displayName)")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(AppColor.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)

                Text(permissionSummary)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.textSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: AppSpacing.sm)

            EnvironmentBadge(environment: session.configuration.environment)
        }
    }

    private var placeholderCard: some View {
        QsEmptyState(
            title: "首页内容将在后续版本提供",
            message: "公告、业绩与常用入口将在数据接口接入后展示。",
            systemImage: "house"
        )
        .padding(.vertical, AppSpacing.xl)
        .frame(maxWidth: .infinity)
        .cardSurface()
    }

    private var permissionSummary: String {
        context.permissions.isEmpty ? "暂无可用权限" : "已授权 \(context.permissions.count) 项权限"
    }
}
