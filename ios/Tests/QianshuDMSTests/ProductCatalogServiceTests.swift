import Auth
import Foundation
import Networking
import ProductCatalog
import Testing

@Suite("ProductCatalogService")
struct ProductCatalogServiceTests {
    /// 列表查询参数映射与 DTO 字段适配（金额 Decimal、供应商、媒体、别名默认值）。
    @Test
    func listProductsMapsQueryAndDTO() async throws {
        let api = FakeProductCatalogAPI()
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let dto = makeProductDTO(id: "p-1", name: "电竞椅", date: date)
        api.listResponse = ProductPageResponse(items: [dto], page: 2, pageSize: 24, total: 41)
        let service = ProductCatalogService(api: api, tokenStore: ProductTestTokenStore(token: "mobile-token"))

        let page = try await service.listProducts(query: ProductListQuery(
            filters: ProductFilters(
                keyword: "  电竞椅 ",
                status: .inactive,
                supplierValue: "SUP",
                categoryID: "CAT",
                productHeadID: "HEAD"
            ),
            page: 2,
            pageSize: 24
        ))

        #expect(api.listInput?.token == "mobile-token")
        #expect(api.listInput?.keyword == "电竞椅")
        #expect(api.listInput?.supplierValue == "SUP")
        #expect(api.listInput?.categoryID == "CAT")
        #expect(api.listInput?.productHeadID == "HEAD")
        #expect(api.listInput?.status == .inactive)
        #expect(api.listInput?.page == 2)
        #expect(api.listInput?.pageSize == 24)

        #expect(page.total == 41)
        let product = try #require(page.items.first)
        #expect(product.id == "p-1")
        #expect(product.name == "电竞椅")
        #expect(product.productNo == "P0001")
        #expect(product.defaultAlias == "默认别名")
        #expect(product.status == .active)
        #expect(product.supplier?.displayName == "供应商A")
        #expect(product.supplier?.state == .effective)
        #expect(product.twdSalePrice.amount == Decimal(string: "3680.00"))
        #expect(product.twdSalePrice.currency == "TWD")
        #expect(product.myrSalePrice.amount == nil)
        #expect(product.purchaseCost.amount == Decimal(string: "650.50"))
        #expect(product.media.mainImage?.id == "m1")
        #expect(product.media.images.map(\.id) == ["m1", "m2"])
        #expect(product.attributes.first?.title == "尺寸")
        #expect(product.remark == "备注")
        #expect(product.createdBy?.displayName == "张三")
        #expect(product.twdSalePrice.amount.map { NSDecimalNumber(decimal: $0).stringValue } == "3680")
    }

    /// 详情、分类树、供应商字典与个人别名读写映射。
    @Test
    func detailTaxonomyDictionaryAndAliases() async throws {
        let api = FakeProductCatalogAPI()
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        api.productResponse = makeProductDTO(id: "p-1", name: "电竞椅", date: date)
        api.taxonomyResponse = ProductTaxonomyTreeResponse(
            suppliers: [
                .init(
                    supplierValue: "SUP_A",
                    productCount: 2,
                    unclassifiedCount: 1,
                    categories: [
                        .init(
                            id: "CAT_1",
                            name: "沙发",
                            sortOrder: 1,
                            productCount: 1,
                            productHeads: [
                                .init(id: "HEAD_1", name: "L 型", sortOrder: 1, productCount: 1),
                            ]
                        ),
                    ]
                ),
            ],
            totalProducts: 2,
            unclassifiedCount: 1
        )
        api.dictionaryResponse = DictionaryCatalogResponse(
            code: "service_provider.supplier",
            name: "供应商",
            enabled: true,
            items: [
                .init(
                    value: "SUP_A",
                    label: "供应商甲",
                    tone: ._default,
                    enabled: true,
                    effectiveEnabled: true,
                    sortOrder: 1
                ),
                .init(
                    value: "SUP_B",
                    label: "供应商乙",
                    tone: ._default,
                    enabled: false,
                    effectiveEnabled: false,
                    sortOrder: 2
                ),
            ]
        )
        api.aliasesResponse = ProductAliasListResponse(items: [
            .init(productId: "p-1", alias: " 我的椅子 ", updatedAt: date),
        ])
        api.upsertAliasResponse = ProductAliasResponse(productId: "p-1", alias: "新别名", updatedAt: date)
        let service = ProductCatalogService(api: api, tokenStore: ProductTestTokenStore(token: "token"))

        let product = try await service.product(id: "p-1")
        #expect(product.name == "电竞椅")
        #expect(api.getProductID == "p-1")

        let tree = try await service.taxonomyTree()
        #expect(tree.totalProducts == 2)
        #expect(tree.suppliers.first?.categories.first?.productHeads.first?.name == "L 型")

        let suppliers = try await service.supplierOptions()
        #expect(suppliers.map(\.filterTitle) == ["供应商甲", "供应商乙（已停用）"])
        #expect(api.dictionaryCode == "service_provider.supplier")

        let aliases = try await service.aliases(productIDs: ["p-1", "p-2"])
        #expect(aliases == ["p-1": "我的椅子"])
        #expect(api.aliasListIDs == ["p-1", "p-2"])

        let saved = try await service.saveAlias(productID: "p-1", alias: "新别名")
        #expect(saved == "新别名")
        #expect(api.upsertInput?.productID == "p-1")
        #expect(api.upsertInput?.alias == "新别名")

        try await service.clearAlias(productID: "p-1")
        #expect(api.clearedProductID == "p-1")
    }

