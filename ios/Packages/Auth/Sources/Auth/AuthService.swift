import Foundation
import Networking

/// 登录与鉴权服务协议。
public protocol AuthServing: Sendable {
    func login(username: String, password: String) async throws -> AuthContext
    func restoreSession() async throws -> AuthContext?
    func logout() async throws
    func logoutAll() async throws
    func changePassword(currentPassword: String?, newPassword: String) async throws -> AuthContext

    /// 仅清理本地凭据（不请求服务端）；业务接口返回 401 时调用，避免旧 token 残留在 Keychain。
    func clearLocalSession() throws
}

public extension AuthServing {
    /// 测试替身默认无需本地凭据存储。
    func clearLocalSession() throws {}
}

/// 移动端登录、会话恢复、登出与改密服务。
///
/// 负责在 API 响应与 Keychain 之间维护 token；UI 层不直接接触 token。
public struct AuthService: AuthServing, Sendable {
    private let api: any MobileAuthAPI
    private let tokenStore: any TokenStoring

    public init(api: any MobileAuthAPI, tokenStore: any TokenStoring) {
        self.api = api
        self.tokenStore = tokenStore
    }

    public func login(username: String, password: String) async throws -> AuthContext {
        try await perform {
            let response = try await api.login(username: username, password: password)
            try tokenStore.save(response.token)
            return context(from: response)
        }
    }

    public func restoreSession() async throws -> AuthContext? {
        try await perform {
            guard let token = try tokenStore.read() else {
                return nil
            }
            do {
                let response = try await api.me(token: token)
                return context(from: response)
            }
            catch let error as NetworkError {
                if case .api(let apiError) = error, apiError.statusCode == 401 {
                    try? tokenStore.delete()
                    return nil
                }
                throw error
            }
        }
    }

    public func logout() async throws {
        try await perform {
            let token = try tokenStore.read()
            // 先删除本地 token：即使服务端请求失败，也不能让界面继续持有已退出会话。
            try tokenStore.delete()
            if let token {
                try await api.logout(token: token)
            }
        }
    }

    public func clearLocalSession() throws {
        try tokenStore.delete()
    }

    public func logoutAll() async throws {
        try await perform {
            guard let token = try tokenStore.read() else {
                throw AuthError.missingToken
            }
            do {
                try await api.logoutAll(token: token)
            }
            catch let error as NetworkError {
                if case .api(let apiError) = error, apiError.statusCode == 401 {
                    try? tokenStore.delete()
                }
                throw error
            }
            try tokenStore.delete()
        }
    }

    public func changePassword(
        currentPassword: String?,
        newPassword: String
    ) async throws -> AuthContext {
        try await perform {
            guard let token = try tokenStore.read() else {
                throw AuthError.missingToken
            }
            do {
                let response = try await api.changePassword(
                    token: token,
                    currentPassword: currentPassword,
                    newPassword: newPassword
                )
                try tokenStore.save(response.token)
                return context(from: response)
            }
            catch let error as NetworkError {
                if case .api(let apiError) = error, apiError.statusCode == 401 {
                    try? tokenStore.delete()
                }
                throw error
            }
        }
    }

    private func perform<T>(_ operation: () async throws -> T) async throws -> T {
        do {
            return try await operation()
        }
        catch is CancellationError {
            throw CancellationError()
        }
        catch let error as AuthError {
            throw error
        }
        catch let error as TokenStoreError {
            throw AuthError.keychain(error)
        }
        catch let error as NetworkError {
            throw AuthError.network(error)
        }
        catch {
            throw AuthError.network(.transport)
        }
    }

    private func context(from response: MobileAuthSessionResponse) -> AuthContext {
        AuthContext(
            user: AuthUser(
                id: response.user.id,
                username: response.user.username,
                displayName: response.user.displayName,
                mustChangePassword: response.user.mustChangePassword
            ),
            permissions: response.permissions,
            session: AuthSessionInfo(
                createdAt: response.session.createdAt,
                lastActivityAt: response.session.lastActivityAt,
                idleExpiresAt: response.session.idleExpiresAt,
                absoluteExpiresAt: response.session.absoluteExpiresAt
            )
        )
    }

    private func context(from response: AuthContextResponse) -> AuthContext {
        AuthContext(
            user: AuthUser(
                id: response.user.id,
                username: response.user.username,
                displayName: response.user.displayName,
                mustChangePassword: response.user.mustChangePassword
            ),
            permissions: response.permissions,
            session: AuthSessionInfo(
                createdAt: response.session.createdAt,
                lastActivityAt: response.session.lastActivityAt,
                idleExpiresAt: response.session.idleExpiresAt,
                absoluteExpiresAt: response.session.absoluteExpiresAt
            )
        )
    }
}
