import Foundation
import InvoiceRequests
import Observation
import SalesOrders

/// 已选关联销售单摘要（表单与详情展示使用）。
struct InvoiceRequestSelectedSalesOrder: Equatable, Sendable {
    let id: String
    let orderNo: String
    let customerName: String
    let orderStatusTitle: String?
}

/// 提交结果：成功 / 命中疑似重复 / 失败（失败原因已写入 errorMessage）。
enum InvoiceRequestSubmitOutcome: Equatable {
    case success
    case duplicate([InvoiceRequestDuplicateSuspectItem])
    case failed
}

/// 开票申请表单模型：新建与退回补开共用；负责回填、金额自动计算、校验、幂等冻结与疑似重复确认。
@MainActor
@Observable
final class InvoiceRequestFormModel {
    let service: (any InvoiceRequestsServing)?
    let currentUserID: String
    let editingID: String?
    private let onUnauthorized: @MainActor () -> Void

    var form: InvoiceRequestFormState
    private(set) var editingVersion: Int?
    private(set) var selectedSalesOrder: InvoiceRequestSelectedSalesOrder?
    private(set) var ownerUserID: String
    private(set) var returnedReason: String?
    private(set) var fieldError: InvoiceRequestFieldError?
    private(set) var errorMessage: String?
    private(set) var completionMessage: String?
    private(set) var isLoadingRefill = false
    private(set) var loadErrorMessage: String?
    private(set) var isSubmitting = false
    private(set) var isOutcomeUnknown = false
    private(set) var exchangeRate: String?
    private(set) var isLoadingRate = false
    private(set) var rateUnavailable = false

    private var totalDirty: Bool
    private var dirty = false
    private var hasLoadedRefill = false
    private var hasLoadedRate = false

    private enum FrozenSubmission: Sendable {
        case create(input: InvoiceRequestSubmission, requestKey: String)
        case resubmit(id: String, input: InvoiceRequestSubmission, expectedVersion: Int)
    }

    private var frozen: FrozenSubmission?

    init(
        service: (any InvoiceRequestsServing)?,
        currentUserID: String,
        editingID: String?,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.service = service
        self.currentUserID = currentUserID
        self.editingID = editingID
        self.onUnauthorized = onUnauthorized
        self.form = InvoiceRequestFormState()
        self.ownerUserID = currentUserID
        self.totalDirty = editingID != nil
    }

    // MARK: - 派生状态

    /// 页面标题。
    var pageTitle: String {
        editingID == nil ? "开票申请" : "重新提交"
    }

    /// 提交按钮标题（未知结果时变为重试确认）。
    var submitButtonTitle: String {
        if isOutcomeUnknown {
            return "重试确认"
        }
        return editingID == nil ? "提交申请" : "重新提交"
    }

    /// 表单与关闭是否锁定（提交中或结果未知）。
    var isFormLocked: Bool {
        isSubmitting || isOutcomeUnknown
    }

    /// 返回是否允许。
    var canClose: Bool {
        !isSubmitting && !isOutcomeUnknown
    }

    /// 是否存在未提交修改。
    var hasUnsavedChanges: Bool {
        dirty
    }

    /// 提交按钮是否禁用（结果未知时允许重试）。
    var isSubmitDisabled: Bool {
        if isSubmitting {
            return true
        }
        if isOutcomeUnknown {
            return false
        }
        if editingID != nil, !hasLoadedRefill {
            return true
        }
        if loadErrorMessage != nil {
            return true
        }
        return false
    }

    /// 当前金额汇总（总计划线后按手填校验）。
    var totals: InvoiceRequestFormTotals {
        InvoiceRequestLogic.calculateTotals(
            lines: form.lines,
            totalOverride: totalDirty ? form.totalAmount : ""
        )
    }

    /// 预估成本（人民币整数）。
    var estimatedCostCNY: String? {
        InvoiceRequestLogic.estimatedCostCNY(
            totalAmount: totals.totalAmount,
            exchangeRate: exchangeRate
        )
    }

    /// 是否勾选主体核验开关可用。
    var canVerifyBuyer: Bool {
        !form.buyerName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && InvoiceRequestLogic.isBuyerVerificationRequired(form.buyerTaxID)
    }

