import Foundation
import Networking
import Observation
import SalesOrders

/// 开单页模型：四步表单、币种/地区初始化、凭证上传、核对与幂等提交状态机。
///
/// 首次提交冻结 payload 与 `Idempotency-Key`；网络中断、响应解码失败或 5xx 视为结果未知，
/// 表单锁定且只允许用同一提交重发；明确 4xx 失败解冻并回填服务端字段错误。
@MainActor
@Observable
final class SalesOrderCreateModel {
    let initialCurrency: SalesOrderCurrency
    let userDisplayName: String
    private let service: (any SalesOrdersServing)?
    private let onUnauthorized: @MainActor () -> Void
    private let onCreated: (SalesOrderDetail) -> Void

    var draft: SalesOrderCreateDraft
    private(set) var step: SalesOrderCreateStep = .base
    private(set) var fieldErrors: [SalesOrderCreateField: String] = [:]
    private(set) var errorMessage: String?
    private(set) var noticeMessage: String?
    private(set) var isReviewing = false
    private(set) var isSubmitting = false
    private(set) var isOutcomeUnknown = false
    private(set) var createdOrder: SalesOrderDetail?

    private(set) var enabledCurrencies: Set<SalesOrderCurrency>?
    private(set) var isLoadingMetadata = false
    private(set) var metadataErrorMessage: String?
    private(set) var isUploadingVoucher = false
    private(set) var voucherPreviewImage: SalesOrderPreparedImage?

    var isCashOnDeliveryPromptPresented = false
    var isSubmitConfirmationPresented = false

    private var hasLoadedMetadata = false
    private var hasLoadedDefaultRegion = false
    private var frozenSubmission: (key: String, input: SalesOrderCreateInput)?
    private var voucherUploadGeneration = 0

    init(
        currency: SalesOrderCurrency,
        userDisplayName: String,
        service: (any SalesOrdersServing)?,
        onUnauthorized: @escaping @MainActor () -> Void,
        onCreated: @escaping (SalesOrderDetail) -> Void
    ) {
        self.initialCurrency = currency
        self.userDisplayName = userDisplayName
        self.service = service
        self.onUnauthorized = onUnauthorized
        self.onCreated = onCreated
        self.draft = SalesOrderCreateDraft(currency: currency)
    }

    // MARK: - 派生状态

    /// 表单是否可编辑（提交中或结果未知时冻结）。
    var canEdit: Bool {
        !isSubmitting && !isOutcomeUnknown && createdOrder == nil
    }

    /// 提交结果未知时锁定整页。
    var isLockedForUnknownResult: Bool {
        isOutcomeUnknown
    }

    /// 当前出单人展示名。
    var issuerDisplayName: String {
        let trimmed = userDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "当前用户资料不可用" : trimmed
    }

    /// 是否已填写任何业务内容（用于返回/放弃确认，忽略自动填充的默认地区）。
    var hasMeaningfulContent: Bool {
        !SalesOrderEditingSupport.normalizeText(draft.orderDate).isEmpty
            || !SalesOrderEditingSupport.normalizeText(draft.customerName).isEmpty
            || !SalesOrderEditingSupport.normalizeText(draft.customerPhone).isEmpty
            || !SalesOrderEditingSupport.normalizeText(draft.customerFbName).isEmpty
            || !SalesOrderEditingSupport.normalizeText(draft.customerLineName).isEmpty
            || !SalesOrderEditingSupport.normalizeText(draft.addressDetail).isEmpty
            || !draft.lines.isEmpty
            || !SalesOrderEditingSupport.normalizeText(draft.agreedTotalAmount).isEmpty
            || !SalesOrderEditingSupport.normalizeText(draft.depositDueAmount).isEmpty
            || !SalesOrderEditingSupport.normalizeText(draft.balanceDueAmount).isEmpty
            || !SalesOrderEditingSupport.normalizeText(draft.remark).isEmpty
            || draft.voucher != nil
    }

