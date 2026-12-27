import Auth
import Foundation
import Networking

/// 看机预约服务协议：视图模型只依赖此协议，便于注入测试替身。
public protocol MachineViewingServing: Sendable {
    /// 分页查询看机预约列表。
    func list(query: MachineViewingListQuery) async throws -> MachineViewingPage
    /// 查询各状态视图计数（不含状态筛选与分页）。
    func statusCounts(query: MachineViewingCountsQuery) async throws -> MachineViewingStatusCounts
    /// 创建看机预约（带幂等键）。
    func create(request: MachineViewingCreateRequest, idempotencyKey: String) async throws -> MachineViewing
    /// 更新看机预约。
    func update(id: String, request: MachineViewingUpdateRequest) async throws -> MachineViewing
    /// 流转状态（已反馈/已取消/已预约）。
    func transitionStatus(
        id: String,
        status: MachineViewingTransitionTargetValue,
        feedback: String?,
        cancelReason: String?
    ) async throws -> MachineViewing
    /// 读取手动通知文案。
    func manualNotificationText(id: String) async throws -> MachineViewingManualNotificationText
    /// 标记已手动通知。
    func markManuallyNotified(id: String) async throws -> MachineViewing
    /// 读取已合成标签的照片展示图内容。
    func photoData(assetID: String) async throws -> Data
    /// 上传预约照片并返回源图资产 ID。
    func uploadPhoto(data: Data, fileName: String, mimeType: String) async throws -> MachineViewingPhotoUpload
}

/// 看机预约服务实现：负责 token 读取、DTO 映射与错误归一化，不持有页面状态。
public struct MachineViewingService: MachineViewingServing, Sendable {
    private let api: any MachineViewingAPI
    private let tokenStore: any TokenStoring

    public init(api: any MachineViewingAPI, tokenStore: any TokenStoring) {
        self.api = api
        self.tokenStore = tokenStore
    }

    public func list(query: MachineViewingListQuery) async throws -> MachineViewingPage {
        try await perform { token in
            let response = try await api.listMachineViewings(
                token: token,
                keyword: query.keyword,
                status: query.status.map(Self.networkStatus),
                site: query.site.flatMap(Self.networkSite),
                machineType: query.machineType.flatMap(Self.networkMachineType),
                dateFrom: query.dateFrom,
                dateTo: query.dateTo,
                page: query.page,
                pageSize: query.pageSize
            )
            return MachineViewingPage(
                items: response.items.map(Self.mapViewing),
                page: Int(response.page),
                pageSize: Int(response.pageSize),
                total: Int(response.total)
            )
        }
    }

    public func statusCounts(query: MachineViewingCountsQuery) async throws -> MachineViewingStatusCounts {
        try await perform { token in
            let response = try await api.machineViewingStatusCounts(
                token: token,
                keyword: query.keyword,
                site: query.site.flatMap(Self.networkSite),
                machineType: query.machineType.flatMap(Self.networkMachineType),
                dateFrom: query.dateFrom,
                dateTo: query.dateTo
            )
            var counts: [MachineViewingStatusFilter: Int] = [:]
            for item in response.statuses {
                let filter: MachineViewingStatusFilter = switch item.value {
                case .all: .all
                case .pendingAppointment: .pendingAppointment
                case .appointed: .appointed
                case .feedbackGiven: .feedbackGiven
                case .cancelled: .cancelled
                }
                counts[filter] = Int(item.count)
            }
            return MachineViewingStatusCounts(counts: counts)
        }
    }

    public func create(
        request: MachineViewingCreateRequest,
        idempotencyKey: String
    ) async throws -> MachineViewing {
        try await perform { token in
            let response = try await api.createMachineViewing(
                token: token,
                idempotencyKey: idempotencyKey,
                request: request
            )
            return Self.mapViewing(response)
        }
    }

    public func update(
        id: String,
        request: MachineViewingUpdateRequest
    ) async throws -> MachineViewing {
        try await perform { token in
            Self.mapViewing(try await api.updateMachineViewing(token: token, id: id, request: request))
        }
    }

    public func transitionStatus(
        id: String,
        status: MachineViewingTransitionTargetValue,
        feedback: String?,
        cancelReason: String?
    ) async throws -> MachineViewing {
        try await perform { token in
            Self.mapViewing(try await api.transitionMachineViewingStatus(
                token: token,
                id: id,
                status: status,
                feedback: feedback,
                cancelReason: cancelReason
            ))
        }
    }

