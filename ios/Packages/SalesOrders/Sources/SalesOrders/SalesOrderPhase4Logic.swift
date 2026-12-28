import Foundation
import Networking

/// Phase 4 表单校验失败（仅承载可直接展示的中文原因，不暴露服务端内部细节）。
public struct SalesOrderPhase4ValidationError: Error, Equatable, Sendable {
    public let message: String

    public init(message: String) {
        self.message = message
    }
}

/// 新增采购表单行构建输入（由页面模型从来源行与用户输入组装）。
public struct SalesOrderNewPurchaseLineBuildInput: Equatable, Sendable {
    public let sourceLine: SalesOrderPurchaseSourceLine
    public let name: String
    public let description: String
    public let price: String
    public let quantity: String

    public init(
        sourceLine: SalesOrderPurchaseSourceLine,
        name: String,
        description: String,
        price: String,
        quantity: String
    ) {
        self.sourceLine = sourceLine
        self.name = name
        self.description = description
        self.price = price
        self.quantity = quantity
    }
}

/// 销售订单 Phase 4 权限、入口资格、字段校验与请求载荷构建。
///
/// 所有规则均与服务端契约保持一致：服务端事务仍是最终权威，移动端只做入口展示、
/// 即时字段校验与安全载荷构造，避免把明显非法请求提交到服务端。
public enum SalesOrderPhase4Logic {
    public static let updateOrderPermission = "sales-orders:update"
    public static let readOrderPermission = "sales-orders:read"
    public static let reverseTerminationPermission = "sales-orders:reverse-termination"
    public static let voidReceiptPermission = "sales-receipts:void"
    public static let createPurchasePermission = "purchase-orders:create"
    public static let updatePurchasePermission = "purchase-orders:update"
    public static let readPurchasePermission = "purchase-orders:read"
    public static let paymentPurchasePermission = "purchase-orders:payment"
    public static let correctPurchasePermission = "purchase-orders:correction"
    public static let viewCloseoutPermission = "sales-orders:read"

    public static let reasonMaxLength = 500
    public static let remarkMaxLength = 1000
    public static let trackingNoMaxLength = 100

    // MARK: - 入口资格

    /// 终止订单入口：具备更新权限、订单已确认且尚未签收。
    ///
    /// 在途收款申请、状态与货件是否允许由 `termination-context` 二次确认。
    public static func canTerminate(detail: SalesOrderDetail, permissions: [String]) -> Bool {
        permissions.contains(updateOrderPermission)
            && detail.orderStatus == .confirmed
            && detail.fulfillmentStatus != .signed
    }

    /// 撤销终止入口：具备冲正权限且订单已终止。
    public static func canReverseTermination(detail: SalesOrderDetail, permissions: [String]) -> Bool {
        permissions.contains(reverseTerminationPermission)
            && detail.orderStatus == .terminated
    }

    /// 作废收款入口：具备作废权限，且仅历史收款（LEGACY）且尚未作废。
    public static func canVoidPayment(_ payment: SalesOrderPayment, permissions: [String]) -> Bool {
        permissions.contains(voidReceiptPermission)
            && payment.origin == .legacy
            && !payment.isVoided
    }

    /// 结单核算入口：已完成订单且具备只读权限。
    public static func canViewCloseout(detail: SalesOrderDetail, permissions: [String]) -> Bool {
        permissions.contains(viewCloseoutPermission) && detail.orderStatus == .completed
    }

    /// 工厂发货入口：同时具备销售单更新、采购单更新与采购单读取权限，订单待发货。
    public static func canFactoryShipment(detail: SalesOrderDetail, permissions: [String]) -> Bool {
        permissions.contains(updateOrderPermission)
            && permissions.contains(updatePurchasePermission)
            && permissions.contains(readPurchasePermission)
            && detail.orderStatus == .confirmed
            && detail.fulfillmentStatus == .preparing
    }

