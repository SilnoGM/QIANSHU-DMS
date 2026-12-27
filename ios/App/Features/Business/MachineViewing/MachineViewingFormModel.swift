import Foundation
import MachineViewing
import Observation
import SwiftUI
import UIKit

/// 看机预约照片本地准备结果（上传前的数据、文件名、MIME 与本地预览图）。
struct MachineViewingPreparedPhoto {
    let data: Data
    let fileName: String
    let mimeType: String
    let image: UIImage
}

/// 照片准备失败（直接携带用户可读文案）。
struct MachineViewingPhotoPreparationError: Error {
    let message: String

    init(_ message: String) {
        self.message = message
    }
}

/// 看机预约照片准备：已支持格式原样上传；HEIC 等格式转 JPEG 并逐级压缩到 10 MiB 内。
enum MachineViewingPhotoPreparation {
    static let maxBytes = MachineViewingLimits.photoMaxBytes

    static func prepare(_ original: Data) throws -> MachineViewingPreparedPhoto {
        if let detected = detectMimeType(original), original.count <= maxBytes, let image = UIImage(data: original) {
            let ext: String
            switch detected {
            case "image/png": ext = "png"
            case "image/webp": ext = "webp"
            default: ext = "jpg"
            }
            return MachineViewingPreparedPhoto(
                data: original,
                fileName: "viewing-\(UUID().uuidString.prefix(8).lowercased()).\(ext)",
                mimeType: detected,
                image: image
            )
        }
        guard let image = UIImage(data: original) else {
            throw MachineViewingPhotoPreparationError("所选图片格式无法识别，仅支持 JPEG、PNG、WebP")
        }
        for quality in [0.85, 0.7, 0.55, 0.4, 0.25] {
            if let data = image.jpegData(compressionQuality: quality), data.count <= maxBytes {
                return MachineViewingPreparedPhoto(
                    data: data,
                    fileName: "viewing-\(UUID().uuidString.prefix(8).lowercased()).jpg",
                    mimeType: "image/jpeg",
                    image: image
                )
            }
        }
        throw MachineViewingPhotoPreparationError("图片压缩后仍超过 10 MiB，请换一张图片")
    }

    private static func detectMimeType(_ data: Data) -> String? {
        let bytes = [UInt8](data.prefix(12))
        if bytes.count >= 3, bytes[0] == 0xFF, bytes[1] == 0xD8, bytes[2] == 0xFF {
            return "image/jpeg"
        }
        if bytes.count >= 8, bytes[0] == 0x89, bytes[1] == 0x50, bytes[2] == 0x4E, bytes[3] == 0x47 {
            return "image/png"
        }
        if bytes.count >= 12,
           bytes[0] == 0x52, bytes[1] == 0x49, bytes[2] == 0x46, bytes[3] == 0x46,
           bytes[8] == 0x57, bytes[9] == 0x45, bytes[10] == 0x42, bytes[11] == 0x50 {
            return "image/webp"
        }
        return nil
    }
}

/// 预约/编辑表单模型：草稿、校验、照片上传、幂等键与提交。
@MainActor
@Observable
final class MachineViewingFormModel {
    enum Mode {
        case create
        case edit(MachineViewing)
    }

    let mode: Mode
    let service: (any MachineViewingServing)?
    private let loadIssuerPrefix: @MainActor () async -> String?
    private let onUnauthorized: @MainActor () -> Void

    var draft: MachineViewingDraft
    private(set) var fieldErrors: [MachineViewingField: String] = [:]
    private(set) var errorMessage: String?
    private(set) var isSubmitting = false
    private(set) var isUploadingPhoto = false
    /// 新上传照片的本地预览（key 为草稿照片 id）；已有照片由照片缓存加载展示图。
    private(set) var localPreviews: [String: UIImage] = [:]
    private(set) var idempotencyKey = UUID().uuidString.lowercased()
    private var hasPrepared = false

    init(
        mode: Mode,
        service: (any MachineViewingServing)?,
        loadIssuerPrefix: @escaping @MainActor () async -> String?,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.mode = mode
        self.service = service
        self.loadIssuerPrefix = loadIssuerPrefix
        self.onUnauthorized = onUnauthorized
        let now = Date()
        switch mode {
        case .create:
            self.draft = MachineViewingLogic.createDraft(issuerPrefix: nil, now: now)
        case .edit(let record):
            self.draft = MachineViewingLogic.editDraft(record, now: now)
        }
    }

    var editingRecord: MachineViewing? {
        if case .edit(let record) = mode {
            return record
        }
        return nil
    }

    var title: String {
        editingRecord == nil ? "预约看机" : "编辑看机预约"
    }

    var submitTitle: String {
        editingRecord == nil ? "提交预约" : "保存修改"
    }

    var remainingPhotoSlots: Int {
        max(MachineViewingLimits.photoMaxCount - draft.photos.count, 0)
    }

