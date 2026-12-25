import Foundation
import Home
import Observation

/// 首页业绩目标与全局面板模型：持有当前目标快照、设置目标 Sheet、月初强制目标与管理员调整确认。
///
/// 由 `MainShellView` 持有并注入首页目标卡，使月初强制弹窗与管理员调整提醒在切换 Tab 后仍生效；
/// 60 秒通知轮询由页面在应用前台时调度调用 `pollNotice()`。
@MainActor
@Observable
final class SalesTargetGateModel {
    /// 不可关闭的全屏门禁：月初强制设置本月目标 / 管理员调整后必须确认。
    enum GatePresentation: Identifiable, Equatable {
        case monthlyPrompt
        case notice(SalesTargetNotice)

        var id: String {
            switch self {
            case .monthlyPrompt:
                return "monthlyPrompt"
            case .notice(let notice):
                return "notice-\(notice.version)"
            }
        }
    }

    private(set) var targets: SalesTargetsSnapshot?
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    private(set) var isSubmitting = false
    private(set) var submitErrorMessage: String?
    private(set) var isAcknowledgingNotice = false
    private(set) var noticeErrorMessage: String?
    /// 全屏门禁；nil 表示无需弹出不可关闭面板。
    var gatePresentation: GatePresentation?
    /// 普通「设置目标」Sheet 展示状态。
    var isSelfEditorPresented = false

    private let service: (any HomeServing)?
    private let canReadPerformance: Bool
    private let onUnauthorized: @MainActor () -> Void
    private var hasLoaded = false
    private var targetLoadGeneration = 0

    init(
        service: (any HomeServing)?,
        canReadPerformance: Bool,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.service = service
        self.canReadPerformance = canReadPerformance
        self.onUnauthorized = onUnauthorized
    }

    /// 是否可打开「设置目标」入口：有权限且至少有一个周期尚未锁定。
    var canEditTarget: Bool {
        canReadPerformance && targets?.canEditTarget == true
    }

    /// 当前用户是否为运营参与人（用于目标通知轮询门控）。
    var isParticipant: Bool {
        targets?.isParticipant == true
    }

    /// 首次进入主界面时拉取目标；待确认通知优先于月初强制目标。
    func loadInitialIfNeeded() async {
        guard canReadPerformance, !hasLoaded else {
            return
        }
        hasLoaded = true
        await refreshTargets(showLoading: true, presentGate: true)
    }

    /// 拉取目标并刷新卡片；`presentGate` 控制是否根据响应弹出强制目标/调整提醒。
    func refreshTargets(showLoading: Bool = false, presentGate: Bool = true) async {
        guard canReadPerformance else {
            targets = nil
            return
        }
        targetLoadGeneration += 1
        let currentGeneration = targetLoadGeneration
        if showLoading, targets == nil {
            isLoading = true
        }
        errorMessage = nil
        defer {
            if currentGeneration == targetLoadGeneration {
                isLoading = false
            }
        }
        guard let service else {
            errorMessage = "登录服务尚未配置"
            return
        }
        do {
            let next = try await service.loadTargets()
            guard currentGeneration == targetLoadGeneration, !Task.isCancelled else {
                return
            }
            applyTargets(next, presentGate: presentGate)
        }
        catch is CancellationError {
            return
        }
        catch let error as HomeError {
            guard currentGeneration == targetLoadGeneration else {
                return
            }
            if error.isUnauthorized {
                onUnauthorized()
                return
            }
            errorMessage = error.userMessage
        }
        catch {
            guard currentGeneration == targetLoadGeneration else {
                return
            }
            errorMessage = "目标加载失败，请稍后重试"
        }
    }

    /// 打开普通「设置目标」Sheet（仅在仍有未设置周期时可打开）。
    func openSelfEditor() {
        guard canEditTarget else {
            return
        }
        submitErrorMessage = nil
        isSelfEditorPresented = true
    }

    /// 关闭普通「设置目标」Sheet 并清理错误提示。
    func dismissSelfEditor() {
        isSelfEditorPresented = false
        submitErrorMessage = nil
    }

