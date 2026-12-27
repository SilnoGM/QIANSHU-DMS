import Auth
import Foundation
import MachineViewing
import Networking
import Testing

@testable import QianshuDMS

@Suite("看机预约服务与列表模型")
@MainActor
struct MachineViewingServiceTests {
    /// 列表/计数/创建/流转/通知文本/上传的请求参数映射与 DTO 回映射。
    @Test
    func serviceMapsRequestsAndResponses() async throws {
        let api = FakeMachineViewingAPI()
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        api.listResponse = MachineViewingPageResponse(
            items: [makeDTO(date: date)],
            page: 1,
            pageSize: 20,
            total: 1
        )
        api.countsResponse = MachineViewingStatusCountsResponse(statuses: [
            .init(value: .all, count: 3),
            .init(value: .pendingAppointment, count: 1),
            .init(value: .appointed, count: 1),
            .init(value: .feedbackGiven, count: 1),
            .init(value: .cancelled, count: 0),
        ])
        api.viewingResponse = makeDTO(date: date)
        api.manualResponse = MachineViewingManualNotificationTextResponse(title: "提醒", body: "正文")
        api.uploadResponse = MachineViewingPhotoUploadResponse(sourceMediaAssetId: "src-1", fileName: "a.jpg")
        let service = MachineViewingService(api: api, tokenStore: ViewingTestTokenStore(token: "token"))

        let page = try await service.list(query: MachineViewingListQuery(
            filter: MachineViewingFilter(
                keyword: " 陈先生 ",
                status: .appointed,
                site: .newTaipeiLinkou,
                machineType: .miniTiller,
                dateFrom: "2026-12-01",
                dateTo: "2026-12-31"
            ),
            page: 2
        ))
        #expect(api.lastList?.token == "token")
        #expect(api.lastList?.keyword == "陈先生")
        #expect(api.lastList?.status == .appointed)
        #expect(api.lastList?.site == .newTaipeiLinkou)
        #expect(api.lastList?.machineType == .miniTiller)
        #expect(api.lastList?.dateFrom == "2026-12-01")
        #expect(api.lastList?.page == 2)
        #expect(api.lastList?.pageSize == 20)
        #expect(page.total == 1)
        let viewing = try #require(page.items.first)
        #expect(viewing.appointmentNo == "MV/20261227-0001")
        #expect(viewing.site == .newTaipeiLinkou)
        #expect(viewing.machineType == .miniTiller)
        #expect(viewing.period == .am)
        #expect(viewing.status == .pendingAppointment)
        #expect(viewing.photos.map(\.mediaAssetID) == ["rend-1"])
        #expect(viewing.photos.map(\.canTestRun) == [true])
        #expect(viewing.createdBy.name == "张三")

        let counts = try await service.statusCounts(query: MachineViewingCountsQuery(
            filter: MachineViewingFilter(keyword: "陈", site: .taichungLongjing)
        ))
        #expect(api.lastCounts?.keyword == "陈")
        #expect(api.lastCounts?.site == .taichungLongjing)
        #expect(counts.all == 3)
        #expect(counts.count(for: .pendingAppointment) == 1)
        #expect(counts.count(for: .cancelled) == 0)

        let createRequest = MachineViewingCreateRequest(
            site: .newTaipeiLinkou,
            machineType: .shredder,
            appointmentMonth: 12,
            appointmentDay: 28,
            period: .pm,
            hour: 3,
            customerName: "陈先生",
            customerPhone: "0912",
            contactPerson: "陈小明",
            remark: "备注",
            photos: [MachineViewingPhotoInput(sourceMediaAssetID: "src-1", canTestRun: true)]
        )
        _ = try await service.create(request: createRequest, idempotencyKey: "key-1")
        #expect(api.createInput?.idempotencyKey == "key-1")
        #expect(api.createInput?.request == createRequest)

        let updateRequest = MachineViewingUpdateRequest(
            site: .taichungLongjing,
            machineType: .incinerator,
            appointmentDate: "2027-01-05",
            period: .am,
            hour: nil,
            customerName: "陈先生",
            customerPhone: nil,
            contactPerson: "陈小明",
            remark: nil,
            photos: []
        )
        _ = try await service.update(id: "mv-1", request: updateRequest)
        #expect(api.updateInput?.id == "mv-1")
        #expect(api.updateInput?.request == updateRequest)

        _ = try await service.transitionStatus(
            id: "mv-1",
            status: .feedbackGiven,
            feedback: "很好",
            cancelReason: nil
        )
        #expect(api.transitionInput?.status == .feedbackGiven)
        #expect(api.transitionInput?.feedback == "很好")

        let manual = try await service.manualNotificationText(id: "mv-1")
        #expect(manual.displayText == "提醒\n\n正文")

        _ = try await service.markManuallyNotified(id: "mv-1")
        #expect(api.markedID == "mv-1")

        let upload = try await service.uploadPhoto(data: Data([1, 2, 3]), fileName: "a.jpg", mimeType: "image/jpeg")
        #expect(upload.sourceMediaAssetID == "src-1")
        #expect(api.uploadInput?.fileName == "a.jpg")

        let photoData = try await service.photoData(assetID: "rend-1")
        #expect(photoData == Data([9, 8]))
        #expect(api.photoAssetID == "rend-1")
    }

