import Auth
import DesignSystem
import Home
import SwiftUI

/// 登录后主界面：三个底部 Tab（首页 / 业务 / 社群）+ 右下角独立通知按钮，通知即第四个页面。
///
/// 底部导航采用自绘 Liquid Glass 控制层：三个 Tab 放在 regular glass 胶囊中，
/// 通知为胶囊右侧独立 64pt 圆形玻璃按钮；原生 TabView 保留页面状态但隐藏系统 Tab Bar。
/// 个人中心不占底部导航，由首页右上角头像+用户名椭圆入口压栈进入。
/// 首页目标门禁（月初强制设置 / 管理员调整确认）在此层持有，确保切换到其他 Tab 后仍能弹出与轮询。
struct MainShellView: View {
    let session: AppSession
    let context: AuthContext

    @State private var selection: MainTab = .home
    @State private var notificationBadge = NotificationBadgeStore()
    @State private var isBottomBarHidden = false
    @State private var salesTargetGate: SalesTargetGateModel
    @Namespace private var selectionNamespace

    init(session: AppSession, context: AuthContext) {
        self.session = session
        self.context = context
        _salesTargetGate = State(initialValue: SalesTargetGateModel(
            service: session.home,
            canReadPerformance: context.permissions.contains("sales-performance:read"),
            onUnauthorized: { @MainActor in
                session.handleSessionExpiry()
            }
        ))
    }

    var body: some View {
        @Bindable var gate = salesTargetGate

        return TabView(selection: $selection) {
            Tab(value: MainTab.home) {
                HomeTabView(
                    session: session,
                    context: context,
                    isBottomBarHidden: $isBottomBarHidden,
                    targetGate: gate
                )
                .toolbar(.hidden, for: .tabBar)
            } label: {
                tabLabel(for: .home)
            }

            Tab(value: MainTab.business) {
                BusinessTabView(
                    session: session,
                    context: context,
                    isBottomBarHidden: $isBottomBarHidden
                )
                .toolbar(.hidden, for: .tabBar)
            } label: {
                tabLabel(for: .business)
            }

            Tab(value: MainTab.community) {
                CommunityTabView(
                    session: session,
                    context: context,
                    isBottomBarHidden: $isBottomBarHidden
                )
                .toolbar(.hidden, for: .tabBar)
            } label: {
                tabLabel(for: .community)
            }

            Tab(value: MainTab.notifications) {
                NotificationsTabView()
                    .toolbar(.hidden, for: .tabBar)
            } label: {
                tabLabel(for: .notifications)
            }
        }
        .tint(AppColor.brand)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !isBottomBarHidden {
                bottomBar
                    // 整体向屏幕底部安全区再微调下移，贴近屏幕底边。
                    .offset(y: 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.22), value: isBottomBarHidden)
        .task {
            await gate.loadInitialIfNeeded()
        }
        .fullScreenCover(item: $gate.gatePresentation) { presentation in
            switch presentation {
            case .monthlyPrompt:
                SalesTargetMonthlyPromptView(session: session, gate: gate)
            case .notice(let notice):
                SalesTargetNoticeView(session: session, gate: gate, notice: notice)
            }
        }
        .sheet(isPresented: $gate.isSelfEditorPresented) {
            SalesTargetEditorSheet(gate: gate)
        }
    }

    /// 原生 Tab 仍保留页面状态与无障碍信息，选中态图标由自绘底部栏呈现。
    private func tabLabel(for tab: MainTab) -> some View {
        let isSelected = selection == tab
        return Label {
            Text(tab.title)
        } icon: {
            Image(isSelected ? tab.selectedIconName : tab.iconName)
                .renderingMode(.template)
        }
    }

    /// 自绘底部导航：3 个 Tab 的玻璃胶囊 + 右侧独立圆形通知玻璃按钮。
    private var bottomBar: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                HStack(spacing: 0) {
                    ForEach(MainTab.bottomTabs, id: \.self) { tab in
                        tabBarButton(tab)
                    }
                }
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: 64)
                .qsGlassCapsule()

                notificationCircleButton
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.xs)
            .padding(.bottom, AppSpacing.xs)
        }
    }

    private func tabBarButton(_ tab: MainTab) -> some View {
        let isSelected = selection == tab
        return Button {
            select(tab)
        } label: {
            VStack(spacing: 3) {
                tabIcon(tab, isSelected: isSelected, size: 24)

                Text(tab.title)
                    .font(AppTypography.captionSmall.weight(isSelected ? .semibold : .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? AppColor.brand : AppColor.ink)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background {
                if isSelected {
                    Capsule()
                        .fill(AppColor.brandWash)
                        .overlay {
                            Capsule()
                                .strokeBorder(AppColor.brandBorder.opacity(0.55), lineWidth: 0.5)
                        }
                        .matchedGeometryEffect(id: "bottomTabSelection", in: selectionNamespace)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// 通知独立圆形玻璃按钮：右下角，显示铃铛图标与未读角标。
    private var notificationCircleButton: some View {
        let isSelected = selection == .notifications
        let badgeCount = notificationBadge.unreadCount
        return Button {
            select(.notifications)
        } label: {
            ZStack {
                Circle()
                    .fill(AppColor.brandWash)
                    .opacity(isSelected ? 1 : 0)
                    .scaleEffect(isSelected ? 1 : 0.78)

                tabIcon(.notifications, isSelected: isSelected, size: 26)
                    .foregroundStyle(isSelected ? AppColor.brand : AppColor.ink)
            }
            .frame(width: 64, height: 64)
            .overlay(alignment: .topTrailing) {
                if badgeCount > 0 {
                    Text(badgeCount > 99 ? "99+" : "\(badgeCount)")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(AppColor.onDestructive)
                        .padding(.horizontal, 4)
                        .frame(minWidth: 16, minHeight: 16)
                        .background(AppColor.destructive, in: Capsule())
                        .padding(.top, 8)
                        .padding(.trailing, 8)
                }
            }
            .animation(.spring(response: 0.32, dampingFraction: 0.8), value: isSelected)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .qsGlassCircle(interactive: true)
        .accessibilityLabel(accessibilityLabel(for: .notifications, badgeCount: badgeCount))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// 线框/实心图标交叉淡入并轻微缩放，模拟原生 Tab 的 Liquid Glass 切换反馈。
    private func tabIcon(_ tab: MainTab, isSelected: Bool, size: CGFloat) -> some View {
        ZStack {
            Image(tab.iconName)
                .renderingMode(.template)
                .opacity(isSelected ? 0 : 1)
                .scaleEffect(isSelected ? 0.86 : 1)

            Image(tab.selectedIconName)
                .renderingMode(.template)
                .opacity(isSelected ? 1 : 0)
                .scaleEffect(isSelected ? 1 : 0.86)
        }
        .frame(width: size, height: size)
        .animation(.spring(response: 0.28, dampingFraction: 0.78), value: isSelected)
    }

    /// 统一驱动自绘底部栏的选中切换动画（品牌 wash 胶囊滑动 + 圆形按钮缩放）。
    private func select(_ tab: MainTab) {
        guard selection != tab else {
            return
        }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
            selection = tab
        }
    }

    private func accessibilityLabel(for tab: MainTab, badgeCount: Int) -> String {
        badgeCount > 0 ? "\(tab.title)，\(badgeCount) 条未读" : tab.title
    }
}
