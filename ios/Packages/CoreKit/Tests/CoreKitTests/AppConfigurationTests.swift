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
        #expect(configuration.environment.displayName == "测试")
        #expect(configuration.apiBaseURL?.absoluteString == "https://test.invalid")
    }
}