    /// 列表模型：首屏加载列表与计数；筛选刷新列表与计数；状态切换只刷新列表；创建后回第 1 页。
    @Test
    func listModelLoadsFiltersCountsAndMutations() async throws {
        let service = FakeViewingServing()
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let first = makeDomainViewing(id: "mv-1", no: "MV/1", date: date)
        service.listHandler = { query in
            MachineViewingPage(items: [first], page: query.page, pageSize: query.pageSize, total: 2)
        }
        service.counts = MachineViewingStatusCounts(counts: [.all: 2, .appointed: 1])
        let model = MachineViewingListModel(service: service, onUnauthorized: {})

        await model.loadInitialIfNeeded()
        #expect(model.hasLoaded)
        #expect(model.items.map(\.id) == ["mv-1"])
        #expect(model.total == 2)
        #expect(model.statusCounts?.all == 2)
        #expect(service.listQueries.first?.status == nil)
        #expect(service.countsQueries.count == 1)

        await model.selectStatus(.appointed)
        #expect(model.filters.status == .appointed)
        #expect(service.listQueries.last?.status == .appointed)
        #expect(service.countsQueries.count == 1)

        await model.applyFilters(
            status: .appointed,
            site: .newTaipeiLinkou,
            machineType: .miniTiller,
            dateFrom: "2026-12-01",
            dateTo: "2026-12-31"
        )
        #expect(service.listQueries.last?.site == .newTaipeiLinkou)
        #expect(service.listQueries.last?.machineType == .miniTiller)
        #expect(service.listQueries.last?.dateFrom == "2026-12-01")
        #expect(service.listQueries.last?.status == .appointed)
        #expect(service.countsQueries.count == 2)
        #expect(service.countsQueries.last?.site == .newTaipeiLinkou)

        await model.handleCreated(first)
        #expect(service.listQueries.last?.page == 1)
        #expect(service.countsQueries.count == 3)

        await model.resetAllFilters()
        #expect(model.filters == .defaults)
        #expect(model.draftKeyword == "")
        #expect(service.listQueries.last?.status == nil)
        #expect(service.listQueries.last?.site == nil)
    }
}

private final class ViewingTestTokenStore: TokenStoring, @unchecked Sendable {
    private let token: String?

    init(token: String?) {
        self.token = token
    }

    func read() throws -> String? { token }
    func save(_ token: String) throws {}
    func delete() throws {}
}

private func makeDTO(date: Date) -> Components.Schemas.MachineViewingDto {
    Components.Schemas.MachineViewingDto(
        id: "mv-1",
        appointmentNo: "MV/20261227-0001",
        site: .newTaipeiLinkou,
        machineType: .miniTiller,
        appointmentDate: "2026-12-27",
        period: .am,
        hour: nil,
        customerName: "陈先生",
        customerPhone: nil,
        contactPerson: "陈小明",
        remark: nil,
        photos: [
            .init(
                id: "p1",
                sourceMediaAssetId: "src-1",
                mediaAssetId: "rend-1",
                canTestRun: true,
                sortOrder: 1
            ),
        ],
        status: .pendingAppointment,
        feedback: nil,
        createdBy: .init(id: "u1", name: "张三", avatarUrl: nil),
        createdAt: date
    )
}

private func makeDomainViewing(id: String, no: String, date: Date) -> MachineViewing {
    MachineViewing(
        id: id,
        appointmentNo: no,
        site: .newTaipeiLinkou,
        machineType: .miniTiller,
        appointmentDate: "2026-12-27",
        period: .am,
        hour: nil,
        customerName: "陈先生",
        customerPhone: nil,
        contactPerson: "陈小明",
        remark: nil,
        photos: [],
        status: .pendingAppointment,
        feedback: nil,
        createdBy: MachineViewingPerson(id: "u1", name: "张三", avatarURL: nil),
        createdAt: date
    )
}

private final class FakeMachineViewingAPI: MachineViewingAPI, @unchecked Sendable {
    struct ListInput {
        let token: String
        let keyword: String?
        let status: MachineViewingStatusValue?
        let site: MachineViewingSiteValue?
        let machineType: MachineViewingMachineTypeValue?
        let dateFrom: String?
        let dateTo: String?
        let page: Int?
        let pageSize: Int?
    }

    struct CountsInput {
        let token: String
        let keyword: String?
        let site: MachineViewingSiteValue?
        let machineType: MachineViewingMachineTypeValue?
        let dateFrom: String?
        let dateTo: String?
    }

