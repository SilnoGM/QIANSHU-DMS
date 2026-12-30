import Foundation
import Observation
import PurchaseShipments
import UIKit

/// 木架提报表单字段（用于定位行内校验错误）。
enum PackagingFormField: Hashable {
    case packagingType
    case vendor
    case amount
    case packagingImage
    case quotationImage
    case remark
    case recipients
}

/// 木架提报截图槽位。
enum PackagingImageSlot: Hashable {
    case packaging
    case quotation
}

/// 已选择并预处理完成的截图草稿。
struct PackagingImageDraft {
    let id: UUID
    let prepared: SalesOrderPreparedImage
    var mediaAssetID: String?
}

/// OTHER 厂商单个收款方式草稿（支付宝/微信可独立开关）。
struct PackagingRecipientDraft: Identifiable {
    var method: PackagingRecipientMethod
    var isEnabled: Bool
    var recipientName: String
    var qrMediaAssetID: String?
    var qrPreviewData: Data?
    var isUploadingQR: Bool
    var qrError: String?
    var nameError: String?
    var qrRequiredError: String?

    var id: String { method.rawValue }
}

/// 通过本地校验的表单快照（图片媒体资产标识尚未上传）。
private struct ValidatedPackagingForm {
    let packagingType: String
    let vendor: PackagingCostVendor
    let amount: String
    let remark: String?
    let recipients: [PackagingRecipientSubmission]?
    let packagingImage: PackagingImageDraft
    let quotationImage: PackagingImageDraft
}

/// 创建木架提报的冻结快照：结果未知时必须原键原快照重发。
private struct FrozenPackagingSubmission {
    let idempotencyKey: String
    let submission: PackagingCostSubmission
}

/// 木架提报抽屉模型：上下文/历史记录检查、待付款金额修改、提报表单、收款资料、
/// 截图上传与创建幂等状态机。
///
/// 历史记录存在时必须先核对并确认继续；金额修改保存成功后重新读取上下文，失败或
/// 结果未知时要求先重新加载最新状态；创建提报在结果未知时冻结原请求与原幂等键，
/// 只允许「重试确认」，禁止改金额、换截图或换键重发。
@MainActor
@Observable
final class PackagingCostModel {
    let target: PackagingCostTarget
    let service: (any PackagingCostsServing)?
    let webBaseURL: URL?
    private let onUnauthorized: @MainActor () -> Void

    // MARK: - 上下文与历史提报

    private(set) var context: PackagingCostShipmentContext?
    private(set) var isLoadingContext = false
    private(set) var contextErrorMessage: String?
    private(set) var historyConfirmed = false
    private(set) var selectedRecordID: String?
    private(set) var isEditingAmount = false
    private(set) var historyAmountInput = ""
    private(set) var historyAmountError: String?
    private(set) var isSavingAmount = false
    private(set) var historyErrorMessage: String?
    private(set) var historyNeedsReload = false
    private(set) var historySuccessMessage: String?

    // MARK: - 表单

    private(set) var selectedPackagingType: String?
    private(set) var selectedVendor: PackagingCostVendor?
    private(set) var amountInput = ""
    private(set) var remark = ""
    private(set) var packagingImage: PackagingImageDraft?
    private(set) var quotationImage: PackagingImageDraft?
    private(set) var recipientDrafts: [PackagingRecipientDraft]
    private(set) var fieldErrors: [PackagingFormField: String] = [:]
    private(set) var submitError: String?
    private(set) var isSubmitting = false
    private(set) var isOutcomeUnknown = false
    private(set) var uploadingImageSlot: PackagingImageSlot?
    private(set) var completionMessage: String?

    // MARK: - 包装类型与诚信木箱收款资料

    private(set) var packagingTypes: [PackagingTypeOption] = []
    private(set) var isLoadingPackagingTypes = false
    private(set) var packagingTypesErrorMessage: String?
    private(set) var vendorProfile: PackagingPaymentProfile?
    private(set) var isLoadingVendorProfile = false
    private(set) var vendorProfileErrorMessage: String?

    private var hasStarted = false
    private var hasLoadedPackagingTypes = false
    private var contextGeneration = 0
    private var vendorProfileGeneration = 0
    private var recipientUploadGeneration = 0
    private var uploadedMediaIDs: [UUID: String] = [:]
    private var frozen: FrozenPackagingSubmission?

