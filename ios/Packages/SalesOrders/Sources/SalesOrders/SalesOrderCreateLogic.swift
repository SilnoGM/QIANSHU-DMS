import Foundation
import Networking

/// 开单草稿构建请求结果。
public enum SalesOrderCreateBuildResult: Equatable, Sendable {
    case success(SalesOrderCreateInput)
    case failure([SalesOrderCreateField: String])
}

/// 销售订单开单领域逻辑：四步校验、金额等式、地址规范化、服务端错误映射与载荷构建。
///
/// 规则与 Web `sales-order-create.logic.ts` 及服务端 normalizer 对齐；不依赖 UI 或网络。
public enum SalesOrderCreateLogic {
    private static let blankDateMessage = "请选择出单日期"
    private static let futureDateMessage = "出单日期只能选择今天或历史日期"

    /// 校验单个步骤（内部执行完整校验后筛选该步骤字段，确保跨步骤联动一致）。
    public static func validateStep(
        _ step: SalesOrderCreateStep,
        draft: SalesOrderCreateDraft,
        enabledCurrencies: Set<SalesOrderCurrency>? = nil
    ) -> [SalesOrderCreateField: String] {
        validate(draft: draft, enabledCurrencies: enabledCurrencies)
            .filter { $0.key.step == step }
    }

    /// 校验整张开单草稿。
    public static func validate(
        draft: SalesOrderCreateDraft,
        enabledCurrencies: Set<SalesOrderCurrency>? = nil
    ) -> [SalesOrderCreateField: String] {
        var errors: [SalesOrderCreateField: String] = [:]

        // 第 1 步：出单日期与币种。
        let orderDate = draft.orderDate.trimmingCharacters(in: .whitespacesAndNewlines)
        if orderDate.isEmpty {
            errors[.orderDate] = blankDateMessage
        }
        else if !SalesOrderEditingSupport.isValidOrderDate(orderDate) {
            let today = SalesOrderEditingSupport.businessToday()
            errors[.orderDate] = orderDate > today ? futureDateMessage : "出单日期无效"
        }
        if let enabledCurrencies, !enabledCurrencies.contains(draft.currency) {
            errors[.currency] = "当前订单币种不可用，请检查币种启用状态"
        }

        // 第 2 步：客户与地区地址。
        let name = SalesOrderEditingSupport.normalizeText(draft.customerName)
        if name.isEmpty || SalesOrderEditingSupport.codePointCount(name) > SalesOrderEditingSupport.maxCustomerNameLength {
            errors[.customerName] = "客户姓名不能为空且最多 24 个字符"
        }
        let phone = SalesOrderEditingSupport.normalizeText(draft.customerPhone)
        if phone.isEmpty || SalesOrderEditingSupport.codePointCount(phone) > SalesOrderEditingSupport.maxCustomerPhoneLength {
            errors[.customerPhone] = "客户电话不能为空且最多 64 个字符"
        }
        let fbName = SalesOrderEditingSupport.normalizeOptionalText(draft.customerFbName)
        if let fbName, SalesOrderEditingSupport.codePointCount(fbName) > SalesOrderEditingSupport.maxSocialNameLength {
            errors[.customerFbName] = "客户FB名称不能超过 128 个字符"
        }
        let lineName = SalesOrderEditingSupport.normalizeOptionalText(draft.customerLineName)
        if let lineName, SalesOrderEditingSupport.codePointCount(lineName) > SalesOrderEditingSupport.maxSocialNameLength {
            errors[.customerLineName] = "客户LINE名称不能超过 128 个字符"
        }
        if !draft.region.isComplete {
            errors[.region] = "请选择完整的三级地区"
        }
        let normalizedAddress = SalesOrderAddressValidator.normalizedAddressDetail(draft.addressDetail)
        if normalizedAddress.isEmpty || SalesOrderEditingSupport.codePointCount(normalizedAddress) > SalesOrderEditingSupport.maxAddressLength {
            errors[.addressDetail] = "详细地址不能为空且最多 1000 个字符"
        }
        else if SalesOrderAddressValidator.containsSelectedRegion(
            addressDetail: draft.addressDetail,
            region: draft.region
        ) {
            errors[.addressDetail] = "详细地址请勿重复填写已选地区"
        }

        // 第 3 步：产品明细与金额等式。
        if draft.lines.isEmpty || draft.lines.count > SalesOrderEditingSupport.maxLineCount {
            errors[.lines] = "请添加 1 至 100 个产品明细"
        }
        var subtotal = SalesOrderAmount.zero
        var allLinesValid = !draft.lines.isEmpty && draft.lines.count <= SalesOrderEditingSupport.maxLineCount
        for (index, line) in draft.lines.enumerated() {
            let built = SalesOrderEditingSupport.buildNewLinePayload(line)
            for (field, message) in built.errors {
                errors[.line(index: index, field: field)] = message
            }
            if built.payload == nil {
                allLinesValid = false
            }
            else if let lineAmount = lineSubtotalAmount(for: line) {
                subtotal = subtotal + lineAmount
            }
            else {
                allLinesValid = false
            }
        }

        let agreedRaw = draft.agreedTotalAmount.trimmingCharacters(in: .whitespacesAndNewlines)
        let agreedAmount = SalesOrderAmount(agreedRaw)
        let agreedCanonical = SalesOrderEditingSupport.canonicalAmount(agreedRaw)
        if agreedRaw.isEmpty {
            errors[.agreedTotalAmount] = "请填写销售总价"
        }
        else if agreedAmount == nil || agreedCanonical == nil {
            errors[.agreedTotalAmount] = "销售总价必须是非负金额且最多 2 位小数"
        }
        else if allLinesValid, let agreedAmount, subtotal != agreedAmount {
            errors[.agreedTotalAmount] = "手填销售总价必须与产品明细汇总一致"
        }

        let depositRaw = draft.depositDueAmount.trimmingCharacters(in: .whitespacesAndNewlines)
        let depositAmount = SalesOrderAmount(depositRaw)
        if depositRaw.isEmpty {
            errors[.depositDueAmount] = "请填写定金"
        }
        else if depositAmount == nil || SalesOrderEditingSupport.canonicalAmount(depositRaw) == nil {
            errors[.depositDueAmount] = "定金必须是非负金额且最多 2 位小数"
        }

        let balanceRaw = draft.balanceDueAmount.trimmingCharacters(in: .whitespacesAndNewlines)
        let balanceAmount = SalesOrderAmount(balanceRaw)
        if balanceRaw.isEmpty {
            errors[.balanceDueAmount] = "请填写尾款"
        }
        else if balanceAmount == nil || SalesOrderEditingSupport.canonicalAmount(balanceRaw) == nil {
            errors[.balanceDueAmount] = "尾款必须是非负金额且最多 2 位小数"
        }
        else if let agreedAmount,
                let depositAmount,
                let balanceAmount,
                SalesOrderEditingSupport.canonicalAmount(agreedRaw) != nil,
                SalesOrderEditingSupport.canonicalAmount(depositRaw) != nil,
                SalesOrderEditingSupport.canonicalAmount(balanceRaw) != nil,
                depositAmount + balanceAmount != agreedAmount {
            errors[.balanceDueAmount] = "定金与尾款之和必须等于销售总价"
        }

        // 第 4 步：出单凭证与备注。
        if let voucher = draft.voucher {
            if !SalesOrderEditingSupport.isLowercaseUUIDv4(voucher.mediaAssetID) {
                errors[.issuanceVoucher] = "出单凭证上传状态无效"
            }
        }
        else {
            errors[.issuanceVoucher] = "出单凭证必须上传且只能上传一份"
        }
        let normalizedRemark = SalesOrderEditingSupport.normalizeText(draft.remark)
        if SalesOrderEditingSupport.codePointCount(normalizedRemark) > SalesOrderEditingSupport.maxRemarkLength {
            errors[.remark] = "订单备注不能超过 1000 个字符"
        }

        return errors
    }

