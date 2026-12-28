import Foundation
import Networking

/// 订单信息修改载荷构建结果。
public enum SalesOrderInfoBuildResult: Equatable, Sendable {
    case success(SalesOrderInfoUpdateInput)
    case failure([SalesOrderInfoEditField: String])
}

/// 产品改单载荷构建结果。
public enum SalesOrderProductBuildResult: Equatable, Sendable {
    case success(SalesOrderProductsUpdateInput)
    case failure([SalesOrderProductEditField: String])
}

/// 产品改单金额预览结果。
public enum SalesOrderProductPreviewResult: Equatable, Sendable {
    case success(SalesOrderProductEditPreview)
    case failure([SalesOrderProductEditField: String])
}

/// 销售订单改单领域逻辑：订单信息校验/载荷、产品改单资格、金额预览、定金确认与错误映射。
public enum SalesOrderEditLogic {
    // MARK: - 订单信息

    /// 校验订单信息修改草稿。
    public static func validateInfo(_ draft: SalesOrderInfoEditDraft) -> [SalesOrderInfoEditField: String] {
        var errors: [SalesOrderInfoEditField: String] = [:]

        let name = SalesOrderEditingSupport.normalizeText(draft.name)
        if name.isEmpty || SalesOrderEditingSupport.codePointCount(name) > SalesOrderEditingSupport.maxCustomerNameLength {
            errors[.name] = "客户姓名不能为空且最多 24 个字符"
        }
        let phone = SalesOrderEditingSupport.normalizeText(draft.phone)
        if phone.isEmpty || SalesOrderEditingSupport.codePointCount(phone) > SalesOrderEditingSupport.maxCustomerPhoneLength {
            errors[.phone] = "客户电话不能为空且最多 64 个字符"
        }
        let fbName = SalesOrderEditingSupport.normalizeOptionalText(draft.fbName)
        if let fbName, SalesOrderEditingSupport.codePointCount(fbName) > SalesOrderEditingSupport.maxSocialNameLength {
            errors[.fbName] = "客户FB名称不能超过 128 个字符"
        }
        let lineName = SalesOrderEditingSupport.normalizeOptionalText(draft.lineName)
        if let lineName, SalesOrderEditingSupport.codePointCount(lineName) > SalesOrderEditingSupport.maxSocialNameLength {
            errors[.lineName] = "客户LINE名称不能超过 128 个字符"
        }
        if !draft.region.isComplete {
            errors[.region] = "请选择完整的三级地区"
        }
        let address = draft.addressDetail.trimmingCharacters(in: .whitespacesAndNewlines)
        if address.isEmpty || SalesOrderEditingSupport.codePointCount(address) > SalesOrderEditingSupport.maxAddressLength {
            errors[.addressDetail] = "详细地址不能为空且最多 1000 个字符"
        }
        let orderDate = draft.orderDate.trimmingCharacters(in: .whitespacesAndNewlines)
        if orderDate.isEmpty {
            errors[.orderDate] = "请选择出单日期"
        }
        else if !SalesOrderEditingSupport.isValidOrderDate(orderDate) {
            let today = SalesOrderEditingSupport.businessToday()
            errors[.orderDate] = orderDate > today ? "出单日期只能选择今天或历史日期" : "出单日期无效"
        }
        let remark = SalesOrderEditingSupport.normalizeText(draft.remark)
        if SalesOrderEditingSupport.codePointCount(remark) > SalesOrderEditingSupport.maxRemarkLength {
            errors[.remark] = "订单备注不能超过 1000 个字符"
        }
        let reason = SalesOrderEditingSupport.normalizeText(draft.reason)
        if reason.isEmpty {
            errors[.reason] = "请填写本次修改原因"
        }
        else if SalesOrderEditingSupport.codePointCount(reason) > SalesOrderEditingSupport.maxReasonLength {
            errors[.reason] = "修改原因不能超过 500 个字符"
        }
        return errors
    }