    init(
        target: PackagingCostTarget,
        service: (any PackagingCostsServing)?,
        webBaseURL: URL?,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.target = target
        self.service = service
        self.webBaseURL = webBaseURL
        self.onUnauthorized = onUnauthorized
        self.recipientDrafts = PackagingRecipientMethod.allCases.map { method in
            PackagingRecipientDraft(
                method: method,
                isEnabled: false,
                recipientName: "",
                qrMediaAssetID: nil,
                qrPreviewData: nil,
                isUploadingQR: false,
                qrError: nil,
                nameError: nil,
                qrRequiredError: nil
            )
        }
    }

    // MARK: - 计算属性

    /// 已有提报记录（按服务端排序）。
    var existingRequests: [PackagingRequestSummary] {
        context?.existingRequests ?? []
    }

    /// 当前是否展示历史记录确认步骤。
    var showsHistoryStep: Bool {
        guard context != nil, contextErrorMessage == nil else { return false }
        return !existingRequests.isEmpty && !historyConfirmed
    }

    /// 当前是否展示提报表单步骤。
    var showsFormStep: Bool {
        guard context != nil, contextErrorMessage == nil else { return false }
        return existingRequests.isEmpty || historyConfirmed
    }

    /// 上下文是否允许新增提报（可提报且归属人已记录）。
    var canContinueCreate: Bool {
        guard let context, contextErrorMessage == nil, !isLoadingContext else { return false }
        return PackagingCostLogic.canCreate(in: context)
    }

    /// 不可继续提报提示（无则 nil）。
    var unavailableHint: String? {
        guard let context else { return nil }
        return PackagingCostLogic.unavailableMessage(for: context)
    }

    /// 当前选中的历史提报记录。
    var selectedRecord: PackagingRequestSummary? {
        guard let selectedRecordID else { return nil }
        return existingRequests.first { $0.id == selectedRecordID }
    }

    /// 选中记录是否满足修改金额前置条件（不要求尚未进入编辑态）。
    var canEditSelectedRecord: Bool {
        guard context != nil,
              contextErrorMessage == nil,
              !isLoadingContext,
              !isSavingAmount,
              !historyNeedsReload,
              let record = selectedRecord
        else {
            return false
        }
        return PackagingCostLogic.canEditAmount(record: record)
    }

    /// 是否可点击「修改金额」。
    var canStartEditingAmount: Bool {
        canEditSelectedRecord && !isEditingAmount
    }

    /// 历史弹窗底部提示文案。
    var historyHintText: String {
        guard let record = selectedRecord else {
            return "选中提报后可修改待付款金额，或继续新增提报。"
        }
        switch record.status {
        case .paid: return "该提报已支付，金额不可修改。"
        case .cancelled: return "该提报已取消，金额不可修改。"
        case .pendingPayment: return "选中提报后可修改待付款金额，或继续新增提报。"
        }
    }

    /// 当前选中的包装类型展示名。
    var selectedPackagingTypeLabel: String? {
        guard let selectedPackagingType else { return nil }
        return packagingTypes.first { $0.value == selectedPackagingType }?.label
            ?? selectedPackagingType
    }

    /// 表单是否锁定（提交中或结果未知）。
    var isFormLocked: Bool {
        isSubmitting || isOutcomeUnknown
    }

    /// 诚信木箱固定收款资料是否已就绪。
    var isVendorProfileReady: Bool {
        PackagingCostLogic.vendorProfileIsReady(vendorProfile)
    }

    /// 是否有收款码正在上传（上传中禁止提交）。
    var isUploadingRecipientQR: Bool {
        recipientDrafts.contains { $0.isUploadingQR }
    }

    /// 提交按钮是否可点击（结果未知时允许原键重试确认）。
    var canSubmitForm: Bool {
        if isSubmitting { return false }
        if isOutcomeUnknown { return true }
        guard let context,
              contextErrorMessage == nil,
              !isLoadingContext,
              PackagingCostLogic.canCreate(in: context)
        else {
            return false
        }
        if selectedVendor == .chengxin && !isVendorProfileReady {
            return false
        }
        if isUploadingRecipientQR {
            return false
        }
        return true
    }

    /// 提交按钮标题。
    var submitButtonTitle: String {
        isOutcomeUnknown ? "重试确认" : "提交提报"
    }

