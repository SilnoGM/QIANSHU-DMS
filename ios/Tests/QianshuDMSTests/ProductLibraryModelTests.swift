import Foundation
import Networking
import ProductCatalog
import Testing

@testable import QianshuDMS

@Suite("产品库页面模型")
@MainActor
struct ProductLibraryModelTests {
    /// 首次加载：默认启用状态、第 1 页 24 条，加载分类/供应商选项与个人别名。
    @Test
    func loadInitialLoadsFirstPageOptionsAndAliases() async {
        let service = FakeProductCatalogService()
        service.listHandler = { query in
            ProductPage(items: [makeProduct(id: "p1"), makeProduct(id: "p2")], page: query.page, pageSize: query.pageSize, total: 3)
        }
        service.taxonomyResponse = makeTaxonomyTree()
        service.supplierOptionsResponse = [
            ProductSupplierOption(value: "SUP_A", label: "供应商甲", isEnabled: true),
        ]
        service.aliasesResponse = ["p1": "我的椅子"]
        let aliasStore = ProductAliasStore(service: service, canManageAlias: true, onUnauthorized: {})
        let model = ProductLibraryModel(service: service, aliasStore: aliasStore, onUnauthorized: {})

        await model.loadInitialIfNeeded()

        #expect(model.hasLoaded)
        #expect(model.products.map(\.id) == ["p1", "p2"])
        #expect(model.total == 3)
        #expect(model.hasMore)
        #expect(model.filters == .defaults)
        let firstQuery = service.listCalls.first
        #expect(firstQuery?.status == .active)
        #expect(firstQuery?.page == 1)
        #expect(firstQuery?.pageSize == 24)
        #expect(firstQuery?.keyword == nil)
        #expect(model.supplierOptions.map(\.filterTitle) == ["供应商甲"])
        #expect(model.categoryOptions(for: nil).map(\.title) == ["供应商甲 · 沙发"])
        #expect(model.productHeadOptions(for: "CAT_1").map(\.title) == ["L 型"])
        #expect(aliasStore.alias(for: "p1") == "我的椅子")
        #expect(service.aliasListCalls.last == ["p1", "p2"])
    }

    /// 应用筛选回到第 1 页并替换列表；重置恢复默认条件并清空关键字。
    @Test
    func applyFiltersReloadsFirstPageAndResetRestoresDefaults() async {
        let service = FakeProductCatalogService()
        service.listHandler = { query in
            ProductPage(items: [makeProduct(id: "p-\(query.page)")], page: query.page, pageSize: query.pageSize, total: 1)
        }
        let aliasStore = ProductAliasStore(service: service, canManageAlias: false, onUnauthorized: {})
        let model = ProductLibraryModel(service: service, aliasStore: aliasStore, onUnauthorized: {})
        await model.loadInitialIfNeeded()

        await model.applyFilters(ProductFilters(
            keyword: "沙发",
            status: .all,
            supplierValue: "SUP_A",
            categoryID: "CAT_1",
            productHeadID: "HEAD_1"
        ))

        let applied = service.listCalls.last
        #expect(applied?.keyword == "沙发")
        #expect(applied?.status == nil)
        #expect(applied?.supplierValue == "SUP_A")
        #expect(applied?.categoryID == "CAT_1")
        #expect(applied?.productHeadID == "HEAD_1")
        #expect(applied?.page == 1)
        #expect(model.draftKeyword == "沙发")

        await model.resetAllFilters()
        let reset = service.listCalls.last
        #expect(reset?.keyword == nil)
        #expect(reset?.status == .active)
        #expect(reset?.supplierValue == nil)
        #expect(model.filters == .defaults)
        #expect(model.draftKeyword == "")
    }

    /// 关键字提交立即按 trim 后关键字重新查询。
    @Test
    func submitKeywordReloadsWithTrimmedKeyword() async {
        let service = FakeProductCatalogService()
        service.listHandler = { query in
            ProductPage(items: [], page: query.page, pageSize: query.pageSize, total: 0)
        }
        let aliasStore = ProductAliasStore(service: service, canManageAlias: false, onUnauthorized: {})
        let model = ProductLibraryModel(service: service, aliasStore: aliasStore, onUnauthorized: {})
        await model.loadInitialIfNeeded()

        model.updateKeyword("  电竞椅 ")
        await model.submitKeyword()

        #expect(service.listCalls.last?.keyword == "电竞椅")
        #expect(service.listCalls.last?.page == 1)
    }

