import Auth
import CoreKit
import Foundation
import Observation

/// App 层登录状态与鉴权动作协调器。
///
/// View 只观察 `state` 并调用这里的方法；token 读写由 `Auth` 包负责，UI 不接触 token。
@MainActor
@Observable
final class AppSession {
    enum State: Equatable {
        case loading
        case unauthenticated
        case mustChangePassword(AuthContext)
        case authenticated(AuthContext)
        case restoreFailed(String)
        case configurationError(String)
    }

    let configuration: AppConfiguration
    private(set) var state: State
    private let authService: (any AuthServing)?
    private var hasBootstrapped = false

    init(
        authService: (any AuthServing)?,
        configuration: AppConfiguration
    ) {
        self.authService = authService
        self.configuration = configuration
        if authService == nil {
            self.state = .configurationError("API 地址未配置，请检查当前环境的 API_BASE_URL")
        }
        else {
            self.state = .loading
        }
    }

    /// 启动时只执行一次会话恢复；重试时调用 `bootstrap()`。
    func bootstrapIfNeeded() async {
        guard !hasBootstrapped else {
            return
        }
        hasBootstrapped = true
        await bootstrap()
    }

    /// 读取本地 token 并通过 `/api/mobile/auth/me` 恢复会话。
    func bootstrap() async {
        guard let authService else {
            state = .configurationError("API 地址未配置，请检查当前环境的 API_BASE_URL")
            return
        }
        state = .loading
        do {
            if let context = try await authService.restoreSession() {
                apply(context)
            }
            else {
                state = .unauthenticated
            }
        }
        catch is CancellationError {
            return
        }
        catch let error as AuthError {
            state = .restoreFailed(error.userMessage)
        }
        catch {
            state = .restoreFailed("无法恢复登录状态，请重试")
        }
    }

    /// 登录；成功后根据 `mustChangePassword` 进入强制改密或已登录状态。
    func login(username: String, password: String) async throws {
        guard let authService else {
            throw AppSessionError.notConfigured
        }
        let context = try await authService.login(username: username, password: password)
        apply(context)
    }

    /// 修改密码；401 时回到未登录状态，其他错误交由调用方展示。
    func changePassword(currentPassword: String?, newPassword: String) async throws {
        guard let authService else {
            throw AppSessionError.notConfigured
        }
        do {
            let context = try await authService.changePassword(
                currentPassword: currentPassword,
                newPassword: newPassword
            )
            apply(context)
        }
        catch let error as AuthError {
            if error.apiError?.statusCode == 401 {
                state = .unauthenticated
            }
            throw error
        }
    }

    /// 退出当前登录；本地 token 已由 AuthService 清理，无论服务端结果如何都回到登录页。
    func logout() async {
        if let authService {
            try? await authService.logout()
        }
        state = .unauthenticated
    }

    /// 退出全部登录；401 视为会话已失效并回到登录页，其他错误保留当前页面展示。
    func logoutAll() async throws {
        guard let authService else {
            throw AppSessionError.notConfigured
        }
        do {
            try await authService.logoutAll()
            state = .unauthenticated
        }
        catch let error as AuthError {
            if error.apiError?.statusCode == 401 {
                state = .unauthenticated
                return
            }
            throw error
        }
    }

    private func apply(_ context: AuthContext) {
        state = context.user.mustChangePassword
            ? .mustChangePassword(context)
            : .authenticated(context)
    }
}

/// App 组合根在 API 地址缺失时抛出的错误；不携带敏感配置。
enum AppSessionError: Error, Sendable {
    case notConfigured

    var userMessage: String {
        switch self {
        case .notConfigured:
            return "登录服务尚未配置"
        }
    }
}
