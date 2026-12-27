import Auth
import Foundation
import Networking

/// 产品库错误归一化。
public enum ProductCatalogError: Error, Sendable, Equatable {
    case network(NetworkError)
    case missingToken
    case storage
    case notConfigured

    /// 服务端结构化错误（如有）。
    public var apiError: APIErrorResponse? {
        if case .network(.api(let response)) = self {
            return response
        }
        return nil
    }

    /// 可直接展示给用户的文案。
    public var userMessage: String {
        switch self {
        case .network(.api(let response)):
            if response.statusCode == 401 {
                return "登录已失效，请重新登录"
            }
            return response.message
        case .network(let error):
            return error.userMessage
        case .missingToken:
            return "登录已失效，请重新登录"
        case .storage:
            return "无法读取登录状态，请重试"
        case .notConfigured:
            return "产品服务暂不可用，请稍后重试"
        }
    }

    /// 是否为登录失效，需要 AppSession 回到登录页。
    public var isUnauthorized: Bool {
        switch self {
        case .missingToken:
            return true
        default:
            return apiError?.statusCode == 401
        }
    }

    /// 是否为产品不存在。
    public var isNotFound: Bool {
        apiError?.statusCode == 404
    }
}

/// 产品库业务服务协议：视图模型只依赖此协议，便于注入测试替身。
public protocol ProductCatalogServing: Sendable {
    /// 分页查询产品列表。
    func listProducts(query: ProductListQuery) async throws -> ProductPage
    /// 读取产品最新详情。
    func product(id: String) async throws -> Product
    /// 读取产品分类体系树。
    func taxonomyTree() async throws -> ProductTaxonomyTree
    /// 读取供应商筛选项（字典目录；失败由调用方降级到分类树供应商值）。
    func supplierOptions() async throws -> [ProductSupplierOption]
    /// 读取指定产品的个人别名映射；`productIDs` 为空时查全部。
    func aliases(productIDs: [String]) async throws -> [String: String]
    /// 保存个人别名并返回服务端归一化后的别名。
    func saveAlias(productID: String, alias: String) async throws -> String
    /// 清除个人别名。
    func clearAlias(productID: String) async throws
    /// 读取产品图片内容（`variant == nil` 为原图，`.thumb` 为缩略图）。
    func mediaData(productID: String, mediaID: String, variant: ProductImageVariant?) async throws -> Data
}

/// 产品库服务实现：负责 token 读取、DTO 映射与错误归一化，不持有页面状态。
public struct ProductCatalogService: ProductCatalogServing, Sendable {
    /// 供应商字典编码（与 Web 产品库一致）。
    public static let supplierDictionaryCode = "service_provider.supplier"

    private let api: any ProductCatalogAPI
    private let tokenStore: any TokenStoring

    public init(api: any ProductCatalogAPI, tokenStore: any TokenStoring) {
        self.api = api
        self.tokenStore = tokenStore
    }

    public func listProducts(query: ProductListQuery) async throws -> ProductPage {
        try await perform { token in
            let response = try await api.listProducts(
                token: token,
                keyword: query.keyword,
                supplierValue: query.supplierValue,
                categoryID: query.categoryID,
                productHeadID: query.productHeadID,
                status: query.status.map(Self.mapStatusToNetwork),
                page: query.page,
                pageSize: query.pageSize
            )
            return ProductPage(
                items: response.items.map(Self.mapProduct),
                page: response.page,
                pageSize: response.pageSize,
                total: response.total
            )
        }
    }

    public func product(id: String) async throws -> Product {
        try await perform { token in
            Self.mapProduct(try await api.getProduct(token: token, id: id))
        }
    }

    public func taxonomyTree() async throws -> ProductTaxonomyTree {
        try await perform { token in
            Self.mapTaxonomy(try await api.productTaxonomyTree(token: token))
        }
    }

    public func supplierOptions() async throws -> [ProductSupplierOption] {
        try await perform { token in
            let response = try await api.dictionaryCatalog(token: token, code: Self.supplierDictionaryCode)
            return response.items.map { item in
                ProductSupplierOption(
                    value: item.value,
                    label: item.label,
                    isEnabled: item.effectiveEnabled
                )
            }
        }
    }