    /// 是否需要主体核验（真实公司统编）。
    var isBuyerVerificationRequired: Bool {
        InvoiceRequestLogic.isBuyerVerificationRequired(form.buyerTaxID)
    }

    /// 个人抬头提示是否显示（8 位且为 00000000）。
    var showsPersonalBuyerHint: Bool {
        form.buyerTaxID.trimmingCharacters(in: .whitespacesAndNewlines) == InvoiceRequestLogic.personalBuyerTaxID
            && !form.buyerVerified
    }

    /// 确认提交弹窗说明。
    var confirmationMessage: String {
        "共 \(form.lines.count) 行明细，总计 \(totals.totalAmount ?? "—") 元（台币）。"
    }

    /// 预估成本提示（汇率可用时展示当前汇率，不可用时提示无法预估）。
    var costHint: String {
        if isLoadingRate {
            return ""
        }
        guard let formatted = InvoiceRequestLogic.formatExchangeRate(exchangeRate) else {
            return "汇率暂不可用，暂时无法预估。"
        }
        return "按当前汇率 \(formatted) 预估，实际以结算入账为准。"
    }

    // MARK: - 加载

    /// 页面首次出现：读取台币汇率；补开时读取原单详情回填。
    func loadIfNeeded() async {
        await loadExchangeRateIfNeeded()
        await loadRefillIfNeeded()
    }

    /// 重试补开原单加载。
    func retryLoadRefill() async {
        hasLoadedRefill = false
        await loadRefillIfNeeded()
    }

    private func loadExchangeRateIfNeeded() async {
        guard !hasLoadedRate else { return }
        hasLoadedRate = true
        guard let service else {
            rateUnavailable = true
            return
        }
        isLoadingRate = true
        do {
            let rate = try await service.currentTWDExchangeRate()
            exchangeRate = rate
            rateUnavailable = rate == nil
            isLoadingRate = false
        }
        catch is CancellationError {
            isLoadingRate = false
        }
        catch {
            isLoadingRate = false
            rateUnavailable = true
            if let invoiceError = error as? InvoiceRequestError, invoiceError.isUnauthorized {
                onUnauthorized()
            }
        }
    }

    private func loadRefillIfNeeded() async {
        guard let editingID, !hasLoadedRefill else { return }
        guard let service else {
            loadErrorMessage = InvoiceRequestError.notConfigured.userMessage
            return
        }
        isLoadingRefill = true
        loadErrorMessage = nil
        do {
            let detail = try await service.detail(id: editingID)
            editingVersion = detail.record.version
            form = InvoiceRequestLogic.formState(from: detail)
            totalDirty = true
            ownerUserID = detail.record.creatorUserID
            returnedReason = InvoiceRequestLogic.latestReturnReason(for: detail)
            if let orderID = detail.record.salesOrderID {
                selectedSalesOrder = InvoiceRequestSelectedSalesOrder(
                    id: orderID,
                    orderNo: detail.record.salesOrderNo ?? "",
                    customerName: detail.record.salesOrderCustomerName ?? "",
                    orderStatusTitle: InvoiceRequestLogic.salesOrderStatusTitle(detail.record.salesOrderStatus)
                )
            }
            else {
                selectedSalesOrder = nil
            }
            dirty = false
            fieldError = nil
            hasLoadedRefill = true
            isLoadingRefill = false
        }
        catch is CancellationError {
            isLoadingRefill = false
        }
        catch {
            isLoadingRefill = false
            if let invoiceError = error as? InvoiceRequestError, invoiceError.isUnauthorized {
                onUnauthorized()
                return
            }
            loadErrorMessage = Self.failureMessage(error, fallback: "开票申请加载失败，请重试")
        }
    }

    // MARK: - 字段更新

    func setBuyerName(_ value: String) {
        let next = String(value.unicodeScalars.prefix(InvoiceRequestLogic.buyerNameMaxLength))
        guard next != form.buyerName else { return }
        form.buyerName = next
        form.buyerVerified = false
        markDirty()
    }