    var listResponse = MachineViewingPageResponse(items: [], page: 1, pageSize: 20, total: 0)
    private(set) var lastList: ListInput?
    var countsResponse = MachineViewingStatusCountsResponse(statuses: [])
    private(set) var lastCounts: CountsInput?
    var viewingResponse: MachineViewingResponse!
    private(set) var createInput: (idempotencyKey: String, request: MachineViewingCreateRequest)?
    private(set) var updateInput: (id: String, request: MachineViewingUpdateRequest)?
    private(set) var transitionInput: (id: String, status: MachineViewingTransitionTargetValue, feedback: String?, cancelReason: String?)?
    var manualResponse = MachineViewingManualNotificationTextResponse(title: nil, body: "")
    private(set) var markedID: String?
    private(set) var uploadInput: (token: String, data: Data, fileName: String, mimeType: String)?
    var uploadResponse = MachineViewingPhotoUploadResponse(sourceMediaAssetId: "src", fileName: "file.jpg")
    private(set) var photoAssetID: String?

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
    ) async throws -> MachineViewingPageResponse {
        lastList = ListInput(
            token: token,
            keyword: keyword,
            status: status,
            site: site,
            machineType: machineType,
            dateFrom: dateFrom,
            dateTo: dateTo,
            page: page,
            pageSize: pageSize
        )
        return listResponse
    }

    func machineViewingStatusCounts(
        token: String,
        keyword: String?,
        site: MachineViewingSiteValue?,
        machineType: MachineViewingMachineTypeValue?,
        dateFrom: String?,
        dateTo: String?
    ) async throws -> MachineViewingStatusCountsResponse {
        lastCounts = CountsInput(
            token: token,
            keyword: keyword,
            site: site,
            machineType: machineType,
            dateFrom: dateFrom,
            dateTo: dateTo
        )
        return countsResponse
    }

    func createMachineViewing(
        token: String,
        idempotencyKey: String,
        request: MachineViewingCreateRequest
    ) async throws -> MachineViewingResponse {
        createInput = (idempotencyKey, request)
        return viewingResponse
    }

    func updateMachineViewing(
        token: String,
        id: String,
        request: MachineViewingUpdateRequest
    ) async throws -> MachineViewingResponse {
        updateInput = (id, request)
        return viewingResponse
    }

    func transitionMachineViewingStatus(
        token: String,
        id: String,
        status: MachineViewingTransitionTargetValue,
        feedback: String?,
        cancelReason: String?
    ) async throws -> MachineViewingResponse {
        transitionInput = (id, status, feedback, cancelReason)
        return viewingResponse
    }

    func machineViewingManualNotificationText(
        token: String,
        id: String
    ) async throws -> MachineViewingManualNotificationTextResponse {
        manualResponse
    }

    func markMachineViewingManuallyNotified(token: String, id: String) async throws -> MachineViewingResponse {
        markedID = id
        return viewingResponse
    }

    func machineViewingPhotoData(token: String, assetID: String) async throws -> Data {
        photoAssetID = assetID
        return Data([9, 8])
    }

    func uploadMachineViewingPhoto(
        token: String,
        data: Data,
        fileName: String,
        mimeType: String
    ) async throws -> MachineViewingPhotoUploadResponse {
        uploadInput = (token, data, fileName, mimeType)
        return uploadResponse
    }
}

private final class FakeViewingServing: MachineViewingServing, @unchecked Sendable {
    var listHandler: ((MachineViewingListQuery) async throws -> MachineViewingPage)?
    private(set) var listQueries: [MachineViewingListQuery] = []
    private(set) var countsQueries: [MachineViewingCountsQuery] = []
    var counts = MachineViewingStatusCounts(counts: [:])

    func list(query: MachineViewingListQuery) async throws -> MachineViewingPage {
        listQueries.append(query)
        if let listHandler {
            return try await listHandler(query)
        }
        return MachineViewingPage(items: [], page: query.page, pageSize: query.pageSize, total: 0)
    }

    func statusCounts(query: MachineViewingCountsQuery) async throws -> MachineViewingStatusCounts {
        countsQueries.append(query)
        return counts
    }

    func create(request: MachineViewingCreateRequest, idempotencyKey: String) async throws -> MachineViewing {
        throw MachineViewingError.notConfigured
    }

    func update(id: String, request: MachineViewingUpdateRequest) async throws -> MachineViewing {
        throw MachineViewingError.notConfigured
    }

    func transitionStatus(
        id: String,
        status: MachineViewingTransitionTargetValue,
        feedback: String?,
        cancelReason: String?
    ) async throws -> MachineViewing {
        throw MachineViewingError.notConfigured
    }

    func manualNotificationText(id: String) async throws -> MachineViewingManualNotificationText {
        throw MachineViewingError.notConfigured
    }

    func markManuallyNotified(id: String) async throws -> MachineViewing {
        throw MachineViewingError.notConfigured
    }

    func photoData(assetID: String) async throws -> Data {
        Data()
    }

    func uploadPhoto(data: Data, fileName: String, mimeType: String) async throws -> MachineViewingPhotoUpload {
        throw MachineViewingError.notConfigured
    }
}
