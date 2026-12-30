import Foundation

/// 调货申请纯逻辑：权限/状态资格、产品映射、装柜收件人与代收校验、提交载荷构造。
public enum ShipmentStorageClaimLogic {
    /// 运营申请/撤回调货申请所需权限。
    public static let claimRequestPermission = "shipment-storage:claim-request"
    /// 认领映射确认原因最大 Unicode 码点数。
    public static let overrideReasonMaxLength = 500

    private static let posixLocale = Locale(identifier: "en_US_POSIX")

    // MARK: - 权限与状态资格

    /// 当前账号是否具备申请/撤回调货申请权限。
    public static func hasClaimRequestPermission(_ permissions: [String]) -> Bool {
        permissions.contains(claimRequestPermission)
    }

    /// 卡片「申请调货」禁用原因；null 表示当前可申请。
    public static func claimApplyDisabledReason(
        record: ShipmentStorageRecord,
        permissions: [String]
    ) -> String? {
        guard hasClaimRequestPermission(permissions) else {
            return "无申请调货权限"
        }
        if record.claimRequest != nil {
            return claimLockText
        }
        guard record.status == .inStorage else {
            return "当前状态为「\(record.status.title)」，不能申请调货"
        }
        return nil
    }

    /// 当前用户是否可撤回该记录的调货申请（需申请权限且为申请人）。
    public static func canWithdrawClaim(
        record: ShipmentStorageRecord,
        permissions: [String],
        currentUserID: String
    ) -> Bool {
        guard hasClaimRequestPermission(permissions),
              let request = record.claimRequest,
              !currentUserID.isEmpty
        else {
            return false
        }
        return request.applicant.id == currentUserID
    }

    /// 锁定的调货申请提示文案。
    private static var claimLockText: String {
        ShipmentStorageLogic.claimLockText
    }

    // MARK: - 产品名称规范化与映射

    /// 自定义产品名称规范化：NFKC、去首尾空白、连续空白折叠为单空格、转小写（与服务端一致）。
    public static func normalizeClaimProductName(_ value: String) -> String {
        value.precomposedStringWithCompatibilityMapping
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .lowercased()
    }

    /// 目标订单是否包含自定义产品行。
    public static func hasCustomTargetLine(_ targetLines: [ShipmentStorageTargetLine]) -> Bool {
        targetLines.contains { $0.lineType == .custom }
    }

    /// 预演认领产品映射：先按产品身份自动匹配，自定义产品剩余量可由用户显式选择一条
    /// 自定义目标行（进入跨产品人工确认），最终以服务端校验为准。
    public static func buildClaimMapping(
        allocations: [ShipmentStorageProductPreview],
        targetLines: [ShipmentStorageTargetLine],
        manualTargets: [String: String] = [:]
    ) -> ShipmentStorageClaimMapping {
        var remainingByLine: [String: Int] = [:]
        var lineByID: [String: ShipmentStorageTargetLine] = [:]
        for line in targetLines {
            remainingByLine[line.id] = line.quantity
            lineByID[line.id] = line
        }
        var rows: [ShipmentStorageClaimMappingRow] = []
        var unmatched: [ShipmentStorageClaimMappingUnmatched] = []
        let totalQuantity = allocations.reduce(0) { $0 + $1.quantity }

        for allocation in allocations {
            var remaining = allocation.quantity
            if allocation.lineType == .catalog || allocation.lineType == .custom {
                for line in targetLines {
                    if remaining <= 0 { break }
                    guard matchesProduct(allocation, line) else { continue }
                    let capacity = remainingByLine[line.id] ?? 0
                    let quantity = min(capacity, remaining)
                    guard quantity > 0 else { continue }
                    rows.append(mappingRow(
                        allocation: allocation,
                        target: line,
                        quantity: quantity,
                        mismatch: false,
                        index: rows.count
                    ))
                    remainingByLine[line.id] = capacity - quantity
                    remaining -= quantity
                }
            }
            if remaining > 0, allocation.lineType == .custom,
               let manualLineID = manualTargets[allocation.lineID],
               let manualLine = lineByID[manualLineID],
               manualLine.lineType == .custom
            {
                let capacity = remainingByLine[manualLine.id] ?? 0
                let quantity = min(capacity, remaining)
                if quantity > 0 {
                    rows.append(mappingRow(
                        allocation: allocation,
                        target: manualLine,
                        quantity: quantity,
                        mismatch: !matchesProduct(allocation, manualLine),
                        index: rows.count
                    ))
                    remainingByLine[manualLine.id] = capacity - quantity
                    remaining -= quantity
                }
            }
            if remaining > 0 {
                unmatched.append(ShipmentStorageClaimMappingUnmatched(
                    purchaseOrderLineID: allocation.lineID,
                    productName: allocation.productName,
                    remaining: remaining
                ))
            }
        }

        let mappedQuantity = rows.reduce(0) { $0 + $1.quantity }
        return ShipmentStorageClaimMapping(
            rows: rows,
            unmatched: unmatched,
            totalQuantity: totalQuantity,
            mappedQuantity: mappedQuantity,
            complete: totalQuantity > 0 && mappedQuantity == totalQuantity && unmatched.isEmpty,
            requiresConfirmation: rows.contains(where: \.mismatch)
        )
    }

