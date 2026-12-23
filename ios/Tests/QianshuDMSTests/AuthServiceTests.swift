import Auth
import Foundation
import Networking
import Testing

@Suite("AuthService")
struct AuthServiceTests {
    /// 登录成功后将服务端 token 写入存储，并映射用户、权限与会话信息。
    @Test
    func loginStoresTokenAndMapsContext() async throws {
        let api = FakeMobileAuthAPI()
        api.loginResponse = makeSessionResponse(token: "mobile-token", mustChangePassword: false)
        let store = InMemoryTokenStore()
        let service = AuthService(api: api, tokenStore: store)

        let context = try await service.login(username: "operator", password: "secret-pass")

        #expect(try store.read() == "mobile-token")
        #expect(api.loginCredentials?.username == "operator")
        #expect(api.loginCredentials?.password == "secret-pass")
        #expect(context.user.username == "operator")
        #expect(context.user.displayName == "运营测试")
        #expect(context.permissions == ["sales-orders:read"])
        #expect(context.user.mustChangePassword == false)
    }

    /// 登录业务错误保留服务端错误码、字段错误与请求 ID，供界面展示。
    @Test
    func loginMapsAPIError() async throws {
        let api = FakeMobileAuthAPI()
        api.loginError = NetworkError.api(APIErrorResponse(
            statusCode: 401,
            code: "INVALID_CREDENTIALS",
            message: "用户名或密码错误",
            fieldErrors: ["password": ["密码错误"]],
            requestId: "req_test"
        ))
        let store = InMemoryTokenStore()
        let service = AuthService(api: api, tokenStore: store)

        do {
            _ = try await service.login(username: "operator", password: "wrong-pass")
            Issue.record("Expected login to throw")
        }
        catch let error as AuthError {
            #expect(error.apiError?.code == "INVALID_CREDENTIALS")
            #expect(error.apiError?.fieldErrors["password"] == ["密码错误"])
            #expect(error.apiError?.requestId == "req_test")
        }
        catch {
            Issue.record("Unexpected error: \(error)")
        }
        #expect(try store.read() == nil)
    }

    /// 没有本地 token 时直接返回未登录，不发起网络请求。
    @Test
    func restoreWithoutTokenReturnsNil() async throws {
        let api = FakeMobileAuthAPI()
        let store = InMemoryTokenStore()
        let service = AuthService(api: api, tokenStore: store)

        let context = try await service.restoreSession()

        #expect(context == nil)
        #expect(api.meCallCount == 0)
    }

    /// 恢复会话时遇到 401 清理本地 token 并返回未登录；其他错误保留 token 并抛出。
    @Test
    func restoreHandlesUnauthorizedAndTransportErrors() async throws {
        let api = FakeMobileAuthAPI()
        api.meError = NetworkError.api(APIErrorResponse(
            statusCode: 401,
            code: "AUTHENTICATION_REQUIRED",
            message: "需要登录"
        ))
        let store = InMemoryTokenStore(token: "expired-token")
        let service = AuthService(api: api, tokenStore: store)

        let context = try await service.restoreSession()
        #expect(context == nil)
        #expect(try store.read() == nil)
        #expect(api.meToken == "expired-token")

        let api2 = FakeMobileAuthAPI()
        api2.meError = NetworkError.transport
        let store2 = InMemoryTokenStore(token: "valid-token")
        let service2 = AuthService(api: api2, tokenStore: store2)
        do {
            _ = try await service2.restoreSession()
            Issue.record("Expected restore to throw")
        }
        catch let error as AuthError {
            #expect(error == .network(.transport))
        }
        catch {
            Issue.record("Unexpected error: \(error)")
        }
        #expect(try store2.read() == "valid-token")
    }

