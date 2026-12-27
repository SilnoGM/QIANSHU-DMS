import Foundation
import Observation
import ProductCatalog

/// 产品个人别名的共享状态：列表与详情共用，保存/清除后两边同时刷新。
///
/// 只有具备 `product-aliases:manage` 权限时才会请求别名接口；无权限或无服务时
/// 所有读取返回 nil，页面退回默认别名/产品名。别名加载失败不阻塞产品列表，
/// 401 统一交给 `onUnauthorized`（由 AppSession 回登录页）。
@MainActor
@Observable
final class ProductAliasStore {
    private let service: (any ProductCatalogServing)?
    let canManageAlias: Bool
    private let onUnauthorized: @MainActor () -> Void

    private(set) var aliases: [String: String] = [:]
    private var loadedIDs: Set<String> = []

    init(
        service: (any ProductCatalogServing)?,
        canManageAlias: Bool,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.service = service
        self.canManageAlias = canManageAlias
        self.onUnauthorized = onUnauthorized
    }

    /// 当前用户对某产品的个人别名；未设置返回 nil。
    func alias(for productID: String) -> String? {
        aliases[productID]
    }

    /// 批量加载个人别名；已加载过的产品默认跳过（`force` 时强制刷新）。
    func loadAliases(for productIDs: [String], force: Bool = false) async {
        guard canManageAlias, let service else {
            return
        }
        let uniqueIDs = Array(Set(productIDs)).sorted()
        let idsToLoad = uniqueIDs.filter { force || !loadedIDs.contains($0) }
        guard !idsToLoad.isEmpty else {
            return
        }
        do {
            let loaded = try await service.aliases(productIDs: idsToLoad)
            for productID in idsToLoad {
                if let alias = loaded[productID], !alias.isEmpty {
                    aliases[productID] = alias
                }
                else {
                    aliases.removeValue(forKey: productID)
                }
                loadedIDs.insert(productID)
            }
        }
        catch is CancellationError {
            return
        }
        catch let error as ProductCatalogError {
            if error.isUnauthorized {
                onUnauthorized()
            }
            // 别名加载失败不阻塞列表；保留已加载缓存，等待下次刷新重试。
        }
        catch {
            return
        }
    }

    /// 保存个人别名并更新共享缓存；失败向上抛出由编辑弹窗展示。
    func saveAlias(productID: String, alias: String) async throws {
        guard canManageAlias, let service else {
            throw ProductCatalogError.notConfigured
        }
        do {
            let saved = try await service.saveAlias(productID: productID, alias: alias)
            aliases[productID] = saved
            loadedIDs.insert(productID)
        }
        catch let error as ProductCatalogError {
            if error.isUnauthorized {
                onUnauthorized()
            }
            throw error
        }
    }

    /// 清除个人别名并更新共享缓存；失败向上抛出由编辑弹窗展示。
    func clearAlias(productID: String) async throws {
        guard canManageAlias, let service else {
            throw ProductCatalogError.notConfigured
        }
        do {
            try await service.clearAlias(productID: productID)
            aliases.removeValue(forKey: productID)
            loadedIDs.insert(productID)
        }
        catch let error as ProductCatalogError {
            if error.isUnauthorized {
                onUnauthorized()
            }
            throw error
        }
    }
}
