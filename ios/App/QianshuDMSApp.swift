import Auth
import Community
import CoreKit
import Networking
import SwiftUI

/// 千树DMS iOS 应用入口与依赖组合根。
@main
struct QianshuDMSApp: App {
    @State private var session: AppSession

    init() {
        let configuration = AppConfiguration()
        let authService: (any AuthServing)?
        let profileService: (any ProfileServing)?
        let communityService: (any CommunityServing)?
        if let baseURL = configuration.apiBaseURL {
            let metadata = ClientMetadata(
                clientVersion: configuration.appVersion,
                contractVersion: configuration.contractVersion
            )
            let api = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata)
            let tokenStore = KeychainTokenStore()
            authService = AuthService(api: api, tokenStore: tokenStore)
            profileService = ProfileService(api: api, tokenStore: tokenStore)
            communityService = CommunityService(api: api, tokenStore: tokenStore)
        }
        else {
            authService = nil
            profileService = nil
            communityService = nil
        }
        _session = State(initialValue: AppSession(
            authService: authService,
            profileService: profileService,
            communityService: communityService,
            configuration: configuration
        ))
    }

    var body: some Scene {
        WindowGroup {
            RootView(session: session)
        }
    }
}
