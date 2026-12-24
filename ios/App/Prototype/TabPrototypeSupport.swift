#if DEBUG
import Auth
import CoreKit
import Foundation

/// Tab 原型启动参数（仅 Debug 构建生效）。
///
/// 用法示例：
/// `-prototype-tabs` 进入首页；
/// `-prototype-tabs -prototype-tab community|business|me` 直接进入指定 Tab；
/// `-prototype-tabs -prototype-notifications` 直接打开首页右上角的通知页（兼容旧参数 `-prototype-tab notifications`）；
/// 也兼容旧入口 `-prototype-screen tabs`。
enum TabPrototypeLaunchOptions {
    static let isEnabled: Bool = {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-prototype-tabs") {
            return true
        }
        return value(after: "-prototype-screen", in: arguments) == "tabs"
    }()

    static var initialTab: PrototypeTab {
        guard let raw = value(after: "-prototype-tab", in: ProcessInfo.processInfo.arguments) else {
            return .home
        }
        // 通知不再占用 Tab；旧参数指向通知时仍落在首页，并由下面的开关自动打开通知页。
        if raw == "notifications" {
            return .home
        }
        return PrototypeTab(rawValue: raw) ?? .home
    }

    /// 是否在启动后自动打开首页右上角的通知页，方便直接查看原型。
    static var opensNotificationsInitially: Bool {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-prototype-notifications") {
            return true
        }
        return value(after: "-prototype-tab", in: arguments) == "notifications"
    }

    private static func value(after flag: String, in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else {
            return nil
        }
        return arguments[index + 1]
    }
}

/// Debug 原型用内存鉴权服务：不读写 Keychain、不发起网络请求。
///
/// 原型入口从 `PrototypeFixtures.context` 恢复会话；登录、改密与登出均返回固定上下文，
/// 方便查看 Tab 主壳、修改密码 Sheet 与退出后回到登录页的原型流程。
struct PrototypeAuthService: AuthServing, Sendable {
    let context: AuthContext

    func login(username: String, password: String) async throws -> AuthContext {
        context
    }

    func restoreSession() async throws -> AuthContext? {
        context
    }

    func logout() async throws {}

    func logoutAll() async throws {}

    func changePassword(currentPassword: String?, newPassword: String) async throws -> AuthContext {
        context
    }
}
#endif
