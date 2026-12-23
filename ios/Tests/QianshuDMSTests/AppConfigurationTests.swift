import CoreKit
import Testing

@testable import QianshuDMS

@Suite("App Info.plist")
struct AppInfoTests {
    /// 校验 xcconfig 注入 Info.plist 的值在 Debug 配置下生效。
    @Test
    func debugConfigurationComesFromXcconfig() {
        let configuration = AppConfiguration()

        #expect(configuration.environment == .debug)
        #expect(configuration.apiBaseURL?.absoluteString == "http://127.0.0.1:3000")
        #expect(configuration.appVersion == "0.0.1")
        #expect(configuration.buildNumber == "1")
        #expect(configuration.contractVersion == "2.2.13")
    }
}
