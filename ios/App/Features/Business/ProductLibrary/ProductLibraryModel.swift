import Foundation
import Observation
import ProductCatalog

/// 产品库列表页模型：筛选条件、分页加载、分类树选项与个人别名加载。
///
/// 列表查询使用 `ProductListQuery`（默认状态启用、每页 24 条）；任何筛选或关键字变化
/// 回到第 1 页并取消旧结果覆盖；加载更多按页追加；401 统一交给 `onUnauthorized`。
/// 分类树/供应商字典加载失败只降级筛选项，不阻塞产品列表。
@MainActor
@Observable
final class ProductLibraryModel {
    let service: (any ProductCatalogServing)?
    let aliasStore: ProductAliasStore
    private let onUnauthorized: @MainActor () -> Void

    private(set) var filters: ProductFilters = .defaults
    var draftKeyword: String = ""
    private(set) var products: [Product] = []
    private(set) var total = 0
    private(set) var page = 1
    private(set) var isInitialLoading = false
    private(set) var isRefreshing = false
    private(set) var isLoadingMore = false
    private(set) var hasLoaded = false
    private(set) var errorMessage: String?
    private(set) var loadMoreErrorMessage: String?
    private(set) var taxonomy: ProductTaxonomyTree?
    private(set) var supplierDictionary: [ProductSupplierOption] = []

    private let pageSize = ProductListQuery.defaultPageSize
    private var loadGeneration = 0
    @ObservationIgnored private var searchTask: Task<Void, Never>?

    init(
        service: (any ProductCatalogServing)?,
        aliasStore: ProductAliasStore,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.service = service
        self.aliasStore = aliasStore
        self.onUnauthorized = onUnauthorized
    }

    /// 是否还有下一页。
    var hasMore: Bool {
        products.count < total
    }

    /// 供应商筛选项（字典目录优先，缺失时回退分类树）。
    var supplierOptions: [ProductSupplierOption] {
        ProductFilterOptions.suppliers(tree: taxonomy, dictionary: supplierDictionary)
    }

    /// 分类筛选项（随草稿供应商联动）。
    func categoryOptions(for supplierValue: String?) -> [ProductFilterOption] {
        ProductFilterOptions.categories(
            tree: taxonomy,
            supplierValue: supplierValue,
            supplierLabels: ProductFilterOptions.supplierLabels(tree: taxonomy, dictionary: supplierDictionary)
        )
    }

    /// 产品头筛选项（随草稿分类联动）。
    func productHeadOptions(for categoryID: String?) -> [ProductFilterOption] {
        ProductFilterOptions.productHeads(tree: taxonomy, categoryID: categoryID)
    }

    /// 筛选 Sheet 打开时确保分类树/供应商字典已加载（失败静默降级）。
    func loadFilterOptionsIfNeeded() async {
        await loadTaxonomyIfNeeded()
    }

    /// 按草稿筛选条件轻量查询匹配总数（每页 1 条，仅取 `total` 用于底部按钮实时计数）。
    ///
    /// 不修改列表、分页与已应用条件；查询失败或取消返回 nil（401 仍按会话失效处理），
    /// 由调用方决定按钮回退文案。并发请求由调用方 `.task(id:)` 取消防抖。
    func previewCount(for filters: ProductFilters) async -> Int? {
        guard let service else {
            return nil
        }
        do {
            let response = try await service.listProducts(
                query: ProductListQuery(filters: filters, page: 1, pageSize: 1)
            )
            return response.total
        }
        catch let error as ProductCatalogError where error.isUnauthorized {
            onUnauthorized()
            return nil
        }
        catch {
            return nil
        }
    }

    /// 首次进入加载列表与筛选项。
    func loadInitialIfNeeded() async {
        guard !hasLoaded else {
            return
        }
        hasLoaded = true
        await reloadFirstPage(initial: true, forceAliases: false)
        await loadTaxonomyIfNeeded()
    }

    /// 下拉刷新：重拉第一页与别名，并补充分类树（如尚未成功加载）。
    func refresh() async {
        await reloadFirstPage(initial: products.isEmpty, forceAliases: true)
        await loadTaxonomyIfNeeded()
    }

    /// 重试首屏失败。
    func retryInitial() async {
        await reloadFirstPage(initial: products.isEmpty, forceAliases: false)
        await loadTaxonomyIfNeeded()
    }

    /// 重试加载更多失败。
    func retryLoadMore() async {
        await loadNextPage()
    }

