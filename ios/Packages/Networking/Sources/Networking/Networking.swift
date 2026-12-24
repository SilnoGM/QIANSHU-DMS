import Foundation

/// 移动端鉴权登录/改密响应类型别名，避免业务层直接依赖生成代码目录结构。
public typealias MobileAuthSessionResponse = Components.Schemas.MobileAuthSessionDto

/// 移动端当前用户上下文类型别名。
public typealias AuthContextResponse = Components.Schemas.AuthContextDto

/// 当前登录用户的个人资料响应类型别名。
public typealias UserProfileResponse = Components.Schemas.CurrentUserProfileDto

/// 随请求发送的客户端元数据。
///
/// 版本号与契约版本由 App 组合根从配置注入，网络层不自行读取 Bundle 或硬编码版本。
public struct ClientMetadata: Sendable, Equatable {
    public let clientVersion: String
    public let contractVersion: String
    public let platform: String

    public init(
        clientVersion: String,
        contractVersion: String,
        platform: String = "iOS"
    ) {
        self.clientVersion = clientVersion
        self.contractVersion = contractVersion
        self.platform = platform
    }
}

/// 服务端 `ApiError` 的客户端归一化表示。
public struct APIErrorResponse: Error, Sendable, Equatable {
    public let statusCode: Int
    public let code: String
    public let message: String
    public let fieldErrors: [String: [String]]
    public let requestId: String?

    public init(
        statusCode: Int,
        code: String,
        message: String,
        fieldErrors: [String: [String]] = [:],
        requestId: String? = nil
    ) {
        self.statusCode = statusCode
        self.code = code
        self.message = message
        self.fieldErrors = fieldErrors
        self.requestId = requestId
    }
}

/// 网络层统一错误；不携带底层异常文本、URL 或请求体，避免敏感信息扩散。
public enum NetworkError: Error, Sendable, Equatable {
    case api(APIErrorResponse)
    case transport
    case invalidResponse(statusCode: Int)
    case invalidAvatarURL
    case invalidCommunityImageID
    case decoding

    /// 面向用户的基础错误文案；具体字段错误由界面与调用方继续处理。
    public var userMessage: String {
        switch self {
        case .api(let response):
            return response.message
        case .transport:
            return "网络异常，请检查后重试"
        case .invalidResponse:
            return "服务返回异常，请稍后重试"
        case .invalidAvatarURL:
            return "头像地址无效"
        case .invalidCommunityImageID:
            return "图片地址无效"
        case .decoding:
            return "服务返回数据异常，请稍后重试"
        }
    }
}
