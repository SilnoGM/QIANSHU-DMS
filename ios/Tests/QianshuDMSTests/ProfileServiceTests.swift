import Auth
import Foundation
import Networking
import Testing

@Suite("ProfileService")
struct ProfileServiceTests {
    /// 读取资料时携带本地 token，并把空白字段收敛为 nil。
    @Test
    func fetchProfileMapsAndTrimsFields() async throws {
        let api = FakeProfileAPI()
        api.profileResponse = makeProfileResponse(
            email: "  ops@example.com  ",
            mobileE164: " +8613800138000 ",
            issuerPrefix: " 李华 ",
            avatarUrl: " https://test.invalid/api/profile/avatars/00000000-0000-4000-8000-000000000001/content "
        )
        let store = ProfileTokenStore(token: "mobile-token")
        let service = ProfileService(api: api, tokenStore: store)

        let profile = try await service.fetchProfile()

        #expect(api.profileToken == "mobile-token")
        #expect(profile.userId == "user-1")
        #expect(profile.email == "ops@example.com")
        #expect(profile.mobileE164 == "+8613800138000")
        #expect(profile.issuerPrefix == "李华")
        #expect(profile.avatarUrl == "https://test.invalid/api/profile/avatars/00000000-0000-4000-8000-000000000001/content")

        api.profileResponse = makeProfileResponse(email: "   ", mobileE164: nil, issuerPrefix: "", avatarUrl: nil)
        let empty = try await service.fetchProfile()
        #expect(empty.email == nil)
        #expect(empty.mobileE164 == nil)
        #expect(empty.issuerPrefix == nil)
        #expect(empty.avatarUrl == nil)
    }

    /// 缺少 token 时按会话失效处理，不发起资料请求。
    @Test
    func fetchProfileRequiresToken() async {
        let api = FakeProfileAPI()
        let service = ProfileService(api: api, tokenStore: ProfileTokenStore())

        do {
            _ = try await service.fetchProfile()
            Issue.record("Expected missing token error")
        }
        catch let error as AuthError {
            #expect(error == .missingToken)
        }
        catch {
            Issue.record("Unexpected error: \(error)")
        }
        #expect(api.profileCallCount == 0)
    }

    /// 头像读取携带 token 与头像 URL，网络错误归一化为 AuthError。
    @Test
    func fetchAvatarDataForwardsURLAndMapsErrors() async throws {
        let api = FakeProfileAPI()
        api.avatarData = Data([0x89, 0x50, 0x4E, 0x47])
        let service = ProfileService(api: api, tokenStore: ProfileTokenStore(token: "mobile-token"))
        let url = "https://test.invalid/api/profile/avatars/00000000-0000-4000-8000-000000000001/content"

        let data = try await service.fetchAvatarData(avatarURL: url)
        #expect(data == Data([0x89, 0x50, 0x4E, 0x47]))
        #expect(api.avatarInput?.token == "mobile-token")
        #expect(api.avatarInput?.avatarURL == url)

        api.avatarError = NetworkError.transport
        do {
            _ = try await service.fetchAvatarData(avatarURL: url)
            Issue.record("Expected avatar error")
        }
        catch let error as AuthError {
            #expect(error == .network(.transport))
        }
        catch {
            Issue.record("Unexpected error: \(error)")
        }
    }
}

private final class ProfileTokenStore: TokenStoring, @unchecked Sendable {
    private var token: String?

    init(token: String? = nil) {
        self.token = token
    }

    func read() throws -> String? {
        token
    }

    func save(_ token: String) throws {
        self.token = token
    }

    func delete() throws {
        token = nil
    }
}

private final class FakeProfileAPI: ProfileAPI, @unchecked Sendable {
    var profileResponse: UserProfileResponse?
    var profileError: NetworkError?
    var avatarData: Data?
    var avatarError: NetworkError?

    private(set) var profileToken: String?
    private(set) var profileCallCount = 0
    private(set) var avatarInput: (token: String, avatarURL: String)?

    func currentProfile(token: String) async throws -> UserProfileResponse {
        profileCallCount += 1
        profileToken = token
        if let profileError {
            throw profileError
        }
        guard let profileResponse else {
            throw NetworkError.transport
        }
        return profileResponse
    }

    func avatarData(token: String, avatarURL: String) async throws -> Data {
        avatarInput = (token, avatarURL)
        if let avatarError {
            throw avatarError
        }
        guard let avatarData else {
            throw NetworkError.transport
        }
        return avatarData
    }
}

private func makeProfileResponse(
    email: String?,
    mobileE164: String?,
    issuerPrefix: String?,
    avatarUrl: String?
) -> UserProfileResponse {
    UserProfileResponse(
        userId: "user-1",
        email: email,
        mobileE164: mobileE164,
        avatarUrl: avatarUrl,
        issuerPrefix: issuerPrefix,
        createdAt: Date(timeIntervalSince1970: 1_767_225_600),
        updatedAt: Date(timeIntervalSince1970: 1_767_225_600)
    )
}
