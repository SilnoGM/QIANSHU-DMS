import Auth
import CoreKit
import Foundation
import Networking
import Testing

@testable import QianshuDMS

@Suite("AppSession")
@MainActor
struct AppSessionTests {
    @Test
    func missingAuthServiceShowsConfigurationError() {
        let session = AppSession(authService: nil, configuration: makeConfiguration(apiBaseURL: nil))

        guard case .configurationError = session.state else {
            Issue.record("Expected configuration error")
            return
        }
    }

    @Test
    func bootstrapWithoutTokenShowsLoginOnlyOnce() async {
        let service = FakeAuthServing()
        service.restoreContext = nil
        let session = AppSession(authService: service, configuration: makeConfiguration())

        await session.bootstrapIfNeeded()
        await session.bootstrapIfNeeded()

        #expect(session.state == .unauthenticated)
        #expect(service.restoreCallCount == 1)
    }

    @Test
    func bootstrapAppliesRestoredSessionState() async {
        let service = FakeAuthServing()
        service.restoreContext = makeContext(mustChangePassword: false)
        let session = AppSession(authService: service, configuration: makeConfiguration())

        await session.bootstrap()

        #expect(session.state == .authenticated(makeContext(mustChangePassword: false)))

        service.restoreContext = makeContext(mustChangePassword: true)
        await session.bootstrap()

        #expect(session.state == .mustChangePassword(makeContext(mustChangePassword: true)))
    }

    @Test
    func bootstrapFailureAllowsRetry() async {
        let service = FakeAuthServing()
        service.restoreError = AuthError.network(.transport)
        let session = AppSession(authService: service, configuration: makeConfiguration())

        await session.bootstrap()
        #expect(session.state == .restoreFailed("网络异常，请检查后重试"))

        service.restoreError = nil
        service.restoreContext = makeContext(mustChangePassword: false)
        await session.bootstrap()
        #expect(session.state == .authenticated(makeContext(mustChangePassword: false)))
    }

    @Test
    func loginUpdatesStateAndPropagatesErrors() async throws {
        let service = FakeAuthServing()
        service.loginContext = makeContext(mustChangePassword: false)
        let session = AppSession(authService: service, configuration: makeConfiguration())

        try await session.login(username: "operator", password: "password")

        #expect(service.loginInput?.username == "operator")
        #expect(session.state == .authenticated(makeContext(mustChangePassword: false)))

        service.loginContext = makeContext(mustChangePassword: true)
        try await session.login(username: "operator", password: "password")
        #expect(session.state == .mustChangePassword(makeContext(mustChangePassword: true)))

        let failedSession = AppSession(authService: FeedbackErrorAuthService(), configuration: makeConfiguration())
        do {
            try await failedSession.login(username: "operator", password: "wrong-password")
            Issue.record("Expected login error")
        }
        catch let error as AuthError {
            #expect(error.apiError?.code == "INVALID_CREDENTIALS")
        }
        catch {
            Issue.record("Unexpected error: \(error)")
        }
        #expect(failedSession.state == .loading)
    }

    @Test
    func changePasswordUpdatesOrClearsSession() async throws {
        let service = FakeAuthServing()
        service.restoreContext = makeContext(mustChangePassword: true)
        let session = AppSession(authService: service, configuration: makeConfiguration())
        await session.bootstrap()

        service.changePasswordContext = makeContext(mustChangePassword: false)
        try await session.changePassword(currentPassword: nil, newPassword: "new-password")

        #expect(service.changePasswordInput?.currentPassword == nil)
        #expect(session.state == .authenticated(makeContext(mustChangePassword: false)))

        service.changePasswordError = AuthError.network(.api(APIErrorResponse(
            statusCode: 401,
            code: "AUTHENTICATION_REQUIRED",
            message: "需要登录"
        )))
        do {
            try await session.changePassword(currentPassword: "old", newPassword: "new-password")
            Issue.record("Expected password change error")
        }
        catch let error as AuthError {
            #expect(error.apiError?.statusCode == 401)
        }
        catch {
            Issue.record("Unexpected error: \(error)")
        }
        #expect(session.state == .unauthenticated)
    }