    public func manualNotificationText(id: String) async throws -> MachineViewingManualNotificationText {
        try await perform { token in
            let response = try await api.machineViewingManualNotificationText(token: token, id: id)
            return MachineViewingManualNotificationText(title: response.title, body: response.body)
        }
    }

    public func markManuallyNotified(id: String) async throws -> MachineViewing {
        try await perform { token in
            Self.mapViewing(try await api.markMachineViewingManuallyNotified(token: token, id: id))
        }
    }

    public func photoData(assetID: String) async throws -> Data {
        try await perform { token in
            try await api.machineViewingPhotoData(token: token, assetID: assetID)
        }
    }

    public func uploadPhoto(
        data: Data,
        fileName: String,
        mimeType: String
    ) async throws -> MachineViewingPhotoUpload {
        try await perform { token in
            let response = try await api.uploadMachineViewingPhoto(
                token: token,
                data: data,
                fileName: fileName,
                mimeType: mimeType
            )
            return MachineViewingPhotoUpload(
                sourceMediaAssetID: response.sourceMediaAssetId,
                fileName: response.fileName
            )
        }
    }

    // MARK: - 映射

    private static func mapViewing(_ dto: Components.Schemas.MachineViewingDto) -> MachineViewing {
        MachineViewing(
            id: dto.id,
            appointmentNo: dto.appointmentNo,
            site: mapSite(dto.site),
            machineType: mapMachineType(dto.machineType),
            appointmentDate: dto.appointmentDate,
            period: mapPeriod(dto.period),
            hour: dto.hour,
            customerName: dto.customerName,
            customerPhone: dto.customerPhone,
            contactPerson: dto.contactPerson,
            remark: dto.remark,
            photos: dto.photos
                .map { photo in
                    MachineViewingPhoto(
                        id: photo.id,
                        sourceMediaAssetID: photo.sourceMediaAssetId,
                        mediaAssetID: photo.mediaAssetId,
                        canTestRun: photo.canTestRun,
                        sortOrder: Int(photo.sortOrder)
                    )
                }
                .sorted { $0.sortOrder < $1.sortOrder },
            status: mapStatus(dto.status),
            feedback: dto.feedback,
            createdBy: MachineViewingPerson(
                id: dto.createdBy.id,
                name: dto.createdBy.name,
                avatarURL: dto.createdBy.avatarUrl
            ),
            createdAt: dto.createdAt
        )
    }

    private static func mapSite(_ payload: Components.Schemas.MachineViewingDto.SitePayload) -> MachineViewingSite {
        switch payload {
        case .newTaipeiLinkou: .newTaipeiLinkou
        case .taichungLongjing: .taichungLongjing
        }
    }

    private static func mapMachineType(
        _ payload: Components.Schemas.MachineViewingDto.MachineTypePayload
    ) -> MachineViewingMachineType {
        switch payload {
        case .miniTiller: .miniTiller
        case .shredder: .shredder
        case .incinerator: .incinerator
        }
    }

    private static func mapPeriod(_ payload: Components.Schemas.MachineViewingDto.PeriodPayload) -> MachineViewingPeriod {
        switch payload {
        case .am: .am
        case .pm: .pm
        }
    }

    private static func mapStatus(_ payload: Components.Schemas.MachineViewingDto.StatusPayload) -> MachineViewingStatus {
        switch payload {
        case .pendingAppointment: .pendingAppointment
        case .appointed: .appointed
        case .feedbackGiven: .feedbackGiven
        case .cancelled: .cancelled
        }
    }

    private static func networkStatus(_ status: MachineViewingStatus) -> MachineViewingStatusValue {
        MachineViewingStatusValue(rawValue: status.rawValue) ?? .pendingAppointment
    }

    private static func networkSite(_ site: MachineViewingSite) -> MachineViewingSiteValue? {
        MachineViewingSiteValue(rawValue: site.rawValue)
    }

    private static func networkMachineType(_ type: MachineViewingMachineType) -> MachineViewingMachineTypeValue? {
        MachineViewingMachineTypeValue(rawValue: type.rawValue)
    }

    /// 统一读取本地 token 并转换错误；取消错误原样抛出，便于筛选切换时取消旧请求。
    private func perform<T>(_ operation: (String) async throws -> T) async throws -> T {
        do {
            guard let token = try tokenStore.read() else {
                throw MachineViewingError.missingToken
            }
            return try await operation(token)
        }
        catch is CancellationError {
            throw CancellationError()
        }
        catch let error as MachineViewingError {
            throw error
        }
        catch let error as NetworkError {
            throw MachineViewingError.network(error)
        }
        catch {
            throw MachineViewingError.storage
        }
    }
}
