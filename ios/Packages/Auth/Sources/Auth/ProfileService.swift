import Foundation
import Networking

/// 当前登录用户的个人资料摘要。
///
/// 字段均可为空：界面在值为空时展示占位文案；`avatarUrl` 仅作为同源头像内容地址
/// 交给资料接口解析，不直接由界面加载。
public struct UserProfileSummary: Sendable, Equatable {
    public let userId: String
    public let email: String?
    public let mobileE164: String?
    public let issuerPrefix: String?
    public let avatarUrl: String?

    public init(
        userId: String,
        email: String? = nil,
        mobileE164: String? = nil,
        issuerPrefix: String? = nil,
        avatarUrl: String? = nil
    ) {
        self.userId = userId
        self.email = email
        self.mobileE164 = mobileE164
        self.issuerPrefix = issuerPrefix
        self.avatarUrl = avatarUrl
    }
}

/// 个人资料读取协议，供 App 层注入并做测试替身。
public protocol ProfileServing: Sendable {
    func fetchProfile() async throws -> UserProfileSummary

    /// 读取头像二进制内容；非当前 API 同源地址会被 Network 层拒绝。
    func fetchAvatarData(avatarURL: String) async throws -> Data
}

/// 个人资料服务：复用登录态 token 读取 `/api/profile` 与头像内容。
///
/// 只负责接口调用、错误归一化与空字符串收敛；不缓存资料，不修改 token。
public struct ProfileService: ProfileServing, Sendable {
    private let api: any ProfileAPI
    private let tokenStore: any TokenStoring

    public init(api: any ProfileAPI, tokenStore: any TokenStoring) {
        self.api = api
        self.tokenStore = tokenStore
    }

    public func fetchProfile() async throws -> UserProfileSummary {
        try await perform {
            guard let token = try tokenStore.read() else {
                throw AuthError.missingToken
            }
            let response = try await api.currentProfile(token: token)
            return UserProfileSummary(
                userId: response.userId,
                email: normalized(response.email),
                mobileE164: normalized(response.mobileE164),
                issuerPrefix: normalized(response.issuerPrefix),
                avatarUrl: normalized(response.avatarUrl)
            )
        }
    }

    public func fetchAvatarData(avatarURL: String) async throws -> Data {
        try await perform {
            guard let token = try tokenStore.read() else {
                throw AuthError.missingToken
            }
            return try await api.avatarData(token: token, avatarURL: avatarURL)
        }
    }

    /// 将接口返回的空白字符串收敛为 nil，避免界面把空串当作已设置值。
    private func normalized(_ value: String?) -> String? {
        guard let value else {
            return nil
        }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// 与 AuthService 相同的错误归一化：鉴权错误保留，网络错误转为 AuthError。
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
}