    /// 需要手动选择目标销售行的自定义库存产品（未能自动映射的自定义来源行）。
    public static func manualTargetSources(
        allocations: [ShipmentStorageProductPreview],
        mapping: ShipmentStorageClaimMapping
    ) -> [ShipmentStorageProductPreview] {
        let unmatchedIDs = Set(mapping.unmatched.map(\.purchaseOrderLineID))
        return allocations.filter { $0.lineType == .custom && unmatchedIDs.contains($0.lineID) }
    }

    /// 校验并构造产品行映射提交载荷。
    public static func buildClaimLines(
        mapping: ShipmentStorageClaimMapping,
        overrideConfirmed: Bool,
        overrideReason: String
    ) -> Result<[ShipmentStorageClaimLinePayload], ShipmentStorageClaimValidationError> {
        guard mapping.complete else {
            return .failure(.mappingIncomplete)
        }
        let reason = overrideReason.trimmingCharacters(in: .whitespacesAndNewlines)
        if mapping.requiresConfirmation {
            guard overrideConfirmed, !reason.isEmpty else {
                return .failure(.overrideReasonRequired)
            }
            guard reason.unicodeScalars.count <= overrideReasonMaxLength else {
                return .failure(.overrideReasonTooLong)
            }
        }
        let lines = mapping.rows.map { row in
            ShipmentStorageClaimLinePayload(
                purchaseOrderLineID: row.purchaseOrderLineID,
                salesOrderLineID: row.targetLineID,
                quantity: row.quantity,
                productMatchOverride: row.mismatch ? true : nil,
                productMatchNote: row.mismatch ? reason : nil
            )
        }
        return .success(lines)
    }

    // MARK: - 装柜明细草稿与提交载荷

    /// 为每条装柜明细生成初始草稿（收件人取当前值，代收未编辑）。
    public static func defaultContainerDrafts(
        items: [ShipmentStorageContainerItem]
    ) -> [String: ShipmentStorageClaimContainerDraft] {
        var drafts: [String: ShipmentStorageClaimContainerDraft] = [:]
        for item in items {
            drafts[item.id] = ShipmentStorageClaimContainerDraft(
                loadingItemID: item.id,
                recipientName: item.recipientName ?? "",
                recipientPhone: item.recipientPhone ?? "",
                recipientAddress: item.recipientAddress ?? "",
                codAmountTwd: item.codAmountTwd,
                codTouched: false
            )
        }
        return drafts
    }

    /// 选择目标订单后，将各装柜明细收件人同步为目标订单客户（保留已编辑代收状态）。
    public static func syncContainerRecipients(
        drafts: [String: ShipmentStorageClaimContainerDraft],
        items: [ShipmentStorageContainerItem],
        recipientName: String,
        recipientPhone: String,
        recipientAddress: String
    ) -> [String: ShipmentStorageClaimContainerDraft] {
        var next = drafts
        for item in items {
            var draft = next[item.id] ?? ShipmentStorageClaimContainerDraft(
                loadingItemID: item.id,
                recipientName: item.recipientName ?? "",
                recipientPhone: item.recipientPhone ?? "",
                recipientAddress: item.recipientAddress ?? "",
                codAmountTwd: item.codAmountTwd,
                codTouched: false
            )
            draft.recipientName = recipientName
            draft.recipientPhone = recipientPhone
            draft.recipientAddress = recipientAddress
            next[item.id] = draft
        }
        return next
    }

    /// 装柜草稿基本必填检查（姓名/电话/地址去空白后非空），用于提交按钮禁用态。
    public static func containerDraftsHaveRequiredRecipients(
        items: [ShipmentStorageContainerItem],
        drafts: [String: ShipmentStorageClaimContainerDraft]
    ) -> Bool {
        items.allSatisfy { item in
            guard let draft = drafts[item.id] else { return false }
            return isNonEmpty(draft.recipientName)
                && isNonEmpty(draft.recipientPhone)
                && isNonEmpty(draft.recipientAddress)
        }
    }

