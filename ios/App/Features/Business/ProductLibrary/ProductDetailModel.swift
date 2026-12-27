import Foundation
import Observation
import ProductCatalog

/// 产品详情页模型：按产品 ID 拉取最新资料，并触发个人别名加载。
@MainActor
@Observable
final class ProductDetailModel {
    let productID: String
    let service: (any ProductCatalogServing)?
    let aliasStore: ProductAliasStore
    private let onUnauthorized: @MainActor () -> Void

    private(set) var product: Product?
    private(set) var isLoading = false
    private(set) var isNotFound = false
    private(set) var errorMessage: String?
    private var hasLoaded = false

    init(
        productID: String,
        service: (any ProductCatalogServing)?,
        aliasStore: ProductAliasStore,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.productID = productID
        self.service = service
        self.aliasStore = aliasStore
        self.onUnauthorized = onUnauthorized
    }

    /// 首次进入加载详情。
    func loadInitialIfNeeded() async {
        guard !hasLoaded else {
            return
        }
        hasLoaded = true
        await load()
    }

    /// 重新加载详情（进入/重试）。
    func load() async {
        guard let service else {
            errorMessage = ProductCatalogError.notConfigured.userMessage
            isLoading = false
            return
        }
        isLoading = true
        isNotFound = false
        errorMessage = nil
        do {
            let loaded = try await service.product(id: productID)
            product = loaded
            isLoading = false
            await aliasStore.loadAliases(for: [productID])
        }
        catch is CancellationError {
            isLoading = false
        }
        catch {
            isLoading = false
            if let catalogError = error as? ProductCatalogError {
                if catalogError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                isNotFound = catalogError.isNotFound
                errorMessage = catalogError.isNotFound
                    ? "产品不存在或已删除"
                    : catalogError.userMessage
            }
            else {
                errorMessage = "产品详情加载失败，请稍后重试"
            }
        }
    }
}
