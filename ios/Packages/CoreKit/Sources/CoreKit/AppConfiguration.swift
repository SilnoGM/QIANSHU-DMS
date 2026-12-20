import Foundation

/// 应用运行环境，与 xcconfig 中的 `APP_ENVIRONMENT` 一一对应。
public enum AppEnvironment: String, Sendable, CaseIterable {
    case debug
    case staging
    case release

    /// 用于界面显示的中文环境名。
    public var displayName: String {
        switch self {
        case .debug:
            "开发"
        case .staging:
            "测试"
        case .release:
            "生产"
        }
    }
}

/// 启动时从 `Info.plist` 读取的不可变配置。
///
/// 环境值缺失或非法时回落到 `.release`，避免调试构建因配置缺失误连测试环境；
/// `APIBaseURL` 为空时不提供地址，由界面明确提示未配置，禁止隐式回退到生产地址。
public struct AppConfiguration: Sendable, Equatable {
    public let environment: AppEnvironment
    public let apiBaseURL: URL?

    public init(environment: AppEnvironment, apiBaseURL: URL?) {
        self.environment = environment
        self.apiBaseURL = apiBaseURL
    }

    /// 从应用 Bundle 的 `Info.plist` 读取 `AppEnvironmentName` 与 `APIBaseURL`。
    public init(bundle: Bundle = .main) {
        let rawEnvironment = (bundle.object(forInfoDictionaryKey: "AppEnvironmentName") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        self.environment = rawEnvironment.flatMap(AppEnvironment.init(rawValue:)) ?? .release

        let rawBaseURL = (bundle.object(forInfoDictionaryKey: "APIBaseURL") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let rawBaseURL, !rawBaseURL.isEmpty, let url = URL(string: rawBaseURL) {
            self.apiBaseURL = url
        }
        else {
            self.apiBaseURL = nil
        }
    }
}