    /// 校验并构造装柜明细收件人/代收提交载荷（无装柜明细返回空数组）。
    public static func buildContainerChanges(
        items: [ShipmentStorageContainerItem],
        drafts: [String: ShipmentStorageClaimContainerDraft]
    ) -> Result<[ShipmentStorageClaimContainerChangePayload], ShipmentStorageClaimValidationError> {
        var changes: [ShipmentStorageClaimContainerChangePayload] = []
        for item in items {
            guard let draft = drafts[item.id] else {
                return .failure(.recipientRequired)
            }
            let name: String
            switch normalizeRecipientText(draft.recipientName, limit: 128) {
            case .success(let value): name = value
            case .failure(let error): return .failure(error)
            }
            let phone: String
            switch normalizeRecipientText(draft.recipientPhone, limit: 128) {
            case .success(let value): phone = value
            case .failure(let error): return .failure(error)
            }
            let address: String
            switch normalizeRecipientText(draft.recipientAddress, limit: 2000) {
            case .success(let value): address = value
            case .failure(let error): return .failure(error)
            }
            let codAmount: String?
            if draft.codTouched {
                switch normalizeClaimCodAmount(draft.codAmountTwd) {
                case .success(let value): codAmount = value
                case .failure(let error): return .failure(error)
                }
            }
            else {
                codAmount = nil
            }
            changes.append(ShipmentStorageClaimContainerChangePayload(
                loadingItemID: item.id,
                expectedVersion: item.version,
                recipientName: name,
                recipientPhone: phone,
                recipientAddress: address,
                codTouched: draft.codTouched,
                codAmountTwd: codAmount
            ))
        }
        return .success(changes)
    }

    // MARK: - 私有辅助

    private static func matchesProduct(
        _ allocation: ShipmentStorageProductPreview,
        _ line: ShipmentStorageTargetLine
    ) -> Bool {
        if allocation.lineType != line.lineType {
            return false
        }
        switch line.lineType {
        case .catalog:
            guard let allocationProductID = allocation.productID,
                  let lineProductID = line.productID
            else {
                return false
            }
            return allocationProductID == lineProductID
        case .custom:
            return allocation.normalizedNames.contains(normalizeClaimProductName(line.productName))
        case .unresolved:
            return false
        }
    }

    private static func mappingRow(
        allocation: ShipmentStorageProductPreview,
        target: ShipmentStorageTargetLine,
        quantity: Int,
        mismatch: Bool,
        index: Int
    ) -> ShipmentStorageClaimMappingRow {
        ShipmentStorageClaimMappingRow(
            key: "\(allocation.lineID):\(target.id):\(index)",
            purchaseOrderLineID: allocation.lineID,
            sourceLineNumber: allocation.lineNumber,
            sourceProductName: allocation.productName,
            sourceProductDescription: allocation.productDescription,
            targetLineID: target.id,
            targetLineNumber: target.lineNumber,
            targetProductName: target.productName,
            targetProductDescription: target.description,
            quantity: quantity,
            mismatch: mismatch
        )
    }

    private static func normalizeRecipientText(
        _ raw: String,
        limit: Int
    ) -> Result<String, ShipmentStorageClaimValidationError> {
        if hasInvalidControlCharacters(raw) {
            return .failure(.invalidRecipientText)
        }
        let normalized = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else {
            return .failure(.recipientRequired)
        }
        guard normalized.unicodeScalars.count <= limit else {
            return .failure(.recipientTooLong)
        }
        return .success(normalized)
    }

    private static func hasInvalidControlCharacters(_ value: String) -> Bool {
        for scalar in value.unicodeScalars {
            if scalar == "\n" || scalar == "\r" || scalar == "\t" {
                continue
            }
            if scalar.properties.generalCategory == .control
                || scalar.properties.generalCategory == .surrogate
            {
                return true
            }
        }
        return false
    }

    /// 非负代收金额归一化：空/空白为 nil（取消代收），固定两位小数；最多 28 位整数。
    private static func normalizeClaimCodAmount(
        _ raw: String?
    ) -> Result<String?, ShipmentStorageClaimValidationError> {
        guard let raw else { return .success(nil) }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return .success(nil)
        }
        let pattern = #"^(?:0|[1-9]\d{0,27})(?:\.\d{1,2})?$"#
        guard trimmed.range(of: pattern, options: .regularExpression) != nil else {
            return .failure(.invalidCodAmount)
        }
        let segments = trimmed.split(separator: ".", omittingEmptySubsequences: false)
        let integer = String(segments[0])
        let fraction = segments.count == 2 ? String(segments[1]) : ""
        let padded = fraction.padding(toLength: 2, withPad: "0", startingAt: 0)
        return .success("\(integer).\(padded)")
    }

    private static func isNonEmpty(_ value: String) -> Bool {
        !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