    /// 抽屉关闭按钮/取消按钮是否禁用。
    var isDismissDisabled: Bool {
        isSubmitting || isOutcomeUnknown
    }

    /// 按槽位读取已选截图。
    func imageDraft(for slot: PackagingImageSlot) -> PackagingImageDraft? {
        switch slot {
        case .packaging: packagingImage
        case .quotation: quotationImage
        }
    }

    /// 按槽位查询行内错误。
    func imageError(for slot: PackagingImageSlot) -> String? {
        fieldErrors[slot == .packaging ? .packagingImage : .quotationImage]
    }

    /// 查询表单字段错误。
    func error(for field: PackagingFormField) -> String? {
        fieldErrors[field]
    }

    /// 查询单个收款方式草稿。
    func recipientDraft(for method: PackagingRecipientMethod) -> PackagingRecipientDraft? {
        recipientDrafts.first { $0.method == method }
    }

    // MARK: - 上下文加载

    /// 首次进入加载货件上下文。
    func loadInitialIfNeeded() async {
        guard !hasStarted else { return }
        hasStarted = true
        await loadContext(preserveSuccessNotice: false)
    }

    /// 重新加载货件上下文与历史记录（重置新增确认与金额编辑状态）。
    func retryContext() async {
        await loadContext(preserveSuccessNotice: false)
    }

    private func loadContext(preserveSuccessNotice: Bool) async {
        guard let service else {
            context = nil
            contextErrorMessage = ShipmentError.notConfigured.userMessage
            isLoadingContext = false
            return
        }
        contextGeneration += 1
        let generation = contextGeneration
        isLoadingContext = true
        contextErrorMessage = nil
        do {
            let loaded = try await service.shipmentContext(shipmentID: target.shipmentID)
            guard generation == contextGeneration else { return }
            isLoadingContext = false
            context = loaded
            historyConfirmed = false
            if !preserveSuccessNotice {
                historySuccessMessage = nil
            }
            resetHistoryEditor(records: loaded.existingRequests)
        }
        catch is CancellationError {
            guard generation == contextGeneration else { return }
            isLoadingContext = false
        }
        catch {
            guard generation == contextGeneration else { return }
            isLoadingContext = false
            if let shipmentError = error as? ShipmentError, shipmentError.isUnauthorized {
                onUnauthorized()
                return
            }
            contextErrorMessage = message(for: error, fallback: "货件或销售来源加载失败，请重试。")
        }
    }

    private func resetHistoryEditor(records: [PackagingRequestSummary]) {
        if !records.contains(where: { $0.id == selectedRecordID }) {
            selectedRecordID = records.first { $0.status == .pendingPayment }?.id
                ?? records.first?.id
        }
        isEditingAmount = false
        historyAmountInput = ""
        historyAmountError = nil
        isSavingAmount = false
        historyErrorMessage = nil
        historyNeedsReload = false
    }

    // MARK: - 历史记录与金额修改

    /// 确认核对历史提报后继续填写新增表单。
    func confirmContinueCreate() {
        guard canContinueCreate else { return }
        historyConfirmed = true
    }

    /// 选中一条历史提报记录（编辑或保存中禁止切换）。
    func selectRecord(_ id: String) {
        guard !isSavingAmount, !isEditingAmount else { return }
        guard existingRequests.contains(where: { $0.id == id }) else { return }
        if selectedRecordID != id {
            selectedRecordID = id
            historySuccessMessage = nil
        }
        historyAmountError = nil
        historyErrorMessage = nil
    }

    /// 开始修改选中待付款提报的金额。
    func startEditingAmount() {
        guard canStartEditingAmount, let record = selectedRecord else { return }
        isEditingAmount = true
        historyAmountInput = PackagingCostLogic.formatAmount(record.amount)
        historyAmountError = nil
        historyErrorMessage = nil
        historySuccessMessage = nil
    }

    /// 取消当前金额编辑。
    func cancelEditingAmount() {
        guard !isSavingAmount else { return }
        isEditingAmount = false
        historyAmountInput = ""
        historyAmountError = nil
        historyErrorMessage = nil
    }

    /// 更新金额编辑输入并清除旧校验错误。
    func updateHistoryAmountInput(_ value: String) {
        guard !isSavingAmount, !historyNeedsReload else { return }
        historyAmountInput = value
        if historyAmountError != nil {
            historyAmountError = nil
        }
    }