    /// 当前币种是否已确认启用。
    var isCurrencyAvailable: Bool? {
        guard let enabledCurrencies else { return nil }
        return enabledCurrencies.contains(draft.currency)
    }

    /// 当前币种的错误提示。
    var currencyAvailabilityMessage: String? {
        if let metadataErrorMessage {
            return metadataErrorMessage
        }
        if let isCurrencyAvailable, !isCurrencyAvailable {
            return "当前订单币种不可用，请返回列表重新选择币种"
        }
        return nil
    }

    /// 当前草稿实际单价合计展示文本。
    var linesSubtotalText: String {
        guard let amount = SalesOrderCreateLogic.linesSubtotalAmount(lines: draft.lines) else {
            return "—"
        }
        return SalesOrderFormFormatting.amount(amount.canonicalString, currency: draft.currency)
    }

    /// 出单凭证预览标题（仅展示，提交只传 mediaAssetId）。
    var voucherTitle: String {
        guard let voucher = draft.voucher else { return "" }
        return SalesOrderEditingSupport.documentTitle(
            customerName: draft.customerName,
            timestamp: voucher.timestamp
        )
    }

    /// 字段错误读取。
    func error(_ field: SalesOrderCreateField) -> String? {
        fieldErrors[field]
    }

    /// 明细行字段错误读取。
    func lineError(lineID: String, field: SalesOrderLineField) -> String? {
        guard let index = draft.lines.firstIndex(where: { $0.id == lineID }) else { return nil }
        return fieldErrors[.line(index: index, field: field)]
    }

    // MARK: - 初始化

    /// 加载币种目录与默认地区；失败展示错误，币种失败会阻断下一步。
    func loadMetadataIfNeeded() async {
        guard !hasLoadedMetadata else { return }
        hasLoadedMetadata = true
        await loadCurrencyCatalog()
        await loadDefaultRegionIfNeeded()
    }

    /// 重试币种资料加载。
    func retryMetadata() async {
        await loadCurrencyCatalog()
        if !hasLoadedDefaultRegion {
            await loadDefaultRegionIfNeeded()
        }
    }

    private func loadCurrencyCatalog() async {
        guard let service else {
            metadataErrorMessage = SalesOrderError.notConfigured.userMessage
            return
        }
        isLoadingMetadata = true
        metadataErrorMessage = nil
        defer { isLoadingMetadata = false }
        do {
            let items = try await service.currencyCatalog()
            var enabled = Set<SalesOrderCurrency>()
            for item in items where item.isEnabled {
                if let currency = SalesOrderCurrency(rawValue: item.code) {
                    enabled.insert(currency)
                }
            }
            enabledCurrencies = enabled
        }
        catch is CancellationError {
            return
        }
        catch {
            if let salesOrderError = error as? SalesOrderError, salesOrderError.isUnauthorized {
                onUnauthorized()
                return
            }
            metadataErrorMessage = (error as? SalesOrderError)?.userMessage ?? "币种资料加载失败，请重试"
        }
    }

    /// 按币种名称精确回填默认国家/省（不覆盖用户已有选择）。
    private func loadDefaultRegionIfNeeded() async {
        guard !hasLoadedDefaultRegion, canEdit else { return }
        guard draft.region.countryID == nil, let service else { return }
        hasLoadedDefaultRegion = true
        let names = SalesOrderEditingSupport.defaultRegionNames(for: draft.currency)
        do {
            let roots = try await service.regionOptions(parentID: nil)
            guard canEdit, draft.region.countryID == nil else { return }
            guard let country = roots.first(where: { $0.name == names.country && $0.isSelectable }) else {
                return
            }
            draft.region.selectCountry(id: country.id, name: country.name)
            if let provinceName = names.province {
                let provinces = try await service.regionOptions(parentID: country.id)
                guard canEdit,
                      draft.region.countryID == country.id,
                      draft.region.provinceID == nil
                else {
                    return
                }
                if let province = provinces.first(where: {
                    $0.name == provinceName && $0.isSelectable
                }) {
                    draft.region.selectProvince(id: province.id, name: province.name)
                }
            }
            fieldErrors.removeValue(forKey: .region)
        }
        catch is CancellationError {
            return
        }
        catch {
            // 默认地区失败不阻塞；用户仍可在客户步骤手动选择。
        }
    }

