import Foundation

/// 木架提报编辑中的单个收款方式草稿（用于校验与归一化）。
public struct PackagingRecipientEditorInput: Equatable, Sendable {
    /// 收款方式。
    public let paymentMethod: PackagingRecipientMethod
    /// 是否启用该方式。
    public let isEnabled: Bool
    /// 收款人姓名原始输入。
    public let recipientName: String
    /// 已上传的收款码媒体资产标识。
    public let qrMediaAssetID: String?

    public init(
        paymentMethod: PackagingRecipientMethod,
        isEnabled: Bool,
        recipientName: String,
        qrMediaAssetID: String?
    ) {
        self.paymentMethod = paymentMethod
        self.isEnabled = isEnabled
        self.recipientName = recipientName
        self.qrMediaAssetID = qrMediaAssetID
    }
}

/// 收款资料校验错误（文案与 Web 收款人编辑器一致）。
public enum PackagingRecipientFieldError: Error, Equatable, Sendable {
    /// 未启用任何收款方式。
    case required
    /// 收款人姓名为空或超过 128 个字符。
    case recipientName
    /// 已启用方式尚未上传收款码。
    case qrRequired

    /// 可直接展示的文案。
    public var message: String {
        switch self {
        case .required: "请至少配置一种收款方式。"
        case .recipientName: "请填写收款人或开户名称，最多 128 个字符。"
        case .qrRequired: "请为所选的支付宝或微信收款上传收款码。"
        }
    }
}

/// 木架提报表单校验错误（文案与 Web 对齐）。
public enum PackagingCostFormError: Error, Equatable, Sendable {
    case requiredPackagingType
    case requiredVendor
    case requiredAmount
    case invalidAmount
    case requiredImages
    case invalidImageType
    case imageTooLarge
    case previewFailed
    case remarkTooLong
    case invalidRecipients

    /// 可直接展示的文案。
    public var message: String {
        switch self {
        case .requiredPackagingType: "请选择包装类型"
        case .requiredVendor: "请选择厂商"
        case .requiredAmount: "请输入费用金额"
        case .invalidAmount: "请输入大于 0 的有效金额，最多保留两位小数"
        case .requiredImages: "请至少添加一张截图"
        case .invalidImageType: "仅支持 JPEG、PNG、WebP 图片"
        case .imageTooLarge: "单张图片不能超过 10 MiB"
        case .previewFailed: "图片预览失败，请重新选择图片"
        case .remarkTooLong: "备注不能超过 500 字"
        case .invalidRecipients: "请填写收款人并上传至少一种收款码"
        }
    }
}

/// 木架提报纯逻辑：入口资格、仓库白名单、金额/收款/截图校验、金额修改资格与付款申请文案。
public enum PackagingCostLogic {
    /// 木架提报所需权限。
    public static let createPermission = "packaging-costs:create"
    /// 允许打木架提报的仓库稳定值：顺联航 B5 与深圳百荣达。
    public static let woodenPackingWarehouseValues: Set<String> = [
        "SLH.SZ.BA.SJJD.HSNP.B5",
        "SLH.SZ.BA.SJ.BRDWLY.17-21",
    ]
    /// 备注最大 Unicode 码点数。
    public static let remarkMaxLength = 500
    /// 收款人姓名最大 Unicode 码点数。
    public static let recipientNameMaxLength = 128
    /// 单张截图上限（10 MiB）。
    public static let imageMaxBytes = 10 * 1024 * 1024

    // MARK: - 入口与仓库

    /// 是否为开放打木架提报的仓库。
    public static func isWoodenPackingWarehouse(_ warehouseValue: String?) -> Bool {
        guard let warehouseValue else { return false }
        return woodenPackingWarehouseValues.contains(warehouseValue)
    }

    /// 到仓货件列表是否展示「木架提报」行内动作。
    ///
    /// 仅已到仓视图且行状态为 `WAREHOUSE_RECEIVED`、仓库在开放白名单内且具备
    /// `packaging-costs:create` 权限时展示；与 Web 入口条件一致。
    public static func canShowPackagingAction(
        row: ShipmentListItem,
        view: ShipmentView,
        permissions: [String]
    ) -> Bool {
        view == .warehouseReceived
            && row.viewStatus == .warehouseReceived
            && permissions.contains(createPermission)
            && isWoodenPackingWarehouse(row.destinationWarehouseValue)
    }

    /// 当前账号是否具备提报权限。
    public static func hasCreatePermission(_ permissions: [String]) -> Bool {
        permissions.contains(createPermission)
    }

    // MARK: - 上下文

