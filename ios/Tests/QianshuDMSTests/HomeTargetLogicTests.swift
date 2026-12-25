import Home
import Testing

@Suite("HomeTargetLogic")
struct HomeTargetLogicTests {
    /// 金额格式与服务端一致：1–12 位整数、可选 1–2 位小数且必须大于 0。
    @Test
    func targetAmountValidationMatchesServerRules() {
        #expect(HomeTargetLogic.isValidTargetAmount("500000"))
        #expect(HomeTargetLogic.isValidTargetAmount(" 123.45 "))
        #expect(HomeTargetLogic.isValidTargetAmount("0001"))
        #expect(HomeTargetLogic.isValidTargetAmount("999999999999.99"))

        #expect(!HomeTargetLogic.isValidTargetAmount(""))
        #expect(!HomeTargetLogic.isValidTargetAmount("abc"))
        #expect(!HomeTargetLogic.isValidTargetAmount("1."))
        #expect(!HomeTargetLogic.isValidTargetAmount(".5"))
        #expect(!HomeTargetLogic.isValidTargetAmount("1.234"))
        #expect(!HomeTargetLogic.isValidTargetAmount("1234567890123"))
        #expect(!HomeTargetLogic.isValidTargetAmount("-100"))
        #expect(!HomeTargetLogic.isValidTargetAmount("1,000"))
        #expect(!HomeTargetLogic.isValidTargetAmount("0"))
        #expect(!HomeTargetLogic.isValidTargetAmount("0.00"))
    }

    /// 强制模式：只校验并提交本月目标，忽略年度输入。
    @Test
    func mandatoryPayloadOnlyIncludesMonthlyAmount() {
        #expect(
            HomeTargetLogic.buildSelfUpdatePayload(
                monthlyInput: "  ",
                annualInput: "1200000",
                monthlyEditable: true,
                annualEditable: true,
                mandatory: true
            ) == .invalid
        )
        #expect(
            HomeTargetLogic.buildSelfUpdatePayload(
                monthlyInput: "0",
                annualInput: "",
                monthlyEditable: true,
                annualEditable: true,
                mandatory: true
            ) == .invalid
        )
        #expect(
            HomeTargetLogic.buildSelfUpdatePayload(
                monthlyInput: " 500000 ",
                annualInput: "1200000",
                monthlyEditable: true,
                annualEditable: true,
                mandatory: true
            ) == .payload(TargetSelfUpdatePayload(monthlyTargetAmount: "500000", annualTargetAmount: nil))
        )
    }

    /// 普通模式：已锁定周期不进入负载，空字段不提交，全空为无变更。
    @Test
    func selfPayloadOmitsLockedAndEmptyFields() {
        // 本月已锁定、年度可编辑：只提交年度目标，不提交本月避免触发锁定 409。
        #expect(
            HomeTargetLogic.buildSelfUpdatePayload(
                monthlyInput: "999999",
                annualInput: "1200000",
                monthlyEditable: false,
                annualEditable: true,
                mandatory: false
            ) == .payload(TargetSelfUpdatePayload(monthlyTargetAmount: nil, annualTargetAmount: "1200000"))
        )
        // 两个周期均可编辑但都为空：不发请求，直接关闭。
        #expect(
            HomeTargetLogic.buildSelfUpdatePayload(
                monthlyInput: "",
                annualInput: "  ",
                monthlyEditable: true,
                annualEditable: true,
                mandatory: false
            ) == .noChanges
        )
        #expect(
            HomeTargetLogic.buildSelfUpdatePayload(
                monthlyInput: "500000",
                annualInput: "",
                monthlyEditable: true,
                annualEditable: true,
                mandatory: false
            ) == .payload(TargetSelfUpdatePayload(monthlyTargetAmount: "500000", annualTargetAmount: nil))
        )
        #expect(
            HomeTargetLogic.buildSelfUpdatePayload(
                monthlyInput: "500000",
                annualInput: "-1",
                monthlyEditable: true,
                annualEditable: true,
                mandatory: false
            ) == .invalid
        )
        // 锁定字段即使非法也不参与校验（界面按可编辑状态派发）。
        #expect(
            HomeTargetLogic.buildSelfUpdatePayload(
                monthlyInput: "bad",
                annualInput: "",
                monthlyEditable: false,
                annualEditable: false,
                mandatory: false
            ) == .noChanges
        )
    }

    /// 团队视角判定与调整通知周期文案。
    @Test
    func teamViewAndNoticePeriodLabels() {
        #expect(HomeTargetLogic.isTeamView(isParticipant: false, canViewTeam: true))
        #expect(!HomeTargetLogic.isTeamView(isParticipant: true, canViewTeam: true))
        #expect(!HomeTargetLogic.isTeamView(isParticipant: false, canViewTeam: false))

        #expect(
            HomeTargetLogic.noticePeriodLabel(periodType: .year, periodStart: "2026-01-01") == "2026 年度"
        )
        #expect(
            HomeTargetLogic.noticePeriodLabel(periodType: .month, periodStart: "2026-12-01") == "2026 年 12 月"
        )
    }
}
