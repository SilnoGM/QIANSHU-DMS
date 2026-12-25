import Foundation
import Home
import Networking
import Testing

@testable import QianshuDMS

@Suite("SalesTargetGateModel")
@MainActor
struct SalesTargetGateModelTests {
    /// 月初无目标：加载后弹出不可关闭的强制设置本月目标。
    @Test
    func shouldPromptMonthlyPresentsMonthlyPrompt() async {
        let service = FakeHomeService()
        service.targetsResult = makeTargetsSnapshot(
            monthlyTarget: nil,
            monthlyProgress: nil,
            shouldPromptMonthly: true,
            monthlySelfEditable: true
        )
        let model = SalesTargetGateModel(service: service, canReadPerformance: true, onUnauthorized: {})

        await model.loadInitialIfNeeded()
        #expect(model.targets?.shouldPromptMonthly == true)
        #expect(model.gatePresentation == .monthlyPrompt)
        #expect(model.isParticipant)
        #expect(model.canEditTarget)
    }

    /// 管理员调整提醒优先于月初强制目标。
    @Test
    func pendingNoticeTakesPrecedenceOverMonthlyPrompt() async {
        let notice = makeNotice(version: 4)
        let service = FakeHomeService()
        service.targetsResult = makeTargetsSnapshot(
            monthlyTarget: nil,
            monthlyProgress: nil,
            shouldPromptMonthly: true,
            monthlySelfEditable: true,
            pendingNotice: notice
        )
        let model = SalesTargetGateModel(service: service, canReadPerformance: true, onUnauthorized: {})

        await model.loadInitialIfNeeded()
        #expect(model.gatePresentation == .notice(notice))
    }

    /// 正常目标不弹出门禁；无权限时不请求接口。
    @Test
    func normalTargetsDoNotPresentGateAndNoPermissionSkipsRequest() async {
        let service = FakeHomeService()
        service.targetsResult = makeTargetsSnapshot()
        let model = SalesTargetGateModel(service: service, canReadPerformance: true, onUnauthorized: {})
        await model.loadInitialIfNeeded()
        #expect(model.gatePresentation == nil)
        #expect(service.targetCalls == 1)

        let deniedService = FakeHomeService()
        let denied = SalesTargetGateModel(service: deniedService, canReadPerformance: false, onUnauthorized: {})
        await denied.loadInitialIfNeeded()
        #expect(deniedService.targetCalls == 0)
        #expect(denied.gatePresentation == nil)
    }

    /// 设置目标 Sheet 开关受锁定状态限制。
    @Test
    func selfEditorOnlyOpensWhenEditable() async {
        let service = FakeHomeService()
        service.targetsResult = makeTargetsSnapshot(monthlySelfEditable: true, annualSelfEditable: false)
        let model = SalesTargetGateModel(service: service, canReadPerformance: true, onUnauthorized: {})
        await model.loadInitialIfNeeded()
        #expect(model.canEditTarget)

        model.openSelfEditor()
        #expect(model.isSelfEditorPresented)
        model.dismissSelfEditor()
        #expect(!model.isSelfEditorPresented)

        let lockedService = FakeHomeService()
        lockedService.targetsResult = makeTargetsSnapshot(monthlySelfEditable: false, annualSelfEditable: false)
        let locked = SalesTargetGateModel(service: lockedService, canReadPerformance: true, onUnauthorized: {})
        await locked.loadInitialIfNeeded()
        #expect(!locked.canEditTarget)
        locked.openSelfEditor()
        #expect(!locked.isSelfEditorPresented)
    }

    /// 保存成功：关闭强制弹窗、清理 Sheet 并更新目标快照。
    @Test
    func saveSelfTargetsSuccessClosesGatesAndUpdatesTargets() async {
        let service = FakeHomeService()
        service.targetsResult = makeTargetsSnapshot(
            monthlyTarget: nil,
            monthlyProgress: nil,
            shouldPromptMonthly: true,
            monthlySelfEditable: true
        )
        service.updateTargetsResult = makeTargetsSnapshot(
            monthlyTarget: Decimal(500_000),
            monthlyProgress: "0.0",
            shouldPromptMonthly: false,
            monthlySelfEditable: false
        )
        let model = SalesTargetGateModel(service: service, canReadPerformance: true, onUnauthorized: {})
        await model.loadInitialIfNeeded()
        #expect(model.gatePresentation == .monthlyPrompt)

        let saved = await model.saveSelfTargets(
            payload: TargetSelfUpdatePayload(monthlyTargetAmount: "500000", annualTargetAmount: nil)
        )
        #expect(saved)
        #expect(service.updateTargetsInput?.monthly == "500000")
        #expect(service.updateTargetsInput?.annual == nil)
        #expect(model.gatePresentation == nil)
        #expect(model.isSelfEditorPresented == false)
        #expect(model.targets?.monthly?.targetAmount == Decimal(500_000))
        #expect(model.submitErrorMessage == nil)
    }