    /// 是否允许继续新增提报（上下文可提报且归属人已记录）。
    public static func canCreate(in context: PackagingCostShipmentContext) -> Bool {
        context.eligible && context.owner != nil
    }

    /// 不可提报提示文案；允许提报返回 nil。
    public static func unavailableMessage(for context: PackagingCostShipmentContext) -> String? {
        if let reason = context.unavailableReason {
            return reason.message
        }
        if context.owner == nil {
            return "归属人未记录，暂不可提报"
        }
        return context.eligible ? nil : PackagingUnavailableReason.invalidShipment.message
    }

    /// 历史提报是否允许修改金额：仅待付款且版本号有效。
    public static func canEditAmount(record: PackagingRequestSummary) -> Bool {
        record.status.canEditAmount && record.version >= 1
    }

    /// 历史提报卡片展示金额文案（如 `CNY 3680.00`）。
    public static func displayAmount(record: PackagingRequestSummary) -> String {
        "\(record.currencyCode) \(formatAmount(record.amount))"
    }

    // MARK: - 包装类型与收款资料

    /// 包装类型下拉选项：停用项追加「（已停用）」并禁用选择。
    public static func packagingTypeOptions(from items: [PackagingTypeOption]) -> [PackagingTypeOption] {
        items.map { item in
            PackagingTypeOption(
                value: item.value,
                label: item.isEnabled ? item.label : "\(item.label)（已停用）",
                isEnabled: item.isEnabled
            )
        }
    }

    /// 诚信木箱固定收款资料是否已具备可用收款方式。
    ///
    /// 与 Web 一致：至少存在一个支付宝或微信账户且配置了收款码媒体资产。
    public static func vendorProfileIsReady(_ profile: PackagingPaymentProfile?) -> Bool {
        guard let profile else { return false }
        return profile.accounts.contains { account in
            guard account.paymentMethod == .alipay || account.paymentMethod == .wechat else {
                return false
            }
            let assetID = account.qrMediaAssetID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return !assetID.isEmpty
        }
    }

    /// 校验收款人姓名：去首尾空白后 1–128 个 Unicode 码点。
    public static func isValidRecipientName(_ recipientName: String) -> Bool {
        let trimmed = recipientName.trimmingCharacters(in: .whitespacesAndNewlines)
        let count = trimmed.unicodeScalars.count
        return count >= 1 && count <= recipientNameMaxLength
    }

    /// 是否已获得非空收款码媒体资产标识。
    public static func hasRecipientQR(_ qrMediaAssetID: String?) -> Bool {
        let assetID = qrMediaAssetID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return !assetID.isEmpty
    }

    /// 校验单个已启用收款账户的输入。
    public static func validateRecipientAccount(
        recipientName: String,
        qrMediaAssetID: String?
    ) -> PackagingRecipientFieldError? {
        if !isValidRecipientName(recipientName) {
            return .recipientName
        }
        if !hasRecipientQR(qrMediaAssetID) {
            return .qrRequired
        }
        return nil
    }

    /// 校验收款方式草稿：至少启用一种方式，且所有已启用账户完整。
    public static func validateRecipients(
        _ inputs: [PackagingRecipientEditorInput]
    ) -> PackagingRecipientFieldError? {
        let enabled = orderedEnabledRecipients(inputs)
        guard !enabled.isEmpty else { return .required }
        for input in enabled {
            if let error = validateRecipientAccount(
                recipientName: input.recipientName,
                qrMediaAssetID: input.qrMediaAssetID
            ) {
                return error
            }
        }
        return nil
    }

    /// 归一化已启用的收款方式输入（按支付宝、微信固定顺序，姓名去首尾空白）。
    public static func normalizedRecipients(
        _ inputs: [PackagingRecipientEditorInput]
    ) -> [PackagingRecipientSubmission] {
        orderedEnabledRecipients(inputs).compactMap { input in
            let name = input.recipientName.trimmingCharacters(in: .whitespacesAndNewlines)
            let assetID = input.qrMediaAssetID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !name.isEmpty, !assetID.isEmpty else { return nil }
            return PackagingRecipientSubmission(
                paymentMethod: input.paymentMethod,
                recipientName: name,
                qrMediaAssetID: assetID
            )
        }
    }

    private static func orderedEnabledRecipients(
        _ inputs: [PackagingRecipientEditorInput]
    ) -> [PackagingRecipientEditorInput] {
        PackagingRecipientMethod.allCases.compactMap { method in
            inputs.first { $0.paymentMethod == method && $0.isEnabled }
        }
    }

    // MARK: - 金额与备注

