import Foundation
import Observation
import SalesOrders
import UIKit

/// 产品选择器图片作用域：创建按表单币种；改单按订单 ID。
enum SalesOrderOptionImageScope: Hashable, Sendable {
    case create(currency: SalesOrderCurrency)
    case edit(orderID: String)

    fileprivate var keySegment: String {
        switch self {
        case .create(let currency): "create/\(currency.rawValue)"
        case .edit(let orderID): "edit/\(orderID.lowercased())"
        }
    }
}

/// 销售订单列表行主图与产品选择器主图的会话级内存缓存。
///
/// 图片接口要求 Bearer 且内容随订单状态可能变化，因此只做内存缓存、不落盘；
/// 同一资源（列表 `(orderID, lineID, mediaID)` 或选择器 `(scope, productID, mediaID)`）的并发请求合并，
/// 失败后本次会话不重复请求；退出登录、切换账号或会话失效时由 `AppSession` 清空，避免跨账号残留。
@MainActor
@Observable
final class SalesOrderImageStore {
    private(set) var images: [String: UIImage] = [:]
    private var failedKeys: Set<String> = []
    private var tasks: [String: Task<Void, Never>] = [:]
    private var loader: (@Sendable (String, String, String) async throws -> Data)?

    private(set) var optionImages: [String: UIImage] = [:]
    private var failedOptionKeys: Set<String> = []
    private var optionTasks: [String: Task<Void, Never>] = [:]
    private var createOptionLoader: (@Sendable (String, String, SalesOrderCurrency) async throws -> Data)?
    private var editOptionLoader: (@Sendable (String, String, String) async throws -> Data)?

    /// 注入图片读取闭包；由 AppSession 在组合根调用。
    func configure(loader: @escaping @Sendable (String, String, String) async throws -> Data) {
        self.loader = loader
    }

    /// 注入产品选择器主图读取闭包（创建页按币种、改单页按订单 ID）。
    func configureOptionLoaders(
        create: @escaping @Sendable (String, String, SalesOrderCurrency) async throws -> Data,
        edit: @escaping @Sendable (String, String, String) async throws -> Data
    ) {
        createOptionLoader = create
        editOptionLoader = edit
    }

    /// 读取已缓存图片；未加载或失败时返回 nil。
    func image(orderID: String, lineID: String, mediaID: String) -> UIImage? {
        images[Self.key(orderID: orderID, lineID: lineID, mediaID: mediaID)]
    }

    /// 该图片是否已在本次会话内请求失败。
    func didFail(orderID: String, lineID: String, mediaID: String) -> Bool {
        failedKeys.contains(Self.key(orderID: orderID, lineID: lineID, mediaID: mediaID))
    }

    /// 按需加载图片并返回结果（失败返回 nil）；同一资源并发请求合并。
    func loadImage(orderID: String, lineID: String, mediaID: String) async -> UIImage? {
        let key = Self.key(orderID: orderID, lineID: lineID, mediaID: mediaID)
        if let image = images[key] {
            return image
        }
        if failedKeys.contains(key) || loader == nil {
            return nil
        }
        if let existing = tasks[key] {
            await existing.value
            return images[key]
        }
        guard let loader else {
            return nil
        }
        let task = Task { [weak self] in
            let data = try? await loader(orderID, lineID, mediaID)
            let image = data.flatMap(UIImage.init(data:))
            guard let self else {
                return
            }
            if let image {
                self.images[key] = image
            }
            else {
                self.failedKeys.insert(key)
            }
            self.tasks[key] = nil
        }
        tasks[key] = task
        await task.value
        return images[key]
    }

    // MARK: - 产品选择器主图

    /// 读取已缓存的产品选项主图；未加载或失败返回 nil。
    func optionImage(
        scope: SalesOrderOptionImageScope,
        productID: String,
        mediaID: String
    ) -> UIImage? {
        optionImages[Self.optionKey(scope: scope, productID: productID, mediaID: mediaID)]
    }

    /// 该产品选项主图是否已在本次会话内请求失败。
    func didFailOptionImage(
        scope: SalesOrderOptionImageScope,
        productID: String,
        mediaID: String
    ) -> Bool {
        failedOptionKeys.contains(Self.optionKey(scope: scope, productID: productID, mediaID: mediaID))
    }

    /// 按需加载产品选项主图；同资源并发请求合并，失败后本次会话不重试。
    func loadOptionImage(
        scope: SalesOrderOptionImageScope,
        productID: String,
        mediaID: String
    ) async -> UIImage? {
        let key = Self.optionKey(scope: scope, productID: productID, mediaID: mediaID)
        if let image = optionImages[key] {
            return image
        }
        if failedOptionKeys.contains(key) {
            return nil
        }
        if let existing = optionTasks[key] {
            await existing.value
            return optionImages[key]
        }
        let fetch: (@Sendable () async throws -> Data)?
        switch scope {
        case .create(let currency):
            if let createOptionLoader {
                fetch = { try await createOptionLoader(productID, mediaID, currency) }
            }
            else {
                fetch = nil
            }
        case .edit(let orderID):
            if let editOptionLoader {
                fetch = { try await editOptionLoader(orderID, productID, mediaID) }
            }
            else {
                fetch = nil
            }
        }
        guard let fetch else { return nil }
        let task = Task { [weak self] in
            let data = try? await fetch()
            let image = data.flatMap(UIImage.init(data:))
            guard let self else { return }
            if let image {
                self.optionImages[key] = image
            }
            else {
                self.failedOptionKeys.insert(key)
            }
            self.optionTasks[key] = nil
        }
        optionTasks[key] = task
        await task.value
        return optionImages[key]
    }

    /// 清空全部缓存与在途任务；切换账号/退出登录时调用。
    func clear() {
        tasks.values.forEach { $0.cancel() }
        tasks.removeAll()
        images.removeAll()
        failedKeys.removeAll()
        optionTasks.values.forEach { $0.cancel() }
        optionTasks.removeAll()
        optionImages.removeAll()
        failedOptionKeys.removeAll()
    }

    private static func key(orderID: String, lineID: String, mediaID: String) -> String {
        "\(orderID.lowercased())/\(lineID.lowercased())/\(mediaID.lowercased())"
    }

    private static func optionKey(
        scope: SalesOrderOptionImageScope,
        productID: String,
        mediaID: String
    ) -> String {
        "\(scope.keySegment)/\(productID.lowercased())/\(mediaID.lowercased())"
    }
}