    @Test
    func logoutAlwaysReturnsToLogin() async {
        let service = FakeAuthServing()
        service.restoreContext = makeContext(mustChangePassword: false)
        let session = AppSession(authService: service, configuration: makeConfiguration())
        await session.bootstrap()

        service.logoutError = AuthError.network(.transport)
        await session.logout()

        #expect(service.logoutCallCount == 1)
        #expect(session.state == .unauthenticated)
        #expect(session.loginNotice == nil)
    }

    @Test
    func logoutAllHandlesUnauthorizedAndKeepsSessionOnOtherErrors() async throws {
        let service = FakeAuthServing()
        service.restoreContext = makeContext(mustChangePassword: false)
        let session = AppSession(authService: service, configuration: makeConfiguration())
        await session.bootstrap()

        service.logoutAllError = AuthError.network(.transport)
        do {
            try await session.logoutAll()
            Issue.record("Expected logoutAll error")
        }
        catch let error as AuthError {
            #expect(error == .network(.transport))
        }
        catch {
            Issue.record("Unexpected error: \(error)")
        }
        #expect(session.state == .authenticated(makeContext(mustChangePassword: false)))

        service.logoutAllError = AuthError.network(.api(APIErrorResponse(
            statusCode: 401,
            code: "AUTHENTICATION_REQUIRED",
            message: "需要登录"
        )))
        try await session.logoutAll()
        #expect(session.state == .unauthenticated)
        #expect(session.loginNotice == "登录已失效，请重新登录")
    }

    @Test
    func logoutAllConflictReturnsToLoginWithNotice() async throws {
        let service = FakeAuthServing()
        service.restoreContext = makeContext(mustChangePassword: false)
        let session = AppSession(authService: service, configuration: makeConfiguration())
        await session.bootstrap()

        service.logoutAllError = AuthError.network(.api(APIErrorResponse(
            statusCode: 409,
            code: "AUTH_STATE_CHANGED",
            message: "账号状态已变化"
        )))

        try await session.logoutAll()

        #expect(session.state == .unauthenticated)
        #expect(session.loginNotice == "登录状态已变化，请重新登录")
    }

    @Test
    func sessionSetsLoginNoticeOnUnauthorizedOrConflictingPasswordChange() async throws {
        let service = FakeAuthServing()
        service.restoreContext = makeContext(mustChangePassword: false)
        let session = AppSession(authService: service, configuration: makeConfiguration())
        await session.bootstrap()

        service.changePasswordError = AuthError.network(.api(APIErrorResponse(
            statusCode: 401,
            code: "AUTHENTICATION_REQUIRED",
            message: "需要登录"
        )))
        do {
            try await session.changePassword(currentPassword: "old", newPassword: "new-password")
            Issue.record("Expected password change error")
        }
        catch let error as AuthError {
            #expect(error.apiError?.statusCode == 401)
        }
        catch {
            Issue.record("Unexpected error: \(error)")
        }
        #expect(session.state == .unauthenticated)
        #expect(session.loginNotice == "登录已失效，请重新登录")

        session.dismissLoginNotice()
        #expect(session.loginNotice == nil)

        await session.bootstrap()
        service.changePasswordError = AuthError.network(.api(APIErrorResponse(
            statusCode: 409,
            code: "AUTH_STATE_CHANGED",
            message: "账号状态已变化"
        )))
        do {
            try await session.changePassword(currentPassword: "old", newPassword: "new-password")
            Issue.record("Expected password change conflict")
        }
        catch let error as AuthError {
            #expect(error.apiError?.statusCode == 409)
        }
        catch {
            Issue.record("Unexpected error: \(error)")
        }
        #expect(session.state == .unauthenticated)
        #expect(session.loginNotice == "登录状态已变化，请重新登录")
    }

    @Test
    func loginSuccessClearsStaleLoginNotice() async throws {
        let service = FakeAuthServing()
        service.restoreContext = makeContext(mustChangePassword: false)
        let session = AppSession(authService: service, configuration: makeConfiguration())
        await session.bootstrap()
        service.changePasswordError = AuthError.network(.api(APIErrorResponse(
            statusCode: 401,
            code: "AUTHENTICATION_REQUIRED",
            message: "需要登录"
        )))
        _ = try? await session.changePassword(currentPassword: "old", newPassword: "new-password")
        #expect(session.loginNotice != nil)

        service.loginContext = makeContext(mustChangePassword: false)
        try await session.login(username: "operator", password: "password")

        #expect(session.loginNotice == nil)
    }
}