    /// 触底分页追加数据；全部加载完成后不再请求。
    @Test
    func paginationAppendsUntilTotalReached() async {
        let service = FakeProductCatalogService()
        service.listHandler = { query in
            if query.page == 1 {
                return ProductPage(items: [makeProduct(id: "p1"), makeProduct(id: "p2")], page: 1, pageSize: 24, total: 3)
            }
            return ProductPage(items: [makeProduct(id: "p3")], page: 2, pageSize: 24, total: 3)
        }
        let aliasStore = ProductAliasStore(service: service, canManageAlias: false, onUnauthorized: {})
        let model = ProductLibraryModel(service: service, aliasStore: aliasStore, onUnauthorized: {})
        await model.loadInitialIfNeeded()

        await model.loadMoreIfNeeded(currentProduct: model.products[0])
        #expect(service.listCalls.count == 1)

        await model.loadMoreIfNeeded(currentProduct: model.products[1])
        #expect(service.listCalls.count == 2)
        #expect(service.listCalls.last?.page == 2)
        #expect(model.products.map(\.id) == ["p1", "p2", "p3"])
        #expect(model.hasMore == false)

        await model.loadMoreIfNeeded(currentProduct: model.products[2])
        #expect(service.listCalls.count == 2)
    }

    /// 401 交给 onUnauthorized；其他错误展示服务端文案并在重试后恢复。
    @Test
    func errorsAndUnauthorizedAreHandled() async {
        let service = FakeProductCatalogService()
        var unauthorizedCount = 0
        let aliasStore = ProductAliasStore(service: service, canManageAlias: false, onUnauthorized: {})
        service.listHandler = { _ in
            throw ProductCatalogError.network(.api(APIErrorResponse(
                statusCode: 401,
                code: "UNAUTHORIZED",
                message: "会话失效",
                fieldErrors: [:],
                requestId: nil
            )))
        }
        let model = ProductLibraryModel(service: service, aliasStore: aliasStore) {
            unauthorizedCount += 1
        }
        await model.loadInitialIfNeeded()
        #expect(unauthorizedCount == 1)
        #expect(model.products.isEmpty)

        service.listHandler = { _ in
            throw ProductCatalogError.network(.api(APIErrorResponse(
                statusCode: 403,
                code: "FORBIDDEN",
                message: "无权查看产品",
                fieldErrors: [:],
                requestId: nil
            )))
        }
        await model.retryInitial()
        #expect(unauthorizedCount == 1)
        #expect(model.errorMessage == "无权查看产品")

        service.listHandler = { query in
            ProductPage(items: [makeProduct(id: "p1")], page: query.page, pageSize: query.pageSize, total: 1)
        }
        await model.retryInitial()
        #expect(model.errorMessage == nil)
        #expect(model.products.map(\.id) == ["p1"])
    }

    /// 详情加载成功触发别名读取；404 标记不存在。
    @Test
    func detailModelLoadsProductAndHandlesNotFound() async {
        let service = FakeProductCatalogService()
        service.productResponse = makeProduct(id: "p1", name: "电竞椅")
        service.aliasesResponse = ["p1": "我的椅子"]
        let aliasStore = ProductAliasStore(service: service, canManageAlias: true, onUnauthorized: {})
        let model = ProductDetailModel(productID: "p1", service: service, aliasStore: aliasStore, onUnauthorized: {})

        await model.loadInitialIfNeeded()
        #expect(model.product?.name == "电竞椅")
        #expect(model.errorMessage == nil)
        #expect(aliasStore.alias(for: "p1") == "我的椅子")

        service.productError = ProductCatalogError.network(.api(APIErrorResponse(
            statusCode: 404,
            code: "PRODUCT_NOT_FOUND",
            message: "产品不存在",
            fieldErrors: [:],
            requestId: nil
        )))
        let missing = ProductDetailModel(productID: "p2", service: service, aliasStore: aliasStore, onUnauthorized: {})
        await missing.loadInitialIfNeeded()
        #expect(missing.isNotFound)
        #expect(missing.errorMessage == "产品不存在或已删除")
    }

    /// 草稿筛选计数：以 pageSize=1 查询 total，不改变已应用条件与列表；401 交给回调。
    @Test
    func previewCountQueriesTotalWithoutMutatingList() async {
        let service = FakeProductCatalogService()
        service.listHandler = { query in
            ProductPage(items: [], page: query.page, pageSize: query.pageSize, total: 17)
        }
        var unauthorizedCount = 0
        let aliasStore = ProductAliasStore(service: service, canManageAlias: false, onUnauthorized: {})
        let model = ProductLibraryModel(service: service, aliasStore: aliasStore) {
            unauthorizedCount += 1
        }

        let draft = ProductFilters(status: .all, supplierValue: "SUP_A")
        let count = await model.previewCount(for: draft)
        #expect(count == 17)
        #expect(service.listCalls.last?.pageSize == 1)
        #expect(service.listCalls.last?.status == nil)
        #expect(service.listCalls.last?.supplierValue == "SUP_A")
        #expect(model.filters == .defaults)
        #expect(model.products.isEmpty)

        service.listHandler = { _ in
            throw ProductCatalogError.network(.api(APIErrorResponse(
                statusCode: 401,
                code: "UNAUTHORIZED",
                message: "会话失效",
                fieldErrors: [:],
                requestId: nil
            )))
        }
        let unauthorizedCountResult = await model.previewCount(for: draft)
        #expect(unauthorizedCountResult == nil)
        #expect(unauthorizedCount == 1)
    }

