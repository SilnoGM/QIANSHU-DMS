import Foundation

/// 产品状态网络层枚举；与契约 `ProductStatus` 对齐。
public enum ProductStatusValue: String, Sendable, Equatable, CaseIterable {
    case active = "ACTIVE"
    case inactive = "INACTIVE"
}

/// 产品媒体图片的派生变体；`thumb` 仅用于图片缩略图。
public enum ProductImageVariant: String, Sendable, Equatable {
    case thumb = "thumb"
}

/// 产品分页响应类型别名。
public typealias ProductPageResponse = Components.Schemas.ProductPageDto
/// 产品详情/列表项响应类型别名。
public typealias ProductListItemResponse = Components.Schemas.ProductListItemDto
/// 产品分类体系树响应类型别名。
public typealias ProductTaxonomyTreeResponse = Components.Schemas.ProductTaxonomyTreeDto
/// 我的产品别名列表响应类型别名。
public typealias ProductAliasListResponse = Components.Schemas.ProductAliasListDto
/// 产品别名响应类型别名。
public typealias ProductAliasResponse = Components.Schemas.ProductAliasDto
/// 字典目录响应类型别名。
public typealias DictionaryCatalogResponse = Components.Schemas.DictionaryCatalogDto

/// 产品库接口协议：产品只读查询、分类树、媒体内容、个人别名读写与供应商字典目录。
///
/// 所有方法都要求传入当前移动端 Bearer token；网络层不保存会话，也不记录令牌。
/// 产品的新增/编辑/上下架/媒体上传不在该协议内（属于管理员工作台的产品管理）。
public protocol ProductCatalogAPI: Sendable {
    /// 分页查询产品列表（`products_list`）。
    func listProducts(
        token: String,
        keyword: String?,
        supplierValue: String?,
        categoryID: String?,
        productHeadID: String?,
        status: ProductStatusValue?,
        page: Int,
        pageSize: Int
    ) async throws -> ProductPageResponse

    /// 按 ID 读取产品最新详情（`products_get_by_id`）。
    func getProduct(token: String, id: String) async throws -> ProductListItemResponse

    /// 读取产品分类体系树（`products_taxonomy_tree`）。
    func productTaxonomyTree(token: String) async throws -> ProductTaxonomyTreeResponse

    /// 读取产品媒体内容字节（`products_get_media_content`）：图片或视频；`variant` 仅图片支持 `thumb` / nil 原图。
    func productMediaData(
        token: String,
        productID: String,
        mediaID: String,
        variant: ProductImageVariant?
    ) async throws -> Data

    /// 查询当前用户的个人产品别名（`product_aliases_list_mine`）；`productIDs` 为空时查全部。
    func listMyProductAliases(
        token: String,
        productIDs: [String]?
    ) async throws -> ProductAliasListResponse

    /// 保存当前用户对某产品的个人别名（`product_aliases_upsert_mine`）。
    func upsertMyProductAlias(
        token: String,
        productID: String,
        alias: String
    ) async throws -> ProductAliasResponse

    /// 清除当前用户对某产品的个人别名（`product_aliases_clear_mine`）。
    func clearMyProductAlias(token: String, productID: String) async throws

    /// 读取业务字典目录（`dictionary_catalog_get_by_code`），用于供应商筛选项展示名。
    func dictionaryCatalog(token: String, code: String) async throws -> DictionaryCatalogResponse
}