    /// 校验并规范化正数人民币金额（最多两位小数，规范为固定两位小数）。
    ///
    /// 规则对齐服务端：禁止前导零、千分位、正负号、科学计数法与超过 26 位整数；`0` 非法。
    public static func normalizePositiveMoney(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let segments = trimmed.split(separator: ".", omittingEmptySubsequences: false)
        guard segments.count == 1 || segments.count == 2 else { return nil }
        let integerPart = String(segments[0])
        guard !integerPart.isEmpty, integerPart.count <= 26 else { return nil }
        guard integerPart.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        if integerPart.count > 1, integerPart.hasPrefix("0") {
            return nil
        }
        var fractionPart = ""
        if segments.count == 2 {
            fractionPart = String(segments[1])
            guard (1...2).contains(fractionPart.count) else { return nil }
            guard fractionPart.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        }
        let paddedFraction = fractionPart.padding(toLength: 2, withPad: "0", startingAt: 0)
        if integerPart == "0", paddedFraction == "00" {
            return nil
        }
        return "\(integerPart).\(paddedFraction)"
    }

    /// 展示金额：首尾去空白并按两位小数补齐；无法规范化时原样返回。
    public static func formatAmount(_ raw: String) -> String {
        normalizePositiveMoney(raw) ?? raw
    }

    /// 校验备注长度（最多 500 个 Unicode 码点）。
    public static func isRemarkValid(_ remark: String) -> Bool {
        remark.unicodeScalars.count <= remarkMaxLength
    }

    /// 校验截图文件类型与大小（JPEG/PNG/WebP，≤10 MiB，非空）。
    public static func validateImage(fileName: String, mimeType: String, byteCount: Int) -> PackagingCostFormError? {
        if byteCount <= 0 {
            return .invalidImageType
        }
        let lowerMime = mimeType.lowercased()
        let ext = (fileName as NSString).pathExtension.lowercased()
        let validPair: Bool
        switch lowerMime {
        case "image/jpeg":
            validPair = ext == "jpg" || ext == "jpeg"
        case "image/png":
            validPair = ext == "png"
        case "image/webp":
            validPair = ext == "webp"
        default:
            validPair = false
        }
        guard validPair else { return .invalidImageType }
        return byteCount > imageMaxBytes ? .imageTooLarge : nil
    }

    // MARK: - 付款申请文案

    /// 生成与 Web 一致的资金付款页深链（hash 路由，保留部署路径）。
    ///
    /// 仅接受 `http`/`https` 且带 host 的基础地址；记录 ID 按路径段编码。
    public static func buildPaymentLink(webBaseURL: URL?, requestID: String) -> String? {
        guard let baseURL = webBaseURL,
              let scheme = baseURL.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = baseURL.host,
              !host.isEmpty,
              !requestID.isEmpty
        else {
            return nil
        }
        var components = URLComponents()
        components.scheme = scheme
        components.host = host
        components.port = baseURL.port
        var path = baseURL.path
        while path.hasSuffix("/") {
            path.removeLast()
        }
        components.path = path
        guard let baseString = components.string, !baseString.isEmpty else { return nil }
        let encodedID = requestID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? requestID
        return "\(baseString)/#/qs-finance/realtime-payments/packaging-payments/\(encodedID)/payment"
    }

    /// 生成复制到剪贴板/发送给财务的打木架付款申请文案。
    ///
    /// 环境缺少合法 Web 地址时返回 nil；提报本身已成功时调用方应仅提示复制失败，不要重试提报。
    public static func buildPaymentText(
        request: PackagingCreatedRequest,
        webBaseURL: URL?
    ) -> String? {
        buildPaymentText(
            requestID: request.id,
            shippingMarkText: request.shippingMarkText,
            packagingVendor: request.packagingVendor,
            packagingTypeName: request.packagingTypeName,
            amount: request.amount,
            webBaseURL: webBaseURL
        )
    }

    /// 按付款申请文案所需字段生成复制文本（创建成功与木架付款列表共用同一模板）。
    ///
    /// 环境缺少合法 Web 地址时返回 nil；金额统一补齐两位小数。
    public static func buildPaymentText(
        requestID: String,
        shippingMarkText: String,
        packagingVendor: PackagingCostVendor,
        packagingTypeName: String,
        amount rawAmount: String,
        webBaseURL: URL?
    ) -> String? {
        guard let link = buildPaymentLink(webBaseURL: webBaseURL, requestID: requestID) else {
            return nil
        }
        let amount = formatAmount(rawAmount)
        return "【打木架/木箱付款申请】\n货件唛头：\(shippingMarkText)\n包装厂商：\(packagingVendor.title)\n本次申请支付 [\(packagingTypeName)]费用：\(amount) 元。\n付款链接： \(link)"
    }
}