    /// 缺少 token 时不发请求，错误映射为 missingToken 且标记未授权。
    @Test
    func missingTokenFailsWithoutCallingAPI() async {
        let api = FakeProductCatalogAPI()
        let service = ProductCatalogService(api: api, tokenStore: ProductTestTokenStore())
        do {
            _ = try await service.listProducts(query: ProductListQuery(filters: .defaults, page: 1))
            Issue.record("Expected missing token")
        }
        catch let error as ProductCatalogError {
            #expect(error == .missingToken)
            #expect(error.isUnauthorized)
            #expect(error.userMessage == "登录已失效，请重新登录")
        }
        catch {
            Issue.record("Unexpected error: \(error)")
        }
        #expect(api.listCallCount == 0)
    }

    /// 网络错误原样归一化为 ProductCatalogError.network。
    @Test
    func networkErrorIsWrapped() async {
        let api = FakeProductCatalogAPI()
        api.listError = NetworkError.api(APIErrorResponse(
            statusCode: 403,
            code: "FORBIDDEN",
            message: "无权查看产品",
            fieldErrors: [:],
            requestId: "req_1"
        ))
        let service = ProductCatalogService(api: api, tokenStore: ProductTestTokenStore(token: "token"))
        do {
            _ = try await service.listProducts(query: ProductListQuery(filters: .defaults, page: 1))
            Issue.record("Expected error")
        }
        catch let error as ProductCatalogError {
            #expect(error.userMessage == "无权查看产品")
            #expect(error.isUnauthorized == false)
            #expect(error.isNotFound == false)
        }
        catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    private func makeProductDTO(
        id: String,
        name: String,
        date: Date
    ) -> ProductListItemResponse {
        ProductListItemResponse(
            id: id,
            name: name,
            categoryId: "CAT_1",
            categoryName: "沙发",
            productHeadId: "HEAD_1",
            productHeadName: "L 型",
            productNo: "P0001",
            defaultAlias: " 默认别名 ",
            excludeFromShippingMark: false,
            excludeFromSalesReport: true,
            status: .active,
            sortOrder: 1,
            supplier: .init(value1: .init(
                value: "SUP_A",
                label: "供应商A",
                tone: nil,
                state: .effective
            )),
            media: .init(
                mainImage: .init(value1: .init(
                    id: "m1",
                    kind: .image,
                    originalFilename: "m1.png",
                    mimeType: "image/png",
                    sizeBytes: "100",
                    width: 800,
                    height: 600,
                    durationMs: nil,
                    sortOrder: 0,
                    isPrimary: true,
                    contentUrl: "/api/products/\(id)/media/m1/content",
                    createdAt: date
                )),
                images: [
                    .init(
                        id: "m1",
                        kind: .image,
                        originalFilename: "m1.png",
                        mimeType: "image/png",
                        sizeBytes: "100",
                        width: 800,
                        height: 600,
                        durationMs: nil,
                        sortOrder: 0,
                        isPrimary: true,
                        contentUrl: "/api/products/\(id)/media/m1/content",
                        createdAt: date
                    ),
                    .init(
                        id: "m2",
                        kind: .image,
                        originalFilename: "m2.png",
                        mimeType: "image/png",
                        sizeBytes: "100",
                        width: 800,
                        height: 600,
                        durationMs: nil,
                        sortOrder: 1,
                        isPrimary: false,
                        contentUrl: "/api/products/\(id)/media/m2/content",
                        createdAt: date
                    ),
                ],
                videos: []
            ),
            twdSalePrice: .init(amount: "3680.00", currency: "TWD"),
            myrSalePrice: .init(amount: nil, currency: "MYR"),
            purchaseCost: .init(amount: "650.50", currency: "CNY"),
            attributes: [.init(title: "尺寸", value: "大")],
            remark: " 备注 ",
            createdBy: .init(value1: .init(id: "u1", displayName: "张三", avatarUrl: nil)),
            updatedBy: nil,
            version: 3,
            createdAt: date,
            updatedAt: date
        )
    }
}

/// 测试用 token 存储。
private final class ProductTestTokenStore: TokenStoring, @unchecked Sendable {
    private let token: String?