    func setBuyerTaxID(_ value: String) {
        let next = String(value.unicodeScalars.prefix(8))
        guard next != form.buyerTaxID else { return }
        form.buyerTaxID = next
        form.buyerVerified = false
        markDirty()
    }

    func setBuyerVerified(_ value: Bool) {
        guard form.buyerVerified != value else { return }
        form.buyerVerified = value
        fieldError = nil
    }

    /// 有误重填：清空抬头与统编并重置核验状态。
    func clearBuyerInfo() {
        form.buyerName = ""
        form.buyerTaxID = ""
        form.buyerVerified = false
        markDirty()
    }

    func setInvoiceRemark(_ value: String) {
        form.invoiceRemark = String(value.unicodeScalars.prefix(InvoiceRequestLogic.remarkMaxLength))
        markDirty()
    }

    func setInternalRemark(_ value: String) {
        form.internalRemark = String(value.unicodeScalars.prefix(InvoiceRequestLogic.remarkMaxLength))
        markDirty()
    }

    func setRecipientName(_ value: String) {
        guard value != form.recipientName else { return }
        form.recipientName = value
        markDirty()
    }

    func setRecipientPhone(_ value: String) {
        guard value != form.recipientPhone else { return }
        form.recipientPhone = value
        markDirty()
    }

    func setRecipientAddress(_ value: String) {
        guard value != form.recipientAddress else { return }
        form.recipientAddress = value
        markDirty()
    }

    func setTotalAmount(_ value: String) {
        let digits = value.filter(\.isNumber)
        let next = String(digits.prefix(16))
        totalDirty = true
        guard next != form.totalAmount else { return }
        form.totalAmount = next
        markDirty()
    }

    func selectSalesOrder(_ item: SalesOrderListItem) {
        selectedSalesOrder = InvoiceRequestSelectedSalesOrder(
            id: item.id,
            orderNo: item.orderNo,
            customerName: item.customerName,
            orderStatusTitle: item.orderStatus.title
        )
        form.salesOrderID = item.id
        markDirty()
    }

    func clearSalesOrder() {
        guard selectedSalesOrder != nil || form.salesOrderID != nil else { return }
        selectedSalesOrder = nil
        form.salesOrderID = nil
        markDirty()
    }

    // MARK: - 明细行

    func updateLineProductName(index: Int, value: String) {
        guard form.lines.indices.contains(index) else { return }
        let next = String(value.unicodeScalars.prefix(InvoiceRequestLogic.productNameMaxLength))
        guard form.lines[index].productName != next else { return }
        form.lines[index].productName = next
        markDirty()
    }

    func updateLineQuantity(index: Int, value: String) {
        guard form.lines.indices.contains(index) else { return }
        let digits = value.filter(\.isNumber)
        let next = String(digits.prefix(7))
        guard form.lines[index].quantity != next else { return }
        form.lines[index].quantity = next
        markDirty()
        syncAutoTotal()
    }

    func stepLineQuantity(index: Int, delta: Int) {
        guard form.lines.indices.contains(index) else { return }
        let next = InvoiceRequestLogic.stepQuantity(form.lines[index].quantity, delta: delta)
        guard form.lines[index].quantity != next else { return }
        form.lines[index].quantity = next
        markDirty()
        syncAutoTotal()
    }

    func updateLineUnitPrice(index: Int, value: String) {
        guard form.lines.indices.contains(index) else { return }
        let digits = value.filter(\.isNumber)
        let next = String(digits.prefix(16))
        guard form.lines[index].unitPrice != next else { return }
        form.lines[index].unitPrice = next
        markDirty()
        syncAutoTotal()
    }

    func addLine() {
        guard InvoiceRequestLogic.canAddLine(count: form.lines.count) else { return }
        form.lines.append(InvoiceRequestFormLineDraft())
        markDirty()
        syncAutoTotal()
    }

    func removeLine(index: Int) {
        guard InvoiceRequestLogic.canRemoveLine(count: form.lines.count), form.lines.indices.contains(index) else { return }
        form.lines.remove(at: index)
        markDirty()
        syncAutoTotal()
    }

    // MARK: - 校验与提交