    /// 输入框关键字变化防抖（300ms）后查询。
    func updateKeyword(_ value: String) {
        draftKeyword = value
        searchTask?.cancel()
        searchTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else {
                return
            }
            await self?.commitKeyword()
        }
    }

    /// 回车立即查询。
    func submitKeyword() async {
        searchTask?.cancel()
        await commitKeyword()
    }

    /// 应用筛选 Sheet 的结果（回到第 1 页）。
    func applyFilters(_ nextFilters: ProductFilters) async {
        searchTask?.cancel()
        draftKeyword = nextFilters.keyword
        filters = nextFilters
        await reloadFirstPage(initial: products.isEmpty, forceAliases: false)
    }

    /// 重置全部筛选（含关键字）。
    func resetAllFilters() async {
        searchTask?.cancel()
        draftKeyword = ""
        filters = .defaults
        await reloadFirstPage(initial: products.isEmpty, forceAliases: false)
    }

    /// 移除状态筛选（恢复默认启用）。
    func removeStatusFilter() async {
        var next = filters
        next.status = .active
        await applyFilters(next)
    }

    /// 移除供应商筛选（同时清空分类/产品头）。
    func removeSupplierFilter() async {
        var next = filters
        next.supplierValue = nil
        next.categoryID = nil
        next.productHeadID = nil
        await applyFilters(next)
    }

    /// 移除分类筛选（同时清空产品头）。
    func removeCategoryFilter() async {
        var next = filters
        next.categoryID = nil
        next.productHeadID = nil
        await applyFilters(next)
    }

    /// 移除产品头筛选。
    func removeProductHeadFilter() async {
        var next = filters
        next.productHeadID = nil
        await applyFilters(next)
    }

    /// 触底加载下一页（仅当当前条目是最后一条时触发，避免重复请求）。
    func loadMoreIfNeeded(currentProduct: Product) async {
        guard currentProduct.id == products.last?.id else {
            return
        }
        await loadNextPage()
    }

    // MARK: - 内部

    private func loadTaxonomyIfNeeded() async {
        guard let service else {
            return
        }
        if taxonomy == nil {
            do {
                taxonomy = try await service.taxonomyTree()
            }
            catch let error as ProductCatalogError where error.isUnauthorized {
                onUnauthorized()
                return
            }
            catch is CancellationError {
                return
            }
            catch {
                taxonomy = nil
            }
        }
        if supplierDictionary.isEmpty {
            do {
                supplierDictionary = try await service.supplierOptions()
            }
            catch let error as ProductCatalogError where error.isUnauthorized {
                onUnauthorized()
                return
            }
            catch is CancellationError {
                return
            }
            catch {
                supplierDictionary = []
            }
        }
    }

    private func commitKeyword() async {
        let trimmed = draftKeyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed != filters.keyword else {
            return
        }
        filters.keyword = trimmed
        await reloadFirstPage(initial: products.isEmpty, forceAliases: false)
    }

    private func reloadFirstPage(initial: Bool, forceAliases: Bool) async {
        guard let service else {
            errorMessage = ProductCatalogError.notConfigured.userMessage
            isInitialLoading = false
            isRefreshing = false
            return
        }
        loadGeneration += 1
        let generation = loadGeneration
        if initial || products.isEmpty {
            isInitialLoading = true
            isRefreshing = false
        }
        else {
            isRefreshing = true
        }
        errorMessage = nil
        loadMoreErrorMessage = nil
        let query = ProductListQuery(filters: filters, page: 1, pageSize: pageSize)
        do {
            let response = try await service.listProducts(query: query)
            guard generation == loadGeneration else {
                return
            }
            products = response.items
            total = response.total
            page = 1
            isInitialLoading = false
            isRefreshing = false
            await aliasStore.loadAliases(
                for: response.items.map(\.id),
                force: forceAliases
            )
        }
        catch is CancellationError {
            return
        }
        catch {
            guard generation == loadGeneration else {
                return
            }
            isInitialLoading = false
            isRefreshing = false
            if let catalogError = error as? ProductCatalogError {
                if catalogError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                errorMessage = catalogError.userMessage
            }
            else {
                errorMessage = "产品列表加载失败，请稍后重试"
            }
        }
    }

    private func loadNextPage() async {
        guard let service, !isLoadingMore, !isInitialLoading, hasMore else {
            return
        }
        let generation = loadGeneration
        let nextPage = page + 1
        isLoadingMore = true
        loadMoreErrorMessage = nil
        let query = ProductListQuery(filters: filters, page: nextPage, pageSize: pageSize)
        do {
            let response = try await service.listProducts(query: query)
            guard generation == loadGeneration else {
                return
            }
            products.append(contentsOf: response.items)
            total = response.total
            page = nextPage
            isLoadingMore = false
            await aliasStore.loadAliases(for: response.items.map(\.id))
        }
        catch is CancellationError {
            isLoadingMore = false
        }
        catch {
            guard generation == loadGeneration else {
                return
            }
            isLoadingMore = false
            if let catalogError = error as? ProductCatalogError {
                if catalogError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                loadMoreErrorMessage = catalogError.userMessage
            }
            else {
                loadMoreErrorMessage = "加载更多失败，请稍后重试"
            }
        }
    }
}