    /// 构建创建订单请求载荷；校验失败返回全部字段错误。
    public static func buildCreateInput(
        from draft: SalesOrderCreateDraft
    ) -> SalesOrderCreateBuildResult {
        let errors = validate(draft: draft)
        guard errors.isEmpty else {
            return .failure(errors)
        }
        let region = draft.region
        guard let countryID = region.countryID,
              let provinceID = region.provinceID,
              let cityID = region.cityID,
              let voucher = draft.voucher,
              let agreed = SalesOrderEditingSupport.canonicalAmount(draft.agreedTotalAmount),
              let deposit = SalesOrderEditingSupport.canonicalAmount(draft.depositDueAmount),
              let balance = SalesOrderEditingSupport.canonicalAmount(draft.balanceDueAmount)
        else {
            return .failure(errors)
        }
        var linePayloads: [SalesOrderLinePayload] = []
        for line in draft.lines {
            let built = SalesOrderEditingSupport.buildNewLinePayload(line)
            guard let payload = built.payload else {
                return .failure(errors)
            }
            linePayloads.append(payload)
        }
        let customer = SalesOrderCustomerPayload(
            name: SalesOrderEditingSupport.normalizeText(draft.customerName),
            phone: SalesOrderEditingSupport.normalizeText(draft.customerPhone),
            countryRegionID: countryID,
            provinceStateID: provinceID,
            cityID: cityID,
            addressDetail: SalesOrderAddressValidator.normalizedAddressDetail(draft.addressDetail),
            fbName: SalesOrderEditingSupport.normalizeOptionalText(draft.customerFbName),
            lineName: SalesOrderEditingSupport.normalizeOptionalText(draft.customerLineName)
        )
        return .success(SalesOrderCreateInput(
            orderDate: draft.orderDate.trimmingCharacters(in: .whitespacesAndNewlines),
            currency: SalesOrderCurrencyValue(rawValue: draft.currency.rawValue) ?? .twd,
            customer: customer,
            lines: linePayloads,
            agreedTotalAmount: agreed,
            depositDueAmount: deposit,
            balanceDueAmount: balance,
            voucherMediaAssetID: voucher.mediaAssetID,
            remark: SalesOrderEditingSupport.normalizeOptionalText(draft.remark),
            isReplacementParts: draft.isReplacementParts
        ))
    }