    /// 订单信息草稿相对上下文是否有实际变化（修改原因不参与判断）。
    public static func hasInfoChanges(
        context: SalesOrderEditContext,
        draft: SalesOrderInfoEditDraft
    ) -> Bool {
        let trimmedName = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedPhone = draft.phone.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedFb = SalesOrderEditingSupport.normalizeOptionalText(draft.fbName)
        let trimmedLine = SalesOrderEditingSupport.normalizeOptionalText(draft.lineName)
        let trimmedAddress = draft.addressDetail.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedDate = draft.orderDate.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedRemark = SalesOrderEditingSupport.normalizeOptionalText(draft.remark)
        let contextFb = SalesOrderEditingSupport.normalizeOptionalText(context.customer.fbName)
        let contextLine = SalesOrderEditingSupport.normalizeOptionalText(context.customer.lineName)
        let contextRemark = SalesOrderEditingSupport.normalizeOptionalText(context.remark)
        return trimmedName != context.customer.name
            || trimmedPhone != context.customer.phone
            || trimmedFb != contextFb
            || trimmedLine != contextLine
            || draft.region.countryID != context.customer.countryRegion.id
            || draft.region.provinceID != context.customer.provinceState.id
            || draft.region.cityID != context.customer.city.id
            || trimmedAddress != context.customer.addressDetail
            || trimmedDate != context.orderDate
            || trimmedRemark != contextRemark
    }

    /// 构建订单信息修改请求；修改原因为必填，空备注以 nil 显式提交清空。
    public static func buildInfoUpdate(
        context: SalesOrderEditContext,
        draft: SalesOrderInfoEditDraft
    ) -> SalesOrderInfoBuildResult {
        let errors = validateInfo(draft)
        guard errors.isEmpty,
              let countryID = draft.region.countryID,
              let provinceID = draft.region.provinceID,
              let cityID = draft.region.cityID
        else {
            return .failure(errors)
        }
        let customer = SalesOrderCustomerPayload(
            name: SalesOrderEditingSupport.normalizeText(draft.name),
            phone: SalesOrderEditingSupport.normalizeText(draft.phone),
            countryRegionID: countryID,
            provinceStateID: provinceID,
            cityID: cityID,
            addressDetail: draft.addressDetail.trimmingCharacters(in: .whitespacesAndNewlines),
            fbName: SalesOrderEditingSupport.normalizeOptionalText(draft.fbName),
            lineName: SalesOrderEditingSupport.normalizeOptionalText(draft.lineName)
        )
        return .success(SalesOrderInfoUpdateInput(
            expectedVersion: context.version,
            reason: SalesOrderEditingSupport.normalizeText(draft.reason),
            customer: customer,
            orderDate: draft.orderDate.trimmingCharacters(in: .whitespacesAndNewlines),
            remark: SalesOrderEditingSupport.normalizeOptionalText(draft.remark)
        ))
    }

    /// 映射订单信息接口字段错误。
    public static func mapInfoServerFieldErrors(
        _ fieldErrors: [String: [String]]
    ) -> [SalesOrderInfoEditField: String] {
        let flattened = SalesOrderEditingSupport.firstFieldErrors(fieldErrors)
        var result: [SalesOrderInfoEditField: String] = [:]
        for (path, message) in flattened {
            switch path {
            case "customer.name", "name": result[.name] = message
            case "customer.phone", "phone": result[.phone] = message
            case "customer.fbName", "fbName": result[.fbName] = message
            case "customer.lineName", "lineName": result[.lineName] = message
            case "customer.countryRegionId", "customer.provinceStateId", "customer.cityId", "region": result[.region] = message
            case "customer.addressDetail", "customerAddress", "addressDetail": result[.addressDetail] = message
            case "orderDate": result[.orderDate] = message
            case "remark": result[.remark] = message
            case "reason": result[.reason] = message
            default: break
            }
        }
        return result
    }

