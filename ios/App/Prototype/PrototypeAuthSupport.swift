#if DEBUG
import Auth
import CoreKit
import Foundation
import Networking

/// 原型启动参数：仅在 Debug 构建且显式传入时启用 Mock 鉴权与页面预设，不连接真实 API。
///
/// 用法示例：
/// `-prototype-screen login|forced|personal|change-password|change-password-success|logout-all-confirm`
/// 或仅传 `-prototype-auth` 进入登录页。
enum PrototypeLaunchOptions {
    static let screen: String? = {
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "-prototype-screen"), index + 1 < arguments.count {
            return arguments[index + 1]
        }
        return arguments.contains("-prototype-auth") ? "login" : nil
    }()

    static var opensChangePasswordSheet: Bool {
        screen == "change-password"
            || screen == "change-password-error"
            || screen == "change-password-success"
    }

    static var startsInPasswordSuccess: Bool {
        screen == "change-password-success"
    }

    static var autofillsPasswordChangeError: Bool {
        screen == "change-password-error"
    }

    static var autofillsLoginError: Bool {
        screen == "login-error"
    }

    static var opensLogoutAllDialog: Bool {
        screen == "logout-all-confirm"
    }
}

/// Debug 原型用内存鉴权服务：不读写 Keychain、不发起网络请求，响应与错误模拟真实接口形状。
///
/// 约定行为：
/// - 用户名 `lisi` → 强制改密；`locked` → 429；`offline` → 网络异常；`error` 或密码 `wrong` → 401；
/// - 其余任意非空用户名与密码 → 登录成功进入个人中心；
/// - 改密：当前密码 `wrong` → 当前密码错误；新密码少于 8 位 → 密码策略错误；
///   新密码与当前密码相同 → PASSWORD_MUST_DIFFER。
final class MockAuthService: AuthServing, @unchecked Sendable {
    private let screen: String
    private var currentUser: (username: String, displayName: String)

    init(screen: String) {
        self.screen = screen
        if screen == "forced" {
            currentUser = ("lisi", "李四")
        }
        else {
            currentUser = ("superadmin", "superadmin")
        }
    }

    func login(username: String, password: String) async throws -> AuthContext {
        try await Task.sleep(for: .milliseconds(600))
        let normalized = username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        if normalized == "locked" {
            throw AuthError.network(.api(APIErrorResponse(
                statusCode: 429,
                code: "AUTH_RATE_LIMITED",
                message: "登录尝试过于频繁，请稍后再试"
            )))
        }
        if normalized == "offline" {
            throw AuthError.network(.transport)
        }
        if normalized == "error" || password == "wrong" {
            throw AuthError.network(.api(APIErrorResponse(
                statusCode: 401,
                code: "INVALID_CREDENTIALS",
                message: "用户名或密码错误"
            )))
        }
        if normalized == "lisi" {
            currentUser = (username, "李四")
            return Self.makeContext(
                user: currentUser,
                mustChangePassword: true,
                permissionCount: 3
            )
        }

        let displayName = normalized == "zhangsan" ? "张三" : username
        currentUser = (username, displayName)
        return Self.makeContext(
            user: currentUser,
            mustChangePassword: false,
            permissionCount: 12
        )
    }

    func restoreSession() async throws -> AuthContext? {
        guard screen != "login", screen != "login-error" else {
            return nil
        }
        try await Task.sleep(for: .milliseconds(150))
        if screen == "forced" {
            return Self.makeContext(
                user: currentUser,
                mustChangePassword: true,
                permissionCount: 3
            )
        }
        return Self.makeContext(
            user: currentUser,
            mustChangePassword: false,
            permissionCount: 12
        )
    }

    func logout() async throws {
        try await Task.sleep(for: .milliseconds(250))
    }

    func logoutAll() async throws {
        try await Task.sleep(for: .milliseconds(600))
    }

    func changePassword(currentPassword: String?, newPassword: String) async throws -> AuthContext {
        try await Task.sleep(for: .milliseconds(600))

        if let currentPassword, currentPassword == "wrong" {
            throw AuthError.network(.api(APIErrorResponse(
                statusCode: 422,
                code: "CURRENT_PASSWORD_INVALID",
                message: "当前密码不正确"
            )))
        }
        if newPassword.count < 8 {
            throw AuthError.network(.api(APIErrorResponse(
                statusCode: 422,
                code: "PASSWORD_POLICY_VIOLATION",
                message: "密码不符合安全要求",
                fieldErrors: ["newPassword": ["密码至少需要 8 位"]]
            )))
        }
        if let currentPassword, currentPassword == newPassword {
            throw AuthError.network(.api(APIErrorResponse(
                statusCode: 422,
                code: "PASSWORD_MUST_DIFFER",
                message: "新密码不能与当前密码相同"
            )))
        }
        return Self.makeContext(
            user: currentUser,
            mustChangePassword: false,
            permissionCount: 12
        )
    }

    private static func makeContext(
        user: (username: String, displayName: String),
        mustChangePassword: Bool,
        permissionCount: Int
    ) -> AuthContext {
        let now = Date()
        let permissions = Array((1...max(permissionCount, 1)).prefix(permissionCount)).map {
            "prototype:permission-\($0)"
        }
        return AuthContext(
            user: AuthUser(
                id: "prototype-user",
                username: user.username,
                displayName: user.displayName,
                mustChangePassword: mustChangePassword
            ),
            permissions: permissions,
            session: AuthSessionInfo(
                createdAt: now,
                lastActivityAt: now,
                idleExpiresAt: now.addingTimeInterval(48 * 3600),
                absoluteExpiresAt: now.addingTimeInterval(30 * 24 * 3600)
            )
        )
    }
}

/// 按启动参数创建原型会话；未传原型参数时返回 nil，保持真实登录流程不变。
enum PrototypeAuthSupport {
    @MainActor
    static func makeSessionIfRequested() -> AppSession? {
        guard let screen = PrototypeLaunchOptions.screen else {
            return nil
        }
        return AppSession(
            authService: MockAuthService(screen: screen),
            configuration: AppConfiguration()
        )
    }
}
#endif