    /// 货物入仓入口：与工厂发货相同权限集，订单处于待入仓。
    public static func canWarehouseReceipt(detail: SalesOrderDetail, permissions: [String]) -> Bool {
        permissions.contains(updateOrderPermission)
            && permissions.contains(updatePurchasePermission)
            && permissions.contains(readPurchasePermission)
            && detail.orderStatus == .confirmed
            && detail.fulfillmentStatus == .landTransit
    }

    /// 新增采购入口：具备采购创建权限，订单已确认且处于待采购阶段。
    public static func canCreatePurchase(detail: SalesOrderDetail, permissions: [String]) -> Bool {
        permissions.contains(createPurchasePermission)
            && detail.orderStatus == .confirmed
            && detail.fulfillmentStatus == .pending
    }

    /// 误建采购纠正入口：同时具备纠正与采购付款权限，订单处于已确认状态。
    public static func canCorrectPurchase(detail: SalesOrderDetail, permissions: [String]) -> Bool {
        permissions.contains(correctPurchasePermission)
            && permissions.contains(paymentPurchasePermission)
            && detail.orderStatus == .confirmed
    }

    // MARK: - 通用文本

    /// NFKC 文本规范化（与服务端一致）。
    public static func normalizeText(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCompatibilityMapping
    }

    /// 必填原因规范化；空或超过 500 个 Unicode 标量返回 nil。
    public static func normalizedReason(_ raw: String) -> String? {
        let text = normalizeText(raw)
        guard !text.isEmpty, text.unicodeScalars.count <= reasonMaxLength else {
            return nil
        }
        return text
    }

    /// 选填文本规范化并校验上限；超限返回 nil，空白返回 nil。
    public static func normalizedOptionalText(_ raw: String, maxLength: Int) -> String? {
        let text = normalizeText(raw)
        guard text.unicodeScalars.count <= maxLength else { return nil }
        return text.isEmpty ? nil : text
    }

    /// 选填文本是否超长。
    public static func isTextTooLong(_ raw: String, maxLength: Int) -> Bool {
        normalizeText(raw).unicodeScalars.count > maxLength
    }

    // MARK: - 终止订单

    /// 校验终止订单表单并返回可提交原因；无待处理货件时通过现有状态更新接口终止。
    public static func validateTermination(
        context: SalesOrderTerminationContext,
        reason: String,
        shipmentIDs: [String],
        overseasWarehouseValue: String?,
        loadGroupHandling: SalesOrderLoadGroupHandling?
    ) -> String? {
        guard context.canTerminate else {
            return context.blockedReason?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty
                ?? "当前订单不满足终止条件"
        }
        guard let normalizedReason = normalizedReason(reason) else {
            return "请填写终止原因（1–500 字）"
        }
        _ = normalizedReason
        let pendingIDs = Set(context.pendingShipments.map(\.id))
        if pendingIDs.isEmpty {
            return nil
        }
        guard Set(shipmentIDs) == pendingIDs, shipmentIDs.count == pendingIDs.count else {
            return "终止订单必须包含全部 \(pendingIDs.count) 个待处理货件"
        }
        if context.hasLoadedPendingShipment {
            let warehouse = normalizeText(overseasWarehouseValue ?? "")
            guard !warehouse.isEmpty else {
                return "存在已装柜货件，请选择海外仓"
            }
            guard loadGroupHandling != nil else {
                return "请选择同票合并组货件的处理方式"
            }
        }
        return nil
    }