    /// 将订单信息接口规则码映射到字段。
    public static func mapInfoServerCode(
        _ code: String,
        message: String
    ) -> [SalesOrderInfoEditField: String] {
        switch code {
        case "ADDRESS_DETAIL_CONTAINS_SELECTED_REGION":
            return [.addressDetail: message.isEmpty ? "详细地址请勿重复填写已选地区" : message]
        case "SALES_ORDER_REGION_UNAVAILABLE":
            return [.region: message.isEmpty ? "所选地区不可用，请重新选择" : message]
        default:
            return [:]
        }
    }

    // MARK: - 产品改单

    /// 从产品编辑上下文生成初始草稿。
    public static func productEditDraft(
        context: SalesOrderProductEditContext
    ) -> SalesOrderProductEditDraft {
        SalesOrderProductEditDraft(
            lines: context.existingLines.map(SalesOrderLineDraft.existing),
            reason: "客户调整产品"
        )
    }

    /// 校验产品改单草稿。
    public static func validateProductDraft(
        context: SalesOrderProductEditContext,
        draft: SalesOrderProductEditDraft
    ) -> [SalesOrderProductEditField: String] {
        var errors: [SalesOrderProductEditField: String] = [:]
        let originalByID = Dictionary(uniqueKeysWithValues: context.existingLines.map { ($0.id, $0) })
        var seenExistingIDs = Set<String>()
        let draftExistingIDs = Set(draft.lines.compactMap(\.existingLineID))

        for (index, line) in draft.lines.enumerated() {
            if let existingID = line.existingLineID {
                guard let original = originalByID[existingID] else {
                    errors[.lines] = "产品明细已变化，请重新加载"
                    continue
                }
                if !seenExistingIDs.insert(existingID).inserted {
                    errors[.lines] = "产品明细存在重复行，请重新加载"
                    continue
                }
                let name = SalesOrderEditingSupport.normalizeText(line.name)
                if name.isEmpty || SalesOrderEditingSupport.codePointCount(name) > SalesOrderEditingSupport.maxLineNameLength {
                    errors[.line(index: index, field: .name)] = "产品名称不能为空且最多 128 个字符"
                }
                let description = SalesOrderEditingSupport.normalizeText(line.description)
                if SalesOrderEditingSupport.codePointCount(description) > SalesOrderEditingSupport.maxLineDescriptionLength {
                    errors[.line(index: index, field: .description)] = "明细备注不能超过 1000 个字符"
                }
                if line.actualUnitPriceAmount.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    errors[.line(index: index, field: .actualUnitPriceAmount)] = "请填写本单售价"
                }
                else if SalesOrderEditingSupport.canonicalAmount(line.actualUnitPriceAmount) == nil {
                    errors[.line(index: index, field: .actualUnitPriceAmount)] = "本单售价必须是非负金额且最多 2 位小数"
                }
                if line.quantity.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    errors[.line(index: index, field: .quantity)] = "请填写数量"
                }
                else if let quantity = SalesOrderEditingSupport.positiveQuantity(line.quantity) {
                    if quantity < original.activePurchasedQuantity {
                        errors[.line(index: index, field: .quantity)] =
                            "该产品数量不能低于已采购数量 \(original.activePurchasedQuantity) 件"
                    }
                }
                else if original.activePurchasedQuantity > 0,
                        SalesOrderEditingSupport.nonNegativeQuantity(line.quantity) != nil {
                    errors[.line(index: index, field: .quantity)] =
                        "该产品数量不能低于已采购数量 \(original.activePurchasedQuantity) 件"
                }
                else {
                    errors[.line(index: index, field: .quantity)] = "数量必须是 1 至 2147483647 的整数"
                }
            }
            else {
                let built = SalesOrderEditingSupport.buildNewLinePayload(line)
                for (field, message) in built.errors {
                    errors[.line(index: index, field: field)] = message
                }
            }
        }

        if draft.lines.isEmpty || draft.lines.count > SalesOrderEditingSupport.maxLineCount {
            errors[.lines] = "请保留 1 至 100 个产品明细"
        }
        for original in context.existingLines where original.activePurchasedQuantity > 0 {
            if !draftExistingIDs.contains(original.id) {
                errors[.lines] = "存在有效采购单的产品不能删除"
            }
        }
        let reason = SalesOrderEditingSupport.normalizeText(draft.reason)
        if reason.isEmpty {
            errors[.reason] = "请填写本次修改原因"
        }
        else if SalesOrderEditingSupport.codePointCount(reason) > SalesOrderEditingSupport.maxReasonLength {
            errors[.reason] = "修改原因不能超过 500 个字符"
        }
        return errors
    }

    /// 预览产品改单后的金额、行变化与定金减少。
    public static func previewProductEdit(
        context: SalesOrderProductEditContext,
        draft: SalesOrderProductEditDraft
    ) -> SalesOrderProductPreviewResult {
        let errors = validateProductDraft(context: context, draft: draft)
        guard errors.isEmpty else {
            return .failure(errors)
        }
        let originalByID = Dictionary(uniqueKeysWithValues: context.existingLines.map { ($0.id, $0) })
        let draftExistingByID = Dictionary(
            uniqueKeysWithValues: draft.lines.compactMap { line in
                line.existingLineID.map { ($0, line) }
            }
        )

        var newLineSubtotal = SalesOrderAmount.zero
        for line in context.existingLines {
            let desiredQuantity: Int
            let canonicalPrice: String
            if let draftLine = draftExistingByID[line.id] {
                desiredQuantity = SalesOrderEditingSupport.positiveQuantity(draftLine.quantity) ?? 0
                canonicalPrice = SalesOrderEditingSupport.canonicalAmount(draftLine.actualUnitPriceAmount)
                    ?? SalesOrderEditingSupport.canonicalAmount(line.actualUnitPriceAmount)
                    ?? "0.00"
            }
            else {
                // 被删除的既有行以 desiredQuantity = 0 提交。
                desiredQuantity = 0
                canonicalPrice = SalesOrderEditingSupport.canonicalAmount(line.actualUnitPriceAmount) ?? "0.00"
            }
            if desiredQuantity > 0, let price = SalesOrderAmount(canonicalPrice) {
                newLineSubtotal = newLineSubtotal + price.multiplied(by: desiredQuantity)
            }
        }
        for line in draft.lines where line.existingLineID == nil {
            guard let priceString = SalesOrderEditingSupport.canonicalAmount(line.actualUnitPriceAmount),
                  let price = SalesOrderAmount(priceString),
                  let quantity = SalesOrderEditingSupport.positiveQuantity(line.quantity)
            else {
                return .failure(errors)
            }
            newLineSubtotal = newLineSubtotal + price.multiplied(by: quantity)
        }

        guard let oldLineSubtotal = SalesOrderAmount(
            context.amounts.lineSubtotalAmount.trimmingCharacters(in: .whitespacesAndNewlines)
        ),
        let oldAgreed = SalesOrderAmount(
            context.amounts.agreedTotalAmount.trimmingCharacters(in: .whitespacesAndNewlines)
        ),
        let oldDeposit = SalesOrderAmount(
            context.amounts.depositDueAmount.trimmingCharacters(in: .whitespacesAndNewlines)
        ),
        let paid = SalesOrderAmount(
            context.amounts.paidAmount.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        else {
            return .failure([.lines: "当前订单金额数据无法解析，请重新加载"])
        }
        let delta = newLineSubtotal - oldLineSubtotal
        let newAgreed = oldAgreed + delta
        if newAgreed.isNegative {
            return .failure([.lines: "产品明细调整后销售总价不能小于 0"])
        }
        let newDeposit = newAgreed < oldDeposit ? newAgreed : oldDeposit
        let newBalance = newAgreed - newDeposit
        let outstanding = newAgreed - paid
        let requiresDepositReduction = newDeposit < oldDeposit
        let depositReduction = oldDeposit - newDeposit

        let removedCount = context.existingLines.filter { draftExistingByID[$0.id] == nil }.count
        let addedCount = draft.lines.filter { $0.existingLineID == nil }.count
        var changedCount = 0
        for line in context.existingLines {
            guard let draftLine = draftExistingByID[line.id] else { continue }
            if lineChanged(original: line, draft: draftLine) {
                changedCount += 1
            }
        }

        return .success(SalesOrderProductEditPreview(
            lineSubtotalAmount: newLineSubtotal.canonicalString,
            amountDelta: delta.canonicalString,
            agreedTotalAmount: newAgreed.canonicalString,
            depositDueAmount: newDeposit.canonicalString,
            balanceDueAmount: newBalance.canonicalString,
            paidAmount: paid.canonicalString,
            outstandingAmount: outstanding.canonicalString,
            requiresDepositReduction: requiresDepositReduction,
            depositReductionAmount: depositReduction.canonicalString,
            addedLineCount: addedCount,
            removedLineCount: removedCount,
            changedLineCount: changedCount,
            totalLineCount: draft.lines.count
        ))
    }

    /// 构建产品修改载荷；`confirmDepositReduction` 必须与当前预览的定金减少判断一致。
    public static func buildProductsUpdate(
        context: SalesOrderProductEditContext,
        draft: SalesOrderProductEditDraft,
        confirmDepositReduction: Bool
    ) -> SalesOrderProductBuildResult {
        let previewResult = previewProductEdit(context: context, draft: draft)
        let preview: SalesOrderProductEditPreview
        switch previewResult {
        case .failure(let errors):
            return .failure(errors)
        case .success(let value):
            preview = value
        }
        if confirmDepositReduction != preview.requiresDepositReduction {
            return .failure([.lines: "定金调整确认状态已变化，请重新核对"])
        }

        let originalByID = Dictionary(uniqueKeysWithValues: context.existingLines.map { ($0.id, $0) })
        let draftExistingByID = Dictionary(
            uniqueKeysWithValues: draft.lines.compactMap { line in
                line.existingLineID.map { ($0, line) }
            }
        )

        var existingTargets: [SalesOrderExistingLineTarget] = []
        for original in context.existingLines {
            if let draftLine = draftExistingByID[original.id] {
                guard let price = SalesOrderEditingSupport.canonicalAmount(draftLine.actualUnitPriceAmount),
                      let quantity = SalesOrderEditingSupport.positiveQuantity(draftLine.quantity)
                else {
                    return .failure([.lines: "产品明细数据无效，请检查后重试"])
                }
                let name = SalesOrderEditingSupport.normalizeText(draftLine.name)
                let description = SalesOrderEditingSupport.normalizeOptionalText(draftLine.description)
                existingTargets.append(SalesOrderExistingLineTarget(
                    lineID: original.id,
                    name: name,
                    description: description,
                    actualUnitPriceAmount: price,
                    desiredQuantity: quantity
                ))
            }
            else {
                guard original.activePurchasedQuantity <= 0 else {
                    return .failure([.lines: "存在有效采购单的产品不能删除"])
                }
                existingTargets.append(SalesOrderExistingLineTarget(
                    lineID: original.id,
                    name: original.productName,
                    description: SalesOrderEditingSupport.normalizeOptionalText(original.description ?? ""),
                    actualUnitPriceAmount: SalesOrderEditingSupport.canonicalAmount(original.actualUnitPriceAmount)
                        ?? original.actualUnitPriceAmount,
                    desiredQuantity: 0
                ))
            }
        }
        guard !existingTargets.isEmpty, existingTargets.count <= SalesOrderEditingSupport.maxLineCount else {
            return .failure([.lines: "既有产品明细数据无效，请重新加载"])
        }

        var newLinePayloads: [SalesOrderLinePayload] = []
        for (index, line) in draft.lines.enumerated() where line.existingLineID == nil {
            let built = SalesOrderEditingSupport.buildNewLinePayload(line)
            guard let payload = built.payload else {
                var mapped: [SalesOrderProductEditField: String] = [:]
                for (field, message) in built.errors {
                    mapped[.line(index: index, field: field)] = message
                }
                return .failure(mapped)
            }
            newLinePayloads.append(payload)
        }
        // originalByID 仅用于保证既有行引用来自上下文；校验阶段已检查未知 ID。
        _ = originalByID
        return .success(SalesOrderProductsUpdateInput(
            expectedVersion: context.order.version,
            reason: SalesOrderEditingSupport.normalizeText(draft.reason),
            confirmDepositReduction: confirmDepositReduction,
            existingLines: existingTargets,
            newLines: newLinePayloads
        ))
    }

    /// 产品上下文刷新后合并保留仍合法的本地草稿（对齐 Web `reconcileSalesOrderProductEditLines`）。
    ///
    /// - 既有行保留用户修改过的名称、备注与售价；数量若低于最新已采购数量则抬高到下限；
    /// - 用户已删除的未采购既有行保持删除；刷新后若出现有效采购则恢复该行并重新受锁；
    /// - 服务端新增的既有行直接补入；本地新增行与修改原因原样保留。
    public static func reconcileProductDraft(
        newContext: SalesOrderProductEditContext,
        previousContext: SalesOrderProductEditContext,
        previousDraft: SalesOrderProductEditDraft
    ) -> SalesOrderProductEditDraft {
        let previousExistingIDs = Set(previousContext.existingLines.map(\.id))
        let previousDraftExistingByID = Dictionary(
            uniqueKeysWithValues: previousDraft.lines.compactMap { line in
                line.existingLineID.map { ($0, line) }
            }
        )
        var reconciledLines: [SalesOrderLineDraft] = []
        reconciledLines.reserveCapacity(newContext.existingLines.count + previousDraft.lines.count)

        for newLine in newContext.existingLines {
            if let edited = previousDraftExistingByID[newLine.id] {
                var merged = SalesOrderLineDraft.existing(newLine)
                merged.name = edited.name
                merged.description = edited.description
                merged.actualUnitPriceAmount = edited.actualUnitPriceAmount
                let minimumQuantity = max(1, newLine.activePurchasedQuantity)
                let editedQuantity = SalesOrderEditingSupport.positiveQuantity(edited.quantity)
                    ?? minimumQuantity
                merged.quantity = String(max(editedQuantity, minimumQuantity))
                reconciledLines.append(merged)
            }
            else if previousExistingIDs.contains(newLine.id) {
                // 上一轮草稿删除了该既有行：未采购则保持删除，新增有效采购则恢复并受锁。
                if newLine.activePurchasedQuantity > 0 {
                    reconciledLines.append(.existing(newLine))
                }
            }
            else {
                reconciledLines.append(.existing(newLine))
            }
        }

        for line in previousDraft.lines where line.existingLineID == nil {
            reconciledLines.append(line)
        }

        return SalesOrderProductEditDraft(
            lines: reconciledLines,
            reason: previousDraft.reason
        )
    }

    /// 映射产品改单接口字段错误到草稿行索引。
    public static func mapProductServerFieldErrors(
        _ fieldErrors: [String: [String]],
        draft: SalesOrderProductEditDraft,
        context: SalesOrderProductEditContext
    ) -> [SalesOrderProductEditField: String] {
        let flattened = SalesOrderEditingSupport.firstFieldErrors(fieldErrors)
        var result: [SalesOrderProductEditField: String] = [:]
        let draftIndexByExistingID = Dictionary(
            uniqueKeysWithValues: draft.lines.compactMap { line in
                line.existingLineID.map { ($0, draft.lines.firstIndex(where: { $0.id == line.id }) ?? 0) }
            }
        )
        let newLineIndices = draft.lines.indices.filter { draft.lines[$0].existingLineID == nil }

        for (path, message) in flattened {
            let parts = path.split(separator: ".").map(String.init)
            if path == "reason" {
                result[.reason] = message
                continue
            }
            if path == "lines" || path == "existingLines" || path == "newLines" {
                result[.lines] = message
                continue
            }
            guard parts.count == 3 else {
                if path == "confirmDepositReduction" {
                    result[.lines] = message
                }
                continue
            }
            guard let index = Int(parts[1]), let field = salesOrderLineField(from: parts[2]) else {
                continue
            }
            let mobileField = field == .productID ? SalesOrderLineField.productID : field
            if parts[0] == "existingLines" {
                guard index >= 0, index < context.existingLines.count else { continue }
                let existingID = context.existingLines[index].id
                if let draftIndex = draftIndexByExistingID[existingID] {
                    result[.line(index: draftIndex, field: mobileField)] = message
                }
                else {
                    result[.lines] = message
                }
            }
            else if parts[0] == "newLines" {
                guard index >= 0, index < newLineIndices.count else { continue }
                result[.line(index: newLineIndices[index], field: mobileField)] = message
            }
        }
        return result
    }

    /// 将产品改单接口规则码转换为用户提示/字段错误；版本冲突与状态变化由调用方识别刷新。
    public static func mapProductServerCode(
        _ code: String,
        message: String
    ) -> [SalesOrderProductEditField: String] {
        switch code {
        case "SALES_ORDER_PRODUCT_DECREASE_PURCHASE_LOCKED",
             "SALES_ORDER_LINE_LIMIT_EXCEEDED",
             "SALES_ORDER_TOTAL_BELOW_RECEIVED",
             "SALES_RECEIPT_AMOUNT_EXCEEDS_AVAILABLE",
             "SALES_ORDER_PRODUCT_EDIT_NOT_ALLOWED":
            return [.lines: message]
        case "SALES_ORDER_DEPOSIT_REDUCTION_CONFIRMATION_REQUIRED":
            return [.lines: message.isEmpty ? "定金减少需要确认后再保存" : message]
        default:
            return [:]
        }
    }

    /// 从服务端错误路径解析行字段名。
    private static func salesOrderLineField(from raw: String) -> SalesOrderLineField? {
        switch raw {
        case "productId": .productID
        case "name": .name
        case "description": .description
        case "actualUnitPriceAmount": .actualUnitPriceAmount
        case "quantity", "desiredQuantity": .quantity
        default: nil
        }
    }

    private static func lineChanged(
        original: SalesOrderProductEditLine,
        draft: SalesOrderLineDraft
    ) -> Bool {
        let originalName = SalesOrderEditingSupport.normalizeText(original.productName)
        let draftName = SalesOrderEditingSupport.normalizeText(draft.name)
        let originalDescription = SalesOrderEditingSupport.normalizeOptionalText(original.description ?? "")
        let draftDescription = SalesOrderEditingSupport.normalizeOptionalText(draft.description)
        let originalPrice = SalesOrderEditingSupport.canonicalAmount(original.actualUnitPriceAmount)
            ?? original.actualUnitPriceAmount
        let draftPrice = SalesOrderEditingSupport.canonicalAmount(draft.actualUnitPriceAmount)
        let originalQuantity = original.quantity
        let draftQuantity = SalesOrderEditingSupport.positiveQuantity(draft.quantity)
        return originalName != draftName
            || originalDescription != draftDescription
            || originalPrice != draftPrice
            || originalQuantity != draftQuantity
    }
}
