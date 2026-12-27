import Foundation
import Networking

/// 看机预约错误归一化。
public enum MachineViewingError: Error, Sendable, Equatable {
    case network(NetworkError)
    case missingToken
    case storage
    case notConfigured

    /// 服务端结构化错误（如有）。
    public var apiError: APIErrorResponse? {
        if case .network(.api(let response)) = self {
            return response
        }
        return nil
    }

    /// 可直接展示给用户的文案。
    public var userMessage: String {
        switch self {
        case .network(.api(let response)):
            if response.statusCode == 401 {
                return "登录已失效，请重新登录"
            }
            return response.message
        case .network(let error):
            return error.userMessage
        case .missingToken:
            return "登录已失效，请重新登录"
        case .storage:
            return "无法读取登录状态，请重试"
        case .notConfigured:
            return "看机预约服务暂不可用，请稍后重试"
        }
    }

    /// 是否为登录失效，需要 AppSession 回到登录页。
    public var isUnauthorized: Bool {
        switch self {
        case .missingToken:
            return true
        default:
            return apiError?.statusCode == 401
        }
    }

    /// 预约不存在或已不可见（404）。
    public var isNotFound: Bool {
        apiError?.statusCode == 404
    }

    /// 状态已变化或冲突（409），需刷新列表/详情。
    public var isConflict: Bool {
        apiError?.statusCode == 409
    }

    /// 服务端逐字段错误的首条文案，映射到表单字段。
    public var fieldErrors: [MachineViewingField: String] {
        guard let raw = apiError?.fieldErrors, !raw.isEmpty else {
            return [:]
        }
        var mapped: [MachineViewingField: String] = [:]
        for (key, messages) in raw {
            guard let message = messages.first, !message.isEmpty else {
                continue
            }
            let field = Self.field(forServerKey: key)
            if let field, mapped[field] == nil {
                mapped[field] = message
            }
        }
        return mapped
    }

    /// 服务端字段名 → 表单字段；预约时间相关键统一归并到 appointmentTime。
    public static func field(forServerKey key: String) -> MachineViewingField? {
        switch key {
        case "site": .site
        case "machineType": .machineType
        case "appointmentMonth", "appointmentDay", "appointmentDate", "period", "hour": .appointmentTime
        case "customerName": .customerName
        case "customerPhone": .customerPhone
        case "contactPerson": .contactPerson
        case "remark": .remark
        case "photos": .photos
        default: nil
        }
    }
}

/// 看机预约地点。
public enum MachineViewingSite: String, Sendable, Equatable, CaseIterable, Identifiable {
    case newTaipeiLinkou = "NEW_TAIPEI_LINKOU"
    case taichungLongjing = "TAICHUNG_LONGJING"

    public var id: String { rawValue }

    /// 展示文案。
    public var title: String {
        switch self {
        case .newTaipeiLinkou: "新北林口"
        case .taichungLongjing: "台中龙井"
        }
    }
}

/// 看机机型。
public enum MachineViewingMachineType: String, Sendable, Equatable, CaseIterable, Identifiable {
    case miniTiller = "MINI_TILLER"
    case shredder = "SHREDDER"
    case incinerator = "INCINERATOR"

    public var id: String { rawValue }

    /// 展示文案。
    public var title: String {
        switch self {
        case .miniTiller: "微耕机"
        case .shredder: "撕碎机"
        case .incinerator: "焚烧炉"
        }
    }
}

/// 看机时段（上午/下午）。
public enum MachineViewingPeriod: String, Sendable, Equatable, CaseIterable, Identifiable {
    case am = "AM"
    case pm = "PM"

    public var id: String { rawValue }

    /// 展示文案。
    public var title: String {
        switch self {
        case .am: "上午"
        case .pm: "下午"
        }
    }
}

/// 看机预约状态。
public enum MachineViewingStatus: String, Sendable, Equatable, CaseIterable, Identifiable {
    case pendingAppointment = "PENDING_APPOINTMENT"
    case appointed = "APPOINTED"
    case feedbackGiven = "FEEDBACK_GIVEN"
    case cancelled = "CANCELLED"

    public var id: String { rawValue }

    /// 展示文案。
    public var title: String {
        switch self {
        case .pendingAppointment: "待预约"
        case .appointed: "已预约"
        case .feedbackGiven: "已反馈"
        case .cancelled: "已取消"
        }
    }

    /// 是否允许编辑预约内容。
    public var isEditable: Bool {
        self == .pendingAppointment || self == .appointed
    }
}

/// 列表状态视图（全部 + 四种状态），顺序与 Web 状态栏一致。
public enum MachineViewingStatusFilter: Hashable, Sendable, CaseIterable, Identifiable {
    case all
    case pendingAppointment
    case appointed
    case feedbackGiven
    case cancelled

    public var id: String {
        switch self {
        case .all: "ALL"
        case .pendingAppointment: MachineViewingStatus.pendingAppointment.rawValue
        case .appointed: MachineViewingStatus.appointed.rawValue
        case .feedbackGiven: MachineViewingStatus.feedbackGiven.rawValue
        case .cancelled: MachineViewingStatus.cancelled.rawValue
        }
    }

    /// 展示文案。
    public var title: String {
        switch self {
        case .all: "全部"
        case .pendingAppointment: "待预约"
        case .appointed: "已预约"
        case .feedbackGiven: "已反馈"
        case .cancelled: "已取消"
        }
    }