    /// 保存待付款提报金额；成功后重新读取上下文，失败或结果未知时要求先重新加载。
    func saveAmount() async {
        guard isEditingAmount, canEditSelectedRecord, let record = selectedRecord else { return }
        guard let normalized = PackagingCostLogic.normalizePositiveMoney(historyAmountInput) else {
            historyAmountError = "请输入大于 0 且最多两位小数的金额"
            return
        }
        guard let service else {
            historyErrorMessage = ShipmentError.notConfigured.userMessage
            historyNeedsReload = true
            return
        }
        isSavingAmount = true
        historyErrorMessage = nil
        historyAmountError = nil
        do {
            _ = try await service.updateAmount(
                requestID: record.id,
                amount: normalized,
                expectedVersion: record.version
            )
            isSavingAmount = false
            isEditingAmount = false
            historyAmountInput = ""
            historyNeedsReload = true
            historySuccessMessage = "提报金额已修改"
            // Web 保存后立即重读上下文，避免沿用保存前版本再次修改。
            await loadContext(preserveSuccessNotice: true)
        }
        catch is CancellationError {
            isSavingAmount = false
        }
        catch {
            isSavingAmount = false
            if let shipmentError = error as? ShipmentError, shipmentError.isUnauthorized {
                onUnauthorized()
                return
            }
            historyErrorMessage = message(for: error, fallback: "保存金额失败，请稍后重试")
            // 网络中断可能已保存，冲突也需先读取最新付款状态与金额。
            historyNeedsReload = true
        }
    }

    /// 重新加载历史提报（金额修改失败/结果未知或保存成功后重读失败时使用）。
    func reloadHistory() async {
        guard !isSavingAmount else { return }
        await loadContext(preserveSuccessNotice: false)
    }

    // MARK: - 包装类型与厂商收款资料

    /// 进入表单时按需加载包装类型字典。
    func loadPackagingTypesIfNeeded() async {
        guard !hasLoadedPackagingTypes, !isLoadingPackagingTypes else { return }
        await reloadPackagingTypes()
    }

    /// 重试加载包装类型字典。
    func reloadPackagingTypes() async {
        guard let service else {
            packagingTypesErrorMessage = ShipmentError.notConfigured.userMessage
            return
        }
        isLoadingPackagingTypes = true
        packagingTypesErrorMessage = nil
        do {
            let items = try await service.packagingTypeOptions()
            packagingTypes = items
            hasLoadedPackagingTypes = true
            isLoadingPackagingTypes = false
        }
        catch is CancellationError {
            isLoadingPackagingTypes = false
        }
        catch {
            isLoadingPackagingTypes = false
            hasLoadedPackagingTypes = false
            if let shipmentError = error as? ShipmentError, shipmentError.isUnauthorized {
                onUnauthorized()
                return
            }
            packagingTypesErrorMessage = message(for: error, fallback: "包装类型加载失败，请重试")
        }
    }

    /// 选择包装类型。
    func selectPackagingType(_ value: String) {
        guard !isFormLocked else { return }
        selectedPackagingType = value
        clearFormError(.packagingType)
        clearSubmitErrorForEditing()
    }

    /// 选择包装厂商：切换厂商时重置并重新加载诚信木箱固定收款资料。
    func selectVendor(_ vendor: PackagingCostVendor) async {
        guard !isFormLocked else { return }
        guard selectedVendor != vendor else { return }
        selectedVendor = vendor
        clearFormError(.vendor)
        clearSubmitErrorForEditing()
        recipientUploadGeneration += 1
        resetRecipientUploadState()
        resetVendorProfile()
        if vendor == .chengxin {
            await loadVendorProfile()
        }
    }

    /// 加载/重试诚信木箱固定收款资料。
    func loadVendorProfile() async {
        guard selectedVendor == .chengxin else { return }
        vendorProfileGeneration += 1
        let generation = vendorProfileGeneration
        vendorProfile = nil
        vendorProfileErrorMessage = nil
        isLoadingVendorProfile = true
        guard let service else {
            isLoadingVendorProfile = false
            vendorProfileErrorMessage = ShipmentError.notConfigured.userMessage
            return
        }
        do {
            let loaded = try await service.vendorProfile()
            guard generation == vendorProfileGeneration, selectedVendor == .chengxin else { return }
            vendorProfile = loaded
            isLoadingVendorProfile = false
        }
        catch is CancellationError {
            guard generation == vendorProfileGeneration else { return }
            isLoadingVendorProfile = false
        }
        catch {
            guard generation == vendorProfileGeneration, selectedVendor == .chengxin else { return }
            isLoadingVendorProfile = false
            if let shipmentError = error as? ShipmentError, shipmentError.isUnauthorized {
                onUnauthorized()
                return
            }
            vendorProfileErrorMessage = message(for: error, fallback: "收款资料暂不可用")
        }
    }

