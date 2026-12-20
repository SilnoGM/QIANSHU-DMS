import SwiftUI

/// 千树DMS iOS 应用入口；当前只承载骨架期根视图，真实登录在鉴权门禁通过后接入。
@main
struct QianshuDMSApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}
