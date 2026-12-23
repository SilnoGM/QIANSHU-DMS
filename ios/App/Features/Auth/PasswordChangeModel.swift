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
            return false
        }
    }

    private func apply(_ error: AuthError) {
        if let apiError = error.apiError {
            currentPasswordError = apiError.fieldErrors["currentPassword"]?.first
            newPasswordError = apiError.fieldErrors["newPassword"]?.first
            if apiError.fieldErrors.isEmpty {
                bannerMessage = apiError.message
            }
            else if currentPasswordError == nil && newPasswordError == nil {
                bannerMessage = apiError.message
            }
        }
        else {
            bannerMessage = error.userMessage
        }
    }
}