    /// 保存遇到锁定 409：显示锁定文案并静默刷新阈值但不弹出确认面板。
    @Test
    func saveLockedShowsMessageAndRefreshesTargets() async {
        let service = FakeHomeService()
        var callCount = 0
        service.targetsHandler = {
            callCount += 1
            if callCount == 1 {
                return makeTargetsSnapshot(monthlyTarget: Decimal(500_000), annualTarget: Decimal(6_000_000))
            }
            return makeTargetsSnapshot(monthlyTarget: Decimal(500_000), annualTarget: Decimal(7_000_000))
        }
        service.updateTargetsError = .network(.api(APIErrorResponse(
            statusCode: 409,
            code: "SALES_PERFORMANCE_TARGET_LOCKED",
            message: "目标已锁定"
        )))
        let model = SalesTargetGateModel(service: service, canReadPerformance: true, onUnauthorized: {})
        await model.loadInitialIfNeeded()
        model.openSelfEditor()

        let saved = await model.saveSelfTargets(
            payload: TargetSelfUpdatePayload(monthlyTargetAmount: nil, annualTargetAmount: "7000000")
        )
        #expect(!saved)
        #expect(model.submitErrorMessage == "目标已锁定，如需调整请联系管理员")
        #expect(model.targets?.annual?.targetAmount == Decimal(7_000_000))
        #expect(model.gatePresentation == nil)
        #expect(service.targetCalls == 2)
    }

    /// 保存 401 触发会话失效回调。
    @Test
    func saveUnauthorizedTriggersExpiry() async {
        let service = FakeHomeService()
        service.targetsResult = makeTargetsSnapshot(monthlySelfEditable: true)
        service.updateTargetsError = .network(.api(APIErrorResponse(
            statusCode: 401,
            code: "AUTHENTICATION_REQUIRED",
            message: "需要登录"
        )))
        var expired = false
        let model = SalesTargetGateModel(service: service, canReadPerformance: true, onUnauthorized: { expired = true })
        await model.loadInitialIfNeeded()
        let saved = await model.saveSelfTargets(
            payload: TargetSelfUpdatePayload(monthlyTargetAmount: "500000", annualTargetAmount: nil)
        )
        #expect(!saved)
        #expect(expired)
        #expect(model.submitErrorMessage == nil)
    }

    /// 确认管理员调整成功：关闭提醒并刷新目标卡。
    @Test
    func acknowledgeNoticeSuccessClosesGateAndRefreshes() async {
        let notice = makeNotice(version: 3)
        let service = FakeHomeService()
        var callCount = 0
        service.targetsHandler = {
            callCount += 1
            if callCount == 1 {
                return makeTargetsSnapshot(pendingNotice: notice)
            }
            return makeTargetsSnapshot(pendingNotice: nil)
        }
        let model = SalesTargetGateModel(service: service, canReadPerformance: true, onUnauthorized: {})
        await model.loadInitialIfNeeded()
        #expect(model.gatePresentation == .notice(notice))

        let acknowledged = await model.acknowledgeNotice(version: 3)
        #expect(acknowledged)
        #expect(service.acknowledgedVersions == [3])
        #expect(model.gatePresentation == nil)
        #expect(model.targets?.pendingTargetUpdate == nil)
        #expect(service.targetCalls == 2)
    }

    /// 确认过期：显示过期文案并刷新到新版本通知（新通知清空旧错误并继续展示）。
    @Test
    func acknowledgeNoticeStaleRefreshesToNewNotice() async {
        let noticeV1 = makeNotice(version: 1)
        let noticeV2 = makeNotice(version: 2, changedByName: "管理员A")
        let service = FakeHomeService()
        var callCount = 0
        service.targetsHandler = {
            callCount += 1
            return makeTargetsSnapshot(pendingNotice: callCount == 1 ? noticeV1 : noticeV2)
        }
        service.ackHandler = { _ in
            throw HomeError.network(.api(APIErrorResponse(
                statusCode: 409,
                code: "SALES_PERFORMANCE_TARGET_NOTICE_STALE",
                message: "目标已被再次调整"
            )))
        }
        let model = SalesTargetGateModel(service: service, canReadPerformance: true, onUnauthorized: {})
        await model.loadInitialIfNeeded()
        #expect(model.gatePresentation == .notice(noticeV1))

        let acknowledged = await model.acknowledgeNotice(version: 1)
        #expect(!acknowledged)
        #expect(model.targets?.pendingTargetUpdate?.version == 2)
        #expect(model.gatePresentation == .notice(noticeV2))
        #expect(model.noticeErrorMessage == nil)
        #expect(service.targetCalls == 2)
    }

