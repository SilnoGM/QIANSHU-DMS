import Foundation
import Observation
import SalesOrders
import ShipmentStorage

/// 调货申请抽屉目标（最新寄仓详情快照，用于 sheet(item:) 标识）。
struct GoodsStorageClaimTarget: Identifiable, Equatable {
    let detail: ShipmentStorageDetail

    var id: String { detail.record.id }
}

/// 申请调货抽屉模型：加载本人待采购销售订单、选择目标订单并预演映射、编辑装柜收件人/
/// 代收、跨产品人工确认，并以冻结幂等请求提交。
@MainActor
@Observable
final class GoodsStorageClaimModel {
    let detail: ShipmentStorageDetail
    let storageService: (any ShipmentStorageServing)?
    let salesOrderService: (any SalesOrdersServing)?
    let currentUserID: String
    private let onUnauthorized: @MainActor () -> Void
    private let idGenerator: () -> String

    private(set) var orders: [SalesOrderListItem] = []
    private(set) var isLoadingOrders = false
    private(set) var ordersErrorMessage: String?
    private(set) var selectedOrderID = ""
    private(set) var selectedOrder: SalesOrderDetail?
    private(set) var isLoadingOrder = false
    private(set) var orderDetailErrorMessage: String?
    private(set) var errorMessage: String?
    private(set) var isSubmitting = false
    private(set) var isOutcomeUnknown = false
    private(set) var completionMessage: String?
    private(set) var manualTargets: [String: String] = [:]
    private(set) var drafts: [String: ShipmentStorageClaimContainerDraft]
    private(set) var overrideConfirmed = false
    private(set) var overrideReason = ""

    private var frozen: ShipmentStorageClaimSubmission?
    private var hasLoadedOrders = false
    private var ordersGeneration = 0
    private var orderDetailGeneration = 0

    init(
        detail: ShipmentStorageDetail,
        storageService: (any ShipmentStorageServing)?,
        salesOrderService: (any SalesOrdersServing)?,
        currentUserID: String,
        onUnauthorized: @escaping @MainActor () -> Void,
        idGenerator: @escaping () -> String = { UUID().uuidString.lowercased() }
    ) {
        self.detail = detail
        self.storageService = storageService
        self.salesOrderService = salesOrderService
        self.currentUserID = currentUserID
        self.onUnauthorized = onUnauthorized
        self.idGenerator = idGenerator
        self.drafts = ShipmentStorageClaimLogic.defaultContainerDrafts(
            items: detail.containerLoadingItems
        )
    }

    // MARK: - 计算属性

    /// 可选目标销售订单（排除原销售单）。
    var orderOptions: [SalesOrderListItem] {
        orders.filter { $0.id != detail.record.originSalesOrderID }
    }

    /// 订单选择占位文案。
    var orderSelectPlaceholder: String {
        if isLoadingOrders { return "加载中…" }
        return orderOptions.isEmpty ? "暂无待采购订单" : "选择待采购的销售订单"
    }

    /// 订单选择当前展示值。
    var selectedOrderDisplay: String? {
        if let selectedOrder {
            return "\(selectedOrder.orderNo) · \(selectedOrder.customer.name)"
        }
        if !selectedOrderID.isEmpty {
            return orderOptions.first { $0.id == selectedOrderID }.map {
                "\($0.orderNo) · \($0.customerName)"
            }
        }
        return nil
    }

    /// 无可用目标订单时的提示。
    var emptyOrderHint: String {
        "当前没有你本人负责且处于待采购阶段的销售订单。"
    }

    /// 装柜明细列表。
    var containerItems: [ShipmentStorageContainerItem] {
        detail.containerLoadingItems
    }

    /// 是否有装柜明细。
    var hasContainerItems: Bool {
        !containerItems.isEmpty
    }

    /// 目标销售行（供纯逻辑映射）。
    var targetLines: [ShipmentStorageTargetLine] {
        (selectedOrder?.lines ?? []).map { line in
            ShipmentStorageTargetLine(
                id: line.id,
                lineNumber: line.lineNumber,
                lineType: line.lineType == .catalog ? .catalog : .custom,
                productID: line.productID,
                productName: line.productName,
                description: line.description.isEmpty ? nil : line.description,
                quantity: line.quantity
            )
        }
    }