    /// 构建终止提交载荷；调用方应先通过 `validateTermination` 校验。
    public static func makeTerminationSubmission(
        context: SalesOrderTerminationContext,
        reason: String,
        overseasWarehouseValue: String? = nil,
        loadGroupHandling: SalesOrderLoadGroupHandling? = nil
    ) throws -> SalesOrderTerminationSubmission {
        let normalizedReason = normalizeText(reason)
        let shipmentIDs = context.pendingShipments.map(\.id)
        if let error = validateTermination(
            context: context,
            reason: normalizedReason,
            shipmentIDs: shipmentIDs,
            overseasWarehouseValue: overseasWarehouseValue,
            loadGroupHandling: loadGroupHandling
        ) {
            throw SalesOrderPhase4ValidationError(message: error)
        }
        if shipmentIDs.isEmpty {
            return SalesOrderTerminationSubmission(reason: normalizedReason, shipmentIDs: [])
        }
        if context.hasLoadedPendingShipment {
            return SalesOrderTerminationSubmission(
                reason: normalizedReason,
                shipmentIDs: shipmentIDs,
                overseasWarehouseValue: normalizeText(overseasWarehouseValue ?? ""),
                loadGroupHandling: loadGroupHandling
            )
        }
        return SalesOrderTerminationSubmission(reason: normalizedReason, shipmentIDs: shipmentIDs)
    }

    /// 依据上下文与当前选择推导默认合并组处理方式：有已装柜货件默认释放装柜，否则为 nil。
    public static func defaultLoadGroupHandling(
        for context: SalesOrderTerminationContext
    ) -> SalesOrderLoadGroupHandling? {
        context.hasLoadedPendingShipment ? .revoke : nil
    }

    // MARK: - 撤销终止

    /// 校验撤销终止表单：必须精确输入订单编号并填写原因。
    public static func validateTerminationReversal(
        context: SalesOrderTerminationReversalContext,
        confirmOrderNo: String,
        reason: String
    ) -> String? {
        if !context.canApply {
            return context.blockers.first?.message.nonEmpty ?? "当前订单不满足撤销终止条件"
        }
        let normalizedReason = normalizeText(reason)
        guard !normalizedReason.isEmpty, normalizedReason.unicodeScalars.count <= reasonMaxLength else {
            return "请填写撤销原因（1–500 字）"
        }
        let confirmed = normalizeText(confirmOrderNo)
        guard confirmed == context.orderNo else {
            return "确认订单编号不匹配，请精确输入 \(context.orderNo)"
        }
        guard !context.storageRecordIDs.isEmpty else {
            return "当前订单没有可恢复的寄仓记录"
        }
        return nil
    }

    /// 构建撤销终止提交载荷。
    public static func makeTerminationReversalSubmission(
        context: SalesOrderTerminationReversalContext,
        confirmOrderNo: String,
        reason: String
    ) throws -> SalesOrderTerminationReversalSubmission {
        if let error = validateTerminationReversal(
            context: context,
            confirmOrderNo: confirmOrderNo,
            reason: reason
        ) {
            throw SalesOrderPhase4ValidationError(message: error)
        }
        return SalesOrderTerminationReversalSubmission(
            expectedVersion: context.version,
            confirmOrderNo: normalizeText(confirmOrderNo),
            reason: normalizeText(reason),
            storageRecordIDs: context.storageRecordIDs
        )
    }

    // MARK: - 作废收款

    /// 校验作废收款原因（1–500 字）。
    public static func validatePaymentVoid(reason: String) -> String? {
        normalizedReason(reason) == nil ? "请填写作废原因（1–500 字）" : nil
    }

    // MARK: - 工厂发货

    /// 工厂发货默认选择：全单仅一个可发货货件时默认勾选，否则不勾选。
    public static func defaultFactoryShipmentSelection(
        context: SalesOrderFactoryShipmentContext
    ) -> Set<String> {
        let eligible = context.eligibleParts
        return eligible.count == 1 ? Set(eligible.map(\.id)) : []
    }

