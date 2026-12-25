import Foundation

/// 自助目标设置请求负载；nil 表示该字段不提交，不触碰已锁定周期。
public struct TargetSelfUpdatePayload: Sendable, Equatable {
    public let monthlyTargetAmount: String?
    public let annualTargetAmount: String?

    public init(monthlyTargetAmount: String?, annualTargetAmount: String?) {
        self.monthlyTargetAmount = monthlyTargetAmount
        self.annualTargetAmount = annualTargetAmount
    }
}

/// 目标编辑校验结果。
public enum TargetEditOutcome: Sendable, Equatable {
    /// 表单为空且没有可提交字段：直接关闭，不发起请求。
    case noChanges
    /// 输入不符合金额规则（非空非法、强制模式为空、金额不大于 0 等）。
    case invalid
    /// 可提交的负载；只包含当前可编辑且已填写金额的周期。
    case payload(TargetSelfUpdatePayload)
}

/// 业绩目标与调整通知的纯展示/校验逻辑。
public enum HomeTargetLogic {
    /// 目标金额输入格式：最多 12 位整数与 2 位小数（与服务端校验一致）。
    public static func isValidTargetAmountFormat(_ raw: String) -> Bool {
        let parts = raw.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 1 || parts.count == 2 else {
            return false
        }
        let integerPart = parts[0]
        guard (1...12).contains(integerPart.count), integerPart.allSatisfy(isASCIIDigit) else {
            return false
        }
        if parts.count == 2 {
            let fractionPart = parts[1]
            guard (1...2).contains(fractionPart.count), fractionPart.allSatisfy(isASCIIDigit) else {
                return false
            }
        }
        return true
    }

    /// 金额必须格式合法且严格大于 0。
    public static func isValidTargetAmount(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isValidTargetAmountFormat(trimmed),
              let value = Decimal(string: trimmed, locale: Locale(identifier: "en_US_POSIX"))
        else {
            return false
        }
        return value > 0
    }

    /// 按编辑态与强制模式构建自助目标负载。
    ///
    /// - 已锁定周期（editable=false）不进入负载，避免服务端返回 409 LOCKED；
    /// - 可编辑周期为空时不提交该字段（服务端语义为保持原值，未设置即不变）；
    /// - 强制模式只校验并提交本月目标，年度字段忽略；
    /// - 没有任何可提交字段时返回 `.noChanges`，由界面直接关闭而不发空请求
    ///   （服务端要求至少提供一项目标）。
    public static func buildSelfUpdatePayload(
        monthlyInput: String,
        annualInput: String,
        monthlyEditable: Bool,
        annualEditable: Bool,
        mandatory: Bool
    ) -> TargetEditOutcome {
        let trimmedMonthly = monthlyInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if mandatory {
            guard isValidTargetAmount(trimmedMonthly) else {
                return .invalid
            }
            return .payload(TargetSelfUpdatePayload(
                monthlyTargetAmount: trimmedMonthly,
                annualTargetAmount: nil
            ))
        }

        var monthly: String?
        if monthlyEditable {
            if trimmedMonthly.isEmpty {
                monthly = nil
            }
            else if isValidTargetAmount(trimmedMonthly) {
                monthly = trimmedMonthly
            }
            else {
                return .invalid
            }
        }

        var annual: String?
        if annualEditable {
            let trimmedAnnual = annualInput.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedAnnual.isEmpty {
                annual = nil
            }
            else if isValidTargetAmount(trimmedAnnual) {
                annual = trimmedAnnual
            }
            else {
                return .invalid
            }
        }

        if monthly == nil && annual == nil {
            return .noChanges
        }
        return .payload(TargetSelfUpdatePayload(
            monthlyTargetAmount: monthly,
            annualTargetAmount: annual
        ))
    }

    /// 仅为团队视角判定：非运营参与人且持 read-team 权限时展示团队汇总。
    public static func isTeamView(isParticipant: Bool, canViewTeam: Bool) -> Bool {
        !isParticipant && canViewTeam
    }

    /// 目标调整通知里的周期标题：`2026 年度` / `2026 年 12 月`（对齐 Web 文案）。
    public static func noticePeriodLabel(
        periodType: SalesPerformancePeriod,
        periodStart: String
    ) -> String {
        let parts = periodStart.split(separator: "-")
        let year = parts.first.flatMap { Int($0) } ?? 0
        switch periodType {
        case .year:
            return "\(year) 年度"
        case .month:
            let month = parts.count > 1 ? (Int(parts[1]) ?? 0) : 0
            return "\(year) 年 \(month) 月"
        }
    }

    /// 统一数字判定只接受 ASCII 0-9，避免其他书写系统数字混入金额。
    private static func isASCIIDigit(_ character: Character) -> Bool {
        character.isASCII && character.isNumber
    }
}
