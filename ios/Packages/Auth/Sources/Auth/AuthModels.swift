import Foundation
import Networking

/// 当前登录用户。
public struct AuthUser: Sendable, Equatable, Identifiable {
    public let id: String
    public let username: String
    public let displayName: String
    public let mustChangePassword: Bool

    public init(
        id: String,
        username: String,
        displayName: String,
        mustChangePassword: Bool
    ) {
        self.id = id
        self.username = username
        self.displayName = displayName
        self.mustChangePassword = mustChangePassword
    }
}

/// 当前会话时间信息。
public struct AuthSessionInfo: Sendable, Equatable {
    public let createdAt: Date
    public let lastActivityAt: Date
    public let idleExpiresAt: Date
    public let absoluteExpiresAt: Date

    public init(
        createdAt: Date,
        lastActivityAt: Date,
        idleExpiresAt: Date,
        absoluteExpiresAt: Date
    ) {
        self.createdAt = createdAt
        self.lastActivityAt = lastActivityAt
        self.idleExpiresAt = idleExpiresAt
        self.absoluteExpiresAt = absoluteExpiresAt
    }
}

/// 登录与 `me` 共用的当前用户上下文，不包含 token。
public struct AuthContext: Sendable, Equatable {
    public let user: AuthUser
    public let permissions: [String]
    public let session: AuthSessionInfo

    public init(
        user: AuthUser,
        permissions: [String],
        session: AuthSessionInfo
    ) {
        self.user = user
        self.permissions = permissions
        self.session = session
    }
}

/// 鉴权服务统一错误；不向界面暴露底层异常文本。
public enum AuthError: Error, Sendable, Equatable {
    case network(NetworkError)
    case keychain(TokenStoreError)
    case missingToken

    /// 可直接展示的用户文案；字段级错误继续由 `apiError` 承载。
    public var userMessage: String {
        switch self {
        case .network(let error):
            return error.userMessage
        case .keychain:
            return "无法读取登录状态，请重试"
        case .missingToken:
            return "登录已失效，请重新登录"
        }
    }

    /// 服务端业务错误的归一化响应，供界面定位字段与错误码。
    public var apiError: APIErrorResponse? {
        if case .network(.api(let response)) = self {
            return response
        }
        return nil
    }
}
