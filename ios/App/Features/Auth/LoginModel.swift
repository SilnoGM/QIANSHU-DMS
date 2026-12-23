import Auth
import Foundation
import Observation

/// 登录页 ViewModel：管理输入、校验、提交态与服务端错误映射。
@MainActor
@Observable
final class LoginModel {
    var username = ""
    var password = ""
    var usernameError: String?
    var passwordError: String?
    var bannerMessage: String?
    private(set) var isSubmitting = false

    func submit(session: AppSession) async {
        guard !isSubmitting else {
            return
        }
        usernameError = nil
        passwordError = nil
        bannerMessage = nil

        let normalizedUsername = username.trimmingCharacters(in: .whitespacesAndNewlines)
        if normalizedUsername.isEmpty {
            usernameError = "请输入用户名"
        }
        if password.isEmpty {
            passwordError = "请输入密码"
        }
        if usernameError != nil || passwordError != nil {
            return
        }

        isSubmitting = true
        defer { isSubmitting = false }

        do {
            try await session.login(username: normalizedUsername, password: password)
            password = ""
        }
        catch is CancellationError {
            return
        }
        catch let error as AuthError {
            apply(error)
        }
        catch {
            bannerMessage = "登录失败，请稍后重试"
        }
    }

    private func apply(_ error: AuthError) {
        if let apiError = error.apiError {
            usernameError = apiError.fieldErrors["username"]?.first
            passwordError = apiError.fieldErrors["password"]?.first
            if apiError.fieldErrors.isEmpty {
                bannerMessage = apiError.message
            }
        }
        else {
            bannerMessage = error.userMessage
        }
    }
}
