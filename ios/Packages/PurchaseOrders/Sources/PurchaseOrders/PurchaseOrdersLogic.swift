import Foundation

/// 采购订单纯逻辑：筛选草稿收敛、关键字规范化与历史状态文案。
///
/// 不发起网络请求、不依赖 SwiftUI，便于对筛选与展示规则做单测。
public enum PurchaseOrdersLogic {
    /// 按视图模式收敛筛选：非法状态回退当前视图默认状态，非法日期范围清空。
    public static func normalizedFilter(
        _ filter: PurchaseOrderFilter,
        for viewMode: PurchaseOrderViewMode
    ) -> PurchaseOrderFilter {
        var next = filter
        if !next.statusSelection.isValid(for: viewMode) {
            next.statusSelection = .defaultSelection(for: viewMode)
        }
        if !next.isDateRangeValid {
            next.orderDateFrom = nil
            next.orderDateTo = nil
        }
        return next
    }

    /// 关键字收敛：去除首尾空白并按服务端 128 上限截断。
    public static func normalizedKeyword(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return String(trimmed.prefix(PurchaseOrderLimits.maxKeywordLength))
    }

    /// 筛选抽屉初始草稿：非法日期不进入草稿。
    public static func filterDraft(from filter: PurchaseOrderFilter) -> PurchaseOrderFilter {
        var draft = filter
        if !draft.isDateRangeValid {
            draft.orderDateFrom = nil
            draft.orderDateTo = nil
        }
        return draft
    }