@Suite("登录与改密 Model")
@MainActor
struct AuthFormModelTests {
    @Test
    func loginValidatesRequiredFieldsBeforeNetwork() async {
        let service = FakeAuthServing()
        service.loginContext = makeContext(mustChangePassword: false)
        let session = AppSession(authService: service, configuration: makeConfiguration())
        let model = makeLoginModel()

        await model.submit(session: session)

        #expect(model.usernameError == "请输入用户名")
        #expect(model.passwordError == "请输入密码")
        #expect(service.loginInput == nil)
    }

    @Test
    func loginTrimsUsernameAndClearsPasswordOnSuccess() async {
        let service = FakeAuthServing()
        service.loginContext = makeContext(mustChangePassword: false)
        let session = AppSession(authService: service, configuration: makeConfiguration())
        let model = makeLoginModel()
        model.username = "  operator  "
        model.password = "secret-pass"

        await model.submit(session: session)

        #expect(service.loginInput?.username == "operator")
        #expect(service.loginInput?.password == "secret-pass")
        #expect(model.password.isEmpty)
        #expect(model.bannerMessage == nil)
        #expect(session.state == .authenticated(makeContext(mustChangePassword: false)))
    }

    @Test
    func loginMapsFieldErrorsAndBannerErrors() async {
        let service = FakeAuthServing()
        service.loginError = AuthError.network(.api(APIErrorResponse(
            statusCode: 422,
            code: "VALIDATION_FAILED",
            message: "请求参数校验失败",
            fieldErrors: ["username": ["必须是字符串"]]
        )))
        let session = AppSession(authService: service, configuration: makeConfiguration())
        let model = makeLoginModel()
        model.username = "operator"
        model.password = "secret-pass"

        await model.submit(session: session)

        #expect(model.usernameError == "必须是字符串")
        #expect(model.bannerMessage == nil)

        service.loginError = AuthError.network(.transport)
        await model.submit(session: session)
        #expect(model.bannerMessage == "网络异常，请检查后重试")
        #expect(model.bannerRetryable)
    }

    @Test
    func loginClearsPasswordAndDoesNotOfferRetryOnInvalidCredentials() async {
        let service = FakeAuthServing()
        service.loginError = AuthError.network(.api(APIErrorResponse(
            statusCode: 401,
            code: "INVALID_CREDENTIALS",
            message: "用户名或密码错误"
        )))
        let session = AppSession(authService: service, configuration: makeConfiguration())
        let model = makeLoginModel()
        model.username = "operator"
        model.password = "wrong-password"

        await model.submit(session: session)

        #expect(model.username == "operator")
        #expect(model.password.isEmpty)
        #expect(model.bannerMessage == "用户名或密码错误")
        #expect(model.bannerRetryable == false)
    }

    @Test
    func loginRateLimitKeepsInputWithoutRetryAction() async {
        let service = FakeAuthServing()
        service.loginError = AuthError.network(.api(APIErrorResponse(
            statusCode: 429,
            code: "AUTH_RATE_LIMITED",
            message: "登录尝试过于频繁，请稍后重试"
        )))
        let session = AppSession(authService: service, configuration: makeConfiguration())
        let model = makeLoginModel()
        model.username = "operator"
        model.password = "secret-pass"

        await model.submit(session: session)

        #expect(model.username == "operator")
        #expect(model.password == "secret-pass")
        #expect(model.bannerMessage == "登录尝试过于频繁，请稍后重试")
        #expect(model.bannerRetryable == false)
    }

