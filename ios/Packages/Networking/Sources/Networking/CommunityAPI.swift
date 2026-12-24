import Foundation
import OpenAPIRuntime

extension MobileAuthAPIClient: CommunityAPI {
    public func listCommunityPosts(
        token: String,
        category: CommunityCategoryValue?,
        featured: Bool?,
        page: Int,
        pageSize: Int
    ) async throws -> CommunityPostPageResponse {
        let output = try await send(token: token) { client in
            try await client.communityPostsList(.init(query: .init(
                category: category.map(Self.listCategoryPayload),
                featured: featured,
                page: Double(page),
                pageSize: Double(pageSize)
            )))
        }
        switch output {
        case .ok(let response):
            return try response.body.json
        case .badRequest(let response):
            throw apiError(statusCode: 400, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .forbidden(let response):
            throw apiError(statusCode: 403, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    public func createCommunityPost(
        token: String,
        category: CommunityCategoryValue,
        title: String,
        content: String,
        contentHTML: String?
    ) async throws -> CommunityPostResponse {
        let output = try await send(token: token) { client in
            try await client.communityPostsCreate(.init(
                headers: .init(xQianshuCSRF: ._1),
                body: .json(.init(
                    category: Self.createCategoryPayload(category),
                    title: title,
                    content: content,
                    contentHtml: contentHTML
                ))
            ))
        }
        switch output {
        case .created(let response):
            return try response.body.json
        case .badRequest(let response):
            throw apiError(statusCode: 400, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .forbidden(let response):
            throw apiError(statusCode: 403, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    public func getCommunityPost(token: String, id: String) async throws -> CommunityPostResponse {
        let output = try await send(token: token) { client in
            try await client.communityPostsGet(.init(path: .init(id: id)))
        }
        switch output {
        case .ok(let response):
            return try response.body.json
        case .badRequest(let response):
            throw apiError(statusCode: 400, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .forbidden(let response):
            throw apiError(statusCode: 403, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .notFound(let response):
            throw apiError(statusCode: 404, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    public func updateCommunityPost(
        token: String,
        id: String,
        category: CommunityCategoryValue,
        title: String,
        content: String,
        contentHTML: String?
    ) async throws -> CommunityPostResponse {
        let output = try await send(token: token) { client in
            try await client.communityPostsUpdate(.init(
                path: .init(id: id),
                headers: .init(xQianshuCSRF: ._1),
                body: .json(.init(
                    category: Self.updateCategoryPayload(category),
                    title: title,
                    content: content,
                    contentHtml: contentHTML
                ))
            ))
        }
        switch output {
        case .ok(let response):
            return try response.body.json
        case .badRequest(let response):
            throw apiError(statusCode: 400, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .forbidden(let response):
            throw apiError(statusCode: 403, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .notFound(let response):
            throw apiError(statusCode: 404, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .conflict(let response):
            throw apiError(statusCode: 409, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    public func deleteCommunityPost(token: String, id: String) async throws {
        let output = try await send(token: token) { client in
            try await client.communityPostsDeleteOwn(.init(
                path: .init(id: id),
                headers: .init(xQianshuCSRF: ._1)
            ))
        }
        switch output {
        case .noContent:
            return
        case .badRequest(let response):
            throw apiError(statusCode: 400, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .forbidden(let response):
            throw apiError(statusCode: 403, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .notFound(let response):
            throw apiError(statusCode: 404, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    public func setCommunityPostLike(
        token: String,
        id: String,
        liked: Bool
    ) async throws -> CommunityLikeResultResponse {
        if liked {
            let output = try await send(token: token) { client in
                try await client.communityPostsLike(.init(
                    path: .init(id: id),
                    headers: .init(xQianshuCSRF: ._1)
                ))
            }
            return try likeResult(from: output)
        }
        let output = try await send(token: token) { client in
            try await client.communityPostsUnlike(.init(
                path: .init(id: id),
                headers: .init(xQianshuCSRF: ._1)
            ))
        }
        return try likeResult(from: output)
    }

    private func likeResult(from output: Operations.CommunityPostsLike.Output) throws -> CommunityLikeResultResponse {
        switch output {
        case .ok(let response):
            return try response.body.json
        case .badRequest(let response):
            throw apiError(statusCode: 400, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .forbidden(let response):
            throw apiError(statusCode: 403, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .notFound(let response):
            throw apiError(statusCode: 404, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    private func likeResult(from output: Operations.CommunityPostsUnlike.Output) throws -> CommunityLikeResultResponse {
        switch output {
        case .ok(let response):
            return try response.body.json
        case .badRequest(let response):
            throw apiError(statusCode: 400, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .forbidden(let response):
            throw apiError(statusCode: 403, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .notFound(let response):
            throw apiError(statusCode: 404, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    public func recordCommunityPostView(token: String, id: String) async throws -> CommunityViewResultResponse {
        let output = try await send(token: token) { client in
            try await client.communityPostsView(.init(
                path: .init(id: id),
                headers: .init(xQianshuCSRF: ._1)
            ))
        }
        switch output {
        case .ok(let response):
            return try response.body.json
        case .badRequest(let response):
            throw apiError(statusCode: 400, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .forbidden(let response):
            throw apiError(statusCode: 403, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .notFound(let response):
            throw apiError(statusCode: 404, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    public func communityPostNeighbors(
        token: String,
        id: String,
        category: CommunityCategoryValue?
    ) async throws -> CommunityPostNeighborsResponse {
        let output = try await send(token: token) { client in
            try await client.communityPostsNeighbors(.init(
                path: .init(id: id),
                query: .init(category: category.map(Self.neighborCategoryPayload))
            ))
        }
        switch output {
        case .ok(let response):
            return try response.body.json
        case .badRequest(let response):
            throw apiError(statusCode: 400, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .forbidden(let response):
            throw apiError(statusCode: 403, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .notFound(let response):
            throw apiError(statusCode: 404, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    public func listCommunityComments(
        token: String,
        postID: String,
        page: Int,
        pageSize: Int,
        sort: CommunityCommentSortValue
    ) async throws -> CommunityCommentPageResponse {
        let output = try await send(token: token) { client in
            try await client.communityCommentsList(.init(
                path: .init(id: postID),
                query: .init(
                    page: Double(page),
                    pageSize: Double(pageSize),
                    sort: sort == .hot ? .hot : .time
                )
            ))
        }
        switch output {
        case .ok(let response):
            return try response.body.json
        case .badRequest(let response):
            throw apiError(statusCode: 400, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .forbidden(let response):
            throw apiError(statusCode: 403, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .notFound(let response):
            throw apiError(statusCode: 404, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    public func createCommunityComment(
        token: String,
        postID: String,
        content: String,
        parentCommentID: String?
    ) async throws -> CommunityCommentResponse {
        let output = try await send(token: token) { client in
            try await client.communityCommentsCreate(.init(
                path: .init(id: postID),
                headers: .init(xQianshuCSRF: ._1),
                body: .json(.init(content: content, parentCommentId: parentCommentID))
            ))
        }
        switch output {
        case .created(let response):
            return try response.body.json
        case .badRequest(let response):
            throw apiError(statusCode: 400, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .forbidden(let response):
            throw apiError(statusCode: 403, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .notFound(let response):
            throw apiError(statusCode: 404, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    public func setCommunityCommentPinned(
        token: String,
        postID: String,
        commentID: String,
        pinned: Bool
    ) async throws {
        if pinned {
            let output = try await send(token: token) { client in
                try await client.communityCommentsPin(.init(
                    path: .init(postId: postID, commentId: commentID),
                    headers: .init(xQianshuCSRF: ._1)
                ))
            }
            try throwPinFailure(from: output)
        }
        else {
            let output = try await send(token: token) { client in
                try await client.communityCommentsUnpin(.init(
                    path: .init(postId: postID, commentId: commentID),
                    headers: .init(xQianshuCSRF: ._1)
                ))
            }
            try throwPinFailure(from: output)
        }
    }

    private func throwPinFailure(from output: Operations.CommunityCommentsPin.Output) throws {
        switch output {
        case .noContent:
            return
        case .badRequest(let response):
            throw apiError(statusCode: 400, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .forbidden(let response):
            throw apiError(statusCode: 403, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .notFound(let response):
            throw apiError(statusCode: 404, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    private func throwPinFailure(from output: Operations.CommunityCommentsUnpin.Output) throws {
        switch output {
        case .noContent:
            return
        case .badRequest(let response):
            throw apiError(statusCode: 400, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .forbidden(let response):
            throw apiError(statusCode: 403, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .notFound(let response):
            throw apiError(statusCode: 404, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    public func deleteCommunityComment(token: String, commentID: String) async throws {
        let output = try await send(token: token) { client in
            try await client.communityCommentsDeleteOwn(.init(
                path: .init(id: commentID),
                headers: .init(xQianshuCSRF: ._1)
            ))
        }
        switch output {
        case .noContent:
            return
        case .badRequest(let response):
            throw apiError(statusCode: 400, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .forbidden(let response):
            throw apiError(statusCode: 403, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .notFound(let response):
            throw apiError(statusCode: 404, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    public func uploadCommunityImage(
        token: String,
        data: Data,
        fileName: String,
        mimeType: String
    ) async throws -> CommunityPostImageUploadResponse {
        let request: URLRequest
        do {
            request = try CommunityImageUploadRequest.make(
                baseURL: baseURL,
                metadata: metadata,
                token: token,
                data: data,
                fileName: fileName,
                mimeType: mimeType
            )
        }
        catch let error as NetworkError {
            throw error
        }
        catch {
            throw NetworkError.transport
        }

        let responseData: Data
        let response: URLResponse
        do {
            (responseData, response) = try await uploadSession.data(for: request)
        }
        catch is CancellationError {
            throw CancellationError()
        }
        catch {
            throw NetworkError.transport
        }
        guard let http = response as? HTTPURLResponse else {
            throw NetworkError.transport
        }
        let requestId = http.value(forHTTPHeaderField: "X-Request-Id")
        guard (200..<300).contains(http.statusCode) else {
            let payload = try? JSONDecoder().decode(Components.Schemas.ApiError.self, from: responseData)
            throw apiError(statusCode: http.statusCode, payload: payload, requestId: requestId)
        }
        do {
            return try JSONDecoder().decode(CommunityPostImageUploadResponse.self, from: responseData)
        }
        catch {
            throw NetworkError.decoding
        }
    }

    public func communityImageData(token: String, assetID: String) async throws -> Data {
        guard UUID(uuidString: assetID) != nil else {
            throw NetworkError.invalidCommunityImageID
        }
        let output = try await send(token: token) { client in
            try await client.communityPostImagesContent(.init(path: .init(assetId: assetID)))
        }
        switch output {
        case .ok(let response):
            let body: HTTPBody
            switch response.body {
            case .jpeg(let payload):
                body = payload
            case .png(let payload):
                body = payload
            case .imageWebp(let payload):
                body = payload
            }
            do {
                return try await Data(collecting: body, upTo: CommunityImageUploadRequest.maxImageBytes)
            }
            catch {
                throw NetworkError.decoding
            }
        case .badRequest(let response):
            throw apiError(statusCode: 400, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .forbidden(let response):
            throw apiError(statusCode: 403, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .notFound(let response):
            throw apiError(statusCode: 404, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .serviceUnavailable(let response):
            throw apiError(statusCode: 503, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    private static func listCategoryPayload(
        _ value: CommunityCategoryValue
    ) -> Operations.CommunityPostsList.Input.Query.CategoryPayload {
        switch value {
        case .industryNews: .industryNews
        case .experience: .experience
        case .tips: .tips
        case .chatter: .chatter
        }
    }

    private static func neighborCategoryPayload(
        _ value: CommunityCategoryValue
    ) -> Operations.CommunityPostsNeighbors.Input.Query.CategoryPayload {
        switch value {
        case .industryNews: .industryNews
        case .experience: .experience
        case .tips: .tips
        case .chatter: .chatter
        }
    }

    private static func createCategoryPayload(
        _ value: CommunityCategoryValue
    ) -> Components.Schemas.CommunityPostCreateDto.CategoryPayload {
        switch value {
        case .industryNews: .industryNews
        case .experience: .experience
        case .tips: .tips
        case .chatter: .chatter
        }
    }

    private static func updateCategoryPayload(
        _ value: CommunityCategoryValue
    ) -> Components.Schemas.CommunityPostUpdateDto.CategoryPayload {
        switch value {
        case .industryNews: .industryNews
        case .experience: .experience
        case .tips: .tips
        case .chatter: .chatter
        }
    }
}