    /// 状态历史展示文案；未知原始值回退原文。
    public static func historyStatusText(_ raw: String, dimension: PurchaseOrderStatusDimension) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "—" }
        switch dimension {
        case .order:
            if let status = PurchaseOrderOrderStatus(rawValue: trimmed) {
                return status.title
            }
        case .fulfillment:
            if let status = PurchaseOrderFulfillmentStatus(rawValue: trimmed) {
                return status.title
            }
        case .payment:
            if let status = PurchaseOrderPaymentStatus(rawValue: trimmed) {
                return status.title
            }
        }
        return trimmed
    }

    /// 状态变更前后展示：空值/相同值简化。
    public static func historyTransition(
        from rawFrom: String,
        to rawTo: String,
        dimension: PurchaseOrderStatusDimension
    ) -> String {
        let trimmedFrom = rawFrom.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedTo = rawTo.trimmingCharacters(in: .whitespacesAndNewlines)
        let from = historyStatusText(rawFrom, dimension: dimension)
        let to = historyStatusText(rawTo, dimension: dimension)
        if trimmedFrom.isEmpty {
            return to
        }
        if trimmedTo.isEmpty {
            return from
        }
        if from == to {
            return from
        }
        return "\(from) → \(to)"
    }

    // MARK: - Phase 2 写操作资格与校验

    public static let updatePermission = "purchase-orders:update"
    public static let reviewPermission = "purchase-orders:review"
    public static let paymentPermission = "purchase-orders:payment"

    /// 工厂发货可操作货件：已确认、待发货阶段（已下单/备货中/部分发货）的活动且未发货货件。
    public static func eligibleFactoryShipmentParts(_ detail: PurchaseOrderDetail) -> [PurchaseOrderPart] {
        guard detail.orderStatus == .confirmed,
              [.ordered, .preparing, .partiallyShipped].contains(detail.fulfillmentStatus)
        else {
            return []
        }
        return detail.parts.filter { $0.status == .active && $0.shippedAt == nil }
    }

    /// 仓库收货可操作货件：已确认订单下活动、已发货且尚未入仓的货件。
    public static func eligibleWarehouseReceiptParts(_ detail: PurchaseOrderDetail) -> [PurchaseOrderPart] {
        guard detail.orderStatus == .confirmed else {
            return []
        }
        return detail.parts.filter {
            $0.status == .active && $0.shippedAt != nil && $0.warehouseReceivedAt == nil
        }
    }

    /// 详情入口工厂发货资格。
    public static func canFactoryShipment(detail: PurchaseOrderDetail, permissions: [String]) -> Bool {
        permissions.contains(updatePermission) && !eligibleFactoryShipmentParts(detail).isEmpty
    }

    /// 列表行入口工厂发货资格（列表摘要无货件明细，由 Sheet 重读详情二次校验）。
    public static func canFactoryShipment(item: PurchaseOrderListItem, permissions: [String]) -> Bool {
        permissions.contains(updatePermission)
            && item.orderStatus == .confirmed
            && [.ordered, .preparing, .partiallyShipped].contains(item.fulfillmentStatus)
    }

    /// 详情入口仓库收货资格。
    public static func canWarehouseReceipt(detail: PurchaseOrderDetail, permissions: [String]) -> Bool {
        permissions.contains(updatePermission) && !eligibleWarehouseReceiptParts(detail).isEmpty
    }

    /// 列表行入口仓库收货资格。
    public static func canWarehouseReceipt(item: PurchaseOrderListItem, permissions: [String]) -> Bool {
        permissions.contains(updatePermission)
            && item.orderStatus == .confirmed
            && item.pendingWarehousePartCount > 0
    }

    /// 取消采购单阻塞原因（与 Web 运营列表口径一致：允许审核中或已确认，且未发货、无有效付款）。
    public static func cancelBlockedReason(
        orderStatus: PurchaseOrderOrderStatus,
        fulfillmentStatus: PurchaseOrderFulfillmentStatus,
        paidAmount: String,
        permissions: [String],
        entryMode: PurchaseOrderViewMode
    ) -> String? {
        guard entryMode == .all else {
            return "待办视图不提供取消采购单入口"
        }
        guard permissions.contains(updatePermission) || permissions.contains(reviewPermission) else {
            return "当前账号无权取消采购单"
        }
        guard orderStatus == .pendingReview || orderStatus == .confirmed else {
            return "只有审核中或已确认的采购单可以取消"
        }
        guard fulfillmentStatus == .ordered || fulfillmentStatus == .preparing else {
            return "采购单已有货件发出，不能整单取消"
        }
        guard let paid = PurchaseOrdersFormatting.parseDecimal(paidAmount) else {
            return "付款金额不可用，请刷新后重试"
        }
        return paid == 0 ? nil : "采购单已有有效付款，请先作废付款后再取消"
    }

    /// 列表行取消资格。
    public static func canCancelOrder(
        item: PurchaseOrderListItem,
        permissions: [String],
        entryMode: PurchaseOrderViewMode
    ) -> Bool {
        cancelBlockedReason(
            orderStatus: item.orderStatus,
            fulfillmentStatus: item.fulfillmentStatus,
            paidAmount: item.paidAmount,
            permissions: permissions,
            entryMode: entryMode
        ) == nil
    }

    /// 详情入口取消资格。
    public static func canCancelOrder(
        detail: PurchaseOrderDetail,
        permissions: [String],
        entryMode: PurchaseOrderViewMode
    ) -> Bool {
        cancelBlockedReason(
            orderStatus: detail.orderStatus,
            fulfillmentStatus: detail.fulfillmentStatus,
            paidAmount: detail.amounts.paidAmount,
            permissions: permissions,
            entryMode: entryMode
        ) == nil
    }

    /// 采购单详情取消阻塞原因（供详情菜单/弹窗展示）。
    public static func cancelBlockedMessage(
        detail: PurchaseOrderDetail,
        permissions: [String],
        entryMode: PurchaseOrderViewMode
    ) -> String? {
        cancelBlockedReason(
            orderStatus: detail.orderStatus,
            fulfillmentStatus: detail.fulfillmentStatus,
            paidAmount: detail.amounts.paidAmount,
            permissions: permissions,
            entryMode: entryMode
        )
    }

    /// 统一文本规范化：去首尾空白并做 NFKC 兼容归一化。
    public static func normalizeText(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCompatibilityMapping
    }

    /// 必填原因/备注规范化；空或超过上限返回 nil。
    public static func normalizedRequiredReason(_ raw: String, maxLength: Int = 500) -> String? {
        let text = normalizeText(raw)
        guard !text.isEmpty, text.unicodeScalars.count <= maxLength else {
            return nil
        }
        return text
    }

    /// 选填文本规范化；空返回 nil；超长返回 nil（调用方应先检查超长）。
    public static func normalizedOptionalText(_ raw: String, maxLength: Int = 500) -> String? {
        let text = normalizeText(raw)
        guard text.unicodeScalars.count <= maxLength else {
            return nil
        }
        return text.isEmpty ? nil : text
    }

    /// 文本是否超过上限。
    public static func isTextTooLong(_ raw: String, maxLength: Int = 500) -> Bool {
        normalizeText(raw).unicodeScalars.count > maxLength
    }

    /// 工厂发货默认勾选：仅有一个可发货货件时默认选中，否则不选。
    public static func defaultFactoryShipmentSelection(detail: PurchaseOrderDetail) -> Set<String> {
        let eligible = eligibleFactoryShipmentParts(detail)
        return eligible.count == 1 ? Set(eligible.map(\.id)) : []
    }

    /// 仓库收货默认勾选：仅有一个待入仓货件时默认选中，否则不选。
    public static func defaultWarehouseReceiptSelection(detail: PurchaseOrderDetail) -> Set<String> {
        let eligible = eligibleWarehouseReceiptParts(detail)
        return eligible.count == 1 ? Set(eligible.map(\.id)) : []
    }

    /// 构建采购单工厂发货提交载荷。
    public static func makeFactoryShipmentSubmission(
        detail: PurchaseOrderDetail,
        selectedPartIDs: Set<String>,
        destinations: [String: String],
        trackingNumbers: [String: String],
        reason: String
    ) throws -> PurchaseOrderFactoryShipmentSubmission {
        let eligible = eligibleFactoryShipmentParts(detail)
        guard !eligible.isEmpty else {
            throw PurchaseOrderValidationError(message: "当前采购单没有可发货货件")
        }
        let eligibleIDs = Set(eligible.map(\.id))
        guard !selectedPartIDs.isEmpty else {
            throw PurchaseOrderValidationError(message: "请至少选择一个未发货货件")
        }
        guard selectedPartIDs.isSubset(of: eligibleIDs) else {
            throw PurchaseOrderValidationError(message: "所选货件已发货或不可发货，请刷新后重试")
        }
        if isTextTooLong(reason, maxLength: 500) {
            throw PurchaseOrderValidationError(message: "原因不能超过 500 字")
        }
        var parts: [PurchaseOrderFactoryShipmentPartSubmission] = []
        for part in detail.parts.sorted(by: { $0.partNumber < $1.partNumber })
        where eligibleIDs.contains(part.id) && selectedPartIDs.contains(part.id) {
            let warehouse = normalizeText(destinations[part.id] ?? "")
            guard !warehouse.isEmpty else {
                throw PurchaseOrderValidationError(message: "请为货件 \(part.displayNo) 选择目的仓")
            }
            let tracking = try normalizedTrackingNo(trackingNumbers[part.id] ?? "", part: part)
            parts.append(PurchaseOrderFactoryShipmentPartSubmission(
                partID: part.id,
                destinationWarehouseValue: warehouse,
                trackingNo: tracking
            ))
        }
        return PurchaseOrderFactoryShipmentSubmission(
            expectedVersion: detail.version,
            parts: parts,
            reason: normalizedOptionalText(reason, maxLength: 500)
        )
    }

    /// 物流单号校验：选填、100 code point 内、禁止控制字符。
    private static func normalizedTrackingNo(
        _ raw: String,
        part: PurchaseOrderPart
    ) throws -> String? {
        let trimmed = normalizeText(raw)
        guard !trimmed.isEmpty else { return nil }
        guard trimmed.unicodeScalars.count <= 100 else {
            throw PurchaseOrderValidationError(
                message: "货件 \(part.displayNo) 的物流单号不能超过 100 字"
            )
        }
        guard trimmed.rangeOfCharacter(from: .controlCharacters) == nil else {
            throw PurchaseOrderValidationError(
                message: "货件 \(part.displayNo) 的物流单号包含非法控制字符"
            )
        }
        return trimmed
    }

    /// 构建采购单仓库收货提交载荷。
    public static func makeWarehouseReceiptSubmission(
        detail: PurchaseOrderDetail,
        selectedPartIDs: Set<String>,
        receivedAt: Date?,
        remark: String,
        now: Date = Date()
    ) throws -> PurchaseOrderWarehouseReceiptSubmission {
        let eligible = eligibleWarehouseReceiptParts(detail)
        guard !eligible.isEmpty else {
            throw PurchaseOrderValidationError(message: "当前采购单没有待入仓货件")
        }
        let eligibleIDs = Set(eligible.map(\.id))
        guard !selectedPartIDs.isEmpty else {
            throw PurchaseOrderValidationError(message: "请至少选择一个待入仓货件")
        }
        guard selectedPartIDs.isSubset(of: eligibleIDs) else {
            throw PurchaseOrderValidationError(message: "所选货件不满足入仓条件，请刷新后重试")
        }
        if isTextTooLong(remark, maxLength: 500) {
            throw PurchaseOrderValidationError(message: "备注不能超过 500 字")
        }
        let selectedParts = eligible
            .filter { selectedPartIDs.contains($0.id) }
            .sorted { $0.partNumber < $1.partNumber }
        if let receivedAt {
            let tolerance: TimeInterval = 2
            guard receivedAt.timeIntervalSince1970.isFinite,
                  receivedAt <= now.addingTimeInterval(tolerance)
            else {
                throw PurchaseOrderValidationError(message: "入仓时间不能晚于当前时间")
            }
            let shippedDates = selectedParts.compactMap(\.shippedAt)
            guard shippedDates.count == selectedParts.count else {
                throw PurchaseOrderValidationError(message: "货件缺少发货时间，请刷新后重试")
            }
            if let latestShipped = shippedDates.max(), receivedAt < latestShipped {
                throw PurchaseOrderValidationError(message: "入仓时间不能早于货件的发货时间")
            }
        }
        return PurchaseOrderWarehouseReceiptSubmission(
            expectedVersion: detail.version,
            partIDs: selectedParts.map(\.id),
            receivedAt: receivedAt,
            remark: normalizedOptionalText(remark, maxLength: 500)
        )
    }

    /// 仓库收货成功提示：根据返回详情剩余待入仓货件生成。
    public static func warehouseReceiptSuccessMessage(_ updated: PurchaseOrderDetail) -> String {
        if updated.pendingWarehousePartCount > 0 {
            return "货物入仓已提交，仍有 \(updated.pendingWarehousePartCount) 个货件待入仓"
        }
        return "货物入仓已提交，全部货物已入仓"
    }

    /// 取消采购单原因校验（1–500 字）。
    public static func validateCancelReason(_ raw: String) -> String? {
        normalizedRequiredReason(raw, maxLength: 500) == nil ? "请填写取消原因（1–500 字）" : nil
    }

    /// 列表状态选项标题：有计数时附「标题 数量」。
    public static func statusOptionTitle(
        _ selection: PurchaseOrderStatusSelection,
        viewMode: PurchaseOrderViewMode,
        counts: PurchaseOrderStatusCounts?
    ) -> String {
        let title = selection.title(in: viewMode)
        guard let counts else {
            return title
        }
        return "\(title) \(counts.count(for: selection))"
    }
}