    /// 状态筛选切换后实际传给列表接口的状态；全部为 nil。
    public var apiStatus: MachineViewingStatus? {
        switch self {
        case .all: nil
        case .pendingAppointment: .pendingAppointment
        case .appointed: .appointed
        case .feedbackGiven: .feedbackGiven
        case .cancelled: .cancelled
        }
    }

    /// 从服务端状态字符串转换；非法值返回 nil。
    public init?(apiValue: String) {
        switch apiValue {
        case "ALL": self = .all
        case MachineViewingStatus.pendingAppointment.rawValue: self = .pendingAppointment
        case MachineViewingStatus.appointed.rawValue: self = .appointed
        case MachineViewingStatus.feedbackGiven.rawValue: self = .feedbackGiven
        case MachineViewingStatus.cancelled.rawValue: self = .cancelled
        default: return nil
        }
    }
}

/// 看机预约照片（已提交记录，展示使用已合成标签的 mediaAssetID）。
public struct MachineViewingPhoto: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let sourceMediaAssetID: String
    public let mediaAssetID: String
    public let canTestRun: Bool
    public let sortOrder: Int

    public init(
        id: String,
        sourceMediaAssetID: String,
        mediaAssetID: String,
        canTestRun: Bool,
        sortOrder: Int
    ) {
        self.id = id
        self.sourceMediaAssetID = sourceMediaAssetID
        self.mediaAssetID = mediaAssetID
        self.canTestRun = canTestRun
        self.sortOrder = sortOrder
    }
}

/// 提交人信息。
public struct MachineViewingPerson: Sendable, Equatable {
    public let id: String
    public let name: String
    public let avatarURL: String?

    public init(id: String, name: String, avatarURL: String?) {
        self.id = id
        self.name = name
        self.avatarURL = avatarURL
    }
}

/// 看机预约记录。
public struct MachineViewing: Identifiable, Sendable, Equatable {
    public let id: String
    public let appointmentNo: String
    public let site: MachineViewingSite
    public let machineType: MachineViewingMachineType
    /// 服务端返回的 YYYY-MM-DD（Asia/Shanghai 自然日）。
    public let appointmentDate: String
    public let period: MachineViewingPeriod
    public let hour: Int?
    public let customerName: String
    public let customerPhone: String?
    public let contactPerson: String
    public let remark: String?
    public let photos: [MachineViewingPhoto]
    public let status: MachineViewingStatus
    public let feedback: String?
    public let createdBy: MachineViewingPerson
    public let createdAt: Date

    public init(
        id: String,
        appointmentNo: String,
        site: MachineViewingSite,
        machineType: MachineViewingMachineType,
        appointmentDate: String,
        period: MachineViewingPeriod,
        hour: Int?,
        customerName: String,
        customerPhone: String?,
        contactPerson: String,
        remark: String?,
        photos: [MachineViewingPhoto],
        status: MachineViewingStatus,
        feedback: String?,
        createdBy: MachineViewingPerson,
        createdAt: Date
    ) {
        self.id = id
        self.appointmentNo = appointmentNo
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
        self.status = status
        self.feedback = feedback
        self.createdBy = createdBy
        self.createdAt = createdAt
    }
}

/// 看机预约分页结果。
public struct MachineViewingPage: Sendable, Equatable {
    public let items: [MachineViewing]
    public let page: Int
    public let pageSize: Int
    public let total: Int

    public init(items: [MachineViewing], page: Int, pageSize: Int, total: Int) {
        self.items = items
        self.page = page
        self.pageSize = pageSize
        self.total = total
    }
}

/// 各状态视图计数（关键字/地点/机型/日期筛选生效，状态筛选不生效）。
public struct MachineViewingStatusCounts: Sendable, Equatable {
    private let counts: [MachineViewingStatusFilter: Int]

    public init(counts: [MachineViewingStatusFilter: Int]) {
        self.counts = counts
    }

    /// 指定状态视图的数量；缺失视为 0。
    public func count(for filter: MachineViewingStatusFilter) -> Int {
        counts[filter] ?? 0
    }

    public var all: Int { count(for: .all) }
}

/// 手动通知文案。
public struct MachineViewingManualNotificationText: Sendable, Equatable {
    public let title: String?
    public let body: String

    public init(title: String?, body: String) {
        self.title = title
        self.body = body
    }

    /// 展示/复制文本：标题与正文非空时以空行连接。
    public var displayText: String {
        [title, body]
            .compactMap { value -> String? in
                guard let value else { return nil }
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed.isEmpty ? nil : value
            }
            .joined(separator: "\n\n")
    }
}

/// 照片上传结果。
public struct MachineViewingPhotoUpload: Sendable, Equatable {
    public let sourceMediaAssetID: String
    public let fileName: String

    public init(sourceMediaAssetID: String, fileName: String) {
        self.sourceMediaAssetID = sourceMediaAssetID
        self.fileName = fileName
    }
}

/// 限额与校验常量（与 Web/服务端契约一致）。
public enum MachineViewingLimits {
    public static let customerNameMaxLength = 128
    public static let customerPhoneMaxLength = 64
    public static let contactPersonMaxLength = 64
    public static let remarkMaxLength = 100
    public static let feedbackMaxLength = 500
    public static let cancelReasonMaxLength = 500
    public static let photoMaxCount = 3
    public static let photoMaxBytes = 10 * 1024 * 1024
    public static let hours = Array(1...12)
}