    /// 正常改密需要发送当前密码并保存响应返回的新 token。
    @Test
    func changePasswordReplacesStoredToken() async throws {
        let api = FakeMobileAuthAPI()
        api.changePasswordResponse = makeSessionResponse(
            token: "rotated-token",
            mustChangePassword: false
        )
        let store = InMemoryTokenStore(token: "old-token")
        let service = AuthService(api: api, tokenStore: store)

        let context = try await service.changePassword(
            currentPassword: "old-password",
            newPassword: "new-password-123"
        )

        #expect(api.changePasswordInput?.token == "old-token")
        #expect(api.changePasswordInput?.currentPassword == "old-password")
        #expect(api.changePasswordInput?.newPassword == "new-password-123")
        #expect(try store.read() == "rotated-token")
        #expect(context.user.username == "operator")
    }

    /// 强制改密可以不带当前密码；401 时清理本地 token。
    @Test
    func changePasswordHandlesForcedModeAndUnauthorized() async throws {
        let api = FakeMobileAuthAPI()
        api.changePasswordResponse = makeSessionResponse(
            token: "forced-token",
            mustChangePassword: false
        )
        let store = InMemoryTokenStore(token: "forced-session")
        let service = AuthService(api: api, tokenStore: store)

        _ = try await service.changePassword(currentPassword: nil, newPassword: "new-password-123")
        #expect(api.changePasswordInput?.currentPassword == nil)
        #expect(try store.read() == "forced-token")

        let api2 = FakeMobileAuthAPI()
        api2.changePasswordError = NetworkError.api(APIErrorResponse(
            statusCode: 401,
            code: "AUTHENTICATION_REQUIRED",
            message: "需要登录"
        ))
        let store2 = InMemoryTokenStore(token: "expired-token")
        let service2 = AuthService(api: api2, tokenStore: store2)
        do {
            _ = try await service2.changePassword(currentPassword: nil, newPassword: "new-password-123")
            Issue.record("Expected password change to throw")
        }
        catch {
            #expect(error is AuthError)
        }
        #expect(try store2.read() == nil)
    }

    /// 退出当前登录必须先删除本地 token，即使服务端请求失败也不保留本地会话。
    @Test
    func logoutClearsLocalTokenBeforeAPIFailure() async throws {
        let api = FakeMobileAuthAPI()
        api.logoutError = NetworkError.transport
        let store = InMemoryTokenStore(token: "active-token")
        let service = AuthService(api: api, tokenStore: store)

        do {
            try await service.logout()
            Issue.record("Expected logout to throw")
        }
        catch let error as AuthError {
            #expect(error == .network(.transport))
        }
        catch {
            Issue.record("Unexpected error: \(error)")
        }
        #expect(try store.read() == nil)
        #expect(api.logoutToken == "active-token")
    }

    /// 退出全部登录成功后清理本地 token；缺少本地 token 时按会话失效处理。
    @Test
    func logoutAllClearsTokenOnlyAfterSuccess() async throws {
        let api = FakeMobileAuthAPI()
        let store = InMemoryTokenStore(token: "active-token")
        let service = AuthService(api: api, tokenStore: store)

        try await service.logoutAll()
        #expect(api.logoutAllToken == "active-token")
        #expect(try store.read() == nil)

        let api2 = FakeMobileAuthAPI()
        api2.logoutAllError = NetworkError.transport
        let store2 = InMemoryTokenStore(token: "active-token")
        let service2 = AuthService(api: api2, tokenStore: store2)
        do {
            try await service2.logoutAll()
            Issue.record("Expected logoutAll to throw")
        }
        catch let error as AuthError {
            #expect(error == .network(.transport))
        }
        catch {
            Issue.record("Unexpected error: \(error)")
        }
        #expect(try store2.read() == "active-token")

        let service3 = AuthService(api: FakeMobileAuthAPI(), tokenStore: InMemoryTokenStore())
        do {
            try await service3.logoutAll()
            Issue.record("Expected missing token error")
        }
        catch let error as AuthError {
            #expect(error == .missingToken)
        }
        catch {
            Issue.record("Unexpected error: \(error)")
        }
    }
}