    /// 提交自助目标（普通 Sheet 与月初强制弹窗共用）；成功返回 true。
    func saveSelfTargets(payload: TargetSelfUpdatePayload) async -> Bool {
        guard !isSubmitting else {
            return false
        }
        guard let service else {
            submitErrorMessage = "登录服务尚未配置"
            return false
        }
        isSubmitting = true
        submitErrorMessage = nil
        defer {
            isSubmitting = false
        }
        do {
            let updated = try await service.updateOwnTargets(
                monthlyTargetAmount: payload.monthlyTargetAmount,
                annualTargetAmount: payload.annualTargetAmount
            )
            targets = updated
            hasLoaded = true
            submitErrorMessage = nil
            isSelfEditorPresented = false
            if let notice = updated.pendingTargetUpdate {
                noticeErrorMessage = nil
                gatePresentation = .notice(notice)
            }
            else if updated.shouldPromptMonthly {
                gatePresentation = .monthlyPrompt
            }
            else {
                gatePresentation = nil
            }
            return true
        }
        catch is CancellationError {
            return false
        }
        catch let error as HomeError {
            if error.isUnauthorized {
                onUnauthorized()
                return false
            }
            if error.isTargetLocked {
                submitErrorMessage = "目标已锁定，如需调整请联系管理员"
                // 锁定通常意味着管理员刚改过目标：静默刷新卡片但不主动弹出确认面板。
                await refreshTargets(showLoading: false, presentGate: false)
            }
            else {
                submitErrorMessage = error.userMessage
            }
            return false
        }
        catch {
            submitErrorMessage = "目标保存失败，请重试"
            return false
        }
    }

    /// 确认管理员调整通知（回传版本号）；成功则关闭面板并刷新目标卡。
    func acknowledgeNotice(version: Int) async -> Bool {
        guard !isAcknowledgingNotice else {
            return false
        }
        guard let service else {
            noticeErrorMessage = "登录服务尚未配置"
            return false
        }
        isAcknowledgingNotice = true
        noticeErrorMessage = nil
        defer {
            isAcknowledgingNotice = false
        }
        do {
            try await service.acknowledgeTargetNotice(version: version)
            gatePresentation = nil
            noticeErrorMessage = nil
            await refreshTargets(showLoading: false, presentGate: true)
            return true
        }
        catch is CancellationError {
            return false
        }
        catch let error as HomeError {
            if error.isUnauthorized {
                onUnauthorized()
                return false
            }
            if error.isTargetNoticeStale {
                noticeErrorMessage = "目标已被再次调整，请查看最新内容"
                await refreshTargets(showLoading: false, presentGate: true)
            }
            else {
                noticeErrorMessage = error.userMessage
            }
            return false
        }
        catch {
            noticeErrorMessage = "确认失败，请重试"
            return false
        }
    }

    /// 60 秒轮询待确认通知：仅在运营参与人且应用前台时由页面调度。
    func pollNotice() async {
        guard canReadPerformance, targets?.isParticipant == true, let service else {
            return
        }
        do {
            let incoming = try await service.loadTargetNotice()
            if let incoming {
                if let pending = targets?.pendingTargetUpdate, pending.version == incoming.version {
                    // 同版本已展示或已由强制弹窗占位时不再打断；若面板被清掉则补弹。
                    if gatePresentation == nil, !isSelfEditorPresented {
                        gatePresentation = .notice(incoming)
                    }
                    return
                }
                submitErrorMessage = nil
                noticeErrorMessage = nil
                gatePresentation = .notice(incoming)
            }
            else if case .notice = gatePresentation {
                gatePresentation = nil
                noticeErrorMessage = nil
                await refreshTargets(showLoading: false, presentGate: true)
            }
        }
        catch is CancellationError {
            return
        }
        catch let error as HomeError {
            if error.isUnauthorized {
                onUnauthorized()
            }
        }
        catch {
            // 轮询失败不打断现有界面，下一轮继续。
        }
    }

    /// 退出登录前清空门禁与表单状态，避免会话切换残留。
    func clearForLogout() {
        gatePresentation = nil
        isSelfEditorPresented = false
        submitErrorMessage = nil
        noticeErrorMessage = nil
        targets = nil
        hasLoaded = false
    }

    private func applyTargets(_ next: SalesTargetsSnapshot, presentGate: Bool) {
        let previousNoticeVersion = targets?.pendingTargetUpdate?.version
        targets = next
        guard presentGate else {
            return
        }
        if let notice = next.pendingTargetUpdate {
            if previousNoticeVersion != notice.version {
                noticeErrorMessage = nil
            }
            submitErrorMessage = nil
            gatePresentation = .notice(notice)
        }
        else if next.shouldPromptMonthly {
            submitErrorMessage = nil
            gatePresentation = .monthlyPrompt
        }
        else {
            gatePresentation = nil
        }
    }
}
