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
#if DEBUG
            // Tab 原型仅在 Debug 构建显式传入 `-prototype-tabs` 时启用，不改变真实登录流程。
            if TabPrototypeLaunchOptions.isEnabled {
                TabPrototypeEntryView(
                    initialTab: TabPrototypeLaunchOptions.initialTab,
                    opensNotificationsInitially: TabPrototypeLaunchOptions.opensNotificationsInitially
                )
            }
            else {
                RootView(session: session)
            }
#else
            RootView(session: session)
#endif
        }
    }
}