    public func aliases(productIDs: [String]) async throws -> [String: String] {
        try await perform { token in
            let response = try await api.listMyProductAliases(
                token: token,
                productIDs: productIDs.isEmpty ? nil : productIDs
            )
            var result: [String: String] = [:]
            for item in response.items {
                let trimmed = item.alias.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    result[item.productId] = trimmed
                }
            }
            return result
        }
    }

    public func saveAlias(productID: String, alias: String) async throws -> String {
        try await perform { token in
            let response = try await api.upsertMyProductAlias(token: token, productID: productID, alias: alias)
            return response.alias.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    public func clearAlias(productID: String) async throws {
        try await perform { token in
            try await api.clearMyProductAlias(token: token, productID: productID)
        }
    }

    public func mediaData(
        productID: String,
        mediaID: String,
        variant: ProductImageVariant?
    ) async throws -> Data {
        try await perform { token in
            try await api.productMediaData(
                token: token,
                productID: productID,
                mediaID: mediaID,
                variant: variant
            )
        }
    }

    // MARK: - DTO 映射

    private static func mapStatusToNetwork(_ status: ProductStatus) -> ProductStatusValue {
        switch status {
        case .active: .active
        case .inactive: .inactive
        }
    }

    private static func mapStatus(_ payload: ProductListItemResponse.StatusPayload) -> ProductStatus {
        switch payload {
        case .active: .active
        case .inactive: .inactive
        }
    }

    private static func mapSupplier(_ dto: Components.Schemas.ProductSupplierDto) -> ProductSupplier {
        let state: ProductSupplierState
        switch dto.state {
        case .effective: state = .effective
        case .disabled: state = .disabled
        case .unknown: state = .unknown
        }
        return ProductSupplier(
            value: dto.value,
            label: normalizedText(dto.label),
            state: state
        )
    }

    private static func mapMoney(_ dto: Components.Schemas.ProductMoneyDto) -> ProductMoney {
        ProductMoney(
            amount: ProductFormatting.parseDecimal(dto.amount),
            currency: dto.currency.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    private static func mapMediaItem(_ dto: Components.Schemas.ProductMediaItemDto) -> ProductMediaItem {
        let kind: ProductMediaKind
        switch dto.kind {
        case .image: kind = .image
        case .video: kind = .video
        }
        return ProductMediaItem(
            id: dto.id,
            kind: kind,
            originalFilename: dto.originalFilename,
            width: dto.width,
            height: dto.height,
            isPrimary: dto.isPrimary,
            sortOrder: dto.sortOrder,
            contentUrl: dto.contentUrl
        )
    }

    private static func mapMedia(_ dto: Components.Schemas.ProductMediaDto) -> ProductMedia {
        ProductMedia(
            mainImage: dto.mainImage.map { mapMediaItem($0.value1) },
            images: dto.images.map(mapMediaItem),
            videos: dto.videos.map(mapMediaItem)
        )
    }

    private static func mapActor(_ dto: Components.Schemas.ProductActorDto) -> ProductActor {
        ProductActor(
            id: dto.id,
            displayName: dto.displayName,
            avatarURL: normalizedText(dto.avatarUrl)
        )
    }

    private static func mapProduct(_ dto: ProductListItemResponse) -> Product {
        Product(
            id: dto.id,
            name: dto.name,
            productNo: dto.productNo,
            defaultAlias: normalizedText(dto.defaultAlias),
            status: mapStatus(dto.status),
            supplier: dto.supplier.map { mapSupplier($0.value1) },
            categoryId: dto.categoryId,
            categoryName: normalizedText(dto.categoryName),
            productHeadId: dto.productHeadId,
            productHeadName: normalizedText(dto.productHeadName),
            media: mapMedia(dto.media),
            twdSalePrice: mapMoney(dto.twdSalePrice),
            myrSalePrice: mapMoney(dto.myrSalePrice),
            purchaseCost: mapMoney(dto.purchaseCost),
            attributes: dto.attributes.map { ProductAttribute(title: $0.title, value: $0.value) },
            remark: normalizedText(dto.remark),
            excludeFromShippingMark: dto.excludeFromShippingMark,
            excludeFromSalesReport: dto.excludeFromSalesReport,
            createdBy: dto.createdBy.map { mapActor($0.value1) },
            updatedBy: dto.updatedBy.map { mapActor($0.value1) },
            version: dto.version,
            createdAt: dto.createdAt,
            updatedAt: dto.updatedAt
        )
    }

    private static func mapTaxonomy(_ dto: ProductTaxonomyTreeResponse) -> ProductTaxonomyTree {
        ProductTaxonomyTree(
            suppliers: dto.suppliers.map { supplier in
                ProductTaxonomySupplier(
                    supplierValue: supplier.supplierValue,
                    productCount: supplier.productCount,
                    unclassifiedCount: supplier.unclassifiedCount,
                    categories: supplier.categories.map { category in
                        ProductTaxonomyCategory(
                            id: category.id,
                            name: category.name,
                            productCount: category.productCount,
                            productHeads: category.productHeads.map { head in
                                ProductTaxonomyHead(
                                    id: head.id,
                                    name: head.name,
                                    productCount: head.productCount
                                )
                            }
                        )
                    }
                )
            },
            totalProducts: dto.totalProducts,
            unclassifiedCount: dto.unclassifiedCount
        )
    }

    private static func normalizedText(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// 统一读取本地 token 并转换错误；取消错误原样抛出。
    private func perform<T>(_ operation: (String) async throws -> T) async throws -> T {
        do {
            guard let token = try tokenStore.read() else {
                throw ProductCatalogError.missingToken
            }
            return try await operation(token)
        }
        catch is CancellationError {
            throw CancellationError()
        }
        catch let error as ProductCatalogError {
            throw error
        }
        catch let error as NetworkError {
            throw ProductCatalogError.network(error)
        }
        catch {
            throw ProductCatalogError.storage
        }
    }
}
