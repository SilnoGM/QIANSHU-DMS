import Foundation
import PersonalFinance
import Observation

/// 申请提款弹窗模型：金额校验、幂等请求冻结与未知结果重试。
@MainActor
@Observable
final class ApplyWithdrawalModel {
    let service: (any PersonalFinanceServing)?
    let balance: String
    let currency: String
    private let onUnauthorized: @MainActor () -> Void

    var amount: String = ""
    private(set) var fieldError: FundWithdrawalAmountError?
    private(set) var errorMessage: String?
    private(set) var isSubmitting = false
    private(set) var isOutcomeUnknown = false
    private(set) var completionMessage: String?

    private var frozenAmount: String?
    private var requestKey: String?

    init(
        service: (any PersonalFinanceServing)?,
        balance: String,
        currency: String,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.service = service
        self.balance = balance
        self.currency = currency
        self.onUnauthorized = onUnauthorized
    }

    /// 弹窗是否允许关闭（提交中或结果未知时锁定）。
    var canClose: Bool {
        !isSubmitting && !isOutcomeUnknown
    }

    /// 输入与提交是否锁定。
    var isFormLocked: Bool {
        isSubmitting || isOutcomeUnknown
    }

    /// 提交按钮标题。
    var submitButtonTitle: String {
        isOutcomeUnknown ? "重试确认" : "提交"
    }

    /// 输入变更：清空本地校验与服务端错误（仅未锁定时允许编辑）。
    func setAmount(_ value: String) {
        guard !isFormLocked else { return }
        amount = String(value.unicodeScalars.prefix(32))
        fieldError = nil
        errorMessage = nil
    }

    /// 提交（或未知结果后重试同一冻结请求）。
    func submit() async {
        guard !isSubmitting else { return }
        let frozen: (amount: String, key: String)
        if let frozenAmount, let requestKey {
            frozen = (frozenAmount, requestKey)
        }
        else {
            switch PersonalFinanceLogic.validateWithdrawalAmount(amount) {
            case .invalid(let error):
                fieldError = error
                return
            case .valid(let normalized):
                fieldError = nil
                amount = normalized
                let key = UUID().uuidString.lowercased()
                frozenAmount = normalized
                requestKey = key
                frozen = (normalized, key)
            }
        }
        guard let service else {
            frozenAmount = nil
            requestKey = nil
            isOutcomeUnknown = false
            errorMessage = PersonalFinanceError.notConfigured.userMessage
            return
        }
        isSubmitting = true
        errorMessage = nil
        do {
            _ = try await service.createWithdrawal(
                amount: frozen.amount,
                requestKey: frozen.key
            )
            frozenAmount = nil
            requestKey = nil
            isSubmitting = false
            isOutcomeUnknown = false
            completionMessage = "提款申请已提交，等待财务审核"
        }
        catch is CancellationError {
            isSubmitting = false
        }
        catch {
            isSubmitting = false
            if let financeError = error as? PersonalFinanceError {
                if financeError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                if financeError.isOutcomeUnknown {
                    isOutcomeUnknown = true
                    errorMessage = "暂时无法确认提款申请是否已提交，请再次点击“重试确认”核对结果。系统会重试同一次申请。"
                    return
                }
                frozenAmount = nil
                requestKey = nil
                isOutcomeUnknown = false
                errorMessage = financeError.userMessage
                return
            }
            frozenAmount = nil
            requestKey = nil
            isOutcomeUnknown = false
            errorMessage = "提款申请提交失败"
        }
    }
}