    /// 轮询发现新通知弹出门禁；同版本不重复打断；服务端返回无通知时关闭并刷新。
    @Test
    func pollNoticeOpensClosesAndIgnoresErrors() async {
        let noticeV1 = makeNotice(version: 1)
        let service = FakeHomeService()
        var loadCount = 0
        service.targetsHandler = {
            loadCount += 1
            if loadCount == 1 {
                return makeTargetsSnapshot(pendingNotice: noticeV1)
            }
            return makeTargetsSnapshot(pendingNotice: nil)
        }
        let model = SalesTargetGateModel(service: service, canReadPerformance: true, onUnauthorized: {})
        await model.loadInitialIfNeeded()
        #expect(model.gatePresentation == .notice(noticeV1))

        // 同版本：保持展示，不重复刷新。
        service.noticeResult = noticeV1
        await model.pollNotice()
        #expect(model.gatePresentation == .notice(noticeV1))
        #expect(service.targetCalls == 1)

        // 服务端已无待确认：关闭并刷新目标。
        service.noticeResult = nil
        await model.pollNotice()
        #expect(model.gatePresentation == nil)
        #expect(service.targetCalls == 2)

        // 再次发现新通知。
        let noticeV2 = makeNotice(version: 2)
        service.noticeResult = noticeV2
        await model.pollNotice()
        #expect(model.gatePresentation == .notice(noticeV2))

        // 轮询错误忽略现有界面，不崩溃。
        service.noticeError = .network(.transport)
        service.noticeResult = nil
        await model.pollNotice()
        #expect(model.gatePresentation == .notice(noticeV2))
    }

    /// 非运营参与人不轮询通知；轮询 401 触发登出。
    @Test
    func pollNoticeRespectsParticipantGateAndUnauthorized() async {
        let nonParticipant = FakeHomeService()
        nonParticipant.targetsResult = makeTargetsSnapshot(isParticipant: false)
        let nonParticipantModel = SalesTargetGateModel(
            service: nonParticipant,
            canReadPerformance: true,
            onUnauthorized: {}
        )
        await nonParticipantModel.loadInitialIfNeeded()
        await nonParticipantModel.pollNotice()
        #expect(nonParticipant.noticeCalls == 0)

        let expiringService = FakeHomeService()
        expiringService.targetsResult = makeTargetsSnapshot()
        expiringService.noticeError = .network(.api(APIErrorResponse(
            statusCode: 401,
            code: "AUTHENTICATION_REQUIRED",
            message: "需要登录"
        )))
        var expired = false
        let expiringModel = SalesTargetGateModel(
            service: expiringService,
            canReadPerformance: true,
            onUnauthorized: { expired = true }
        )
        await expiringModel.loadInitialIfNeeded()
        await expiringModel.pollNotice()
        #expect(expired)
    }

    /// 退出登录前清理门禁、表单与错误状态，避免会话切换残留。
    @Test
    func clearForLogoutResetsAllPresentationState() async {
        let service = FakeHomeService()
        service.targetsResult = makeTargetsSnapshot(
            monthlyTarget: nil,
            monthlyProgress: nil,
            shouldPromptMonthly: true,
            monthlySelfEditable: true
        )
        let model = SalesTargetGateModel(service: service, canReadPerformance: true, onUnauthorized: {})
        await model.loadInitialIfNeeded()
        model.openSelfEditor()

        model.clearForLogout()
        #expect(model.targets == nil)
        #expect(model.gatePresentation == nil)
        #expect(!model.isSelfEditorPresented)
        #expect(model.submitErrorMessage == nil)
        #expect(model.noticeErrorMessage == nil)
    }

    /// 缺少服务时给出配置错误，不抛出未捕获异常。
    @Test
    func missingServiceShowsConfigurationError() async {
        let model = SalesTargetGateModel(service: nil, canReadPerformance: true, onUnauthorized: {})
        await model.loadInitialIfNeeded()
        #expect(model.errorMessage == "登录服务尚未配置")
        #expect(model.gatePresentation == nil)
    }
}
