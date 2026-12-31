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
            "内测"
        case .release:
            "生产"
        }
    }
}

/// 启动时从 `Info.plist` 读取的不可变配置。
///
/// 环境值缺失或非法时回落到 `.release`，避免调试构建因配置缺失误连测试环境；
/// `APIBaseURL` 为空时不提供地址，由界面明确提示未配置，禁止隐式回退到生产地址。
/// 客户端版本、构建号与契约版本只用于请求元数据和界面展示，不参与业务判断。
public struct AppConfiguration: Sendable, Equatable {
    public let environment: AppEnvironment
    public let apiBaseURL: URL?
    public let appVersion: String
    public let buildNumber: String
    public let contractVersion: String

    public init(
        environment: AppEnvironment,
        apiBaseURL: URL?,
        appVersion: String = "",
        buildNumber: String = "",
        contractVersion: String = ""
    ) {
        self.environment = environment
        self.apiBaseURL = apiBaseURL
        self.appVersion = appVersion
        self.buildNumber = buildNumber
        self.contractVersion = contractVersion
    }

    /// Web 站点基础地址：用于生成与 Web 一致的深链（如采购付款页）。
    ///
    /// 测试/生产环境 Web 与 API 同源（nginx 同时托管静态站点与 `/api`）；本地开发 Web 运行在
    /// `127.0.0.1:9000`，而 API 在 `127.0.0.1:3000`，因此仅本地回环调试地址改为 9000 端口。
    public var webBaseURL: URL? {
        guard let apiBaseURL else { return nil }
        if environment == .debug,
           let host = apiBaseURL.host,
           host == "127.0.0.1" || host == "localhost",
           var components = URLComponents(url: apiBaseURL, resolvingAgainstBaseURL: false)
        {
            components.port = 9000
            return components.url
        }
        return apiBaseURL
    }

    /// 从应用 Bundle 的 `Info.plist` 读取环境、API 地址、版本与契约版本。
    public init(bundle: Bundle = .main) {
        let rawEnvironment = Self.readString(bundle, key: "AppEnvironmentName")
        self.environment = rawEnvironment.flatMap(AppEnvironment.init(rawValue:)) ?? .release

        let rawBaseURL = Self.readString(bundle, key: "APIBaseURL")
        if let rawBaseURL, !rawBaseURL.isEmpty, let url = URL(string: rawBaseURL) {
            self.apiBaseURL = url
        }
        else {
            self.apiBaseURL = nil
        }

        self.appVersion = Self.readString(bundle, key: "CFBundleShortVersionString") ?? ""
        self.buildNumber = Self.readString(bundle, key: "CFBundleVersion") ?? ""
        self.contractVersion = Self.readString(bundle, key: "ContractVersion") ?? ""
    }

    private static func readString(_ bundle: Bundle, key: String) -> String? {
        (bundle.object(forInfoDictionaryKey: key) as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
