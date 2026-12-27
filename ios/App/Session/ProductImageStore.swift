import Foundation
import Networking
import Observation
import UIKit

/// 产品媒体图片的会话级内存缓存。
///
/// 产品媒体接口要求 Bearer 且响应为 `private` 缓存策略，因此只做内存缓存、不做磁盘缓存；
/// 同一 `(productID, mediaID, variant)` 的并发请求会合并，失败后本次会话不再重复请求；
/// 退出登录、切换账号或会话失效时由 `AppSession` 清空，避免跨账号残留。
@MainActor
@Observable
final class ProductImageStore {
    private(set) var images: [String: UIImage] = [:]
    private var failedKeys: Set<String> = []
    private var tasks: [String: Task<Void, Never>] = [:]
    private var loader: (@Sendable (String, String, ProductImageVariant?) async throws -> Data)?

    /// 注入图片读取闭包；由 AppSession 在组合根调用。
    func configure(
        loader: @escaping @Sendable (String, String, ProductImageVariant?) async throws -> Data
    ) {
        self.loader = loader
    }

    /// 读取已缓存图片；未加载或失败时返回 nil。
    func image(productID: String, mediaID: String, variant: ProductImageVariant?) -> UIImage? {
        images[Self.key(productID: productID, mediaID: mediaID, variant: variant)]
    }

    /// 该图片是否已在本次会话内请求失败（避免画廊重复请求并展示失败占位）。
    func didFail(productID: String, mediaID: String, variant: ProductImageVariant?) -> Bool {
        failedKeys.contains(Self.key(productID: productID, mediaID: mediaID, variant: variant))
    }

    /// 按需加载图片并返回结果（失败返回 nil）；同一资源的并发请求合并。
    func loadImage(
        productID: String,
        mediaID: String,
        variant: ProductImageVariant?
    ) async -> UIImage? {
        let key = Self.key(productID: productID, mediaID: mediaID, variant: variant)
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
            let data = try? await loader(productID, mediaID, variant)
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

    /// 清空全部缓存与在途任务；切换账号/退出登录时调用。
    func clear() {
        tasks.values.forEach { $0.cancel() }
        tasks.removeAll()
        images.removeAll()
        failedKeys.removeAll()
    }

    private static func key(
        productID: String,
        mediaID: String,
        variant: ProductImageVariant?
    ) -> String {
        let variantKey = variant?.rawValue ?? "original"
        return "\(productID.lowercased())/\(mediaID.lowercased())/\(variantKey)"
    }
}
