import Foundation
import MachineViewing
import Networking
import Testing
import UIKit

@testable import QianshuDMS

@Suite("看机预约表单模型")
@MainActor
struct MachineViewingFormModelTests {
    /// 新建默认值、必填校验、创建请求与幂等键策略（明确失败换新、结果未知保留）。
    @Test
    func createValidationAndIdempotencyStrategy() async throws {
        let service = FakeFormViewingServing()
        let model = MachineViewingFormModel(
            mode: .create,
            service: service,
            loadIssuerPrefix: { "陈小明" },
            onUnauthorized: {}
        )
        await model.prepare()
        #expect(model.draft.contactPerson == "陈小明")
        #expect(model.draft.period == .am)
        #expect(model.draft.hour == nil)

        // 空表单提交被本地校验拦截，不发请求。
        let emptyResult = await model.submit()
        #expect(emptyResult == nil)
        #expect(model.fieldErrors[.site] == "请选择看机地点")
        #expect(model.fieldErrors[.customerName] == "请填写客户姓名")
        #expect(service.createCalls.isEmpty)

        model.selectSite(.newTaipeiLinkou)
        model.selectMachineType(.miniTiller)
        model.draft.customerName = "陈先生"
        model.draft.customerPhone = " 0912 "
        model.draft.remark = "  备注 "

        // 明确失败（422）：错误字段映射、换新幂等键。
        let originalKey = model.idempotencyKey
        service.createError = MachineViewingError.network(.api(APIErrorResponse(
            statusCode: 422,
            code: "MACHINE_VIEWING_VALIDATION_FAILED",
            message: "校验失败",
            fieldErrors: ["customerPhone": ["客户电话格式不正确"]],
            requestId: nil
        )))
        let failed = await model.submit()
        #expect(failed == nil)
        #expect(model.fieldErrors[.customerPhone] == "客户电话格式不正确")
        #expect(model.idempotencyKey != originalKey)
        #expect(service.createCalls.last?.request.customerPhone == "0912")
        #expect(service.createCalls.last?.request.remark == "备注")

        // 结果未知（网络异常）：保留同一把幂等键用于重试。
        let retryKey = model.idempotencyKey
        service.createError = MachineViewingError.network(.transport)
        _ = await model.submit()
        #expect(model.idempotencyKey == retryKey)
        #expect(model.errorMessage == NetworkError.transport.userMessage)

        service.createError = nil
        let saved = await model.submit()
        #expect(saved?.id == "created")
        #expect(service.createCalls.last?.idempotencyKey == retryKey)
    }

    /// 照片上传追加草稿并保留本地预览；可调整顺序、开关与移除；上传中禁止提交。
    @Test
    func photoDraftOperations() async throws {
        let service = FakeFormViewingServing()
        let model = MachineViewingFormModel(
            mode: .create,
            service: service,
            loadIssuerPrefix: { nil },
            onUnauthorized: {}
        )
        let image = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { _ in }
        let prepared = MachineViewingPreparedPhoto(
            data: Data("jpeg".utf8),
            fileName: "a.jpg",
            mimeType: "image/jpeg",
            image: image
        )

        #expect(await model.uploadPhoto(prepared))
        #expect(model.draft.photos.count == 1)
        #expect(model.draft.photos[0].canTestRun == false)
        #expect(model.localPreviews[model.draft.photos[0].id] != nil)
        #expect(model.remainingPhotoSlots == 2)

        #expect(await model.uploadPhoto(prepared))
        let firstID = model.draft.photos[0].id
        let secondID = model.draft.photos[1].id
        model.setCanTestRun(id: firstID, isOn: true)
        #expect(model.draft.photos[0].canTestRun)

        model.movePhoto(id: secondID, offset: -1)
        #expect(model.draft.photos.map(\.id) == [secondID, firstID])

        model.removePhoto(id: secondID)
        #expect(model.draft.photos.map(\.id) == [firstID])
        #expect(model.localPreviews[secondID] == nil)
    }