    /// 别名 Store：无权限不请求；保存/清除更新缓存；401 通知会话失效。
    @Test
    func aliasStoreRespectsPermissionAndUpdatesCache() async throws {
        let service = FakeProductCatalogService()
        service.aliasesResponse = ["p1": "旧别名"]
        service.saveAliasResponse = "新别名"
        var unauthorizedCount = 0
        let disabled = ProductAliasStore(service: service, canManageAlias: false, onUnauthorized: {})
        await disabled.loadAliases(for: ["p1"])
        #expect(service.aliasListCalls.isEmpty)
        #expect(disabled.alias(for: "p1") == nil)

        let store = ProductAliasStore(service: service, canManageAlias: true) {
            unauthorizedCount += 1
        }
        await store.loadAliases(for: ["p1"])
        #expect(store.alias(for: "p1") == "旧别名")

        try await store.saveAlias(productID: "p1", alias: "新别名")
        #expect(store.alias(for: "p1") == "新别名")
        #expect(service.saveAliasInput?.alias == "新别名")

        try await store.clearAlias(productID: "p1")
        #expect(store.alias(for: "p1") == nil)
        #expect(service.clearedAliasID == "p1")

        service.aliasListError = ProductCatalogError.network(.api(APIErrorResponse(
            statusCode: 401,
            code: "UNAUTHORIZED",
            message: "会话失效",
            fieldErrors: [:],
            requestId: nil
        )))
        await store.loadAliases(for: ["p2"], force: true)
        #expect(unauthorizedCount == 1)
    }
}

@MainActor
private final class FakeProductCatalogService: ProductCatalogServing, @unchecked Sendable {
    var listHandler: ((ProductListQuery) async throws -> ProductPage)?
    var listCalls: [ProductListQuery] = []
    var productResponse: Product?
    var productError: ProductCatalogError?
    var taxonomyResponse = ProductTaxonomyTree(suppliers: [], totalProducts: 0, unclassifiedCount: 0)
    var supplierOptionsResponse: [ProductSupplierOption] = []
    var aliasesResponse: [String: String] = [:]
    var aliasListCalls: [[String]] = []
    var aliasListError: ProductCatalogError?
    var saveAliasResponse = "新别名"
    var saveAliasInput: (productID: String, alias: String)?
    var clearedAliasID: String?

    func listProducts(query: ProductListQuery) async throws -> ProductPage {
        listCalls.append(query)
        if let listHandler {
            return try await listHandler(query)
        }
        return ProductPage(items: [], page: query.page, pageSize: query.pageSize, total: 0)
    }

    func product(id: String) async throws -> Product {
        if let productError {
            throw productError
        }
        if let productResponse {
            return productResponse
        }
        throw ProductCatalogError.network(.transport)
    }

    func taxonomyTree() async throws -> ProductTaxonomyTree {
        taxonomyResponse
    }

    func supplierOptions() async throws -> [ProductSupplierOption] {
        supplierOptionsResponse
    }

    func aliases(productIDs: [String]) async throws -> [String: String] {
        aliasListCalls.append(productIDs)
        if let aliasListError {
            throw aliasListError
        }
        return aliasesResponse
    }

    func saveAlias(productID: String, alias: String) async throws -> String {
        saveAliasInput = (productID, alias)
        return saveAliasResponse
    }

    func clearAlias(productID: String) async throws {
        clearedAliasID = productID
    }

    func mediaData(productID: String, mediaID: String, variant: ProductImageVariant?) async throws -> Data {
        Data()
    }
}

private func makeProduct(id: String, name: String = "产品") -> Product {
    let date = Date(timeIntervalSince1970: 1_800_000_000)
    return Product(
        id: id,
        name: name,
        productNo: "P-\(id)",
        defaultAlias: nil,
        status: .active,
        supplier: nil,
        categoryId: nil,
        categoryName: nil,
        productHeadId: nil,
        productHeadName: nil,
        media: ProductMedia(mainImage: nil, images: [], videos: []),
        twdSalePrice: ProductMoney(amount: Decimal(string: "100"), currency: "TWD"),
        myrSalePrice: ProductMoney(amount: nil, currency: "MYR"),
        purchaseCost: ProductMoney(amount: Decimal(string: "20"), currency: "CNY"),
        attributes: [],
        remark: nil,
        excludeFromShippingMark: false,
        excludeFromSalesReport: false,
        createdBy: nil,
        updatedBy: nil,
        version: 1,
        createdAt: date,
        updatedAt: date
    )
}

private func makeTaxonomyTree() -> ProductTaxonomyTree {
    ProductTaxonomyTree(
        suppliers: [
            ProductTaxonomySupplier(
                supplierValue: "SUP_A",
                productCount: 1,
                unclassifiedCount: 0,
                categories: [
                    ProductTaxonomyCategory(
                        id: "CAT_1",
                        name: "沙发",
                        productCount: 1,
                        productHeads: [
                            ProductTaxonomyHead(id: "HEAD_1", name: "L 型", productCount: 1),
                        ]
                    ),
                ]
            ),
        ],
        totalProducts: 1,
        unclassifiedCount: 0
    )
}
