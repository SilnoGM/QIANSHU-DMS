import Foundation
import ProductCatalog
import Testing

@Suite("产品库领域逻辑")
struct ProductCatalogLogicTests {
    /// 别名展示优先级：个人别名 > 默认别名 > 产品名。
    @Test
    func aliasDisplayPriorityMatchesWeb() {
        let personal = ProductAliasLogic.display(personalAlias: " 我的别名 ", defaultAlias: "默认")
        #expect(personal.label == "自定义别名：我的别名")
        #expect(personal.name == "我的别名")
        #expect(personal.source == .personal)
        #expect(personal.sourceLabel == "个人别名")
        #expect(personal.badgeLabel == "自定义别名")

        let fallback = ProductAliasLogic.display(personalAlias: "   ", defaultAlias: " 默认别名 ")
        #expect(fallback.label == "默认别名：默认别名")
        #expect(fallback.name == "默认别名")
        #expect(fallback.source == .defaultValue)
        #expect(fallback.sourceLabel == "默认别名（管理员维护）")
        #expect(fallback.badgeLabel == "默认别名")

        let product = ProductAliasLogic.display(personalAlias: nil, defaultAlias: nil)
        #expect(product.label == "自定义别名：使用产品名")
        #expect(product.name == "使用产品名")
        #expect(product.source == .product)
        #expect(product.sourceLabel == "产品名")
        #expect(product.badgeLabel == "未设置")
    }

    /// 编辑草稿实时预览：非空为自定义，空草稿回退默认别名，无默认时回退产品名。
    @Test
    func aliasDraftPreviewFollowsPriority() {
        let custom = ProductAliasLogic.draftPreview(
            draft: "  啊  啊 ",
            defaultAlias: "补差价",
            productName: "0号炉"
        )
        #expect(custom.badgeLabel == "自定义")
        #expect(custom.name == "啊 啊")
        #expect(custom.source == .personal)

        let fallback = ProductAliasLogic.draftPreview(
            draft: "   ",
            defaultAlias: " 补差价 ",
            productName: "0号炉"
        )
        #expect(fallback.badgeLabel == "默认")
        #expect(fallback.name == "补差价")
        #expect(fallback.source == .defaultValue)

        let product = ProductAliasLogic.draftPreview(
            draft: "",
            defaultAlias: nil,
            productName: "0号炉"
        )
        #expect(product.badgeLabel == "产品名")
        #expect(product.name == "0号炉")
        #expect(product.source == .product)
    }

    /// 别名归一化与校验：折叠空白、拒绝控制字符/×、≤36 码点、保存守卫。
    @Test
    func aliasValidationMatchesWeb() {
        #expect(ProductAliasLogic.normalize("  甲   乙\t丙  ") == "甲 乙 丙")
        #expect(ProductAliasLogic.validationMessage(for: "甲 乙") == nil)
        #expect(ProductAliasLogic.validationMessage(for: "") == "请输入别名，或使用“清除个人别名”回退产品名")
        #expect(ProductAliasLogic.validationMessage(for: "甲\n乙") == "别名不能包含换行、控制字符或 ×")
        #expect(ProductAliasLogic.validationMessage(for: "甲×乙") == "别名不能包含换行、控制字符或 ×")
        let tooLong = String(repeating: "字", count: 37)
        #expect(ProductAliasLogic.validationMessage(for: tooLong) == "别名最多 36 个字符")
        let exact = String(repeating: "字", count: 36)
        #expect(ProductAliasLogic.validationMessage(for: exact) == nil)

        #expect(ProductAliasLogic.canSave(draft: " 甲 乙 ", currentAlias: "甲 乙") == false)
        #expect(ProductAliasLogic.canSave(draft: " ", currentAlias: nil) == false)
        #expect(ProductAliasLogic.canSave(draft: " 新别名 ", currentAlias: "旧别名") == true)
        #expect(ProductAliasLogic.canSave(draft: "新×别名", currentAlias: nil) == false)
    }

    /// 筛选查询映射：默认状态启用；全部状态不传 status；关键字 trim 后为空不传。
    @Test
    func listQueryMappingFollowsFilters() {
        let defaults = ProductListQuery(filters: .defaults, page: 1)
        #expect(defaults.keyword == nil)
        #expect(defaults.status == .active)
        #expect(defaults.supplierValue == nil)
        #expect(defaults.page == 1)
        #expect(defaults.pageSize == 24)

        let all = ProductListQuery(
            filters: ProductFilters(
                keyword: "  沙发  ",
                status: .all,
                supplierValue: "SUP",
                categoryID: "CAT",
                productHeadID: "HEAD"
            ),
            page: 3,
            pageSize: 48
        )
        #expect(all.keyword == "沙发")
        #expect(all.status == nil)
        #expect(all.supplierValue == "SUP")
        #expect(all.categoryID == "CAT")
        #expect(all.productHeadID == "HEAD")
        #expect(all.page == 3)
        #expect(all.pageSize == 48)

        let inactive = ProductListQuery(filters: ProductFilters(status: .inactive), page: 0)
        #expect(inactive.status == .inactive)
        #expect(inactive.page == 1)
    }