    // MARK: - 步骤与提交

    /// 当前步骤「下一步」：校验当前步骤，产品步骤定金为 0 时弹出货到付款确认，最后一步进入核对。
    func next() {
        guard canEdit, !isReviewing else { return }
        noticeMessage = nil
        errorMessage = nil
        if step == .base {
            if let metadataErrorMessage {
                errorMessage = metadataErrorMessage
                return
            }
            if enabledCurrencies == nil {
                errorMessage = "正在校验币种资料，请稍候"
                return
            }
        }
        guard validateCurrentStep() else {
            noticeMessage = "请先完成并修正当前步骤的必填资料"
            return
        }
        if step == .productsSales, isDepositZero {
            isCashOnDeliveryPromptPresented = true
            return
        }
        if step == .documents {
            enterReview()
        }
        else if let nextStep = SalesOrderCreateStep(rawValue: step.rawValue + 1) {
            step = nextStep
        }
    }

    /// 确认定金为 0 的货到付款订单，进入出单凭证步骤。
    func confirmCashOnDelivery() {
        isCashOnDeliveryPromptPresented = false
        guard step == .productsSales else { return }
        if let nextStep = SalesOrderCreateStep(rawValue: step.rawValue + 1) {
            step = nextStep
        }
    }

    /// 否认货到付款：停留当前步并提示定金不可为 0。
    func rejectCashOnDelivery() {
        isCashOnDeliveryPromptPresented = false
        noticeMessage = "不是货到付款定金不可以为0"
    }

    /// 返回上一步。
    func previousStep() {
        guard canEdit, step.rawValue > 0 else { return }
        noticeMessage = nil
        errorMessage = nil
        if let previous = SalesOrderCreateStep(rawValue: step.rawValue - 1) {
            step = previous
        }
    }

    /// 进入最终核对（完整校验通过才切换）。
    func enterReview() {
        guard canEdit else { return }
        errorMessage = nil
        noticeMessage = nil
        let errors = SalesOrderCreateLogic.validate(
            draft: draft,
            enabledCurrencies: enabledCurrencies
        )
        guard errors.isEmpty else {
            mergeErrors(errors)
            if let earliest = SalesOrderCreateLogic.earliestErrorStep(errors) {
                step = earliest
            }
            isReviewing = false
            noticeMessage = "请先修正未通过的步骤或服务端字段错误"
            return
        }
        removeClientErrors()
        isReviewing = true
    }

    /// 从核对返回修改。
    func returnToEdit() {
        guard canEdit else { return }
        isReviewing = false
        errorMessage = nil
    }

    /// 核对页点击提交：重新完整校验后弹二次确认。
    func requestSubmitConfirmation() {
        guard canEdit else { return }
        errorMessage = nil
        noticeMessage = nil
        if isUploadingVoucher {
            errorMessage = "出单凭证正在上传，请等待上传完成后再提交"
            return
        }
        let errors = SalesOrderCreateLogic.validate(
            draft: draft,
            enabledCurrencies: enabledCurrencies
        )
        guard errors.isEmpty else {
            mergeErrors(errors)
            if let earliest = SalesOrderCreateLogic.earliestErrorStep(errors) {
                step = earliest
            }
            isReviewing = false
            noticeMessage = "请先修正未通过的步骤或服务端字段错误"
            return
        }
        isSubmitConfirmationPresented = true
    }

    /// 二次确认后正式提交（首次生成幂等键并冻结）。
    func confirmSubmit() async {
        isSubmitConfirmationPresented = false
        await performSubmit(reuseFrozen: false)
    }