    /// 重试加载诚信木箱收款资料。
    func retryVendorProfile() async {
        await loadVendorProfile()
    }

    private func resetVendorProfile() {
        vendorProfileGeneration += 1
        vendorProfile = nil
        vendorProfileErrorMessage = nil
        isLoadingVendorProfile = false
    }

    private func resetRecipientUploadState() {
        for index in recipientDrafts.indices {
            recipientDrafts[index].isUploadingQR = false
            recipientDrafts[index].qrError = nil
        }
    }

    /// 读取诚信木箱收款码图片内容。
    func loadRecipientImageData(mediaAssetID: String) async throws -> Data {
        guard let service else {
            throw ShipmentError.notConfigured
        }
        return try await service.recipientImageData(mediaAssetID: mediaAssetID)
    }

    // MARK: - 表单输入

    /// 更新费用金额输入。
    func updateAmountInput(_ value: String) {
        guard !isFormLocked else { return }
        amountInput = value
        clearFormError(.amount)
        clearSubmitErrorForEditing()
    }

    /// 更新备注输入。
    func updateRemark(_ value: String) {
        guard !isFormLocked else { return }
        remark = value
        clearFormError(.remark)
        clearSubmitErrorForEditing()
    }

    /// 选择并预处理截图（HEIC 自动转 JPEG 并按 10 MiB 压缩）。
    func selectImage(slot: PackagingImageSlot, data: Data) {
        guard !isFormLocked else { return }
        let prepared: SalesOrderPreparedImage
        do {
            guard !data.isEmpty else {
                throw SalesOrderImagePreparationError("图片内容不能为空")
            }
            prepared = try SalesOrderImagePreparation.prepare(data)
        }
        catch let error as SalesOrderImagePreparationError {
            setImageError(slot, message: packagingImageErrorMessage(error.message))
            return
        }
        catch {
            setImageError(slot, message: PackagingCostFormError.previewFailed.message)
            return
        }
        var draft = PackagingImageDraft(id: UUID(), prepared: prepared, mediaAssetID: nil)
        draft.mediaAssetID = uploadedMediaIDs[draft.id]
        switch slot {
        case .packaging: packagingImage = draft
        case .quotation: quotationImage = draft
        }
        clearFormError(slot == .packaging ? .packagingImage : .quotationImage)
        clearSubmitErrorForEditing()
    }

    /// 移除已选截图。
    func removeImage(slot: PackagingImageSlot) {
        guard !isFormLocked else { return }
        switch slot {
        case .packaging: packagingImage = nil
        case .quotation: quotationImage = nil
        }
        clearFormError(slot == .packaging ? .packagingImage : .quotationImage)
        clearSubmitErrorForEditing()
    }

    private func setImageError(_ slot: PackagingImageSlot, message: String) {
        fieldErrors[slot == .packaging ? .packagingImage : .quotationImage] = message
    }

    /// 切换 OTHER 厂商收款方式开关；关闭时清空该方式输入（与 Web 编辑器一致）。
    func setRecipientEnabled(_ method: PackagingRecipientMethod, enabled: Bool) {
        guard !isFormLocked, selectedVendor == .other else { return }
        guard let index = recipientDrafts.firstIndex(where: { $0.method == method }) else { return }
        guard recipientDrafts[index].isEnabled != enabled else { return }
        recipientDrafts[index].isEnabled = enabled
        if !enabled {
            recipientDrafts[index].recipientName = ""
            recipientDrafts[index].qrMediaAssetID = nil
            recipientDrafts[index].qrPreviewData = nil
            recipientDrafts[index].isUploadingQR = false
            recipientDrafts[index].qrError = nil
        }
        recipientDrafts[index].nameError = nil
        recipientDrafts[index].qrRequiredError = nil
        clearFormError(.recipients)
        clearSubmitErrorForEditing()
    }

