import Foundation
import OpenAPIRuntime

/// 看机预约接口协议：列表/计数/创建/编辑/状态流转/手动通知/照片上传与读取。
///
/// 所有方法都要求传入当前移动端 Bearer token；写操作由实现附加 `X-Qianshu-CSRF: 1`，
/// 创建额外要求调用方生成并复用 `Idempotency-Key`；令牌不保存在长期客户端中。
public protocol MachineViewingAPI: Sendable {
    /// 分页查询看机预约列表（`machine_viewings_list`）。
    func listMachineViewings(
        token: String,
        keyword: String?,
        status: MachineViewingStatusValue?,
        site: MachineViewingSiteValue?,
        machineType: MachineViewingMachineTypeValue?,
        dateFrom: String?,
        dateTo: String?,
        page: Int?,
        pageSize: Int?
    ) async throws -> MachineViewingPageResponse

    /// 查询状态计数（`machine_viewings_status_counts`，不含状态筛选）。
    func machineViewingStatusCounts(
        token: String,
        keyword: String?,
        site: MachineViewingSiteValue?,
        machineType: MachineViewingMachineTypeValue?,
        dateFrom: String?,
        dateTo: String?
    ) async throws -> MachineViewingStatusCountsResponse

    /// 创建看机预约（`machine_viewings_create`）。
    func createMachineViewing(
        token: String,
        idempotencyKey: String,
        request: MachineViewingCreateRequest
    ) async throws -> MachineViewingResponse

    /// 更新看机预约（`machine_viewings_update`）。
    func updateMachineViewing(
        token: String,
        id: String,
        request: MachineViewingUpdateRequest
    ) async throws -> MachineViewingResponse

    /// 流转看机预约状态（`machine_viewings_transition_status`）。
    func transitionMachineViewingStatus(
        token: String,
        id: String,
        status: MachineViewingTransitionTargetValue,
        feedback: String?,
        cancelReason: String?
    ) async throws -> MachineViewingResponse

    /// 查询手动通知文案（`machine_viewings_manual_notification_text`）。
    func machineViewingManualNotificationText(
        token: String,
        id: String
    ) async throws -> MachineViewingManualNotificationTextResponse

    /// 标记看机预约已手动通知（`machine_viewings_mark_manually_notified`）。
    func markMachineViewingManuallyNotified(
        token: String,
        id: String
    ) async throws -> MachineViewingResponse

    /// 读取照片展示图内容（`machine_viewings_photo_content`）。
    func machineViewingPhotoData(token: String, assetID: String) async throws -> Data

    /// 上传看机预约照片（`machine_viewings_upload_photo`，multipart）。
    func uploadMachineViewingPhoto(
        token: String,
        data: Data,
        fileName: String,
        mimeType: String
    ) async throws -> MachineViewingPhotoUploadResponse
}