    /// 结果未知时使用同一幂等键与同一快照重发。
    func retryUnknownSubmission() async {
        guard isOutcomeUnknown, frozenSubmission != nil else { return }
        await performSubmit(reuseFrozen: true)
    }

    /// 放弃结果未知的提交：清除冻结并重置表单。
    func abandonUnknownSubmission() async {
        guard isOutcomeUnknown else { return }
        frozenSubmission = nil
        isOutcomeUnknown = false
        errorMessage = nil
        noticeMessage = "已放弃本次未知结果，表单已重置"
        draft = SalesOrderCreateDraft(currency: initialCurrency)
        voucherPreviewImage = nil
        fieldErrors = [:]
        step = .base
        isReviewing = false
        hasLoadedDefaultRegion = false
        await loadDefaultRegionIfNeeded()
    }

    /// 提交失败后的确定性处理（4xx）。
    func clearError(_ field: SalesOrderCreateField) {
        fieldErrors.removeValue(forKey: field)
    }

    func clearError(_ fields: [SalesOrderCreateField]) {
        for field in fields {
            fieldErrors.removeValue(forKey: field)
        }
    }

    func clearLineErrors() {
        fieldErrors = fieldErrors.filter { key, _ in
            switch key {
            case .lines, .line, .agreedTotalAmount:
                false
            default:
                true
            }
        }
    }

    func dismissErrorBanner() {
        errorMessage = nil
    }

    func dismissNotice() {
        noticeMessage = nil
    }

    private var isDepositZero: Bool {
        let raw = draft.depositDueAmount.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let canonical = SalesOrderEditingSupport.canonicalAmount(raw),
              let amount = SalesOrderAmount(canonical)
        else {
            return false
        }
        return amount == .zero
    }

    private func validateCurrentStep() -> Bool {
        let errors = SalesOrderCreateLogic.validateStep(
            step,
            draft: draft,
            enabledCurrencies: enabledCurrencies
        )
        clearStepErrors(step)
        guard errors.isEmpty else {
            mergeErrors(errors)
            return false
        }
        return true
    }

    private func clearStepErrors(_ step: SalesOrderCreateStep) {
        for key in fieldErrors.keys where key.step == step {
            fieldErrors.removeValue(forKey: key)
        }
    }

    private func removeClientErrors() {
        // 进入核对前已通过完整校验，清除所有客户端字段错误；服务端错误已在修改时清除。
        fieldErrors.removeAll()
    }

    private func mergeErrors(_ errors: [SalesOrderCreateField: String]) {
        for (field, message) in errors {
            fieldErrors[field] = message
        }
    }

    private func performSubmit(reuseFrozen: Bool) async {
        guard !isSubmitting, createdOrder == nil else { return }
        if reuseFrozen {
            guard let frozen = frozenSubmission else { return }
            await send(frozen)
            return
        }
        guard case .success(let input) = SalesOrderCreateLogic.buildCreateInput(from: draft) else {
            if case .failure(let errors) = SalesOrderCreateLogic.buildCreateInput(from: draft) {
                mergeErrors(errors)
                if let earliest = SalesOrderCreateLogic.earliestErrorStep(errors) {
                    step = earliest
                }
                isReviewing = false
            }
            return
        }
        let frozen = (key: SalesOrderActionLogic.newIdempotencyKey(), input: input)
        frozenSubmission = frozen
        await send(frozen)
    }