    /// 更新收款人姓名输入。
    func updateRecipientName(_ method: PackagingRecipientMethod, value: String) {
        guard !isFormLocked, let index = recipientDrafts.firstIndex(where: { $0.method == method }) else {
            return
        }
        recipientDrafts[index].recipientName = value
        recipientDrafts[index].nameError = nil
        clearFormError(.recipients)
        clearSubmitErrorForEditing()
    }

    /// 上传 OTHER 厂商收款码；失败时保留旧收款码并就地提示。
    func uploadRecipientQR(method: PackagingRecipientMethod, data: Data) async {
        guard !isFormLocked, selectedVendor == .other else { return }
        guard let index = recipientDrafts.firstIndex(where: { $0.method == method }),
              recipientDrafts[index].isEnabled
        else {
            return
        }
        guard !recipientDrafts[index].isUploadingQR else { return }
        guard !data.isEmpty else {
            recipientDrafts[index].qrError = "图片不能为空，且不能超过 10 MB。"
            return
        }
        let prepared: SalesOrderPreparedImage
        do {
            prepared = try SalesOrderImagePreparation.prepare(data)
        }
        catch let error as SalesOrderImagePreparationError {
            recipientDrafts[index].qrError = recipientImageErrorMessage(error.message)
            return
        }
        catch {
            recipientDrafts[index].qrError = "请选择 JPG、PNG 或 WebP 图片。"
            return
        }
        guard let service else {
            recipientDrafts[index].qrError = ShipmentError.notConfigured.userMessage
            return
        }
        recipientUploadGeneration += 1
        let generation = recipientUploadGeneration
        recipientDrafts[index].isUploadingQR = true
        recipientDrafts[index].qrError = nil
        defer {
            if let current = recipientDrafts.firstIndex(where: { $0.method == method }),
               generation == recipientUploadGeneration
            {
                recipientDrafts[current].isUploadingQR = false
            }
        }
        do {
            let uploaded = try await service.uploadRecipientImage(
                data: prepared.data,
                fileName: prepared.fileName,
                mimeType: prepared.mimeType
            )
            guard generation == recipientUploadGeneration,
                  selectedVendor == .other,
                  let current = recipientDrafts.firstIndex(where: { $0.method == method }),
                  recipientDrafts[current].isEnabled
            else {
                return
            }
            recipientDrafts[current].qrMediaAssetID = uploaded.mediaAssetID
            recipientDrafts[current].qrPreviewData = prepared.data
            recipientDrafts[current].qrError = nil
            recipientDrafts[current].qrRequiredError = nil
            clearFormError(.recipients)
            clearSubmitErrorForEditing()
        }
        catch is CancellationError {
            return
        }
        catch {
            guard generation == recipientUploadGeneration,
                  let current = recipientDrafts.firstIndex(where: { $0.method == method })
            else {
                return
            }
            if let shipmentError = error as? ShipmentError, shipmentError.isUnauthorized {
                onUnauthorized()
                return
            }
            recipientDrafts[current].qrError = message(for: error, fallback: "收款码上传失败，请重试。")
        }
    }

    /// 记录收款码选图读取失败（保留原收款码，仅就地提示）。
    func reportRecipientQRPickFailure(_ method: PackagingRecipientMethod) {
        guard !isFormLocked, let index = recipientDrafts.firstIndex(where: { $0.method == method }) else {
            return
        }
        recipientDrafts[index].qrError = "无法读取所选图片，请重试"
    }

    /// 移除已上传的收款码。
    func removeRecipientQR(method: PackagingRecipientMethod) {
        guard !isFormLocked, let index = recipientDrafts.firstIndex(where: { $0.method == method }) else {
            return
        }
        recipientDrafts[index].qrMediaAssetID = nil
        recipientDrafts[index].qrPreviewData = nil
        recipientDrafts[index].qrError = nil
        recipientDrafts[index].qrRequiredError = nil
        clearFormError(.recipients)
        clearSubmitErrorForEditing()
    }

    // MARK: - 提交

