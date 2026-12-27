import Foundation

/// 产品状态；与契约 `ProductStatus` 对齐。
public enum ProductStatus: String, Sendable, Equatable, CaseIterable {
    case active = "ACTIVE"
    case inactive = "INACTIVE"

    /// 展示文案。
    public var title: String {
        switch self {
        case .active: "启用"
        case .inactive: "停用"
        }
    }
}

/// 产品库状态筛选项；`allCases` 按界面阅读顺序「全部 / 启用 / 停用」排列，默认仍为启用。
public enum ProductStatusFilter: String, Sendable, Equatable, CaseIterable, Identifiable {
    case all
    case active
    case inactive

    public var id: String {
        rawValue
    }

    /// 展示文案。
    public var title: String {
        switch self {
        case .active: "启用"
        case .all: "全部"
        case .inactive: "停用"
        }
    }

    /// 请求接口时对应的状态参数；`all` 不传状态。
    public var apiStatus: ProductStatus? {
        switch self {
        case .active: .active
        case .all: nil
        case .inactive: .inactive
        }
    }
}

/// 产品库筛选条件（草稿/已应用共用）。
public struct ProductFilters: Equatable, Sendable {
    public var keyword: String
    public var status: ProductStatusFilter
    public var supplierValue: String?
    public var categoryID: String?
    public var productHeadID: String?

    public init(
        keyword: String = "",
        status: ProductStatusFilter = .active,
        supplierValue: String? = nil,
        categoryID: String? = nil,
        productHeadID: String? = nil
    ) {
        self.keyword = keyword
        self.status = status
        self.supplierValue = supplierValue
        self.categoryID = categoryID
        self.productHeadID = productHeadID
    }

    /// 默认条件：启用状态、无供应商/分类/产品头、无关键字。
    public static let defaults = ProductFilters()

    /// 去除首尾空白后的关键字。
    public var trimmedKeyword: String {
        keyword.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 已选择的筛选项数量（不含关键字），用于筛选按钮角标。
    public var activeFilterCount: Int {
        var count = status == .active ? 0 : 1
        if supplierValue != nil { count += 1 }
        if categoryID != nil { count += 1 }
        if productHeadID != nil { count += 1 }
        return count
    }

    /// 是否设置了除关键字以外的任一筛选条件。
    public var hasNonKeywordFilters: Bool {
        activeFilterCount > 0
    }
}

/// 产品库列表查询参数（已由筛选条件映射到接口字段）。
public struct ProductListQuery: Equatable, Sendable {
    public let keyword: String?
    public let status: ProductStatus?
    public let supplierValue: String?
    public let categoryID: String?
    public let productHeadID: String?
    public let page: Int
    public let pageSize: Int

    /// 产品库默认每页条数（与 Web 一致）。
    public static let defaultPageSize = 24

    public init(
        filters: ProductFilters,
        page: Int,
        pageSize: Int = ProductListQuery.defaultPageSize
    ) {
        let keyword = filters.trimmedKeyword
        self.keyword = keyword.isEmpty ? nil : keyword
        self.status = filters.status.apiStatus
        self.supplierValue = filters.supplierValue
        self.categoryID = filters.categoryID
        self.productHeadID = filters.productHeadID
        self.page = max(page, 1)
        self.pageSize = pageSize
    }
}

/// 产品金额：服务端返回字符串金额与币种编码，客户端用 `Decimal` 保存，不换算汇率。
public struct ProductMoney: Sendable, Equatable, Hashable {
    public let amount: Decimal?
    public let currency: String

    public init(amount: Decimal?, currency: String) {
        self.amount = amount
        self.currency = currency
    }
}

/// 供应商历史状态。
public enum ProductSupplierState: String, Sendable, Equatable {
    case effective = "EFFECTIVE"
    case disabled = "DISABLED"
    case unknown = "UNKNOWN"

    /// 展示文案。
    public var title: String {
        switch self {
        case .effective: "当前有效"
        case .disabled: "已停用"
        case .unknown: "未知历史值"
        }
    }
}

/// 产品供应商信息；字典 label 缺失时回退 value。
public struct ProductSupplier: Sendable, Equatable {
    public let value: String
    public let label: String?
    public let state: ProductSupplierState