    /// 构建工厂发货提交载荷。
    ///
    /// 所选货件必须属于可发货集合；每个货件必须选择目的仓；物流单号仅提交去除空白后的非空值，
    /// 拒绝控制字符与超长输入；按采购单分组携带上下文版本。
    public static func makeFactoryShipmentSubmission(
        context: SalesOrderFactoryShipmentContext,
        selectedPartIDs: Set<String>,
        destinations: [String: String],
        trackingNumbers: [String: String],
        mode: SalesOrderFactoryShipmentMode,
        reason: String
    ) throws -> SalesOrderFactoryShipmentSubmission {
        let eligibleParts = context.eligibleParts
        let eligibleIDs = Set(eligibleParts.map(\.id))
        guard !selectedPartIDs.isEmpty else {
            throw SalesOrderPhase4ValidationError(message: "请至少选择一个未发货货件")
        }
        guard selectedPartIDs.isSubset(of: eligibleIDs) else {
            throw SalesOrderPhase4ValidationError(message: "所选货件已发货或不可发货，请刷新后重试")
        }
        if mode == .allPending, selectedPartIDs != eligibleIDs {
            throw SalesOrderPhase4ValidationError(message: "全选未发货必须包含全部可发货货件")
        }
        if isTextTooLong(reason, maxLength: reasonMaxLength) {
            throw SalesOrderPhase4ValidationError(message: "原因不能超过 500 字")
        }

        var targets: [SalesOrderFactoryShipmentTargetSubmission] = []
        for order in context.purchaseOrders {
            let selected = order.eligibleParts.filter { selectedPartIDs.contains($0.id) }
            guard !selected.isEmpty else { continue }
            var partSubmissions: [SalesOrderFactoryShipmentPartSubmission] = []
            for part in selected {
                let warehouse = normalizeText(destinations[part.id] ?? "")
                guard !warehouse.isEmpty else {
                    throw SalesOrderPhase4ValidationError(
                        message: "请为货件 \(part.displayNo) 选择目的仓"
                    )
                }
                let tracking = try normalizedTrackingNo(trackingNumbers[part.id] ?? "", part: part)
                partSubmissions.append(SalesOrderFactoryShipmentPartSubmission(
                    partID: part.id,
                    destinationWarehouseValue: warehouse,
                    trackingNo: tracking
                ))
            }
            targets.append(SalesOrderFactoryShipmentTargetSubmission(
                purchaseOrderID: order.id,
                expectedVersion: order.version,
                selectedParts: partSubmissions
            ))
        }
        return SalesOrderFactoryShipmentSubmission(
            mode: mode,
            targets: targets,
            reason: normalizedOptionalText(reason, maxLength: reasonMaxLength)
        )
    }

