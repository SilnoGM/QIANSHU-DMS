import DesignSystem
import Home
import SwiftUI

/// 业绩目标编辑表单：普通「设置目标」Sheet 与月初强制目标弹窗共用。
///
/// 表单负责输入校验与负载构建（`HomeTargetLogic`），保存、锁定错误与登出由调用方注入；
/// 已锁定周期禁用输入并显示锁定说明，强制模式只提交本月目标。
struct SalesTargetEditorForm: View {
    let targets: SalesTargetsSnapshot
    let mandatory: Bool
    let isSubmitting: Bool
    let serverErrorMessage: String?
    let onSave: (TargetSelfUpdatePayload) -> Void
    let onNoChanges: () -> Void
    let onCancel: (() -> Void)?
    let onLogout: (() -> Void)?

    @State private var monthlyInput: String
    @State private var annualInput: String
    @State private var validationMessage: String?

    init(
        targets: SalesTargetsSnapshot,
        mandatory: Bool,
        isSubmitting: Bool,
        serverErrorMessage: String?,
        onSave: @escaping (TargetSelfUpdatePayload) -> Void,
        onNoChanges: @escaping () -> Void,
        onCancel: (() -> Void)?,
        onLogout: (() -> Void)?
    ) {
        self.targets = targets
        self.mandatory = mandatory
        self.isSubmitting = isSubmitting
        self.serverErrorMessage = serverErrorMessage
        self.onSave = onSave
        self.onNoChanges = onNoChanges
        self.onCancel = onCancel
        self.onLogout = onLogout
        _monthlyInput = State(initialValue: Self.rawAmount(targets.monthly?.targetAmount))
        _annualInput = State(initialValue: Self.rawAmount(targets.annual?.targetAmount))
    }

    private var monthlyEditable: Bool {
        mandatory ? true : targets.monthlySelfEditable
    }

    private var annualEditable: Bool {
        mandatory ? false : targets.annualSelfEditable
    }

    private var monthNumber: Int {
        if let month = targets.monthNumber {
            return month
        }
        let today = HomeCalendarLogic.shanghaiTodayKey(now: Date())
        let parts = today.split(separator: "-")
        guard parts.count > 1, let month = Int(parts[1]) else {
            return Date().monthNumberInShanghai
        }
        return month
    }

    private var monthlyHelperText: String? {
        if !monthlyEditable {
            return "目标已锁定，如需调整请联系管理员"
        }
        guard let annual = targets.annual?.targetAmount else {
            return nil
        }
        let suggested = HomeFormatting.round(annual / 12, scale: 2)
        return "年度目标 \(HomeFormatting.formatTwdAmount(annual))，月均建议 \(HomeFormatting.formatTwdAmount(suggested))"
    }

    private var annualHelperText: String? {
        if !annualEditable {
            return "目标已锁定，如需调整请联系管理员"
        }
        return "月初需要先设定本月台币业绩目标；设定后本月不再自动弹出。"
    }

    private var displayError: String? {
        let trimmedValidation = validationMessage?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !trimmedValidation.isEmpty {
            return validationMessage
        }
        let trimmedServer = serverErrorMessage?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmedServer.isEmpty ? nil : serverErrorMessage
    }

    var body: some View {
        QsContentCard(padding: AppSpacing.cardPaddingHero) {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                QsTextField(
                    "\(monthNumber)月目标（台币）",
                    text: $monthlyInput,
                    placeholder: "例如 500000",
                    leadingSystemImage: "dollarsign",
                    helperText: monthlyHelperText,
                    isDisabled: isSubmitting || !monthlyEditable,
                    keyboardType: .decimalPad,
                    submitLabel: .done
                )

                if !mandatory {
                    QsTextField(
                        "年度目标",
                        text: $annualInput,
                        placeholder: "例如 6000000",
                        leadingSystemImage: "calendar",
                        helperText: annualHelperText,
                        isDisabled: isSubmitting || !annualEditable,
                        keyboardType: .decimalPad,
                        submitLabel: .done
                    )
                }

                if let displayError {
                    QsErrorBanner(displayError)
                }

                actions
            }
        }
        .onChange(of: monthlyInput) { _, _ in
            validationMessage = nil
        }
        .onChange(of: annualInput) { _, _ in
            validationMessage = nil
        }
    }

    @ViewBuilder
    private var actions: some View {
        if mandatory {
            VStack(spacing: AppSpacing.sm) {
                QsPrimaryButton("保存目标", isLoading: isSubmitting) {
                    save()
                }

                if let onLogout {
                    Button(action: onLogout) {
                        Text("退出登录")
                            .font(AppTypography.secondary.weight(.medium))
                            .foregroundStyle(AppColor.titanium)
                            .frame(minHeight: AppControlSize.minimumTouchTarget)
                            .padding(.horizontal, AppSpacing.md)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(isSubmitting)
                    .opacity(isSubmitting ? 0.55 : 1)
                    .accessibilityLabel("退出登录")
                }
            }
        }
        else {
            HStack(spacing: AppSpacing.md) {
                QsSecondaryButton("取消", isDisabled: isSubmitting) {
                    onCancel?()
                }
                QsPrimaryButton("保存目标", isLoading: isSubmitting) {
                    save()
                }
            }
        }
    }

    private func save() {
        let outcome = HomeTargetLogic.buildSelfUpdatePayload(
            monthlyInput: monthlyInput,
            annualInput: annualInput,
            monthlyEditable: monthlyEditable,
            annualEditable: annualEditable,
            mandatory: mandatory
        )
        switch outcome {
        case .invalid:
            validationMessage = "请输入大于 0 的台币目标金额"
        case .noChanges:
            validationMessage = nil
            onNoChanges()
        case .payload(let payload):
            validationMessage = nil
            onSave(payload)
        }
    }

    private static func rawAmount(_ amount: Decimal?) -> String {
        guard let amount else {
            return ""
        }
        return NSDecimalNumber(decimal: amount).stringValue
    }
}

private extension Date {
    /// 当前公历日期在 Asia/Shanghai 的月份数字，用于目标月份的极端兜底显示。
    var monthNumberInShanghai: Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
        return calendar.component(.month, from: self)
    }
}
