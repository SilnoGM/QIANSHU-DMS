import Foundation
import OpenAPIRuntime

/// 看机预约接口响应与请求类型别名。
public typealias MachineViewingPageResponse = Components.Schemas.MachineViewingPageDto
public typealias MachineViewingResponse = Components.Schemas.MachineViewingDto
public typealias MachineViewingStatusCountsResponse = Components.Schemas.MachineViewingStatusCountsDto
public typealias MachineViewingPhotoUploadResponse = Components.Schemas.MachineViewingPhotoUploadDto
public typealias MachineViewingManualNotificationTextResponse = Components.Schemas.MachineViewingManualNotificationTextDto

/// 看机地点（与契约 `SitePayload` 对齐）。
public enum MachineViewingSiteValue: String, Sendable, Equatable, CaseIterable {
    case newTaipeiLinkou = "NEW_TAIPEI_LINKOU"
    case taichungLongjing = "TAICHUNG_LONGJING"
}

/// 看机机型（与契约 `MachineTypePayload` 对齐）。
public enum MachineViewingMachineTypeValue: String, Sendable, Equatable, CaseIterable {
    case miniTiller = "MINI_TILLER"
    case shredder = "SHREDDER"
    case incinerator = "INCINERATOR"
}

/// 预约时段（与契约 `PeriodPayload` 对齐）。
public enum MachineViewingPeriodValue: String, Sendable, Equatable, CaseIterable {
    case am = "AM"
    case pm = "PM"
}

/// 预约状态（与契约 `StatusPayload` 对齐）。
public enum MachineViewingStatusValue: String, Sendable, Equatable, CaseIterable {
    case pendingAppointment = "PENDING_APPOINTMENT"
    case appointed = "APPOINTED"
    case feedbackGiven = "FEEDBACK_GIVEN"
    case cancelled = "CANCELLED"
}

/// 状态流转目标（与契约 `TransitionTarget` 对齐）。
public enum MachineViewingTransitionTargetValue: String, Sendable, Equatable, CaseIterable {
    case appointed = "APPOINTED"
    case feedbackGiven = "FEEDBACK_GIVEN"
    case cancelled = "CANCELLED"
}

/// 预约照片提交项：上传接口返回的源图资产 ID 与可试机开关。
public struct MachineViewingPhotoInput: Sendable, Equatable {
    public let sourceMediaAssetID: String
    public let canTestRun: Bool

    public init(sourceMediaAssetID: String, canTestRun: Bool) {
        self.sourceMediaAssetID = sourceMediaAssetID
        self.canTestRun = canTestRun
    }
}

/// 创建看机预约请求：传「月 + 日」由服务端按上海自然日推断年份。
public struct MachineViewingCreateRequest: Sendable, Equatable {
    public let site: MachineViewingSiteValue
    public let machineType: MachineViewingMachineTypeValue
    public let appointmentMonth: Int
    public let appointmentDay: Int
    public let period: MachineViewingPeriodValue
    public let hour: Int?
    public let customerName: String
    public let customerPhone: String?
    public let contactPerson: String
    public let remark: String?
    public let photos: [MachineViewingPhotoInput]

    public init(
        site: MachineViewingSiteValue,
        machineType: MachineViewingMachineTypeValue,
        appointmentMonth: Int,
        appointmentDay: Int,
        period: MachineViewingPeriodValue,
        hour: Int?,
        customerName: String,
        customerPhone: String?,
        contactPerson: String,
        remark: String?,
        photos: [MachineViewingPhotoInput]
    ) {
        self.site = site
        self.machineType = machineType
        self.appointmentMonth = appointmentMonth
        self.appointmentDay = appointmentDay
        self.period = period
        self.hour = hour
        self.customerName = customerName
        self.customerPhone = customerPhone
        self.contactPerson = contactPerson
        self.remark = remark
        self.photos = photos
    }
}

/// 编辑看机预约请求：传完整日期，避免跨年预约被客户端二次推断年份。
public struct MachineViewingUpdateRequest: Sendable, Equatable {
    public let site: MachineViewingSiteValue
    public let machineType: MachineViewingMachineTypeValue
    public let appointmentDate: String
    public let period: MachineViewingPeriodValue
    public let hour: Int?
    public let customerName: String
    public let customerPhone: String?
    public let contactPerson: String
    public let remark: String?
    public let photos: [MachineViewingPhotoInput]

    public init(
        site: MachineViewingSiteValue,
        machineType: MachineViewingMachineTypeValue,
        appointmentDate: String,
        period: MachineViewingPeriodValue,
        hour: Int?,
        customerName: String,
        customerPhone: String?,
        contactPerson: String,
        remark: String?,
        photos: [MachineViewingPhotoInput]
    ) {
        self.site = site
        self.machineType = machineType
        self.appointmentDate = appointmentDate
        self.period = period
        self.hour = hour
        self.customerName = customerName
        self.customerPhone = customerPhone
        self.contactPerson = contactPerson
        self.remark = remark
        self.photos = photos
    }
}

/// 看机预约照片上传请求构造器。
///
/// 与社群图片上传一致：生成客户端把 multipart 文件 part 的 Content-Type 固定为
/// `application/octet-stream`，服务端按 part MIME 校验，因此手工构造同一契约的 multipart 请求。
public enum MachineViewingPhotoUploadRequest {
    public static let maxUploadBytes = 10 * 1024 * 1024
    public static let maxImageBytes = 16 * 1024 * 1024
    private static let allowedMimeTypes: Set<String> = ["image/jpeg", "image/png", "image/webp"]

    /// 构造上传看机预约照片的 multipart 请求（mediaType=IMAGE 在 file 之前）。
    public static func make(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        data: Data,
        fileName: String,
        mimeType: String,
        boundary: String = "QsMachineViewingBoundary-\(UUID().uuidString)"
    ) throws -> URLRequest {
        guard allowedMimeTypes.contains(mimeType), data.count <= maxUploadBytes else {
            throw NetworkError.invalidResponse(statusCode: 422)
        }
        let url = baseURL.appending(path: "api/machine-viewings/photos")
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

    /// 去除文件名中的换行、引号、路径分隔符与控制字符，避免 multipart 头注入。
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
            return "machine-viewing-photo.jpg"
        }
        return String(trimmed.prefix(160))
    }
}

private extension Data {
    mutating func appendString(_ value: String) {
        append(contentsOf: value.utf8)
    }
}