    @Test
    func loginAggregatesUnmappedFieldErrorsIntoBanner() async {
        let service = FakeAuthServing()
        service.loginError = AuthError.network(.api(APIErrorResponse(
            statusCode: 422,
            code: "VALIDATION_FAILED",
            message: "请求参数校验失败",
            fieldErrors: ["other": ["未知字段错误"]]
        )))
        let session = AppSession(authService: service, configuration: makeConfiguration())
        let model = makeLoginModel()
        model.username = "operator"
        model.password = "secret-pass"

        await model.submit(session: session)

        #expect(model.usernameError == nil)
        #expect(model.passwordError == nil)
        #expect(model.bannerMessage == "请求参数校验失败")
    }

    @Test
    func forcedPasswordChangeDoesNotRequireCurrentPassword() async {
        let service = FakeAuthServing()
        service.restoreContext = makeContext(mustChangePassword: true)
        let session = AppSession(authService: service, configuration: makeConfiguration())
        await session.bootstrap()
        service.changePasswordContext = makeContext(mustChangePassword: false)

        let model = PasswordChangeModel(mode: .forced)
        model.newPassword = "new-password"
        model.confirmPassword = "new-password"

        let succeeded = await model.submit(session: session)

        #expect(succeeded)
        #expect(service.changePasswordInput?.currentPassword == nil)
        #expect(model.newPassword.isEmpty)
        #expect(session.state == .authenticated(makeContext(mustChangePassword: false)))
    }

    @Test
    func normalPasswordChangeRequiresCurrentPasswordAndMatchingConfirmation() async {
        let service = FakeAuthServing()
        service.restoreContext = makeContext(mustChangePassword: false)
        let session = AppSession(authService: service, configuration: makeConfiguration())
        await session.bootstrap()

        let model = PasswordChangeModel(mode: .normal)
        model.newPassword = "new-password"
        model.confirmPassword = "other-password"

        let invalid = await model.submit(session: session)
        #expect(invalid == false)
        #expect(model.currentPasswordError == "请输入当前密码")
        #expect(model.confirmPasswordError == "两次输入的新密码不一致")
        #expect(service.changePasswordInput == nil)

        service.changePasswordContext = makeContext(mustChangePassword: false)
        model.currentPassword = "old-password"
        model.confirmPassword = "new-password"
        let succeeded = await model.submit(session: session)
        #expect(succeeded)
        #expect(service.changePasswordInput?.currentPassword == "old-password")
    }

    @Test
    func passwordChangeMapsServerFieldErrors() async {
        let service = FakeAuthServing()
        service.restoreContext = makeContext(mustChangePassword: false)
        let session = AppSession(authService: service, configuration: makeConfiguration())
        await session.bootstrap()
        service.changePasswordError = AuthError.network(.api(APIErrorResponse(
            statusCode: 422,
            code: "PASSWORD_POLICY_VIOLATION",
            message: "密码不符合要求",
            fieldErrors: ["newPassword": ["密码至少需要 8 位"]]
        )))
        let model = PasswordChangeModel(mode: .normal)
        model.currentPassword = "old-password"
        model.newPassword = "short"
        model.confirmPassword = "short"

        let succeeded = await model.submit(session: session)

        #expect(succeeded == false)
        #expect(model.newPasswordError == "密码至少需要 8 位")
    }

    @Test
    func passwordChangeInvalidCurrentPasswordClearsFieldAndKeepsNewPassword() async {
        let service = FakeAuthServing()
        service.restoreContext = makeContext(mustChangePassword: false)
        let session = AppSession(authService: service, configuration: makeConfiguration())
        await session.bootstrap()
        service.changePasswordError = AuthError.network(.api(APIErrorResponse(
            statusCode: 422,
            code: "CURRENT_PASSWORD_INVALID",
            message: "当前密码不正确"
        )))
        let model = PasswordChangeModel(mode: .normal)
        model.currentPassword = "wrong-password"
        model.newPassword = "new-password"
        model.confirmPassword = "new-password"

        let succeeded = await model.submit(session: session)

        #expect(succeeded == false)
        #expect(model.currentPasswordError == "当前密码不正确")
        #expect(model.currentPassword.isEmpty)
        #expect(model.newPassword == "new-password")
        #expect(model.confirmPassword == "new-password")
        #expect(model.bannerMessage == nil)
    }