    /// 单行小计金额（实际单价 × 数量），任一输入非法返回 nil。
    public static func lineSubtotalAmount(for line: SalesOrderLineDraft) -> SalesOrderAmount? {
        guard let canonicalPrice = SalesOrderEditingSupport.canonicalAmount(line.actualUnitPriceAmount),
              let price = SalesOrderAmount(canonicalPrice),
              let quantity = SalesOrderEditingSupport.positiveQuantity(line.quantity)
        else {
            return nil
        }
        return price.multiplied(by: quantity)
    }

    /// 明细汇总金额（所有行均合法时返回合计，否则 nil）。
    public static func linesSubtotalAmount(lines: [SalesOrderLineDraft]) -> SalesOrderAmount? {
        guard !lines.isEmpty else { return nil }
        var total = SalesOrderAmount.zero
        for line in lines {
            guard let subtotal = lineSubtotalAmount(for: line) else { return nil }
            total = total + subtotal
        }
        return total
    }

    /// 错误集合中最早需要跳转的步骤；无错误返回 nil。
    public static func earliestErrorStep(
        _ errors: [SalesOrderCreateField: String]
    ) -> SalesOrderCreateStep? {
        errors.keys.map(\.step).min(by: { $0.rawValue < $1.rawValue })
    }

    /// 将服务端字段路径映射为开单字段错误。
    public static func mapServerFieldErrors(
        _ fieldErrors: [String: [String]]
    ) -> [SalesOrderCreateField: String] {
        let flattened = SalesOrderEditingSupport.firstFieldErrors(fieldErrors)
        var result: [SalesOrderCreateField: String] = [:]
        for (path, message) in flattened {
            if let field = field(forServerPath: path) {
                result[field] = message
            }
        }
        return result
    }

    /// 将服务端规则码映射到对应字段（仅当接口未提供同字段错误时补齐提示）。
    public static func mapServerCode(
        _ code: String,
        message: String
    ) -> SalesOrderCreateField? {
        let field: SalesOrderCreateField? = switch code {
        case "ADDRESS_DETAIL_CONTAINS_SELECTED_REGION": .addressDetail
        case "SALES_ORDER_CURRENCY_UNAVAILABLE": .currency
        case "SALES_ORDER_DOCUMENT_UNAVAILABLE": .issuanceVoucher
        case "SALES_ORDER_PAYMENT_TERMS_MISMATCH": .balanceDueAmount
        case "SALES_ORDER_PRODUCT_UNAVAILABLE": .lines
        case "SALES_ORDER_REGION_UNAVAILABLE": .region
        case "SALES_ORDER_TOTAL_MISMATCH": .agreedTotalAmount
        default: nil
        }
        guard !message.isEmpty else { return field }
        return field
    }

    /// 服务端字段路径解析（未知路径返回 nil，由页面保留全局错误）。
    public static func field(forServerPath path: String) -> SalesOrderCreateField? {
        switch path {
        case "orderDate": return .orderDate
        case "currencyCode": return .currency
        case "isReplacementParts": return .isReplacementParts
        case "customer.name": return .customerName
        case "customer.phone": return .customerPhone
        case "customer.fbName": return .customerFbName
        case "customer.lineName": return .customerLineName
        case "customer.countryRegionId", "customer.provinceStateId", "customer.cityId", "region": return .region
        case "customer.addressDetail": return .addressDetail
        case "lines": return .lines
        case "agreedTotalAmount": return .agreedTotalAmount
        case "depositDueAmount": return .depositDueAmount
        case "balanceDueAmount": return .balanceDueAmount
        case "issuanceVoucher", "issuanceVoucher.mediaAssetId": return .issuanceVoucher
        case "remark": return .remark
        default: break
        }
        let parts = path.split(separator: ".").map(String.init)
        guard parts.count == 3, parts[0] == "lines", let index = Int(parts[1]),
              let field = SalesOrderLineField(rawValue: parts[2])
        else {
            return nil
        }
        return .line(index: index, field: field)
    }
}
