import Auth
import Foundation
import Observation

/// 修改密码 / 首次强制改密的 ViewModel。
@MainActor
@Observable
final class PasswordChangeModel {
    enum Mode: Sendable, Equatable {
        case forced
        case normal
    }

    let mode: Mode
    var currentPassword = ""
    var newPassword = ""
    var confirmPassword = ""
    var currentPasswordError: String?
    var newPasswordError: String?
    var confirmPasswordError: String?
    var bannerMessage: String?
    /// 表单级错误是否提供「重试」动作；限流与校验失败不提供重试。
    var bannerRetryable = false
    private(set) var isSubmitting = false

    var requiresCurrentPassword: Bool {
        mode == .normal
    }

    init(mode: Mode) {
        self.mode = mode
    }

    @discardableResult
    func submit(session: AppSession) async -> Bool {
        guard !isSubmitting else {
            return false
        }
        currentPasswordError = nil
        newPasswordError = nil
        confirmPasswordError = nil
        bannerMessage = nil
        bannerRetryable = false

        if requiresCurrentPassword && currentPassword.isEmpty {
            currentPasswordError = "请输入当前密码"
        }
        if newPassword.isEmpty {
            newPasswordError = "请输入新密码"
        }
        if confirmPassword.isEmpty {
            confirmPasswordError = "请再次输入新密码"
        }
        else if newPassword != confirmPassword {
            confirmPasswordError = "两次输入的新密码不一致"
        }
        if currentPasswordError != nil || newPasswordError != nil || confirmPasswordError != nil {
            return false
        }

        isSubmitting = true
        defer { isSubmitting = false }

        do {
            try await session.changePassword(
                currentPassword: requiresCurrentPassword ? currentPassword : nil,
                newPassword: newPassword
            )
            currentPassword = ""
            newPassword = ""
            confirmPassword = ""
            return true
        }
        catch is CancellationError {
            return false
        }
        catch let error as AuthError {
            apply(error)
            return false
        }
        catch {
            bannerMessage = "修改密码失败，请稍后重试"
            bannerRetryable = true
            return false
        }
    }

    private func apply(_ error: AuthError) {
        bannerRetryable = false
        guard let apiError = error.apiError else {
            bannerMessage = error.userMessage
            bannerRetryable = true
            return
        }

        currentPasswordError = apiError.fieldErrors["currentPassword"]?.first
        newPasswordError = apiError.fieldErrors["newPassword"]?.first

        // 服务端用业务码区分错误字段：当前密码错误归到当前密码并清空，便于立即重输；
        // 新密码策略与相同密码归到新密码，保留已输入的新密码方便修改。
        switch apiError.code {
        case "CURRENT_PASSWORD_INVALID":
            if currentPasswordError == nil {
                currentPasswordError = apiError.message
            }
        case "PASSWORD_MUST_DIFFER", "PASSWORD_POLICY_VIOLATION":
            if newPasswordError == nil {
                newPasswordError = apiError.message
            }
        default:
            break
        }

        if currentPasswordError != nil {
            currentPassword = ""
        }

        if currentPasswordError == nil && newPasswordError == nil {
            bannerMessage = apiError.message
            bannerRetryable = apiError.statusCode == 409 || apiError.statusCode >= 500
        }
    }
}