extension MobileAuthAPIClient: MachineViewingAPI {
    public func listMachineViewings(
        token: String,
        keyword: String?,
        status: MachineViewingStatusValue?,
        site: MachineViewingSiteValue?,
        machineType: MachineViewingMachineTypeValue?,
        dateFrom: String?,
        dateTo: String?,
        page: Int?,
        pageSize: Int?
    ) async throws -> MachineViewingPageResponse {
        let statusPayload: Operations.MachineViewingsList.Input.Query.StatusPayload? = status.map {
            switch $0 {
            case .pendingAppointment: .pendingAppointment
            case .appointed: .appointed
            case .feedbackGiven: .feedbackGiven
            case .cancelled: .cancelled
            }
        }
        let sitePayload: Operations.MachineViewingsList.Input.Query.SitePayload? = site.map {
            switch $0 {
            case .newTaipeiLinkou: .newTaipeiLinkou
            case .taichungLongjing: .taichungLongjing
            }
        }
        let machinePayload: Operations.MachineViewingsList.Input.Query.MachineTypePayload? = machineType.map {
            switch $0 {
            case .miniTiller: .miniTiller
            case .shredder: .shredder
            case .incinerator: .incinerator
            }
        }
        let output = try await send(token: token) { client in
            try await client.machineViewingsList(.init(query: .init(
                page: page.map(Double.init),
                pageSize: pageSize.map(Double.init),
                keyword: keyword,
                status: statusPayload,
                site: sitePayload,
                machineType: machinePayload,
                dateFrom: dateFrom,
                dateTo: dateTo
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

    public func machineViewingStatusCounts(
        token: String,
        keyword: String?,
        site: MachineViewingSiteValue?,
        machineType: MachineViewingMachineTypeValue?,
        dateFrom: String?,
        dateTo: String?
    ) async throws -> MachineViewingStatusCountsResponse {
        let sitePayload: Operations.MachineViewingsStatusCounts.Input.Query.SitePayload? = site.map {
            switch $0 {
            case .newTaipeiLinkou: .newTaipeiLinkou
            case .taichungLongjing: .taichungLongjing
            }
        }
        let machinePayload: Operations.MachineViewingsStatusCounts.Input.Query.MachineTypePayload? = machineType.map {
            switch $0 {
            case .miniTiller: .miniTiller
            case .shredder: .shredder
            case .incinerator: .incinerator
            }
        }
        let output = try await send(token: token) { client in
            try await client.machineViewingsStatusCounts(.init(query: .init(
                keyword: keyword,
                site: sitePayload,
                machineType: machinePayload,
                dateFrom: dateFrom,
                dateTo: dateTo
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

    public func createMachineViewing(
        token: String,
        idempotencyKey: String,
        request: MachineViewingCreateRequest
    ) async throws -> MachineViewingResponse {
        let sitePayload: Components.Schemas.CreateMachineViewingDto.SitePayload = request.site == .newTaipeiLinkou ? .newTaipeiLinkou : .taichungLongjing
        let machinePayload: Components.Schemas.CreateMachineViewingDto.MachineTypePayload = switch request.machineType {
        case .miniTiller: .miniTiller
        case .shredder: .shredder
        case .incinerator: .incinerator
        }
        let periodPayload: Components.Schemas.CreateMachineViewingDto.PeriodPayload = request.period == .am ? .am : .pm
        let photos: [Components.Schemas.MachineViewingPhotoInputDto]? = request.photos.isEmpty
            ? nil
            : request.photos.map { .init(sourceMediaAssetId: $0.sourceMediaAssetID, canTestRun: $0.canTestRun) }
        let output = try await send(token: token) { client in
            try await client.machineViewingsCreate(.init(
                headers: .init(xQianshuCSRF: ._1, idempotencyKey: idempotencyKey),
                body: .json(.init(
                    site: sitePayload,
                    machineType: machinePayload,
                    appointmentMonth: request.appointmentMonth,
                    appointmentDay: request.appointmentDay,
                    period: periodPayload,
                    hour: request.hour,
                    customerName: request.customerName,
                    customerPhone: request.customerPhone,
                    contactPerson: request.contactPerson,
                    remark: request.remark,
                    photos: photos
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

    public func updateMachineViewing(
        token: String,
        id: String,
        request: MachineViewingUpdateRequest
    ) async throws -> MachineViewingResponse {
        let sitePayload: Components.Schemas.UpdateMachineViewingDto.SitePayload = request.site == .newTaipeiLinkou ? .newTaipeiLinkou : .taichungLongjing
        let machinePayload: Components.Schemas.UpdateMachineViewingDto.MachineTypePayload = switch request.machineType {
        case .miniTiller: .miniTiller
        case .shredder: .shredder
        case .incinerator: .incinerator
        }
        let periodPayload: Components.Schemas.UpdateMachineViewingDto.PeriodPayload = request.period == .am ? .am : .pm
        let photos: [Components.Schemas.MachineViewingPhotoInputDto]? = request.photos.isEmpty
            ? nil
            : request.photos.map { .init(sourceMediaAssetId: $0.sourceMediaAssetID, canTestRun: $0.canTestRun) }
        let output = try await send(token: token) { client in
            try await client.machineViewingsUpdate(.init(
                path: .init(id: id),
                headers: .init(xQianshuCSRF: ._1),
                body: .json(.init(
                    site: sitePayload,
                    machineType: machinePayload,
                    appointmentDate: request.appointmentDate,
                    period: periodPayload,
                    hour: request.hour,
                    customerName: request.customerName,
                    customerPhone: request.customerPhone,
                    contactPerson: request.contactPerson,
                    remark: request.remark,
                    photos: photos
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

    public func transitionMachineViewingStatus(
        token: String,
        id: String,
        status: MachineViewingTransitionTargetValue,
        feedback: String?,
        cancelReason: String?
    ) async throws -> MachineViewingResponse {
        let statusPayload: Components.Schemas.MachineViewingStatusTransitionDto.StatusPayload = switch status {
        case .appointed: .appointed
        case .feedbackGiven: .feedbackGiven
        case .cancelled: .cancelled
        }
        let output = try await send(token: token) { client in
            try await client.machineViewingsTransitionStatus(.init(
                path: .init(id: id),
                headers: .init(xQianshuCSRF: ._1),
                body: .json(.init(status: statusPayload, feedback: feedback, cancelReason: cancelReason))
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

    public func machineViewingManualNotificationText(
        token: String,
        id: String
    ) async throws -> MachineViewingManualNotificationTextResponse {
        let output = try await send(token: token) { client in
            try await client.machineViewingsManualNotificationText(.init(path: .init(id: id)))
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

    public func markMachineViewingManuallyNotified(
        token: String,
        id: String
    ) async throws -> MachineViewingResponse {
        let output = try await send(token: token) { client in
            try await client.machineViewingsMarkManuallyNotified(.init(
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

    public func machineViewingPhotoData(token: String, assetID: String) async throws -> Data {
        let output = try await send(token: token) { client in
            try await client.machineViewingsPhotoContent(.init(path: .init(assetId: assetID)))
        }
        switch output {
        case .ok(let response):
            let body: HTTPBody
            switch response.body {
            case .jpeg(let payload), .png(let payload), .imageWebp(let payload):
                body = payload
            }
            do {
                return try await Data(collecting: body, upTo: MachineViewingPhotoUploadRequest.maxImageBytes)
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

    public func uploadMachineViewingPhoto(
        token: String,
        data: Data,
        fileName: String,
        mimeType: String
    ) async throws -> MachineViewingPhotoUploadResponse {
        let request: URLRequest
        do {
            request = try MachineViewingPhotoUploadRequest.make(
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
            return try JSONDecoder().decode(MachineViewingPhotoUploadResponse.self, from: responseData)
        }
        catch {
            throw NetworkError.decoding
        }
    }
}