    private func send(_ frozen: (key: String, input: SalesOrderCreateInput)) async {
        guard let service else {
            errorMessage = SalesOrderError.notConfigured.userMessage
            return
        }
        isSubmitting = true
        errorMessage = nil
        noticeMessage = nil
        defer { isSubmitting = false }
        do {
            let detail = try await service.createOrder(
                idempotencyKey: frozen.key,
                input: frozen.input
            )
            frozenSubmission = nil
            isOutcomeUnknown = false
            createdOrder = detail
            onCreated(detail)
        }
        catch is CancellationError {
            return
        }
        catch let error as SalesOrderError {
            if error.isUnauthorized {
                onUnauthorized()
                return
            }
            if error.isOutcomeUnknown {
                isOutcomeUnknown = true
                errorMessage = "订单保存结果暂时无法确认。表单已冻结，请使用相同请求重新确认，避免重复创建订单。"
                return
            }
            frozenSubmission = nil
            handleSubmissionFailure(error)
        }
        catch {
            isOutcomeUnknown = true
            errorMessage = "订单保存结果暂时无法确认。表单已冻结，请使用相同请求重新确认，避免重复创建订单。"
        }
    }

    private func handleSubmissionFailure(_ error: SalesOrderError) {
        var mapped: [SalesOrderCreateField: String] = [:]
        let message = error.userMessage
        if let apiError = error.apiError {
            mapped = SalesOrderCreateLogic.mapServerFieldErrors(apiError.fieldErrors)
            if let field = SalesOrderCreateLogic.mapServerCode(apiError.code, message: apiError.message),
               mapped[field] == nil {
                mapped[field] = apiError.message.isEmpty ? error.userMessage : apiError.message
            }
        }
        if !mapped.isEmpty {
            mergeErrors(mapped)
            if let earliest = SalesOrderCreateLogic.earliestErrorStep(mapped) {
                step = earliest
            }
            isReviewing = false
            noticeMessage = "请先修正未通过的步骤或服务端字段错误"
        }
        errorMessage = message
    }

    // MARK: - 明细行操作

    /// 是否已存在相同目录产品行（用于提示是否增加数量）。
    func existingCatalogLineID(for productID: String) -> String? {
        draft.lines.first(where: { $0.productID == productID && $0.existingLineID == nil })?.id
    }

    /// 添加目录产品行；已存在时返回 false 由调用方提示加量。
    @discardableResult
    func addCatalogProduct(_ option: SalesOrderProductOption) -> Bool {
        guard canEdit else { return false }
        if existingCatalogLineID(for: option.id) != nil {
            return false
        }
        guard draft.lines.count < SalesOrderEditingSupport.maxLineCount else {
            fieldErrors[.lines] = "最多添加 100 个产品明细"
            return false
        }
        draft.lines.append(.catalogNew(option: option, actualUnitPriceAmount: ""))
        clearLineErrors()
        return true
    }

    /// 追加自定义产品行（初始单价留空，与 Web 开单一致）。
    func addCustomLine() {
        guard canEdit else { return }
        guard draft.lines.count < SalesOrderEditingSupport.maxLineCount else {
            fieldErrors[.lines] = "最多添加 100 个产品明细"
            return
        }
        draft.lines.append(.customNew(actualUnitPriceAmount: ""))
        clearLineErrors()
    }

    /// 删除明细行。
    func removeLine(id: String) {
        guard canEdit, let index = draft.lines.firstIndex(where: { $0.id == id }) else { return }
        draft.lines.remove(at: index)
        clearLineErrors()
    }

    /// 增加数量（1 → 2147483647）。
    func incrementLineQuantity(id: String) {
        guard canEdit, let index = draft.lines.firstIndex(where: { $0.id == id }) else { return }
        let current = SalesOrderEditingSupport.positiveQuantity(draft.lines[index].quantity) ?? 0
        guard current < SalesOrderEditingSupport.maxQuantity else { return }
        draft.lines[index].quantity = String(current + 1)
        clearLineErrors()
    }

    /// 减少数量（最小 1，不通过数量 0 删除）。
    func decrementLineQuantity(id: String) {
        guard canEdit, let index = draft.lines.firstIndex(where: { $0.id == id }) else { return }
        let current = SalesOrderEditingSupport.positiveQuantity(draft.lines[index].quantity) ?? 1
        guard current > 1 else { return }
        draft.lines[index].quantity = String(current - 1)
        clearLineErrors()
    }

