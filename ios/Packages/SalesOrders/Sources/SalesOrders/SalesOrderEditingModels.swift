import Foundation

/// 开单流程四个步骤（与 Web 销售订单创建步骤顺序一致）。
public enum SalesOrderCreateStep: Int, CaseIterable, Identifiable, Sendable {
    case base = 0
    case customer
    case productsSales
    case documents

    public var id: Int { rawValue }

    /// 步骤标题。
    public var title: String {
        switch self {
        case .base: "基础信息"
        case .customer: "客户地址"
        case .productsSales: "产品与销售"
        case .documents: "出单凭证"
        }
    }
}

/// 明细行字段（用于创建与产品改单的字段级错误定位）。
public enum SalesOrderLineField: String, Hashable, Sendable {
    case productID = "productId"
    case name
    case description
    case actualUnitPriceAmount
    case quantity
}

/// 开单表单字段（含服务端路径映射后的统一错误键）。
public enum SalesOrderCreateField: Hashable, Sendable {
    case orderDate
    case currency
    case isReplacementParts
    case customerName
    case customerPhone
    case customerFbName
    case customerLineName
    case region
    case addressDetail
    case lines
    case line(index: Int, field: SalesOrderLineField)
    case agreedTotalAmount
    case depositDueAmount
    case balanceDueAmount
    case issuanceVoucher
    case remark

    /// 字段所属步骤，用于「下一步」与提交失败自动跳步。
    public var step: SalesOrderCreateStep {
        switch self {
        case .orderDate, .currency, .isReplacementParts:
            .base
        case .customerName, .customerPhone, .customerFbName, .customerLineName, .region, .addressDetail:
            .customer
        case .lines, .line, .agreedTotalAmount, .depositDueAmount, .balanceDueAmount:
            .productsSales
        case .issuanceVoucher, .remark:
            .documents
        }
    }
}

/// 订单信息修改表单字段。
public enum SalesOrderInfoEditField: Hashable, Sendable {
    case name
    case phone
    case fbName
    case lineName
    case region
    case addressDetail
    case orderDate
    case remark
    case reason
}

/// 产品改单表单字段。
public enum SalesOrderProductEditField: Hashable, Sendable {
    case lines
    case line(index: Int, field: SalesOrderLineField)
    case reason
}

/// 地区层级（与契约 `level` 对齐）。
public enum SalesOrderRegionLevel: String, Sendable, Equatable, CaseIterable {
    case countryRegion = "COUNTRY_REGION"
    case provinceState = "PROVINCE_STATE"
    case city = "CITY"
}

/// 地区选择子级选项。
public struct SalesOrderRegionOption: Identifiable, Equatable, Sendable, Hashable {
    public let id: String
    public let parentID: String?
    public let code: String
    public let name: String
    public let englishName: String
    public let level: SalesOrderRegionLevel
    public let isEnabled: Bool
    public let isEffectiveEnabled: Bool
    public let hasChildren: Bool

    public init(
        id: String,
        parentID: String?,
        code: String,
        name: String,
        englishName: String,
        level: SalesOrderRegionLevel,
        isEnabled: Bool,
        isEffectiveEnabled: Bool,
        hasChildren: Bool
    ) {
        self.id = id
        self.parentID = parentID
        self.code = code
        self.name = name
        self.englishName = englishName
        self.level = level
        self.isEnabled = isEnabled
        self.isEffectiveEnabled = isEffectiveEnabled
        self.hasChildren = hasChildren
    }

    /// 是否可作为当前路径的选择项（自身及祖先均启用）。
    public var isSelectable: Bool {
        isEnabled && isEffectiveEnabled
    }
}

/// 地区路径节点（搜索结果或回显路径）。
public struct SalesOrderRegionPathNode: Equatable, Sendable, Hashable {
    public let id: String
    public let name: String
    public let level: SalesOrderRegionLevel

    public init(id: String, name: String, level: SalesOrderRegionLevel) {
        self.id = id
        self.name = name
        self.level = level
    }
}

