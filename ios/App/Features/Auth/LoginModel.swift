import Auth
import Foundation
import Observation

/// 登录页 ViewModel：管理输入、校验、提交态与服务端错误映射。
@MainActor
@Observable
final class LoginModel {
    var username = ""
    var password = ""
    /// 记住账号复选框状态；登录成功后按该状态持久化用户名。
    var remembersAccount = true
    var usernameError: String?
    var passwordError: String?
    var bannerMessage: String?
    /// 表单级错误是否提供「重试」动作；401/429/校验失败需要用户修改输入，不提供重试。
    var bannerRetryable = false
    private(set) var isSubmitting = false
    private let rememberedAccountStore: any RememberedAccountStoring

    init(
        rememberedAccountStore: any RememberedAccountStoring = UserDefaultsRememberedAccountStore()
    ) {
        self.rememberedAccountStore = rememberedAccountStore
        let remembered = rememberedAccountStore.load()
        remembersAccount = remembered.remembersAccount
        if remembered.remembersAccount {
            username = remembered.username
        }
    }

    func submit(session: AppSession) async {
        guard !isSubmitting else {
            return
        }
        usernameError = nil
        passwordError = nil
        bannerMessage = nil
        bannerRetryable = false
        // 开始新的登录尝试后，不再展示上一次会话失效的一次性提示。
        session.dismissLoginNotice()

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
            // 只有在登录成功后才更新本地记住状态，避免失败尝试覆盖之前保存的账号。
            rememberedAccountStore.save(RememberedAccount(
                username: remembersAccount ? normalizedUsername : "",
                remembersAccount: remembersAccount
            ))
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
            bannerRetryable = true
        }
    }

    private func apply(_ error: AuthError) {
        bannerRetryable = false
        guard let apiError = error.apiError else {
            bannerMessage = error.userMessage
            bannerRetryable = true
            return
        }

        // 账号凭据错误不区分用户名/密码；清空密码并保留用户名方便重试。
        if apiError.statusCode == 401 && apiError.code == "INVALID_CREDENTIALS" {
            password = ""
            bannerMessage = apiError.message
            return
        }

        usernameError = apiError.fieldErrors["username"]?.first
        passwordError = apiError.fieldErrors["password"]?.first
        if usernameError != nil || passwordError != nil {
            return
        }

        bannerMessage = apiError.message
        // 409（状态变化）与 5xx/未知服务错误可以原样重试；429 与环境校验错误需用户等待或修改输入。
        bannerRetryable = apiError.statusCode == 409 || apiError.statusCode >= 500
    }
}