    public init(value: String, label: String?, state: ProductSupplierState) {
        self.value = value
        self.label = label
        self.state = state
    }

    /// 展示名称。
    public var displayName: String {
        let trimmed = label?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? value : trimmed
    }
}

/// 产品媒体类型。
public enum ProductMediaKind: String, Sendable, Equatable {
    case image = "IMAGE"
    case video = "VIDEO"
}

/// 产品媒体条目；`contentUrl` 仅按服务端固定路径规则使用，不作为任意下载地址。
public struct ProductMediaItem: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let kind: ProductMediaKind
    public let originalFilename: String
    public let width: Int
    public let height: Int
    public let isPrimary: Bool
    public let sortOrder: Int
    public let contentUrl: String

    public init(
        id: String,
        kind: ProductMediaKind,
        originalFilename: String,
        width: Int,
        height: Int,
        isPrimary: Bool,
        sortOrder: Int,
        contentUrl: String
    ) {
        self.id = id
        self.kind = kind
        self.originalFilename = originalFilename
        self.width = width
        self.height = height
        self.isPrimary = isPrimary
        self.sortOrder = sortOrder
        self.contentUrl = contentUrl
    }
}

/// 产品媒体集合。
public struct ProductMedia: Sendable, Equatable {
    public let mainImage: ProductMediaItem?
    public let images: [ProductMediaItem]
    public let videos: [ProductMediaItem]

    public init(
        mainImage: ProductMediaItem?,
        images: [ProductMediaItem],
        videos: [ProductMediaItem]
    ) {
        self.mainImage = mainImage
        self.images = images
        self.videos = videos
    }
}

/// 产品属性项。
public struct ProductAttribute: Sendable, Equatable, Hashable {
    public let title: String
    public let value: String

    public init(title: String, value: String) {
        self.title = title
        self.value = value
    }
}

/// 产品审计人员。
public struct ProductActor: Sendable, Equatable {
    public let id: String
    public let displayName: String
    public let avatarURL: String?

    public init(id: String, displayName: String, avatarURL: String?) {
        self.id = id
        self.displayName = displayName
        self.avatarURL = avatarURL
    }
}

/// 产品资料（列表与详情共用）。
public struct Product: Identifiable, Sendable, Equatable {
    public let id: String
    public let name: String
    public let productNo: String
    public let defaultAlias: String?
    public let status: ProductStatus
    public let supplier: ProductSupplier?
    public let categoryId: String?
    public let categoryName: String?
    public let productHeadId: String?
    public let productHeadName: String?
    public let media: ProductMedia
    public let twdSalePrice: ProductMoney
    public let myrSalePrice: ProductMoney
    public let purchaseCost: ProductMoney
    public let attributes: [ProductAttribute]
    public let remark: String?
    public let excludeFromShippingMark: Bool
    public let excludeFromSalesReport: Bool
    public let createdBy: ProductActor?
    public let updatedBy: ProductActor?
    public let version: Int
    public let createdAt: Date
    public let updatedAt: Date