/// 地区搜索结果项：完整三级路径。
public struct SalesOrderRegionSearchItem: Identifiable, Equatable, Sendable {
    public let cityID: String
    public let path: [SalesOrderRegionPathNode]

    public var id: String { cityID }

    public init(cityID: String, path: [SalesOrderRegionPathNode]) {
        self.cityID = cityID
        self.path = path
    }
}

/// 地区搜索分页结果。
public struct SalesOrderRegionSearchPage: Equatable, Sendable {
    public let items: [SalesOrderRegionSearchItem]
    public let limit: Int
    public let hasMore: Bool

    public init(items: [SalesOrderRegionSearchItem], limit: Int, hasMore: Bool) {
        self.items = items
        self.limit = limit
        self.hasMore = hasMore
    }
}

/// 销售订单表单选中的三级地区（ID 与展示名）。
///
/// 修改上级会清空下级；保存时只提交三个 UUID，名称仅用于地址预览与本地重复前缀校验。
public struct SalesOrderRegionSelection: Equatable, Sendable {
    public var countryID: String?
    public var countryName: String
    public var provinceID: String?
    public var provinceName: String
    public var cityID: String?
    public var cityName: String

    public init(
        countryID: String? = nil,
        countryName: String = "",
        provinceID: String? = nil,
        provinceName: String = "",
        cityID: String? = nil,
        cityName: String = ""
    ) {
        self.countryID = countryID
        self.countryName = countryName
        self.provinceID = provinceID
        self.provinceName = provinceName
        self.cityID = cityID
        self.cityName = cityName
    }

    /// 三级是否均已选择。
    public var isComplete: Bool {
        [countryID, provinceID, cityID].allSatisfy { value in
            guard let value else { return false }
            return !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    /// 已选地区展示文本（空层级省略）。
    public var displayText: String {
        [countryName, provinceName, cityName]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " / ")
    }

    /// 选择国家后重置省/市。
    public mutating func selectCountry(id: String, name: String) {
        countryID = id
        countryName = name
        provinceID = nil
        provinceName = ""
        cityID = nil
        cityName = ""
    }

    /// 选择省份后重置市。
    public mutating func selectProvince(id: String, name: String) {
        provinceID = id
        provinceName = name
        cityID = nil
        cityName = ""
    }

    /// 选择城市。
    public mutating func selectCity(id: String, name: String) {
        cityID = id
        cityName = name
    }

    /// 清空全部地区。
    public mutating func clear() {
        self = SalesOrderRegionSelection()
    }
}

/// 币种目录条目（判断 TWD/MYR 是否启用）。
public struct SalesOrderCurrencyCatalogItem: Equatable, Sendable, Identifiable {
    public let code: String
    public let name: String
    public let symbol: String
    public let minorUnit: Int
    public let isEnabled: Bool
    public let sortOrder: Int

    public var id: String { code }

    public init(
        code: String,
        name: String,
        symbol: String,
        minorUnit: Int,
        isEnabled: Bool,
        sortOrder: Int
    ) {
        self.code = code
        self.name = name
        self.symbol = symbol
        self.minorUnit = minorUnit
        self.isEnabled = isEnabled
        self.sortOrder = sortOrder
    }
}

/// 供应商字典选项（`service_provider.supplier`）。
public struct SalesOrderSupplierOption: Identifiable, Equatable, Sendable, Hashable {
    public let value: String
    public let label: String
    public let isEnabled: Bool

    public var id: String { value }

    public init(value: String, label: String, isEnabled: Bool) {
        self.value = value
        self.label = label
        self.isEnabled = isEnabled
    }
}

/// 产品选项主图引用。
public struct SalesOrderProductOptionImage: Equatable, Sendable, Identifiable {
    public let mediaID: String
    public let contentURL: String

    public var id: String { mediaID }