    /// 筛选选项级联：供应商/分类/产品头联动与字典/树回退。
    @Test
    func filterOptionsCascade() {
        let tree = ProductTaxonomyTree(
            suppliers: [
                ProductTaxonomySupplier(
                    supplierValue: "SUP_A",
                    productCount: 3,
                    unclassifiedCount: 0,
                    categories: [
                        ProductTaxonomyCategory(
                            id: "CAT_A1",
                            name: "沙发",
                            productCount: 2,
                            productHeads: [
                                ProductTaxonomyHead(id: "HEAD_A1", name: "L 型", productCount: 1),
                                ProductTaxonomyHead(id: "HEAD_A2", name: "直排", productCount: 1),
                            ]
                        ),
                    ]
                ),
                ProductTaxonomySupplier(
                    supplierValue: "SUP_B",
                    productCount: 1,
                    unclassifiedCount: 0,
                    categories: [
                        ProductTaxonomyCategory(
                            id: "CAT_B1",
                            name: "餐桌",
                            productCount: 1,
                            productHeads: []
                        ),
                    ]
                ),
            ],
            totalProducts: 4,
            unclassifiedCount: 0
        )
        let dictionary = [
            ProductSupplierOption(value: "SUP_A", label: "供应商甲", isEnabled: true),
            ProductSupplierOption(value: "SUP_B", label: "供应商乙", isEnabled: false),
        ]
        let suppliers = ProductFilterOptions.suppliers(tree: tree, dictionary: dictionary)
        #expect(suppliers.map(\.filterTitle) == ["供应商甲", "供应商乙（已停用）"])

        let fallbackSuppliers = ProductFilterOptions.suppliers(tree: tree, dictionary: [])
        #expect(fallbackSuppliers.map(\.value) == ["SUP_A", "SUP_B"])

        let labels = ProductFilterOptions.supplierLabels(tree: tree, dictionary: dictionary)
        let allCategories = ProductFilterOptions.categories(
            tree: tree,
            supplierValue: nil,
            supplierLabels: labels
        )
        #expect(allCategories.map(\.title) == ["供应商甲 · 沙发", "供应商乙 · 餐桌"])

        let filteredCategories = ProductFilterOptions.categories(
            tree: tree,
            supplierValue: "SUP_B",
            supplierLabels: labels
        )
        #expect(filteredCategories.map(\.id) == ["CAT_B1"])
        // 已选供应商时分类标题省略重复的供应商前缀。
        #expect(filteredCategories.map(\.title) == ["餐桌"])
        #expect(ProductStatusFilter.allCases == [.all, .active, .inactive])
        #expect(ProductFilters.defaults.status == .active)

        let heads = ProductFilterOptions.productHeads(tree: tree, categoryID: "CAT_A1")
        #expect(heads.map(\.title) == ["L 型", "直排"])
        #expect(ProductFilterOptions.productHeads(tree: tree, categoryID: nil).isEmpty)
        #expect(ProductFilterOptions.productHeads(tree: tree, categoryID: "CAT_B1").isEmpty)
    }

    /// 画廊图片：主图已存在于图片列表时不重复追加，仅在缺失时追加到末尾。
    @Test
    func galleryImagesDeduplicatesMainImage() {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let main = ProductMediaItem(
            id: "m1",
            kind: .image,
            originalFilename: "main.png",
            width: 800,
            height: 800,
            isPrimary: true,
            sortOrder: 0,
            contentUrl: "/api/products/p1/media/m1/content"
        )
        let second = ProductMediaItem(
            id: "m2",
            kind: .image,
            originalFilename: "second.png",
            width: 800,
            height: 800,
            isPrimary: false,
            sortOrder: 1,
            contentUrl: "/api/products/p1/media/m2/content"
        )
        func makeProduct(mainImage: ProductMediaItem?, images: [ProductMediaItem]) -> Product {
            Product(
                id: "p1",
                name: "产品",
                productNo: "P1",
                defaultAlias: nil,
                status: .active,
                supplier: nil,
                categoryId: nil,
                categoryName: nil,
                productHeadId: nil,
                productHeadName: nil,
                media: ProductMedia(mainImage: mainImage, images: images, videos: []),
                twdSalePrice: ProductMoney(amount: nil, currency: "TWD"),
                myrSalePrice: ProductMoney(amount: nil, currency: "MYR"),
                purchaseCost: ProductMoney(amount: nil, currency: "CNY"),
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

        let overlapping = makeProduct(mainImage: main, images: [main, second])
        #expect(ProductMediaLogic.galleryImages(for: overlapping).map(\.id) == ["m1", "m2"])

        let mainOnly = makeProduct(mainImage: main, images: [second])
        #expect(ProductMediaLogic.galleryImages(for: mainOnly).map(\.id) == ["m2", "m1"])

        let empty = makeProduct(mainImage: nil, images: [])
        #expect(ProductMediaLogic.galleryImages(for: empty).isEmpty)
    }

    /// 金额格式化：字符串转 Decimal，不换算币种，空金额显示「—」。
    @Test
    func moneyFormatting() {
        #expect(ProductFormatting.parseDecimal("3680.50") == Decimal(string: "3680.50"))
        #expect(ProductFormatting.parseDecimal("  ") == nil)
        #expect(ProductFormatting.formatMoney(ProductMoney(amount: Decimal(string: "3680"), currency: "TWD")) == "TWD 3,680.00")
        #expect(ProductFormatting.formatMoney(ProductMoney(amount: nil, currency: "MYR")) == "—")
        #expect(ProductFormatting.formatMoney(ProductMoney(amount: Decimal(string: "-12.5"), currency: "CNY")) == "CNY -12.50")

        // 卡片紧凑金额：整数省略 .00，非零小数保底保留两位，空值显示破折号。
        #expect(ProductFormatting.formatCompactAmount(Decimal(string: "35000.00")) == "35,000")
        #expect(ProductFormatting.formatCompactAmount(Decimal(string: "-12.50")) == "-12.50")
        #expect(ProductFormatting.formatCompactAmount(Decimal(string: "650.5")) == "650.50")
        #expect(ProductFormatting.formatCompactAmount(nil) == "—")
    }
}