    /// 读取明细行编辑字段。
    func lineValue(id: String, field: SalesOrderLineField) -> String {
        guard let line = draft.lines.first(where: { $0.id == id }) else { return "" }
        switch field {
        case .name: return line.name
        case .description: return line.description
        case .actualUnitPriceAmount: return line.actualUnitPriceAmount
        case .quantity: return line.quantity
        case .productID: return line.productID ?? ""
        }
    }

    /// 更新明细行编辑字段并清除对应字段错误。
    func updateLine(id: String, field: SalesOrderLineField, value: String) {
        guard canEdit, let index = draft.lines.firstIndex(where: { $0.id == id }) else { return }
        switch field {
        case .name: draft.lines[index].name = value
        case .description: draft.lines[index].description = value
        case .actualUnitPriceAmount: draft.lines[index].actualUnitPriceAmount = value
        case .quantity: draft.lines[index].quantity = value
        case .productID: break
        }
        fieldErrors.removeValue(forKey: .line(index: index, field: field))
        if field == .actualUnitPriceAmount || field == .quantity {
            fieldErrors.removeValue(forKey: .lines)
            fieldErrors.removeValue(forKey: .agreedTotalAmount)
        }
    }

    // MARK: - 出单凭证

    /// 上传出单凭证图片：成功后固定预览标题时间戳；失败保留错误提示。
    func uploadVoucher(data: Data) async {
        guard canEdit, !isUploadingVoucher else { return }
        guard let service else {
            fieldErrors[.issuanceVoucher] = SalesOrderError.notConfigured.userMessage
            return
        }
        let prepared: SalesOrderPreparedImage
        do {
            prepared = try SalesOrderImagePreparation.prepare(data)
        }
        catch let error as SalesOrderImagePreparationError {
            fieldErrors[.issuanceVoucher] = error.message
            return
        }
        catch {
            fieldErrors[.issuanceVoucher] = "所选图片无法读取，请重试"
            return
        }
        voucherUploadGeneration += 1
        let generation = voucherUploadGeneration
        isUploadingVoucher = true
        fieldErrors.removeValue(forKey: .issuanceVoucher)
        defer {
            if generation == voucherUploadGeneration {
                isUploadingVoucher = false
            }
        }
        do {
            let uploaded = try await service.uploadTemporaryDocument(
                purpose: .issuanceVoucher,
                data: prepared.data,
                fileName: prepared.fileName,
                mimeType: prepared.mimeType
            )
            guard generation == voucherUploadGeneration, canEdit else { return }
            voucherPreviewImage = prepared
            draft.voucher = SalesOrderVoucherDraft(
                mediaAssetID: uploaded.mediaAssetID,
                originalFilename: uploaded.originalFilename,
                mimeType: uploaded.mimeType,
                sizeBytes: uploaded.sizeBytes,
                timestamp: SalesOrderEditingSupport.documentTitleTimestamp()
            )
        }
        catch is CancellationError {
            return
        }
        catch let error as SalesOrderError {
            guard generation == voucherUploadGeneration else { return }
            if error.isUnauthorized {
                onUnauthorized()
                return
            }
            fieldErrors[.issuanceVoucher] = error.userMessage
        }
        catch {
            guard generation == voucherUploadGeneration else { return }
            fieldErrors[.issuanceVoucher] = "出单凭证上传失败，请重试"
        }
    }

    /// 写入出单凭证本地读取/校验错误。
    func setVoucherError(_ message: String) {
        fieldErrors[.issuanceVoucher] = message
    }

    /// 移除出单凭证，允许重新上传。
    func removeVoucher() {
        guard canEdit, !isUploadingVoucher else { return }
        voucherUploadGeneration += 1
        voucherPreviewImage = nil
        draft.voucher = nil
        fieldErrors.removeValue(forKey: .issuanceVoucher)
    }
}