    /// 提交前本地校验（不发送请求）；失败时设置 fieldError 供页面定位。
    @discardableResult
    func validateForSubmit() -> Bool {
        switch InvoiceRequestLogic.buildSubmission(state: form) {
        case .success:
            fieldError = nil
            return true
        case .invalid(let field):
            fieldError = field
            return false
        }
    }

    /// 指定行是否命中字段错误。
    func lineFieldError(index: Int) -> InvoiceRequestFieldError? {
        switch fieldError {
        case .lineProductName(let target) where target == index: return fieldError
        case .lineQuantity(let target) where target == index: return fieldError
        case .lineUnitPrice(let target) where target == index: return fieldError
        default: return nil
        }
    }

    /// 提交（或结果未知时重试同一冻结请求）。
    func submit(duplicateAcknowledged: Bool) async -> InvoiceRequestSubmitOutcome {
        guard !isSubmitting else { return .failed }
        if frozen == nil {
            let built = InvoiceRequestLogic.buildSubmission(
                state: form,
                duplicateAcknowledged: duplicateAcknowledged
            )
            switch built {
            case .invalid(let field):
                fieldError = field
                return .failed
            case .success(let submission):
                if let editingID {
                    guard let editingVersion else {
                        errorMessage = "申请单版本缺失，请返回列表重试"
                        return .failed
                    }
                    frozen = .resubmit(id: editingID, input: submission, expectedVersion: editingVersion)
                }
                else {
                    frozen = .create(input: submission, requestKey: UUID().uuidString.lowercased())
                }
            }
        }
        guard let service else {
            errorMessage = InvoiceRequestError.notConfigured.userMessage
            return .failed
        }
        guard let frozen else { return .failed }
        isSubmitting = true
        errorMessage = nil
        do {
            switch frozen {
            case .create(let input, let requestKey):
                _ = try await service.create(input: input, requestKey: requestKey)
            case .resubmit(let id, let input, let expectedVersion):
                _ = try await service.resubmit(
                    id: id,
                    input: input,
                    expectedVersion: expectedVersion
                )
            }
            self.frozen = nil
            isSubmitting = false
            isOutcomeUnknown = false
            dirty = false
            completionMessage = editingID == nil ? "开票申请已提交" : "开票申请已重新提交"
            return .success
        }
        catch is CancellationError {
            isSubmitting = false
            return .failed
        }
        catch {
            isSubmitting = false
            if let invoiceError = error as? InvoiceRequestError {
                if invoiceError.isUnauthorized {
                    onUnauthorized()
                    return .failed
                }
                if invoiceError.isDuplicateSuspected && !duplicateAcknowledged {
                    self.frozen = nil
                    isOutcomeUnknown = false
                    errorMessage = nil
                    return .duplicate(invoiceError.duplicateSuspects)
                }
                if invoiceError.isOutcomeUnknown {
                    isOutcomeUnknown = true
                    errorMessage = "暂时无法确认开票申请是否已提交，请再次点击“重试确认”核对结果。系统会重试同一次申请。"
                    return .failed
                }
                // 结果未知后的重试若得到确定失败（如重提实际已成功导致状态变化），解除未知锁定并展示服务端文案。
                self.frozen = nil
                isOutcomeUnknown = false
                errorMessage = invoiceError.userMessage
                return .failed
            }
            self.frozen = nil
            isOutcomeUnknown = false
            errorMessage = "开票申请提交失败"
            return .failed
        }
    }

    // MARK: - 内部

    private func markDirty() {
        dirty = true
        fieldError = nil
    }

    /// 未手改正票面总计时，随明细自动填充总计。
    private func syncAutoTotal() {
        guard !totalDirty else { return }
        let computed = InvoiceRequestLogic.calculateTotals(lines: form.lines, totalOverride: "")
        form.totalAmount = computed.computedTotalAmount ?? ""
    }

    private static func failureMessage(_ error: Error, fallback: String) -> String {
        if let invoiceError = error as? InvoiceRequestError {
            let message = invoiceError.userMessage.trimmingCharacters(in: .whitespacesAndNewlines)
            if !message.isEmpty {
                return message
            }
        }
        return fallback
    }
}