    public init(mediaID: String, contentURL: String) {
        self.mediaID = mediaID
        self.contentURL = contentURL
    }
}

/// 销售订单产品可选项。
public struct SalesOrderProductOption: Identifiable, Equatable, Sendable {
    public let id: String
    public let productNo: String
    public let name: String
    public let categoryName: String?
    public let productHeadName: String?
    public let supplierValue: String
    public let standardUnitPriceAmount: String?
    public let currency: SalesOrderCurrency
    public let mainImage: SalesOrderProductOptionImage?

    public init(
        id: String,
        productNo: String,
        name: String,
        categoryName: String?,
        productHeadName: String?,
        supplierValue: String,
        standardUnitPriceAmount: String?,
        currency: SalesOrderCurrency,
        mainImage: SalesOrderProductOptionImage?
    ) {
        self.id = id
        self.productNo = productNo
        self.name = name
        self.categoryName = categoryName
        self.productHeadName = productHeadName
        self.supplierValue = supplierValue
        self.standardUnitPriceAmount = standardUnitPriceAmount
        self.currency = currency
        self.mainImage = mainImage
    }
}

/// 产品选项产品头（分类下二级）。
public struct SalesOrderProductOptionHead: Equatable, Sendable, Hashable {
    public let name: String
    public let count: Int

    public init(name: String, count: Int) {
        self.name = name
        self.count = count
    }
}

/// 产品选项分类。
public struct SalesOrderProductOptionCategory: Equatable, Sendable, Hashable {
    public let name: String
    public let count: Int
    public let productHeads: [SalesOrderProductOptionHead]

    public init(name: String, count: Int, productHeads: [SalesOrderProductOptionHead]) {
        self.name = name
        self.count = count
        self.productHeads = productHeads
    }
}

/// 产品选项分页结果。
public struct SalesOrderProductOptionPage: Equatable, Sendable {
    public let items: [SalesOrderProductOption]
    public let categories: [SalesOrderProductOptionCategory]
    public let unclassifiedCount: Int
    public let page: Int
    public let pageSize: Int
    public let total: Int

    public init(
        items: [SalesOrderProductOption],
        categories: [SalesOrderProductOptionCategory],
        unclassifiedCount: Int,
        page: Int,
        pageSize: Int,
        total: Int
    ) {
        self.items = items
        self.categories = categories
        self.unclassifiedCount = unclassifiedCount
        self.page = page
        self.pageSize = pageSize
        self.total = total
    }
}

/// 出单凭证草稿（仅保存上传结果与预览标题时间戳，正式保存只提交 mediaAssetId）。
public struct SalesOrderVoucherDraft: Equatable, Sendable {
    public let mediaAssetID: String
    public let originalFilename: String
    public let mimeType: String
    public let sizeBytes: String
    public let timestamp: String

    public init(
        mediaAssetID: String,
        originalFilename: String,
        mimeType: String,
        sizeBytes: String,
        timestamp: String
    ) {
        self.mediaAssetID = mediaAssetID
        self.originalFilename = originalFilename
        self.mimeType = mimeType
        self.sizeBytes = sizeBytes
        self.timestamp = timestamp
    }
}

/// 开单/改单共用的明细行草稿。
///
/// 新行使用本地 UUID 作为 `id`；既有行保留 `existingLineID` 与采购锁定信息；
/// 金额与数量保持用户输入的字符串，提交前统一做字段校验与规范序列化。
public struct SalesOrderLineDraft: Identifiable, Equatable, Sendable {
    public let id: String
    public let existingLineID: String?
    public var lineType: SalesOrderLineType
    public var productID: String?
    public var productNo: String
    public var name: String
    public var description: String
    public var standardUnitPriceAmount: String?
    public var actualUnitPriceAmount: String
    public var quantity: String
    public var supplierValue: String?
    public var mainImage: SalesOrderLineImage?
    public var activePurchasedQuantity: Int
    public var canDecrease: Bool