    @Test
    func passwordChangeMapsMustDifferCodeToNewPasswordField() async {
        let service = FakeAuthServing()
        service.restoreContext = makeContext(mustChangePassword: false)
        let session = AppSession(authService: service, configuration: makeConfiguration())
        await session.bootstrap()
        service.changePasswordError = AuthError.network(.api(APIErrorResponse(
            statusCode: 422,
            code: "PASSWORD_MUST_DIFFER",
            message: "新密码不能与当前密码相同"
        )))
        let model = PasswordChangeModel(mode: .normal)
        model.currentPassword = "same-password"
        model.newPassword = "same-password"
        model.confirmPassword = "same-password"

        let succeeded = await model.submit(session: session)

        #expect(succeeded == false)
        #expect(model.newPasswordError == "新密码不能与当前密码相同")
        #expect(model.currentPasswordError == nil)
    }
}


@MainActor
private func makeLoginModel(
    store: FakeRememberedAccountStore = FakeRememberedAccountStore()
) -> LoginModel {
    LoginModel(rememberedAccountStore: store)
}

private final class FakeRememberedAccountStore: RememberedAccountStoring, @unchecked Sendable {
    var account: RememberedAccount
    private(set) var saveCallCount = 0

    init(
        account: RememberedAccount = RememberedAccount(username: "", remembersAccount: true)
    ) {
        self.account = account
    }

    func load() -> RememberedAccount {
        account
    }

    func save(_ account: RememberedAccount) {
        self.account = account
        saveCallCount += 1
    }
}

private func makeConfiguration(
    apiBaseURL: URL? = URL(string: "https://test.invalid")
) -> AppConfiguration {
    AppConfiguration(
        environment: .debug,
        apiBaseURL: apiBaseURL,
        appVersion: "0.0.1",
        buildNumber: "1",
        contractVersion: "2.2.13"
    )
}

private func makeContext(mustChangePassword: Bool) -> AuthContext {
    let now = Date(timeIntervalSince1970: 1_767_225_600)
    return AuthContext(
        user: AuthUser(
            id: "user-1",
            username: "operator",
            displayName: "运营测试",
            mustChangePassword: mustChangePassword
        ),
        permissions: ["sales-orders:read"],
        session: AuthSessionInfo(
            createdAt: now,
            lastActivityAt: now,
            idleExpiresAt: now.addingTimeInterval(48 * 3600),
            absoluteExpiresAt: now.addingTimeInterval(30 * 24 * 3600)
        )
    )
}

private final class FakeAuthServing: AuthServing, @unchecked Sendable {
    var loginContext: AuthContext?
    var loginError: Error?
    var restoreContext: AuthContext?
    var restoreError: Error?
    var logoutError: Error?
    var logoutAllError: Error?
    var changePasswordContext: AuthContext?
    var changePasswordError: Error?

    private(set) var loginInput: (username: String, password: String)?
    private(set) var restoreCallCount = 0
    private(set) var logoutCallCount = 0
    private(set) var logoutAllCallCount = 0
    private(set) var changePasswordInput: (currentPassword: String?, newPassword: String)?

    func login(username: String, password: String) async throws -> AuthContext {
        loginInput = (username, password)
        if let loginError {
            throw loginError
        }
        guard let loginContext else {
            throw AuthError.network(.transport)
        }
        return loginContext
    }

    func restoreSession() async throws -> AuthContext? {
        restoreCallCount += 1
        if let restoreError {
            throw restoreError
        }
        return restoreContext
    }

    func logout() async throws {
        logoutCallCount += 1
        if let logoutError {
            throw logoutError
        }
    }

    func logoutAll() async throws {
        logoutAllCallCount += 1
        if let logoutAllError {
            throw logoutAllError
        }
    }

    func changePassword(currentPassword: String?, newPassword: String) async throws -> AuthContext {
        changePasswordInput = (currentPassword, newPassword)
        if let changePasswordError {
            throw changePasswordError
        }
        guard let changePasswordContext else {
            throw AuthError.network(.transport)
        }
        return changePasswordContext
    }
}

private final class FeedbackErrorAuthService: AuthServing, @unchecked Sendable {
    func login(username: String, password: String) async throws -> AuthContext {
        throw AuthError.network(.api(APIErrorResponse(
            statusCode: 401,
            code: "INVALID_CREDENTIALS",
            message: "用户名或密码错误"
        )))
    }