    init(token: String? = nil) {
        self.token = token
    }

    func read() throws -> String? {
        token
    }

    func save(_ token: String) throws {}

    func delete() throws {}
}

/// 产品库 API 测试替身。
private final class FakeProductCatalogAPI: ProductCatalogAPI, @unchecked Sendable {
    struct ListInput: Equatable {
        let token: String
        let keyword: String?
        let supplierValue: String?
        let categoryID: String?
        let productHeadID: String?
        let status: ProductStatusValue?
        let page: Int
        let pageSize: Int
    }

    var listResponse = ProductPageResponse(items: [], page: 1, pageSize: 24, total: 0)
    var listError: NetworkError?
    private(set) var listInput: ListInput?
    private(set) var listCallCount = 0

    var productResponse: ProductListItemResponse?
    private(set) var getProductID: String?

    var taxonomyResponse = ProductTaxonomyTreeResponse(suppliers: [], totalProducts: 0, unclassifiedCount: 0)
    var dictionaryResponse = DictionaryCatalogResponse(code: "", name: "", enabled: true, items: [])
    private(set) var dictionaryCode: String?

    var aliasesResponse = ProductAliasListResponse(items: [])
    private(set) var aliasListIDs: [String]?
    var upsertAliasResponse: ProductAliasResponse?
    private(set) var upsertInput: (productID: String, alias: String)?
    private(set) var clearedProductID: String?

    func listProducts(
        token: String,
        keyword: String?,
        supplierValue: String?,
        categoryID: String?,
        productHeadID: String?,
        status: ProductStatusValue?,
        page: Int,
        pageSize: Int
    ) async throws -> ProductPageResponse {
        listCallCount += 1
        listInput = ListInput(
            token: token,
            keyword: keyword,
            supplierValue: supplierValue,
            categoryID: categoryID,
            productHeadID: productHeadID,
            status: status,
            page: page,
            pageSize: pageSize
        )
        if let listError {
            throw listError
        }
        return listResponse
    }

    func getProduct(token: String, id: String) async throws -> ProductListItemResponse {
        getProductID = id
        guard let productResponse else {
            throw NetworkError.transport
        }
        return productResponse
    }

    func productTaxonomyTree(token: String) async throws -> ProductTaxonomyTreeResponse {
        taxonomyResponse
    }

    func productMediaData(
        token: String,
        productID: String,
        mediaID: String,
        variant: ProductImageVariant?
    ) async throws -> Data {
        Data([0x89, 0x50, 0x4E, 0x47])
    }

    func listMyProductAliases(
        token: String,
        productIDs: [String]?
    ) async throws -> ProductAliasListResponse {
        aliasListIDs = productIDs
        return aliasesResponse
    }

    func upsertMyProductAlias(
        token: String,
        productID: String,
        alias: String
    ) async throws -> ProductAliasResponse {
        upsertInput = (productID, alias)
        guard let upsertAliasResponse else {
            throw NetworkError.transport
        }
        return upsertAliasResponse
    }

    func clearMyProductAlias(token: String, productID: String) async throws {
        clearedProductID = productID
    }

    func dictionaryCatalog(token: String, code: String) async throws -> DictionaryCatalogResponse {
        dictionaryCode = code
        return dictionaryResponse
    }
}
