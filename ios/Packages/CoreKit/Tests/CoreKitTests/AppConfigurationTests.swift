import Foundation
import Testing

@testable import CoreKit

@Suite("AppConfiguration")
struct AppConfigurationTests {
    @Test
    func parsesKnownEnvironment() {
        #expect(AppEnvironment(rawValue: "debug") == .debug)
        #expect(AppEnvironment(rawValue: "staging") == .staging)
        #expect(AppEnvironment(rawValue: "release") == .release)
        #expect(AppEnvironment(rawValue: "unknown") == nil)
    }

    @Test
    func storesEnvironmentAndBaseURL() {
        let configuration = AppConfiguration(
            environment: .staging,
            apiBaseURL: URL(string: "https://test.invalid")
        )

        #expect(configuration.environment == .staging)
        #expect(configuration.environment.displayName == "内测")
        #expect(AppEnvironment.debug.displayName == "开发")
        #expect(AppEnvironment.staging.displayName == "内测")
        #expect(AppEnvironment.release.displayName == "生产")
        #expect(configuration.apiBaseURL?.absoluteString == "https://test.invalid")
    }

    @Test
    func webBaseURLUsesSameOriginExceptLocalDebugWebPort() {
        let staging = AppConfiguration(
            environment: .staging,
            apiBaseURL: URL(string: "https://dms-test.qianshu.ltd")
        )
        #expect(staging.webBaseURL?.absoluteString == "https://dms-test.qianshu.ltd")

        let production = AppConfiguration(
            environment: .release,
            apiBaseURL: URL(string: "https://dms.qianshu.ltd")
        )
        #expect(production.webBaseURL?.absoluteString == "https://dms.qianshu.ltd")

        let debugLocal = AppConfiguration(
            environment: .debug,
            apiBaseURL: URL(string: "http://127.0.0.1:3000")
        )
        #expect(debugLocal.webBaseURL?.absoluteString == "http://127.0.0.1:9000")

        let debugLocalhost = AppConfiguration(
            environment: .debug,
            apiBaseURL: URL(string: "http://localhost:3000")
        )
        #expect(debugLocalhost.webBaseURL?.absoluteString == "http://localhost:9000")

        let debugRemote = AppConfiguration(
            environment: .debug,
            apiBaseURL: URL(string: "https://debug.example.com")
        )
        #expect(debugRemote.webBaseURL?.absoluteString == "https://debug.example.com")

        let missing = AppConfiguration(environment: .release, apiBaseURL: nil)
        #expect(missing.webBaseURL == nil)
    }
}