    /// 新建时拉取出单人前缀，仅在用户尚未填写对接人时回填；失败静默忽略。
    func prepare() async {
        guard !hasPrepared else {
            return
        }
        hasPrepared = true
        guard editingRecord == nil else {
            return
        }
        if let prefix = await loadIssuerPrefix() {
            let trimmed = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty, draft.contactPerson.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                draft.contactPerson = trimmed
            }
        }
    }

    func clearFieldError(_ field: MachineViewingField) {
        fieldErrors.removeValue(forKey: field)
    }

    func selectSite(_ site: MachineViewingSite) {
        draft.site = site
        clearFieldError(.site)
    }

    func selectMachineType(_ machineType: MachineViewingMachineType) {
        draft.machineType = machineType
        clearFieldError(.machineType)
    }

    func selectMonth(_ month: Int) {
        draft.month = month
        let maxDay = MachineViewingLogic.viewingDayOptions(month: month, now: Date()).last ?? 31
        if draft.day > maxDay {
            draft.day = maxDay
        }
        clearFieldError(.appointmentTime)
    }

    func selectDay(_ day: Int) {
        draft.day = day
        clearFieldError(.appointmentTime)
    }

    func selectPeriod(_ period: MachineViewingPeriod) {
        draft.period = period
        clearFieldError(.appointmentTime)
    }

    func selectHour(_ hour: Int?) {
        draft.hour = hour
        clearFieldError(.appointmentTime)
    }

    /// 文本字段绑定：写入时同步清理该字段的旧错误。
    func textBinding(
        for keyPath: WritableKeyPath<MachineViewingDraft, String>,
        field: MachineViewingField
    ) -> Binding<String> {
        Binding(
            get: { [weak self] in
                self?.draft[keyPath: keyPath] ?? ""
            },
            set: { [weak self] newValue in
                self?.draft[keyPath: keyPath] = newValue
                self?.cleanupErrorIfNeeded(field)
            }
        )
    }

    /// 上传一张已准备好的照片；成功后追加草稿照片并保存本地预览。
    func uploadPhoto(_ prepared: MachineViewingPreparedPhoto) async -> Bool {
        guard remainingPhotoSlots > 0 else {
            fieldErrors[.photos] = "照片最多上传 \(MachineViewingLimits.photoMaxCount) 张"
            return false
        }
        guard let service else {
            fieldErrors[.photos] = MachineViewingError.notConfigured.userMessage
            return false
        }
        isUploadingPhoto = true
        defer {
            isUploadingPhoto = false
        }
        do {
            let upload = try await service.uploadPhoto(
                data: prepared.data,
                fileName: prepared.fileName,
                mimeType: prepared.mimeType
            )
            let photo = MachineViewingDraftPhoto(
                sourceMediaAssetID: upload.sourceMediaAssetID,
                canTestRun: false
            )
            draft.photos.append(photo)
            localPreviews[photo.id] = prepared.image
            clearFieldError(.photos)
            return true
        }
        catch let error as MachineViewingError {
            if error.isUnauthorized {
                onUnauthorized()
                return false
            }
            fieldErrors[.photos] = error.userMessage
            return false
        }
        catch is CancellationError {
            return false
        }
        catch {
            fieldErrors[.photos] = "照片上传失败，请重试"
            return false
        }
    }

    func removePhoto(id: String) {
        draft.photos.removeAll { $0.id == id }
        localPreviews.removeValue(forKey: id)
        clearFieldError(.photos)
    }

    /// 调整照片顺序（-1 前移，+1 后移）；越界忽略。
    func movePhoto(id: String, offset: Int) {
        guard let index = draft.photos.firstIndex(where: { $0.id == id }) else {
            return
        }
        let target = index + offset
        guard draft.photos.indices.contains(target) else {
            return
        }
        draft.photos.swapAt(index, target)
    }

    func setCanTestRun(id: String, isOn: Bool) {
        guard let index = draft.photos.firstIndex(where: { $0.id == id }) else {
            return
        }
        draft.photos[index].canTestRun = isOn
    }

    /// 提交表单：本地校验 → 创建（复用/更新幂等键）或编辑；成功返回最新记录。
    func submit() async -> MachineViewing? {
        guard !isSubmitting else {
            return nil
        }
        if isUploadingPhoto {
            fieldErrors[.photos] = "照片仍在上传中，请稍候"
            return nil
        }
        let now = Date()
        let validationErrors = MachineViewingLogic.validate(
            draft: draft,
            editing: editingRecord,
            now: now
        )
        guard validationErrors.isEmpty else {
            fieldErrors = validationErrors
            errorMessage = nil
            return nil
        }
        guard let service else {
            errorMessage = MachineViewingError.notConfigured.userMessage
            return nil
        }
        fieldErrors = [:]
        errorMessage = nil
        isSubmitting = true
        defer {
            isSubmitting = false
        }
        do {
            switch mode {
            case .create:
                guard let request = MachineViewingLogic.toCreateRequest(draft: draft) else {
                    errorMessage = "预约信息不完整，请检查后重试"
                    return nil
                }
                return try await service.create(request: request, idempotencyKey: idempotencyKey)
            case .edit(let record):
                guard let request = MachineViewingLogic.toUpdateRequest(
                    draft: draft,
                    original: record,
                    now: now
                ) else {
                    errorMessage = "预约信息不完整，请检查后重试"
                    return nil
                }
                return try await service.update(id: record.id, request: request)
            }
        }
        catch let error as MachineViewingError {
            if error.isUnauthorized {
                onUnauthorized()
                return nil
            }
            let serverFields = error.fieldErrors
            if !serverFields.isEmpty {
                fieldErrors = serverFields
            }
            errorMessage = error.userMessage
            // 新建幂等：结果未知（网络/5xx）保留同一把钥匙重试；明确失败换新钥匙。
            if case .create = mode, isKnownFailure(error) {
                idempotencyKey = UUID().uuidString.lowercased()
            }
            return nil
        }
        catch is CancellationError {
            return nil
        }
        catch {
            errorMessage = editingRecord == nil ? "预约提交失败，请重试" : "预约更新失败，请重试"
            return nil
        }
    }

    private func cleanupErrorIfNeeded(_ field: MachineViewingField) {
        fieldErrors.removeValue(forKey: field)
        errorMessage = nil
    }

    private func isKnownFailure(_ error: MachineViewingError) -> Bool {
        guard let apiError = error.apiError else {
            return false
        }
        return apiError.statusCode < 500
    }
}