    /// 物流单号校验：选填、100 code point 内、不得包含控制字符。
    private static func normalizedTrackingNo(
        _ raw: String,
        part: SalesOrderPurchasePart
    ) throws -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let normalized = normalizeText(trimmed)
        guard normalized.unicodeScalars.count <= trackingNoMaxLength else {
            throw SalesOrderPhase4ValidationError(
                message: "货件 \(part.displayNo) 的物流单号不能超过 \(trackingNoMaxLength) 字"
            )
        }
        guard normalized.rangeOfCharacter(from: .controlCharacters) == nil else {
            throw SalesOrderPhase4ValidationError(
                message: "货件 \(part.displayNo) 的物流单号包含非法控制字符"
            )
        }
        return normalized
    }

    // MARK: - 仓库入仓

    /// 入仓默认选择：全部收货货件仅一个时默认勾选。
    public static func defaultWarehouseReceiptSelection(
        context: SalesOrderWarehouseReceiptContext
    ) -> Set<String> {
        let eligible = context.eligibleParts
        return eligible.count == 1 ? Set(eligible.map(\.id)) : []
    }

    /// 构建仓库收货提交载荷。
    ///
    /// `receivedAt` 为空表示交由服务端取当前时间；若填写，不得晚于当前时间，
    /// 且不得早于所选货件中最晚的发货时间。
    public static func makeWarehouseReceiptSubmission(
        context: SalesOrderWarehouseReceiptContext,
        selectedPartIDs: Set<String>,
        receivedAt: Date?,
        remark: String,
        now: Date = Date()
    ) throws -> SalesOrderWarehouseReceiptSubmission {
        let eligibleParts = context.eligibleParts
        let eligibleIDs = Set(eligibleParts.map(\.id))
        guard !selectedPartIDs.isEmpty else {
            throw SalesOrderPhase4ValidationError(message: "请至少选择一个待入仓货件")
        }
        guard selectedPartIDs.isSubset(of: eligibleIDs) else {
            throw SalesOrderPhase4ValidationError(message: "所选货件不满足入仓条件，请刷新后重试")
        }
        if isTextTooLong(remark, maxLength: reasonMaxLength) {
            throw SalesOrderPhase4ValidationError(message: "备注不能超过 500 字")
        }
        let selectedParts = eligibleParts.filter { selectedPartIDs.contains($0.id) }
        if let receivedAt {
            let tolerance: TimeInterval = 2
            guard receivedAt.timeIntervalSince1970.isFinite, receivedAt <= now.addingTimeInterval(tolerance) else {
                throw SalesOrderPhase4ValidationError(message: "入仓时间不能晚于当前时间")
            }
            let shippedDates = selectedParts.compactMap(\.shippedAt)
            guard shippedDates.count == selectedParts.count else {
                throw SalesOrderPhase4ValidationError(message: "货件缺少发货时间，请刷新后重试")
            }
            if let latestShipped = shippedDates.max(), receivedAt < latestShipped {
                throw SalesOrderPhase4ValidationError(message: "入仓时间不能早于货件的发货时间")
            }
        }

        var targets: [SalesOrderWarehouseReceiptTargetSubmission] = []
        for order in context.purchaseOrders {
            let partIDs = order.eligibleParts
                .filter { selectedPartIDs.contains($0.id) }
                .map(\.id)
            guard !partIDs.isEmpty else { continue }
            targets.append(SalesOrderWarehouseReceiptTargetSubmission(
                purchaseOrderID: order.id,
                expectedVersion: order.version,
                partIDs: partIDs
            ))
        }
        return SalesOrderWarehouseReceiptSubmission(
            targets: targets,
            receivedAt: receivedAt,
            remark: normalizedOptionalText(remark, maxLength: reasonMaxLength)
        )
    }

    // MARK: - 新增采购

    /// 校验收款账户是否完整（自定义供应商至少 1 个、最多 3 个且方式不重复）。
    public static func validatePaymentAccounts(
        _ accounts: [SalesOrderPaymentRecipientAccountSubmission]
    ) -> String? {
        guard !accounts.isEmpty else {
            return "自定义采购至少需要配置 1 个收款账户"
        }
        guard accounts.count <= 3 else {
            return "最多配置 3 个收款账户"
        }
        var methods = Set<SalesOrderPaymentRecipientMethod>()
        for account in accounts {
            guard methods.insert(account.paymentMethod).inserted else {
                return "每种收款方式只能配置一个账户"
            }
            let name = normalizeText(account.recipientName)
            guard !name.isEmpty, name.unicodeScalars.count <= 128 else {
                return "请填写收款人姓名（1–128 字）"
            }
            switch account.paymentMethod {
            case .alipay, .wechat:
                guard let qr = account.qrMediaAssetID, SalesOrderEditingSupport.isLowercaseUUIDv4(qr) else {
                    return "\(account.paymentMethod.title)需上传收款码"
                }
                guard account.bankName == nil, account.bankAccount == nil, account.bankBranch == nil else {
                    return "\(account.paymentMethod.title)不应填写银行信息"
                }
            case .bankTransfer:
                let bankName = normalizeText(account.bankName ?? "")
                let bankAccount = normalizeText(account.bankAccount ?? "")
                guard !bankName.isEmpty, bankName.unicodeScalars.count <= 128,
                      !bankAccount.isEmpty, bankAccount.unicodeScalars.count <= 128 else {
                    return "银行转账需填写银行名称和账号"
                }
                if let branch = account.bankBranch,
                   normalizeText(branch).unicodeScalars.count > 128 {
                    return "开户支行不能超过 128 字"
                }
                guard account.qrMediaAssetID == nil else {
                    return "银行转账不应上传收款码"
                }
            }
        }
        return nil
    }

    /// 构建新增采购提交载荷。
    ///
    /// 移动端默认将所有明细合并到单个货件（key 由调用方冻结并重试复用）；
    /// 采购总价由明细单价 × 数量精确求和，尾款自动等于总价减定金。
    public static func makePurchaseOrderSubmission(
        salesOrderID: String,
        productMode: SalesOrderPurchaseProductMode,
        supplierValue: String,
        customSupplierName: String,
        paymentAccounts: [SalesOrderPaymentRecipientAccountSubmission],
        orderDate: String,
        resolutionToken: String?,
        lines: [SalesOrderNewPurchaseLineBuildInput],
        depositDueAmount depositInput: String,
        remark: String,
        partKey: String,
        now: Date = Date()
    ) throws -> SalesOrderNewPurchaseSubmission {
        guard !lines.isEmpty else {
            throw SalesOrderPhase4ValidationError(message: "请至少保留一条采购明细")
        }
        guard lines.count <= 100 else {
            throw SalesOrderPhase4ValidationError(message: "采购明细不能超过 100 行")
        }
        guard SalesOrderEditingSupport.isLowercaseUUIDv4(partKey) else {
            throw SalesOrderPhase4ValidationError(message: "货件标识无效，请重新打开表单")
        }
        let today = SalesOrderEditingSupport.businessToday(now)
        guard SalesOrderEditingSupport.isValidOrderDate(orderDate, today: today) else {
            throw SalesOrderPhase4ValidationError(message: "采购日期必须是有效日期且不晚于今天")
        }
        guard let token = resolutionToken, isValidResolutionToken(token) else {
            throw SalesOrderPhase4ValidationError(message: "采购唛头规则未就绪：\(resolutionMessageFallback)")
        }
        if isTextTooLong(remark, maxLength: remarkMaxLength) {
            throw SalesOrderPhase4ValidationError(message: "备注不能超过 1000 字")
        }

        let supplierValueTrimmed = normalizeText(supplierValue)
        let customSupplierTrimmed = normalizeText(customSupplierName)
        switch productMode {
        case .catalog:
            guard !supplierValueTrimmed.isEmpty, supplierValueTrimmed.unicodeScalars.count <= 64 else {
                throw SalesOrderPhase4ValidationError(message: "请选择产品库供应商")
            }
            guard paymentAccounts.isEmpty else {
                throw SalesOrderPhase4ValidationError(message: "产品库采购无需填写收款账户")
            }
        case .custom:
            guard !customSupplierTrimmed.isEmpty, customSupplierTrimmed.unicodeScalars.count <= 128 else {
                throw SalesOrderPhase4ValidationError(message: "请填写自定义供应商名称（1–128 字）")
            }
            if let error = validatePaymentAccounts(paymentAccounts) {
                throw SalesOrderPhase4ValidationError(message: error)
            }
        }

        var submissions: [SalesOrderNewPurchaseLineSubmission] = []
        var partItems: [SalesOrderPurchasePartItem] = []
        var total = SalesOrderAmount.zero
        for (index, input) in lines.enumerated() {
            let source = input.sourceLine
            guard source.lineType == (productMode == .catalog ? .catalog : .custom) else {
                throw SalesOrderPhase4ValidationError(message: "第 \(index + 1) 行产品类型与采购模式不匹配")
            }
            guard let quantity = SalesOrderEditingSupport.positiveQuantity(input.quantity) else {
                throw SalesOrderPhase4ValidationError(message: "第 \(index + 1) 行数量必须是正整数")
            }
            guard quantity <= source.remainingQuantity else {
                throw SalesOrderPhase4ValidationError(
                    message: "第 \(index + 1) 行数量不能超过待采购数量 \(source.remainingQuantity)"
                )
            }
            let priceText = normalizeText(input.price)
            guard let price = SalesOrderEditingSupport.canonicalAmount(priceText),
                  let priceAmount = SalesOrderAmount(price)
            else {
                throw SalesOrderPhase4ValidationError(
                    message: "第 \(index + 1) 行采购单价必须是非负且最多两位小数的金额"
                )
            }
            let description = normalizedOptionalText(input.description, maxLength: 1000)
            let rawDescription = normalizeText(input.description)
            if rawDescription.unicodeScalars.count > 1000 {
                throw SalesOrderPhase4ValidationError(message: "第 \(index + 1) 行备注不能超过 1000 字")
            }
            switch productMode {
            case .catalog:
                guard let productID = source.productID, !productID.isEmpty else {
                    throw SalesOrderPhase4ValidationError(message: "第 \(index + 1) 行缺少产品库产品标识")
                }
                submissions.append(SalesOrderNewPurchaseLineSubmission(
                    lineType: .catalog,
                    productID: productID,
                    sourceSalesOrderLineID: source.id,
                    name: nil,
                    description: description,
                    referencePurchaseUnitPriceAmount: nil,
                    actualPurchaseUnitPriceAmount: price,
                    quantity: quantity
                ))
            case .custom:
                let name = normalizeText(input.name)
                guard !name.isEmpty, name.unicodeScalars.count <= 128 else {
                    throw SalesOrderPhase4ValidationError(message: "第 \(index + 1) 行名称不能为空且不超过 128 字")
                }
                submissions.append(SalesOrderNewPurchaseLineSubmission(
                    lineType: .custom,
                    productID: nil,
                    sourceSalesOrderLineID: source.id,
                    name: name,
                    description: description,
                    referencePurchaseUnitPriceAmount: price,
                    actualPurchaseUnitPriceAmount: price,
                    quantity: quantity
                ))
            }
            total = total + priceAmount.multiplied(by: quantity)
            partItems.append(SalesOrderPurchasePartItem(
                purchaseOrderLineID: "",
                lineNumber: index + 1,
                quantity: quantity
            ))
        }
        guard !total.isNegative else {
            throw SalesOrderPhase4ValidationError(message: "采购金额无效")
        }
        let totalString = total.canonicalString
        guard !depositInput.contains("-") else {
            throw SalesOrderPhase4ValidationError(message: "定金金额无效")
        }
        guard let depositCanonical = SalesOrderEditingSupport.canonicalAmount(depositInput),
              let depositAmount = SalesOrderAmount(depositCanonical)
        else {
            throw SalesOrderPhase4ValidationError(message: "定金金额必须是非负且最多两位小数的金额")
        }
        guard depositAmount <= total else {
            throw SalesOrderPhase4ValidationError(message: "定金不能超过采购总价 \(totalString)")
        }
        let balance = total - depositAmount

        let accounts = productMode == .custom ? paymentAccounts : []
        let normalizedAccounts = accounts.map { account -> SalesOrderPaymentRecipientAccountSubmission in
            let name = normalizeText(account.recipientName)
            switch account.paymentMethod {
            case .alipay, .wechat:
                return SalesOrderPaymentRecipientAccountSubmission(
                    paymentMethod: account.paymentMethod,
                    recipientName: name,
                    qrMediaAssetID: account.qrMediaAssetID
                )
            case .bankTransfer:
                let branch = normalizedOptionalText(account.bankBranch ?? "", maxLength: 128)
                return SalesOrderPaymentRecipientAccountSubmission(
                    paymentMethod: .bankTransfer,
                    recipientName: name,
                    bankName: normalizeText(account.bankName ?? ""),
                    bankAccount: normalizeText(account.bankAccount ?? ""),
                    bankBranch: branch
                )
            }
        }

        return SalesOrderNewPurchaseSubmission(
            productMode: productMode,
            salesOrderID: salesOrderID,
            supplierValue: productMode == .catalog ? supplierValueTrimmed : nil,
            customSupplierName: productMode == .custom ? customSupplierTrimmed : nil,
            paymentAccounts: normalizedAccounts,
            orderDate: orderDate,
            expectedShippingMarkResolution: token,
            lines: submissions,
            parts: [
                SalesOrderNewPurchasePartSubmission(key: partKey, items: partItems),
            ],
            purchaseTotalAmount: totalString,
            depositDueAmount: depositCanonical,
            balanceDueAmount: balance.canonicalString,
            remark: normalizedOptionalText(remark, maxLength: remarkMaxLength)
        )
    }

    private static let resolutionMessageFallback = "请检查供应商与唛头规则配置"

    /// 预检摘要必须是 64 位小写十六进制字符串。
    public static func isValidResolutionToken(_ token: String) -> Bool {
        token.range(of: "^[0-9a-f]{64}$", options: .regularExpression) != nil
    }

    // MARK: - 误建采购纠正

    /// 校验误建采购纠正：必须精确输入订单编号并填写原因。
    public static func validatePurchaseCorrection(
        context: SalesOrderCorrectionContext,
        confirmOrderNo: String,
        reason: String
    ) -> String? {
        if !context.canApply {
            return context.blockers.first?.message.nonEmpty ?? "当前订单不满足退回待采购条件"
        }
        let normalizedReason = normalizeText(reason)
        guard !normalizedReason.isEmpty, normalizedReason.unicodeScalars.count <= reasonMaxLength else {
            return "请填写纠正原因（1–500 字）"
        }
        guard normalizeText(confirmOrderNo) == context.salesOrderNo else {
            return "确认订单编号不匹配，请精确输入 \(context.salesOrderNo)"
        }
        return nil
    }

    /// 构建误建采购纠正提交载荷。
    public static func makePurchaseCorrectionSubmission(
        context: SalesOrderCorrectionContext,
        confirmOrderNo: String,
        reason: String
    ) throws -> SalesOrderCorrectionSubmission {
        if let error = validatePurchaseCorrection(
            context: context,
            confirmOrderNo: confirmOrderNo,
            reason: reason
        ) {
            throw SalesOrderPhase4ValidationError(message: error)
        }
        return SalesOrderCorrectionSubmission(
            input: PurchaseCorrectionRequestInput(
                salesOrderID: context.salesOrderID,
                expectedSalesOrderVersion: context.version,
                purchaseOrders: context.purchaseOrders.map { po in
                    PurchaseCorrectionOrderVersionInput(
                        purchaseOrderID: po.id,
                        expectedVersion: po.version
                    )
                },
                reason: normalizeText(reason),
                confirmOrderNo: normalizeText(confirmOrderNo)
            )
        )
    }

    // MARK: - 展示辅助

    /// 资金变更类别筛选顺序（隐藏类别不展示）。
    public static func fundChangeCategoryFilters(
        categoryCounts: [SalesOrderFundChangeCategory: Int],
        hiddenCategories: [SalesOrderFundChangeCategory]
    ) -> [SalesOrderFundChangeCategoryFilter] {
        let hidden = Set(hiddenCategories)
        var filters: [SalesOrderFundChangeCategoryFilter] = [.all]
        for category in SalesOrderFundChangeCategory.allCases where !hidden.contains(category) {
            if (categoryCounts[category] ?? 0) > 0 || category != .invoiceCost {
                if let filter = SalesOrderFundChangeCategoryFilter(rawValue: category.rawValue) {
                    filters.append(filter)
                }
            }
        }
        return filters
    }

    /// 结单核算是否有数据差异提示（约定合计 − 实收 ≠ 未结）。
    public static func hasCloseoutReceiptDiscrepancy(_ closeout: SalesOrderCloseout) -> Bool {
        guard
            let agreed = SalesOrderAmount(closeout.sales.agreedTotalAmount),
            let received = SalesOrderAmount(closeout.sales.receivedAmount),
            let outstanding = SalesOrderAmount(closeout.sales.outstandingAmount)
        else {
            return false
        }
        return agreed - received != outstanding
    }
}

/// 误建采购纠正的领域提交载荷（内部携带网络层请求输入，由服务冻结幂等键）。
public struct SalesOrderCorrectionSubmission: Equatable, Sendable {
    public let input: PurchaseCorrectionRequestInput

    public init(input: PurchaseCorrectionRequestInput) {
        self.input = input
    }
}

private extension String {
    /// 去空白后非空则返回自身，否则返回 nil。
    var nonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