    /// 提交提报：首次提交校验并上传截图后冻结幂等键；结果未知时仅原快照重试确认。
    func submit() async {
        guard !isSubmitting else { return }
        guard let service else {
            submitError = ShipmentError.notConfigured.userMessage
            return
        }
        if let frozen {
            await sendFrozen(frozen, service: service)
            return
        }
        guard let context, contextErrorMessage == nil, PackagingCostLogic.canCreate(in: context) else {
            submitError = unavailableHint ?? PackagingUnavailableReason.invalidShipment.message
            return
        }
        guard let validated = validateForm() else {
            return
        }
        if validated.vendor == .chengxin && !isVendorProfileReady {
            submitError = "诚信木箱尚未配置收款方式，请管理员在收款资料配置中补充。"
            return
        }
        isSubmitting = true
        submitError = nil
        do {
            let packagingMediaID = try await ensureUploaded(
                slot: .packaging,
                draft: validated.packagingImage,
                service: service
            )
            let quotationMediaID = try await ensureUploaded(
                slot: .quotation,
                draft: validated.quotationImage,
                service: service
            )
            uploadingImageSlot = nil
            let submission = PackagingCostSubmission(
                shipmentID: target.shipmentID,
                packagingType: validated.packagingType,
                packagingVendor: validated.vendor,
                amount: validated.amount,
                packagingImageMediaAssetID: packagingMediaID,
                quotationImageMediaAssetID: quotationMediaID,
                remark: validated.remark,
                paymentRecipients: validated.vendor == .other ? validated.recipients : nil
            )
            let frozen = FrozenPackagingSubmission(
                idempotencyKey: UUID().uuidString.lowercased(),
                submission: submission
            )
            self.frozen = frozen
            await sendFrozen(frozen, service: service)
        }
        catch is CancellationError {
            uploadingImageSlot = nil
            isSubmitting = false
        }
        catch {
            uploadingImageSlot = nil
            isSubmitting = false
            if let shipmentError = error as? ShipmentError, shipmentError.isUnauthorized {
                onUnauthorized()
                return
            }
            submitError = message(for: error, fallback: "费用提报未完成")
        }
    }

    private func ensureUploaded(
        slot: PackagingImageSlot,
        draft: PackagingImageDraft,
        service: any PackagingCostsServing
    ) async throws -> String {
        if let cached = uploadedMediaIDs[draft.id] {
            return cached
        }
        uploadingImageSlot = slot
        let uploaded = try await service.uploadPackagingImage(
            data: draft.prepared.data,
            fileName: draft.prepared.fileName,
            mimeType: draft.prepared.mimeType
        )
        uploadedMediaIDs[draft.id] = uploaded.mediaAssetID
        return uploaded.mediaAssetID
    }

    private func sendFrozen(
        _ frozen: FrozenPackagingSubmission,
        service: any PackagingCostsServing
    ) async {
        isSubmitting = true
        submitError = nil
        do {
            let request = try await service.createRequest(
                idempotencyKey: frozen.idempotencyKey,
                submission: frozen.submission
            )
            self.frozen = nil
            isOutcomeUnknown = false
            isSubmitting = false
            uploadingImageSlot = nil
            submitError = nil
            completionMessage = copyPaymentRequest(request)
        }
        catch is CancellationError {
            isSubmitting = false
            uploadingImageSlot = nil
        }
        catch {
            isSubmitting = false
            uploadingImageSlot = nil
            if let shipmentError = error as? ShipmentError {
                if shipmentError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                if shipmentError.isOutcomeUnknown {
                    // 连接中断可能发生在服务端保存之后；冻结原快照，不能换键或修改金额再提交。
                    isOutcomeUnknown = true
                    submitError = shipmentError.userMessage
                    return
                }
            }
            self.frozen = nil
            isOutcomeUnknown = false
            submitError = message(for: error, fallback: "费用提报未完成")
        }
    }

    private func copyPaymentRequest(_ request: PackagingCreatedRequest) -> String {
        guard let text = PackagingCostLogic.buildPaymentText(request: request, webBaseURL: webBaseURL) else {
            return "费用提报成功，当前环境未配置 Web 地址，无法复制付款申请"
        }
        UIPasteboard.general.string = text
        return "费用提报成功，付款申请已复制到剪贴板"
    }

    // MARK: - 校验