    public init(
        id: String = UUID().uuidString.lowercased(),
        existingLineID: String? = nil,
        lineType: SalesOrderLineType,
        productID: String? = nil,
        productNo: String = "",
        name: String = "",
        description: String = "",
        standardUnitPriceAmount: String? = nil,
        actualUnitPriceAmount: String = "",
        quantity: String = "1",
        supplierValue: String? = nil,
        mainImage: SalesOrderLineImage? = nil,
        activePurchasedQuantity: Int = 0,
        canDecrease: Bool = true
    ) {
        self.id = id
        self.existingLineID = existingLineID
        self.lineType = lineType
        self.productID = productID
        self.productNo = productNo
        self.name = name
        self.description = description
        self.standardUnitPriceAmount = standardUnitPriceAmount
        self.actualUnitPriceAmount = actualUnitPriceAmount
        self.quantity = quantity
        self.supplierValue = supplierValue
        self.mainImage = mainImage
        self.activePurchasedQuantity = activePurchasedQuantity
        self.canDecrease = canDecrease
    }

    /// 是否为新选目录产品行（名称由产品带出，不可在草稿内改名）。
    public var isNewCatalogLine: Bool {
        existingLineID == nil && lineType == .catalog
    }

    /// 是否为可删除的既有行（有效采购数量为 0）。
    public var canRemoveExisting: Bool {
        guard existingLineID != nil else { return true }
        return activePurchasedQuantity <= 0
    }

    /// 从产品选项创建新的目录行（开单单价为空、改单初始 0.00）。
    public static func catalogNew(
        option: SalesOrderProductOption,
        actualUnitPriceAmount: String,
        quantity: Int = 1
    ) -> SalesOrderLineDraft {
        SalesOrderLineDraft(
            lineType: .catalog,
            productID: option.id,
            productNo: option.productNo,
            name: option.name,
            description: "",
            standardUnitPriceAmount: option.standardUnitPriceAmount,
            actualUnitPriceAmount: actualUnitPriceAmount,
            quantity: String(quantity),
            supplierValue: option.supplierValue,
            mainImage: option.mainImage.map { SalesOrderLineImage(mediaID: $0.mediaID, contentURL: $0.contentURL) }
        )
    }

    /// 创建新的自定义产品行。
    public static func customNew(
        actualUnitPriceAmount: String,
        quantity: Int = 1
    ) -> SalesOrderLineDraft {
        SalesOrderLineDraft(
            lineType: .custom,
            name: "",
            description: "",
            actualUnitPriceAmount: actualUnitPriceAmount,
            quantity: String(quantity)
        )
    }

    /// 从改单上下文的既有行生成草稿；价格去除无意义尾零便于继续编辑。
    public static func existing(_ line: SalesOrderProductEditLine) -> SalesOrderLineDraft {
        SalesOrderLineDraft(
            id: line.id,
            existingLineID: line.id,
            lineType: line.lineType,
            productID: line.productID,
            productNo: line.productNo ?? "",
            name: line.productName,
            description: line.description ?? "",
            standardUnitPriceAmount: line.standardUnitPriceAmount,
            actualUnitPriceAmount: SalesOrderEditingSupport.trimTrailingDecimalZeros(
                line.actualUnitPriceAmount
            ),
            quantity: String(line.quantity),
            supplierValue: line.supplierValue,
            mainImage: line.mainImage,
            activePurchasedQuantity: line.activePurchasedQuantity,
            canDecrease: line.canDecrease
        )
    }
}

/// 开单草稿初始状态。
public struct SalesOrderCreateDraft: Equatable, Sendable {
    public var orderDate: String
    public var currency: SalesOrderCurrency
    public var customerName: String
    public var customerPhone: String
    public var customerFbName: String
    public var customerLineName: String
    public var region: SalesOrderRegionSelection
    public var addressDetail: String
    public var lines: [SalesOrderLineDraft]
    public var agreedTotalAmount: String
    public var depositDueAmount: String
    public var balanceDueAmount: String
    public var remark: String
    public var isReplacementParts: Bool
    public var voucher: SalesOrderVoucherDraft?