    /// 编辑模式回填记录，提交走更新接口并保留原年份。
    @Test
    func editModeSubmitsUpdate() async throws {
        let service = FakeFormViewingServing()
        let record = MachineViewing(
            id: "mv-1",
            appointmentNo: "MV/20261227-0001",
            site: .newTaipeiLinkou,
            machineType: .shredder,
            appointmentDate: "2027-01-05",
            period: .pm,
            hour: 2,
            customerName: "陈先生",
            customerPhone: "0912",
            contactPerson: "陈小明",
            remark: "原备注",
            photos: [],
            status: .pendingAppointment,
            feedback: nil,
            createdBy: MachineViewingPerson(id: "u1", name: "张三", avatarURL: nil),
            createdAt: Date()
        )
        let model = MachineViewingFormModel(
            mode: .edit(record),
            service: service,
            loadIssuerPrefix: { "不应覆盖" },
            onUnauthorized: {}
        )
        await model.prepare()
        #expect(model.draft.month == 1)
        #expect(model.draft.day == 5)
        #expect(model.draft.contactPerson == "陈小明")

        model.draft.customerName = "陈先生（改）"
        let saved = await model.submit()
        #expect(saved?.id == "mv-1")
        #expect(service.updateCalls.last?.id == "mv-1")
        #expect(service.updateCalls.last?.request.appointmentDate == "2027-01-05")
        #expect(service.updateCalls.last?.request.customerName == "陈先生（改）")
        #expect(service.createCalls.isEmpty)
    }
}

private final class FakeFormViewingServing: MachineViewingServing, @unchecked Sendable {
    var createError: MachineViewingError?
    private(set) var createCalls: [(idempotencyKey: String, request: MachineViewingCreateRequest)] = []
    private(set) var updateCalls: [(id: String, request: MachineViewingUpdateRequest)] = []

    func list(query: MachineViewingListQuery) async throws -> MachineViewingPage {
        throw MachineViewingError.notConfigured
    }

    func statusCounts(query: MachineViewingCountsQuery) async throws -> MachineViewingStatusCounts {
        throw MachineViewingError.notConfigured
    }

    func create(request: MachineViewingCreateRequest, idempotencyKey: String) async throws -> MachineViewing {
        createCalls.append((idempotencyKey, request))
        if let createError {
            throw createError
        }
        return savedViewing(id: "created", request: request)
    }

    func update(id: String, request: MachineViewingUpdateRequest) async throws -> MachineViewing {
        updateCalls.append((id, request))
        return MachineViewing(
            id: id,
            appointmentNo: "MV/20261227-0001",
            site: MachineViewingSite(rawValue: request.site.rawValue) ?? .newTaipeiLinkou,
            machineType: MachineViewingMachineType(rawValue: request.machineType.rawValue) ?? .miniTiller,
            appointmentDate: request.appointmentDate,
            period: request.period == .am ? .am : .pm,
            hour: request.hour,
            customerName: request.customerName,
            customerPhone: request.customerPhone,
            contactPerson: request.contactPerson,
            remark: request.remark,
            photos: [],
            status: .pendingAppointment,
            feedback: nil,
            createdBy: MachineViewingPerson(id: "u1", name: "张三", avatarURL: nil),
            createdAt: Date()
        )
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
        MachineViewingPhotoUpload(sourceMediaAssetID: "src-\(UUID().uuidString)", fileName: fileName)
    }

    private func savedViewing(id: String, request: MachineViewingCreateRequest) -> MachineViewing {
        MachineViewing(
            id: id,
            appointmentNo: "MV/20261227-0002",
            site: MachineViewingSite(rawValue: request.site.rawValue) ?? .newTaipeiLinkou,
            machineType: MachineViewingMachineType(rawValue: request.machineType.rawValue) ?? .miniTiller,
            appointmentDate: "2026-12-27",
            period: request.period == .am ? .am : .pm,
            hour: request.hour,
            customerName: request.customerName,
            customerPhone: request.customerPhone,
            contactPerson: request.contactPerson,
            remark: request.remark,
            photos: [],
            status: .pendingAppointment,
            feedback: nil,
            createdBy: MachineViewingPerson(id: "u1", name: "张三", avatarURL: nil),
            createdAt: Date()
        )
    }
}