    private func validateForm() -> ValidatedPackagingForm? {
        var errors: [PackagingFormField: String] = [:]
        let packagingType = selectedPackagingType?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if packagingType.isEmpty {
            errors[.packagingType] = PackagingCostFormError.requiredPackagingType.message
        }

        let vendor = selectedVendor
        if vendor == nil {
            errors[.vendor] = PackagingCostFormError.requiredVendor.message
        }

        let amountTrimmed = amountInput.trimmingCharacters(in: .whitespacesAndNewlines)
        var normalizedAmount: String?
        if amountTrimmed.isEmpty {
            errors[.amount] = PackagingCostFormError.requiredAmount.message
        }
        else if let normalized = PackagingCostLogic.normalizePositiveMoney(amountTrimmed) {
            normalizedAmount = normalized
        }
        else {
            errors[.amount] = PackagingCostFormError.invalidAmount.message
        }

        if packagingImage == nil {
            errors[.packagingImage] = PackagingCostFormError.requiredImages.message
        }
        if quotationImage == nil {
            errors[.quotationImage] = PackagingCostFormError.requiredImages.message
        }

        if !PackagingCostLogic.isRemarkValid(remark) {
            errors[.remark] = PackagingCostFormError.remarkTooLong.message
        }

        var recipientSubmissions: [PackagingRecipientSubmission]?
        if vendor == .other {
            let enabledIndices = recipientDrafts.indices.filter { recipientDrafts[$0].isEnabled }
            if enabledIndices.isEmpty {
                errors[.recipients] = PackagingRecipientFieldError.required.message
            }
            else {
                for index in enabledIndices {
                    recipientDrafts[index].nameError = nil
                    recipientDrafts[index].qrRequiredError = nil
                    if !PackagingCostLogic.isValidRecipientName(recipientDrafts[index].recipientName) {
                        recipientDrafts[index].nameError = PackagingRecipientFieldError.recipientName.message
                        errors[.recipients] = PackagingRecipientFieldError.recipientName.message
                    }
                    if !PackagingCostLogic.hasRecipientQR(recipientDrafts[index].qrMediaAssetID) {
                        recipientDrafts[index].qrRequiredError = PackagingRecipientFieldError.qrRequired.message
                        errors[.recipients] = errors[.recipients] ?? PackagingRecipientFieldError.qrRequired.message
                    }
                }
                if errors[.recipients] == nil {
                    let inputs = recipientDrafts.map { draft in
                        PackagingRecipientEditorInput(
                            paymentMethod: draft.method,
                            isEnabled: draft.isEnabled,
                            recipientName: draft.recipientName,
                            qrMediaAssetID: draft.qrMediaAssetID
                        )
                    }
                    let normalized = PackagingCostLogic.normalizedRecipients(inputs).map { item in
                        PackagingRecipientSubmission(
                            paymentMethod: item.paymentMethod,
                            recipientName: item.recipientName,
                            qrMediaAssetID: item.qrMediaAssetID
                        )
                    }
                    if normalized.isEmpty {
                        errors[.recipients] = PackagingRecipientFieldError.required.message
                    }
                    else {
                        recipientSubmissions = normalized
                    }
                }
            }
        }

        fieldErrors = errors
        guard errors.isEmpty,
              let vendor,
              let normalizedAmount,
              let packagingImage,
              let quotationImage
        else {
            return nil
        }
        let trimmedRemark = remark.trimmingCharacters(in: .whitespacesAndNewlines)
        return ValidatedPackagingForm(
            packagingType: packagingType,
            vendor: vendor,
            amount: normalizedAmount,
            remark: trimmedRemark.isEmpty ? nil : trimmedRemark,
            recipients: vendor == .other ? recipientSubmissions : nil,
            packagingImage: packagingImage,
            quotationImage: quotationImage
        )
    }

    private func clearFormError(_ field: PackagingFormField) {
        fieldErrors[field] = nil
    }

    private func clearSubmitErrorForEditing() {
        guard !isSubmitting, !isOutcomeUnknown else { return }
        submitError = nil
    }

    private func packagingImageErrorMessage(_ message: String) -> String {
        if message.contains("格式") {
            return PackagingCostFormError.invalidImageType.message
        }
        if message.contains("10 MiB") {
            return PackagingCostFormError.imageTooLarge.message
        }
        return PackagingCostFormError.previewFailed.message
    }

    private func recipientImageErrorMessage(_ message: String) -> String {
        if message.contains("格式") {
            return "请选择 JPG、PNG 或 WebP 图片。"
        }
        return "图片不能为空，且不能超过 10 MB。"
    }

    private func message(for error: Error, fallback: String) -> String {
        if let validation = error as? ShipmentActionValidationError {
            return validation.message
        }
        if let shipmentError = error as? ShipmentError {
            return shipmentError.userMessage
        }
        return fallback
    }
}