    public init(
        orderDate: String = "",
        currency: SalesOrderCurrency = .twd,
        customerName: String = "",
        customerPhone: String = "",
        customerFbName: String = "",
        customerLineName: String = "",
        region: SalesOrderRegionSelection = SalesOrderRegionSelection(),
        addressDetail: String = "",
        lines: [SalesOrderLineDraft] = [],
        agreedTotalAmount: String = "",
        depositDueAmount: String = "",
        balanceDueAmount: String = "",
        remark: String = "",
        isReplacementParts: Bool = false,
        voucher: SalesOrderVoucherDraft? = nil
    ) {
        self.orderDate = orderDate
        self.currency = currency
        self.customerName = customerName
        self.customerPhone = customerPhone
        self.customerFbName = customerFbName
        self.customerLineName = customerLineName
        self.region = region
        self.addressDetail = addressDetail
        self.lines = lines
        self.agreedTotalAmount = agreedTotalAmount
        self.depositDueAmount = depositDueAmount
        self.balanceDueAmount = balanceDueAmount
        self.remark = remark
        self.isReplacementParts = isReplacementParts
        self.voucher = voucher
    }
}

/// 订单信息编辑上下文中的地区快照。
public struct SalesOrderEditRegionSnapshot: Equatable, Sendable {
    public let id: String
    public let code: String
    public let name: String

    public init(id: String, code: String, name: String) {
        self.id = id
        self.code = code
        self.name = name
    }
}

/// 订单信息编辑上下文中的客户快照。
public struct SalesOrderEditCustomer: Equatable, Sendable {
    public let name: String
    public let phone: String
    public let fbName: String
    public let lineName: String
    public let countryRegion: SalesOrderEditRegionSnapshot
    public let provinceState: SalesOrderEditRegionSnapshot
    public let city: SalesOrderEditRegionSnapshot
    public let addressDetail: String
    public let fullAddress: String

    public init(
        name: String,
        phone: String,
        fbName: String,
        lineName: String,
        countryRegion: SalesOrderEditRegionSnapshot,
        provinceState: SalesOrderEditRegionSnapshot,
        city: SalesOrderEditRegionSnapshot,
        addressDetail: String,
        fullAddress: String
    ) {
        self.name = name
        self.phone = phone
        self.fbName = fbName
        self.lineName = lineName
        self.countryRegion = countryRegion
        self.provinceState = provinceState
        self.city = city
        self.addressDetail = addressDetail
        self.fullAddress = fullAddress
    }
}

/// 订单信息编辑上下文。
public struct SalesOrderEditContext: Equatable, Sendable {
    public let salesOrderID: String
    public let orderNo: String
    public let version: Int
    public let orderStatus: SalesOrderStatus
    public let fulfillmentStatus: SalesOrderFulfillmentStatus
    public let paymentStatus: SalesOrderPaymentStatus
    public let customer: SalesOrderEditCustomer
    public let orderDate: String
    public let remark: String

    public init(
        salesOrderID: String,
        orderNo: String,
        version: Int,
        orderStatus: SalesOrderStatus,
        fulfillmentStatus: SalesOrderFulfillmentStatus,
        paymentStatus: SalesOrderPaymentStatus,
        customer: SalesOrderEditCustomer,
        orderDate: String,
        remark: String
    ) {
        self.salesOrderID = salesOrderID
        self.orderNo = orderNo
        self.version = version
        self.orderStatus = orderStatus
        self.fulfillmentStatus = fulfillmentStatus
        self.paymentStatus = paymentStatus
        self.customer = customer
        self.orderDate = orderDate
        self.remark = remark
    }
}

/// 订单信息编辑草稿。
public struct SalesOrderInfoEditDraft: Equatable, Sendable {
    public var name: String
    public var phone: String
    public var fbName: String
    public var lineName: String
    public var region: SalesOrderRegionSelection
    public var addressDetail: String
    public var orderDate: String
    public var remark: String
    public var reason: String