    public init(
        id: String,
        name: String,
        productNo: String,
        defaultAlias: String?,
        status: ProductStatus,
        supplier: ProductSupplier?,
        categoryId: String?,
        categoryName: String?,
        productHeadId: String?,
        productHeadName: String?,
        media: ProductMedia,
        twdSalePrice: ProductMoney,
        myrSalePrice: ProductMoney,
        purchaseCost: ProductMoney,
        attributes: [ProductAttribute],
        remark: String?,
        excludeFromShippingMark: Bool,
        excludeFromSalesReport: Bool,
        createdBy: ProductActor?,
        updatedBy: ProductActor?,
        version: Int,
        createdAt: Date,
        updatedAt: Date
    ) {
        self.id = id
        self.name = name
        self.productNo = productNo
        self.defaultAlias = defaultAlias
        self.status = status
        self.supplier = supplier
        self.categoryId = categoryId
        self.categoryName = categoryName
        self.productHeadId = productHeadId
        self.productHeadName = productHeadName
        self.media = media
        self.twdSalePrice = twdSalePrice
        self.myrSalePrice = myrSalePrice
        self.purchaseCost = purchaseCost
        self.attributes = attributes
        self.remark = remark
        self.excludeFromShippingMark = excludeFromShippingMark
        self.excludeFromSalesReport = excludeFromSalesReport
        self.createdBy = createdBy
        self.updatedBy = updatedBy
        self.version = version
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// 分类展示文案。
    public var categoryDisplayName: String {
        normalized(categoryName) ?? "未分类"
    }

    /// 产品头展示文案。
    public var productHeadDisplayName: String {
        normalized(productHeadName) ?? "未填写产品头"
    }

    /// 供应商展示文案。
    public var supplierDisplayName: String {
        supplier?.displayName ?? "未选择供应商"
    }

    /// 唛头参与说明。
    public var shippingMarkText: String {
        excludeFromShippingMark ? "不参与拼接" : "按别名规则参与"
    }

    /// 报表统计说明。
    public var reportStatisticsText: String {
        excludeFromSalesReport ? "不参与统计" : "参与统计"
    }

    private func normalized(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

/// 产品分页结果。
public struct ProductPage: Sendable, Equatable {
    public let items: [Product]
    public let page: Int
    public let pageSize: Int
    public let total: Int

    public init(items: [Product], page: Int, pageSize: Int, total: Int) {
        self.items = items
        self.page = page
        self.pageSize = pageSize
        self.total = total
    }
}

/// 产品分类树：供应商 → 分类 → 产品头。
public struct ProductTaxonomyHead: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let name: String
    public let productCount: Int

    public init(id: String, name: String, productCount: Int) {
        self.id = id
        self.name = name
        self.productCount = productCount
    }
}

/// 产品分类节点。
public struct ProductTaxonomyCategory: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let name: String
    public let productCount: Int
    public let productHeads: [ProductTaxonomyHead]

    public init(id: String, name: String, productCount: Int, productHeads: [ProductTaxonomyHead]) {
        self.id = id
        self.name = name
        self.productCount = productCount
        self.productHeads = productHeads
    }
}

/// 产品供应商节点。
public struct ProductTaxonomySupplier: Sendable, Equatable, Hashable {
    public let supplierValue: String
    public let productCount: Int
    public let unclassifiedCount: Int
    public let categories: [ProductTaxonomyCategory]

    public init(
        supplierValue: String,
        productCount: Int,
        unclassifiedCount: Int,
        categories: [ProductTaxonomyCategory]
    ) {
        self.supplierValue = supplierValue
        self.productCount = productCount
        self.unclassifiedCount = unclassifiedCount
        self.categories = categories
    }
}

/// 产品分类体系树。
public struct ProductTaxonomyTree: Sendable, Equatable {
    public let suppliers: [ProductTaxonomySupplier]
    public let totalProducts: Int
    public let unclassifiedCount: Int

    public init(suppliers: [ProductTaxonomySupplier], totalProducts: Int, unclassifiedCount: Int) {
        self.suppliers = suppliers
        self.totalProducts = totalProducts
        self.unclassifiedCount = unclassifiedCount
    }
}

/// 供应商筛选项（来自字典目录；停用项仍可解释历史值）。
public struct ProductSupplierOption: Identifiable, Sendable, Equatable, Hashable {
    public let value: String
    public let label: String
    public let isEnabled: Bool

    public var id: String {
        value
    }

    public init(value: String, label: String, isEnabled: Bool) {
        self.value = value
        self.label = label
        self.isEnabled = isEnabled
    }

    /// 筛选器展示文案；停用项追加「已停用」。
    public var filterTitle: String {
        isEnabled ? label : "\(label)（已停用）"
    }
}

/// 通用筛选选项（分类/产品头）。
public struct ProductFilterOption: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let title: String

    public init(id: String, title: String) {
        self.id = id
        self.title = title
    }
}
