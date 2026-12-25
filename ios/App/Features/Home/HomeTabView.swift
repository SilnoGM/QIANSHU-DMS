import Auth
import CoreKit
import DesignSystem
import Home
import SwiftUI
import UIKit

/// 首页 Tab：air mesh 背景 + 自定义玻璃顶栏 + 右上角个人中心入口 + 四区块纵向滚动内容。
///
/// 顶栏与个人中心入口保持不变；主体为公告、业绩目标、出单日历、业绩排行榜四张卡片。
/// 目标强制弹窗与管理员调整确认由 `MainShellView` 级 `SalesTargetGateModel` 统一呈现；
/// 页面在前台时每 60 秒静默刷新排行榜与目标待确认通知。
struct HomeTabView: View {
    let session: AppSession
    let context: AuthContext
    @Binding var isBottomBarHidden: Bool
    let targetGate: SalesTargetGateModel

    @Environment(\.scenePhase) private var scenePhase
    @State private var isShowingProfile = false
    @State private var avatarImage: UIImage?
    @State private var announcementModel: AnnouncementBoardModel
    @State private var calendarModel: OrderCalendarModel
    @State private var leaderboardModel: LeaderboardModel

    init(
        session: AppSession,
        context: AuthContext,
        isBottomBarHidden: Binding<Bool>,
        targetGate: SalesTargetGateModel
    ) {
        self.session = session
        self.context = context
        self._isBottomBarHidden = isBottomBarHidden
        self.targetGate = targetGate
        _announcementModel = State(initialValue: AnnouncementBoardModel(
            service: session.home,
            onUnauthorized: { @MainActor in
                session.handleSessionExpiry()
            }
        ))
        _calendarModel = State(initialValue: OrderCalendarModel(
            service: session.home,
            viewerKind: HomeCalendarLogic.viewerKind(permissions: context.permissions),
            onUnauthorized: { @MainActor in
                session.handleSessionExpiry()
            }
        ))
        _leaderboardModel = State(initialValue: LeaderboardModel(
            service: session.home,
            onUnauthorized: { @MainActor in
                session.handleSessionExpiry()
            }
        ))
    }

    private var canReadPerformance: Bool {
        context.permissions.contains("sales-performance:read")
    }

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

                HomeDashboardView(
                    context: context,
                    gate: targetGate,
                    announcementModel: announcementModel,
                    calendarModel: calendarModel,
                    leaderboardModel: leaderboardModel,
                    imageStore: session.communityImages
                )
            }
            .safeAreaBar(edge: .top, spacing: 0) {
                GlassPageHeader(title: "首页") {
                    profileEntryButton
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
            .task(id: scenePhase) {
                await runForegroundPolling()
            }
        }
    }

    /// 应用前台期间每 60 秒静默刷新排行榜与目标待确认通知；退后台或离开页面自动取消。
    private func runForegroundPolling() async {
        guard scenePhase == .active else {
            return
        }
        while !Task.isCancelled {
            do {
                try await Task.sleep(for: .seconds(60))
            }
            catch {
                return
            }
            guard !Task.isCancelled else {
                return
            }
            if canReadPerformance {
                await leaderboardModel.refreshSilently()
            }
            await targetGate.pollNotice()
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
}