    public init(context: SalesOrderEditContext) {
        self.name = context.customer.name
        self.phone = context.customer.phone
        self.fbName = context.customer.fbName
        self.lineName = context.customer.lineName
        self.region = SalesOrderRegionSelection(
            countryID: context.customer.countryRegion.id,
            countryName: context.customer.countryRegion.name,
            provinceID: context.customer.provinceState.id,
            provinceName: context.customer.provinceState.name,
            cityID: context.customer.city.id,
            cityName: context.customer.city.name
        )
        self.addressDetail = context.customer.addressDetail
        self.orderDate = context.orderDate
        self.remark = context.remark
        self.reason = ""
    }
}

/// 产品改单上下文中的订单摘要。
public struct SalesOrderProductEditOrder: Equatable, Sendable {
    public let id: String
    public let orderNo: String
    public let customerName: String
    public let currency: SalesOrderCurrency
    public let orderStatus: SalesOrderStatus
    public let fulfillmentStatus: SalesOrderFulfillmentStatus
    public let paymentStatus: SalesOrderPaymentStatus
    public let version: Int

    public init(
        id: String,
        orderNo: String,
        customerName: String,
        currency: SalesOrderCurrency,
        orderStatus: SalesOrderStatus,
        fulfillmentStatus: SalesOrderFulfillmentStatus,
        paymentStatus: SalesOrderPaymentStatus,
        version: Int
    ) {
        self.id = id
        self.orderNo = orderNo
        self.customerName = customerName
        self.currency = currency
        self.orderStatus = orderStatus
        self.fulfillmentStatus = fulfillmentStatus
        self.paymentStatus = paymentStatus
        self.version = version
    }
}

/// 产品改单上下文中的金额摘要。
public struct SalesOrderProductEditAmounts: Equatable, Sendable {
    public let lineSubtotalAmount: String
    public let agreedTotalAmount: String
    public let depositDueAmount: String
    public let balanceDueAmount: String
    public let paidAmount: String
    public let outstandingAmount: String

    public init(
        lineSubtotalAmount: String,
        agreedTotalAmount: String,
        depositDueAmount: String,
        balanceDueAmount: String,
        paidAmount: String,
        outstandingAmount: String
    ) {
        self.lineSubtotalAmount = lineSubtotalAmount
        self.agreedTotalAmount = agreedTotalAmount
        self.depositDueAmount = depositDueAmount
        self.balanceDueAmount = balanceDueAmount
        self.paidAmount = paidAmount
        self.outstandingAmount = outstandingAmount
    }
}

/// 产品改单上下文的既有明细行。
public struct SalesOrderProductEditLine: Identifiable, Equatable, Sendable {
    public let id: String
    public let lineNumber: Int
    public let lineType: SalesOrderLineType
    public let productID: String?
    public let productNo: String?
    public let productName: String
    public let supplierValue: String?
    public let description: String?
    public let standardUnitPriceAmount: String?
    public let actualUnitPriceAmount: String
    public let quantity: Int
    public let lineTotalAmount: String
    public let activePurchasedQuantity: Int
    public let canDecrease: Bool
    public let mainImage: SalesOrderLineImage?

    public init(
        id: String,
        lineNumber: Int,
        lineType: SalesOrderLineType,
        productID: String?,
        productNo: String?,
        productName: String,
        supplierValue: String?,
        description: String?,
        standardUnitPriceAmount: String?,
        actualUnitPriceAmount: String,
        quantity: Int,
        lineTotalAmount: String,
        activePurchasedQuantity: Int,
        canDecrease: Bool,
        mainImage: SalesOrderLineImage?
    ) {
        self.id = id
        self.lineNumber = lineNumber
        self.lineType = lineType
        self.productID = productID
        self.productNo = productNo
        self.productName = productName
        self.supplierValue = supplierValue
        self.description = description
        self.standardUnitPriceAmount = standardUnitPriceAmount
        self.actualUnitPriceAmount = actualUnitPriceAmount
        self.quantity = quantity
        self.lineTotalAmount = lineTotalAmount
        self.activePurchasedQuantity = activePurchasedQuantity
        self.canDecrease = canDecrease
        self.mainImage = mainImage
    }
}

/// 产品改单上下文。
public struct SalesOrderProductEditContext: Equatable, Sendable {
    public let order: SalesOrderProductEditOrder
    public let amounts: SalesOrderProductEditAmounts
    public let existingLines: [SalesOrderProductEditLine]
    public let availableLineCapacity: Int