    /// 当前产品映射预演结果。
    var mapping: ShipmentStorageClaimMapping {
        ShipmentStorageClaimLogic.buildClaimMapping(
            allocations: detail.record.lineSummary.previews,
            targetLines: targetLines,
            manualTargets: manualTargets
        )
    }

    /// 需要通过下拉手动选择目标行的自定义库存产品。
    var manualTargetSources: [ShipmentStorageProductPreview] {
        ShipmentStorageClaimLogic.manualTargetSources(
            allocations: detail.record.lineSummary.previews,
            mapping: mapping
        )
    }

    /// 目标订单是否包含自定义产品行。
    var hasCustomTargetLines: Bool {
        ShipmentStorageClaimLogic.hasCustomTargetLine(targetLines)
    }

    /// 手动目标行选项（目标订单内的自定义产品行）。
    var manualTargetOptions: [SalesOrderPickerOption] {
        (selectedOrder?.lines ?? [])
            .filter { $0.lineType == .custom }
            .map { line in
                SalesOrderPickerOption(
                    id: line.id,
                    title: "第\(line.lineNumber)行 · \(line.productName)",
                    subtitle: "×\(line.quantity)"
                )
            }
    }

    /// 需要列出的未匹配项：存在自定义目标行时显示全部；否则过滤掉已有专门提示的自定义来源行。
    var unmatchedToDisplay: [ShipmentStorageClaimMappingUnmatched] {
        let result = mapping
        if hasCustomTargetLines {
            return result.unmatched
        }
        let customSourceIDs = Set(manualTargetSources.map(\.lineID))
        return result.unmatched.filter { !customSourceIDs.contains($0.purchaseOrderLineID) }
    }

    /// 指定来源行剩余未映射数量。
    func unmatchedRemaining(for sourceID: String) -> Int {
        mapping.unmatched.first { $0.purchaseOrderLineID == sourceID }?.remaining ?? 0
    }

    /// 目标订单没有自定义产品行时的专用提示。
    var missingCustomTargetMessage: String {
        let names = manualTargetSources.map(\.productName).joined(separator: "、")
        return "自定义库存产品「\(names)」无法映射到目录产品行；请选择包含对应自定义产品的销售订单。"
    }

    /// 装柜收件人草稿是否满足基本必填。
    var containerDraftsValid: Bool {
        ShipmentStorageClaimLogic.containerDraftsHaveRequiredRecipients(
            items: containerItems,
            drafts: drafts
        )
    }

    /// 表单是否锁定（提交中或等待结果核对）。
    var isFormLocked: Bool {
        isSubmitting || isOutcomeUnknown
    }

    /// 是否允许关闭抽屉（等待核对时禁止关闭）。
    var canClose: Bool {
        !isFormLocked
    }

    /// 提交按钮标题。
    var submitButtonTitle: String {
        isOutcomeUnknown ? "重试确认" : "提交申请"
    }

