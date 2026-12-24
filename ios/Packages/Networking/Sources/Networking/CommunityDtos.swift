import Foundation

/// 社群分类的网络层枚举；映射服务端固定枚举值，避免业务层直接依赖生成代码层级。
public enum CommunityCategoryValue: String, Sendable, CaseIterable, Equatable {
    case industryNews = "INDUSTRY_NEWS"
    case experience = "EXPERIENCE"
    case tips = "TIPS"
    case chatter = "CHATTER"
}

/// 社群评论排序的网络层枚举。
public enum CommunityCommentSortValue: String, Sendable, Equatable {
    case time
    case hot
}

/// 社群帖子响应类型别名。
public typealias CommunityPostResponse = Components.Schemas.CommunityPostDto
/// 社群帖子分页响应类型别名。
public typealias CommunityPostPageResponse = Components.Schemas.CommunityPostPageDto
/// 社群评论响应类型别名。
public typealias CommunityCommentResponse = Components.Schemas.CommunityCommentDto
/// 社群评论分页响应类型别名。
public typealias CommunityCommentPageResponse = Components.Schemas.CommunityCommentPageDto
/// 社群点赞结果类型别名。
public typealias CommunityLikeResultResponse = Components.Schemas.CommunityLikeResultDto
/// 社群浏览结果类型别名。
public typealias CommunityViewResultResponse = Components.Schemas.CommunityViewResultDto
/// 社群相邻帖子响应类型别名。
public typealias CommunityPostNeighborsResponse = Components.Schemas.CommunityPostNeighborsDto
/// 社群图片上传结果类型别名。
public typealias CommunityPostImageUploadResponse = Components.Schemas.CommunityPostImageUploadDto
/// 社群作者类型别名。
public typealias CommunityPostAuthorResponse = Components.Schemas.CommunityPostAuthorDto

/// 社群接口协议：供业务服务层注入并做测试替身。
///
/// 所有方法都要求传入当前移动端 Bearer token；网络层不保存会话，也不记录令牌。
public protocol CommunityAPI: Sendable {
    func listCommunityPosts(
        token: String,
        category: CommunityCategoryValue?,
        featured: Bool?,
        page: Int,
        pageSize: Int
    ) async throws -> CommunityPostPageResponse

    func createCommunityPost(
        token: String,
        category: CommunityCategoryValue,
        title: String,
        content: String,
        contentHTML: String?
    ) async throws -> CommunityPostResponse

    func getCommunityPost(token: String, id: String) async throws -> CommunityPostResponse

    func updateCommunityPost(
        token: String,
        id: String,
        category: CommunityCategoryValue,
        title: String,
        content: String,
        contentHTML: String?
    ) async throws -> CommunityPostResponse

    func deleteCommunityPost(token: String, id: String) async throws

    func setCommunityPostLike(
        token: String,
        id: String,
        liked: Bool
    ) async throws -> CommunityLikeResultResponse

    func recordCommunityPostView(token: String, id: String) async throws -> CommunityViewResultResponse

    func communityPostNeighbors(
        token: String,
        id: String,
        category: CommunityCategoryValue?
    ) async throws -> CommunityPostNeighborsResponse

    func listCommunityComments(
        token: String,
        postID: String,
        page: Int,
        pageSize: Int,
        sort: CommunityCommentSortValue
    ) async throws -> CommunityCommentPageResponse

    func createCommunityComment(
        token: String,
        postID: String,
        content: String,
        parentCommentID: String?
    ) async throws -> CommunityCommentResponse

    func setCommunityCommentPinned(
        token: String,
        postID: String,
        commentID: String,
        pinned: Bool
    ) async throws

    func deleteCommunityComment(token: String, commentID: String) async throws

    func uploadCommunityImage(
        token: String,
        data: Data,
        fileName: String,
        mimeType: String
    ) async throws -> CommunityPostImageUploadResponse

    func communityImageData(token: String, assetID: String) async throws -> Data
}

/// 社群图片上传请求构造器。
///
/// 生成客户端把 multipart 文件 part 的 Content-Type 固定为 application/octet-stream，
/// 但服务端媒体校验按 part 声明的 MIME 类型判定，因此上传请求在这里按同一契约手工构造：
/// mediaType 必须排在 file 之前，file part 携带真实 MIME 与文件名。
enum CommunityImageUploadRequest {
    static let maxUploadBytes = 5 * 1024 * 1024
    static let maxImageBytes = maxUploadBytes + 1
    private static let allowedMimeTypes: Set<String> = ["image/jpeg", "image/png", "image/webp"]

    static func make(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        data: Data,
        fileName: String,
        mimeType: String,
        boundary: String = "QsCommunityBoundary-\(UUID().uuidString)"
    ) throws -> URLRequest {
        guard allowedMimeTypes.contains(mimeType), data.count <= maxUploadBytes else {
            throw NetworkError.invalidResponse(statusCode: 422)
        }
        let url = baseURL.appending(path: "api/community/post-images")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = multipartBody(
            data: data,
            fileName: fileName,
            mimeType: mimeType,
            boundary: boundary
        )
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("1", forHTTPHeaderField: "X-Qianshu-CSRF")
        request.setValue(metadata.clientVersion, forHTTPHeaderField: "X-Client-Version")
        request.setValue(metadata.platform, forHTTPHeaderField: "X-Client-Platform")
        request.setValue(metadata.contractVersion, forHTTPHeaderField: "X-Contract-Version")
        return request
    }

    static func multipartBody(
        data: Data,
        fileName: String,
        mimeType: String,
        boundary: String
    ) -> Data {
        let safeFileName = sanitizeFileName(fileName)
        var body = Data()
        body.reserveCapacity(data.count + 320)
        body.appendString("--\(boundary)\r\n")
        body.appendString("Content-Disposition: form-data; name=\"mediaType\"\r\n")
        body.appendString("Content-Type: text/plain; charset=utf-8\r\n\r\n")
        body.appendString("IMAGE\r\n")
        body.appendString("--\(boundary)\r\n")
        body.appendString("Content-Disposition: form-data; name=\"file\"; filename=\"\(safeFileName)\"\r\n")
        body.appendString("Content-Type: \(mimeType)\r\n\r\n")
        body.append(data)
        body.appendString("\r\n--\(boundary)--\r\n")
        return body
    }

    /// 去除文件名中的换行、引号与控制字符，避免 multipart 头注入。
    private static func sanitizeFileName(_ value: String) -> String {
        let cleaned = value.unicodeScalars
            .filter { scalar in
                scalar.value >= 0x20
                    && scalar != "\""
                    && scalar != "\\"
                    && scalar != "/"
                    && scalar != "\r"
                    && scalar != "\n"
            }
            .map(String.init)
            .joined()
        let trimmed = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return "community-image.jpg"
        }
        return String(trimmed.prefix(160))
    }
}

private extension Data {
    mutating func appendString(_ value: String) {
        append(contentsOf: value.utf8)
    }
}