@Suite("KeychainTokenStore")
struct KeychainTokenStoreTests {
    /// 验证真实 Keychain 的保存、更新、读取与删除路径。
    ///
    /// 当前 CI 使用 `CODE_SIGNING_ALLOWED=NO` 的未签名模拟器宿主，缺少 Keychain
    /// entitlement 会返回 `errSecMissingEntitlement (-34018)`；在真实签名 App 上需
    /// 手工复验此用例。这里保留测试体，待签名环境可用时启用。
    @Test(.disabled("未签名模拟器宿主缺少 Keychain entitlement（-34018）"))
    func saveReadUpdateDelete() throws {
        let service = "com.liguangda.qsdms.tests.\(UUID().uuidString)"
        let store = KeychainTokenStore(service: service, account: "token")
        defer { try? store.delete() }

        #expect(try store.read() == nil)
        try store.save("first-token")
        #expect(try store.read() == "first-token")
        try store.save("second-token")
        #expect(try store.read() == "second-token")
        try store.delete()
        #expect(try store.read() == nil)
    }
}

private final class InMemoryTokenStore: TokenStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var token: String?

    init(token: String? = nil) {
        self.token = token
    }

    func read() throws -> String? {
        lock.lock()
        defer { lock.unlock() }
        return token
    }

    func save(_ token: String) throws {
        lock.lock()
        defer { lock.unlock() }
        self.token = token
    }

    func delete() throws {
        lock.lock()
        defer { lock.unlock() }
        token = nil
    }
}

private final class FakeMobileAuthAPI: MobileAuthAPI, @unchecked Sendable {
    var loginResponse: MobileAuthSessionResponse?
    var loginError: NetworkError?
    var meResponse: AuthContextResponse?
    var meError: NetworkError?
    var logoutError: NetworkError?
    var logoutAllError: NetworkError?
    var changePasswordResponse: MobileAuthSessionResponse?
    var changePasswordError: NetworkError?

    private(set) var loginCredentials: (username: String, password: String)?
    private(set) var meToken: String?
    private(set) var meCallCount = 0
    private(set) var logoutToken: String?
    private(set) var logoutAllToken: String?
    private(set) var changePasswordInput: (
        token: String,
        currentPassword: String?,
        newPassword: String
    )?

    func login(username: String, password: String) async throws -> MobileAuthSessionResponse {
        loginCredentials = (username, password)
        if let loginError {
            throw loginError
        }
        guard let loginResponse else {
            throw NetworkError.transport
        }
        return loginResponse
    }

    func me(token: String) async throws -> AuthContextResponse {
        meCallCount += 1
        meToken = token
        if let meError {
            throw meError
        }
        guard let meResponse else {
            throw NetworkError.transport
        }
        return meResponse
    }

    func logout(token: String) async throws {
        logoutToken = token
        if let logoutError {
            throw logoutError
        }
    }

    func logoutAll(token: String) async throws {
        logoutAllToken = token
        if let logoutAllError {
            throw logoutAllError
        }
    }

    func changePassword(
        token: String,
        currentPassword: String?,
        newPassword: String
    ) async throws -> MobileAuthSessionResponse {
        changePasswordInput = (token, currentPassword, newPassword)
        if let changePasswordError {
            throw changePasswordError
        }
        guard let changePasswordResponse else {
            throw NetworkError.transport
        }
        return changePasswordResponse
    }
}

private func makeSessionResponse(
    token: String,
    mustChangePassword: Bool
) -> MobileAuthSessionResponse {
    let now = Date(timeIntervalSince1970: 1_767_225_600)
    return MobileAuthSessionResponse(
        user: Components.Schemas.AuthUserDto(
            id: "user-1",
            username: "operator",
            displayName: "运营测试",
            mustChangePassword: mustChangePassword
        ),
        permissions: ["sales-orders:read"],
        session: Components.Schemas.AuthSessionDto(
            createdAt: now,
            lastActivityAt: now,
            idleExpiresAt: now.addingTimeInterval(48 * 3600),
            absoluteExpiresAt: now.addingTimeInterval(30 * 24 * 3600)
        ),
        token: token,
        tokenType: .bearer
    )
}
