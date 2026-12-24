import Auth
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
        if let baseURL = configuration.apiBaseURL {
            let metadata = ClientMetadata(
                clientVersion: configuration.appVersion,
                contractVersion: configuration.contractVersion
            )
            let api = MobileAuthAPIClient(baseURL: baseURL, metadata: metadata)
            authService = AuthService(api: api, tokenStore: KeychainTokenStore())
        }
        else {
            authService = nil
        }
        _session = State(initialValue: AppSession(
            authService: authService,
            configuration: configuration
        ))
    }

    var body: some Scene {
        WindowGroup {
            RootView(session: session)
        }
    }
}