    /// 是否可提交（结果未知时保留已冻结请求重试，表单处于锁定态）。
    var canSubmit: Bool {
        guard !isSubmitting,
              !selectedOrderID.isEmpty,
              selectedOrder != nil,
              mapping.complete,
              containerDraftsValid
        else {
            return false
        }
        if mapping.requiresConfirmation {
            return overrideConfirmed && !overrideReason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return true
    }

    /// 当前选中订单的客户收件人（供装柜草稿展示绑定）。
    func draft(for itemID: String) -> ShipmentStorageClaimContainerDraft {
        if let draft = drafts[itemID] {
            return draft
        }
        return ShipmentStorageClaimContainerDraft(
            loadingItemID: itemID,
            recipientName: "",
            recipientPhone: "",
            recipientAddress: "",
            codAmountTwd: nil,
            codTouched: false
        )
    }

    // MARK: - 销售订单加载

    /// 首次加载当前用户负责的待采购销售订单（每页 100）。
    func loadOrdersIfNeeded() async {
        guard !hasLoadedOrders else { return }
        hasLoadedOrders = true
        await loadOrders()
    }

    /// 重试加载待采购销售订单。
    func retryOrders() async {
        await loadOrders()
    }

    private func loadOrders() async {
        guard let salesOrderService else {
            ordersErrorMessage = SalesOrderError.notConfigured.userMessage
            return
        }
        ordersGeneration += 1
        let generation = ordersGeneration
        isLoadingOrders = true
        ordersErrorMessage = nil
        let issuer = currentUserID.isEmpty
            ? nil
            : SalesOrderIssuerOption(id: currentUserID, displayName: "", isDisabled: false)
        let filter = SalesOrderFilter(
            viewMode: .pending,
            statusSelection: .pending,
            issuer: issuer
        )
        let query = SalesOrderListQuery(
            viewMode: .pending,
            filter: filter,
            page: 1,
            pageSize: 100
        )
        do {
            let response = try await salesOrderService.list(query: query)
            guard generation == ordersGeneration else { return }
            orders = response.items
            isLoadingOrders = false
        }
        catch is CancellationError {
            guard generation == ordersGeneration else { return }
            isLoadingOrders = false
        }
        catch {
            guard generation == ordersGeneration else { return }
            isLoadingOrders = false
            if let salesError = error as? SalesOrderError, salesError.isUnauthorized {
                onUnauthorized()
                return
            }
            ordersErrorMessage = Self.failureMessage(error, fallback: "销售订单加载失败")
        }
    }

    // MARK: - 目标订单选择

    /// 选择目标销售订单并加载详情、同步装柜收件人（切换订单会重置映射与人工确认）。
    func selectOrder(id: String) async {
        guard !isFormLocked else { return }
        if id == selectedOrderID, selectedOrder != nil {
            return
        }
        selectedOrderID = id
        selectedOrder = nil
        overrideConfirmed = false
        overrideReason = ""
        manualTargets = [:]
        errorMessage = nil
        orderDetailErrorMessage = nil
        frozen = nil
        guard !id.isEmpty else { return }
        await loadOrderDetail(id: id)
    }

    /// 重试读取当前选中订单详情。
    func retrySelectedOrder() async {
        guard !isFormLocked, !selectedOrderID.isEmpty else { return }
        await loadOrderDetail(id: selectedOrderID)
    }

    private func loadOrderDetail(id: String) async {
        guard let salesOrderService else {
            orderDetailErrorMessage = SalesOrderError.notConfigured.userMessage
            return
        }
        orderDetailGeneration += 1
        let generation = orderDetailGeneration
        isLoadingOrder = true
        orderDetailErrorMessage = nil
        do {
            let response = try await salesOrderService.detail(id: id)
            guard generation == orderDetailGeneration, selectedOrderID == id else { return }
            selectedOrder = response
            drafts = ShipmentStorageClaimLogic.syncContainerRecipients(
                drafts: drafts,
                items: containerItems,
                recipientName: response.customer.name,
                recipientPhone: response.customer.phone,
                recipientAddress: response.customer.fullAddress
            )
            isLoadingOrder = false
        }
        catch is CancellationError {
            guard generation == orderDetailGeneration else { return }
            isLoadingOrder = false
        }
        catch {
            guard generation == orderDetailGeneration else { return }
            isLoadingOrder = false
            if let salesError = error as? SalesOrderError, salesError.isUnauthorized {
                onUnauthorized()
                return
            }
            orderDetailErrorMessage = Self.failureMessage(error, fallback: "销售订单详情加载失败")
        }
    }

    // MARK: - 映射与装柜草稿编辑

    /// 为自定义来源行显式选择目标自定义行；任何映射调整都会清除已确认状态与原因。
    func setManualTarget(sourceID: String, targetLineID: String) {
        guard !isFormLocked else { return }
        var next = manualTargets
        if targetLineID.isEmpty {
            next.removeValue(forKey: sourceID)
        }
        else {
            next[sourceID] = targetLineID
        }
        manualTargets = next
        resetOverride()
        errorMessage = nil
    }

    func updateRecipientName(itemID: String, value: String) {
        updateDraft(itemID: itemID) { $0.recipientName = value }
    }

    func updateRecipientPhone(itemID: String, value: String) {
        updateDraft(itemID: itemID) { $0.recipientPhone = value }
    }

    func updateRecipientAddress(itemID: String, value: String) {
        updateDraft(itemID: itemID) { $0.recipientAddress = value }
    }

    /// 编辑代收金额：标记 codTouched；空串表示取消代收（提交为 null）。
    func updateCodAmount(itemID: String, value: String) {
        updateDraft(itemID: itemID) { draft in
            draft.codAmountTwd = value.isEmpty ? nil : value
            draft.codTouched = true
        }
    }

    func setOverrideConfirmed(_ confirmed: Bool) {
        guard !isFormLocked else { return }
        overrideConfirmed = confirmed
        errorMessage = nil
    }

    func updateOverrideReason(_ value: String) {
        guard !isFormLocked else { return }
        overrideReason = value
        errorMessage = nil
    }

    private func updateDraft(
        itemID: String,
        mutate: (inout ShipmentStorageClaimContainerDraft) -> Void
    ) {
        guard !isFormLocked else { return }
        var draft = draft(for: itemID)
        mutate(&draft)
        drafts[itemID] = draft
        resetOverride()
        errorMessage = nil
    }

    private func resetOverride() {
        overrideConfirmed = false
        overrideReason = ""
    }

    // MARK: - 提交

    /// 校验映射/装柜草稿并提交申请；未知结果保留冻结请求与原幂等键，可原样重试。
    func submit() async {
        guard canSubmit, let selectedOrder else { return }
        if let frozen {
            await send(frozen)
            return
        }
        let lines: [ShipmentStorageClaimLinePayload]
        switch ShipmentStorageClaimLogic.buildClaimLines(
            mapping: mapping,
            overrideConfirmed: overrideConfirmed,
            overrideReason: overrideReason
        ) {
        case .success(let value):
            lines = value
        case .failure(let error):
            errorMessage = error.message
            return
        }
        let changes: [ShipmentStorageClaimContainerChangePayload]
        switch ShipmentStorageClaimLogic.buildContainerChanges(
            items: containerItems,
            drafts: drafts
        ) {
        case .success(let value):
            changes = value
        case .failure(let error):
            errorMessage = error.message
            return
        }
        let submission = ShipmentStorageClaimSubmission(
            salesOrderID: selectedOrder.id,
            lines: lines,
            containerChanges: changes,
            requestKey: idGenerator()
        )
        frozen = submission
        await send(submission)
    }

    private func send(_ submission: ShipmentStorageClaimSubmission) async {
        guard let storageService else {
            frozen = nil
            errorMessage = ShipmentStorageError.notConfigured.userMessage
            return
        }
        isSubmitting = true
        errorMessage = nil
        do {
            try await storageService.createClaimRequest(
                storageRecordID: detail.record.id,
                submission: submission
            )
            isSubmitting = false
            isOutcomeUnknown = false
            frozen = nil
            completionMessage = "调货申请已提交"
        }
        catch is CancellationError {
            isSubmitting = false
        }
        catch {
            isSubmitting = false
            if let storageError = error as? ShipmentStorageError {
                if storageError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                if storageError.isOutcomeUnknown {
                    isOutcomeUnknown = true
                    errorMessage = "暂时无法确认调货申请是否已提交，请再次点击“重试确认”核对结果。系统会重试同一次申请。"
                    return
                }
            }
            // 明确失败：释放冻结快照，允许修改后更换幂等键重新提交。
            isOutcomeUnknown = false
            frozen = nil
            errorMessage = Self.failureMessage(error, fallback: "调货申请提交失败")
        }
    }

    private static func failureMessage(_ error: Error, fallback: String) -> String {
        if let salesError = error as? SalesOrderError,
           let apiError = salesError.apiError
        {
            let message = apiError.message.trimmingCharacters(in: .whitespacesAndNewlines)
            if !message.isEmpty { return message }
        }
        if let storageError = error as? ShipmentStorageError,
           let apiError = storageError.apiError
        {
            let message = apiError.message.trimmingCharacters(in: .whitespacesAndNewlines)
            if !message.isEmpty { return message }
        }
        return fallback
    }
}