    public init(
        order: SalesOrderProductEditOrder,
        amounts: SalesOrderProductEditAmounts,
        existingLines: [SalesOrderProductEditLine],
        availableLineCapacity: Int
    ) {
        self.order = order
        self.amounts = amounts
        self.existingLines = existingLines
        self.availableLineCapacity = availableLineCapacity
    }
}

/// 产品改单草稿：既有行（保留既有 `existingLineID`）+ 新增行统一放在 `lines` 中。
public struct SalesOrderProductEditDraft: Equatable, Sendable {
    public var lines: [SalesOrderLineDraft]
    public var reason: String

    public init(lines: [SalesOrderLineDraft], reason: String = "客户调整产品") {
        self.lines = lines
        self.reason = reason
    }
}

/// 产品改单保存响应。
public struct SalesOrderProductsUpdateResult: Equatable, Sendable {
    public let salesOrderID: String
    public let previousVersion: Int
    public let version: Int
    public let addedLineIDs: [String]
    public let updatedLineIDs: [String]
    public let removedLineIDs: [String]
    public let amountDelta: String
    public let fulfillmentStatus: SalesOrderFulfillmentStatus
    public let paymentStatus: SalesOrderPaymentStatus
    public let depositReduced: Bool
    public let amounts: SalesOrderProductEditAmounts

    public init(
        salesOrderID: String,
        previousVersion: Int,
        version: Int,
        addedLineIDs: [String],
        updatedLineIDs: [String],
        removedLineIDs: [String],
        amountDelta: String,
        fulfillmentStatus: SalesOrderFulfillmentStatus,
        paymentStatus: SalesOrderPaymentStatus,
        depositReduced: Bool,
        amounts: SalesOrderProductEditAmounts
    ) {
        self.salesOrderID = salesOrderID
        self.previousVersion = previousVersion
        self.version = version
        self.addedLineIDs = addedLineIDs
        self.updatedLineIDs = updatedLineIDs
        self.removedLineIDs = removedLineIDs
        self.amountDelta = amountDelta
        self.fulfillmentStatus = fulfillmentStatus
        self.paymentStatus = paymentStatus
        self.depositReduced = depositReduced
        self.amounts = amounts
    }
}

/// 产品改单本地预览：金额变化、增删行统计与定金减少提示。
public struct SalesOrderProductEditPreview: Equatable, Sendable {
    public let lineSubtotalAmount: String
    public let amountDelta: String
    public let agreedTotalAmount: String
    public let depositDueAmount: String
    public let balanceDueAmount: String
    public let paidAmount: String
    public let outstandingAmount: String
    public let requiresDepositReduction: Bool
    public let depositReductionAmount: String
    public let addedLineCount: Int
    public let removedLineCount: Int
    public let changedLineCount: Int
    public let totalLineCount: Int

    public init(
        lineSubtotalAmount: String,
        amountDelta: String,
        agreedTotalAmount: String,
        depositDueAmount: String,
        balanceDueAmount: String,
        paidAmount: String,
        outstandingAmount: String,
        requiresDepositReduction: Bool,
        depositReductionAmount: String,
        addedLineCount: Int,
        removedLineCount: Int,
        changedLineCount: Int,
        totalLineCount: Int
    ) {
        self.lineSubtotalAmount = lineSubtotalAmount
        self.amountDelta = amountDelta
        self.agreedTotalAmount = agreedTotalAmount
        self.depositDueAmount = depositDueAmount
        self.balanceDueAmount = balanceDueAmount
        self.paidAmount = paidAmount
        self.outstandingAmount = outstandingAmount
        self.requiresDepositReduction = requiresDepositReduction
        self.depositReductionAmount = depositReductionAmount
        self.addedLineCount = addedLineCount
        self.removedLineCount = removedLineCount
        self.changedLineCount = changedLineCount
        self.totalLineCount = totalLineCount
    }
}