    func restoreSession() async throws -> AuthContext? {
        nil
    }

    func logout() async throws {}

    func logoutAll() async throws {}

    func changePassword(currentPassword: String?, newPassword: String) async throws -> AuthContext {
        throw AuthError.missingToken
    }
}


@Suite("记住账号")
@MainActor
struct RememberedAccountTests {
    @Test
    func loginModelPrefillsUsernameWhenRemembered() {
        let store = FakeRememberedAccountStore(
            account: RememberedAccount(username: "superadmin", remembersAccount: true)
        )

        let model = LoginModel(rememberedAccountStore: store)

        #expect(model.username == "superadmin")
        #expect(model.remembersAccount)
    }

    @Test
    func loginModelHonorsDisabledRememberPreference() {
        let store = FakeRememberedAccountStore(
            account: RememberedAccount(username: "superadmin", remembersAccount: false)
        )

        let model = LoginModel(rememberedAccountStore: store)

        #expect(model.username.isEmpty)
        #expect(model.remembersAccount == false)
    }

    @Test
    func loginSuccessSavesTrimmedUsernameWhenRemembered() async {
        let store = FakeRememberedAccountStore()
        let service = FakeAuthServing()
        service.loginContext = makeContext(mustChangePassword: false)
        let session = AppSession(authService: service, configuration: makeConfiguration())
        let model = makeLoginModel(store: store)
        model.username = "  operator  "
        model.password = "secret-pass"
        model.remembersAccount = true

        await model.submit(session: session)

        #expect(store.saveCallCount == 1)
        #expect(store.account == RememberedAccount(username: "operator", remembersAccount: true))
    }

    @Test
    func loginSuccessClearsRememberedUsernameWhenUnchecked() async {
        let store = FakeRememberedAccountStore(
            account: RememberedAccount(username: "old-user", remembersAccount: true)
        )
        let service = FakeAuthServing()
        service.loginContext = makeContext(mustChangePassword: false)
        let session = AppSession(authService: service, configuration: makeConfiguration())
        let model = makeLoginModel(store: store)
        model.username = "operator"
        model.password = "secret-pass"
        model.remembersAccount = false

        await model.submit(session: session)

        #expect(store.saveCallCount == 1)
        #expect(store.account == RememberedAccount(username: "", remembersAccount: false))
    }

    @Test
    func loginFailureDoesNotOverwriteRememberedAccount() async {
        let store = FakeRememberedAccountStore(
            account: RememberedAccount(username: "old-user", remembersAccount: true)
        )
        let service = FakeAuthServing()
        service.loginError = AuthError.network(.api(APIErrorResponse(
            statusCode: 401,
            code: "INVALID_CREDENTIALS",
            message: "用户名或密码错误"
        )))
        let session = AppSession(authService: service, configuration: makeConfiguration())
        let model = makeLoginModel(store: store)
        model.username = "operator"
        model.password = "wrong-password"

        await model.submit(session: session)

        #expect(store.saveCallCount == 0)
        #expect(store.account == RememberedAccount(username: "old-user", remembersAccount: true))
    }

    @Test
    func userDefaultsStorePersistsUsernameWithoutPassword() {
        let suiteName = "RememberedAccountTests-\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            Issue.record("Unable to create isolated UserDefaults suite")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = UserDefaultsRememberedAccountStore(defaults: defaults)

        #expect(store.load() == RememberedAccount(username: "", remembersAccount: true))

        store.save(RememberedAccount(username: "superadmin", remembersAccount: true))
        let reloaded = UserDefaultsRememberedAccountStore(defaults: defaults)
        #expect(reloaded.load() == RememberedAccount(username: "superadmin", remembersAccount: true))
        #expect(defaults.string(forKey: UserDefaultsRememberedAccountStore.usernameKey) == "superadmin")

        store.save(RememberedAccount(username: "", remembersAccount: false))
        #expect(reloaded.load() == RememberedAccount(username: "", remembersAccount: false))
        #expect(defaults.string(forKey: UserDefaultsRememberedAccountStore.usernameKey) == nil)
    }
}
