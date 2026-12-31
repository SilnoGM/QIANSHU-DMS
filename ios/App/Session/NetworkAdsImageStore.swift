import Foundation
import NetworkAds
import Observation
import UIKit

/// 网络与广告私有图片（续费/充值的收款码与付款凭证）的会话级内存缓存。
///
/// 内容接口要求 Bearer 且仅本人可读，只做内存缓存、不落盘；同一媒体资源的并发请求合并，
/// 失败后本次会话不重复自动请求，详情/预览可显式重试。退出登录、切换账号或会话失效时
/// 由 `AppSession` 清空，避免跨账号残留。
@MainActor
@Observable
final class NetworkAdsImageStore {
    private(set) var images: [String: UIImage] = [:]
    private var failedKeys: Set<String> = []
    private var tasks: [String: Task<Void, Never>] = [:]
    private var loader: (@Sendable (NetworkAdsImageKind, String) async throws -> Data)?

    /// 注入图片读取闭包；由 AppSession 在组合根调用。
    func configure(loader: @escaping @Sendable (NetworkAdsImageKind, String) async throws -> Data) {
        self.loader = loader
    }

    /// 读取已缓存图片；未加载或失败返回 nil。
    func image(kind: NetworkAdsImageKind, requestID: String, mediaAssetID: String) -> UIImage? {
        images[Self.key(kind: kind, requestID: requestID, mediaAssetID: mediaAssetID)]
    }

    /// 该图片是否已在本次会话内请求失败。
    func didFail(kind: NetworkAdsImageKind, requestID: String, mediaAssetID: String) -> Bool {
        failedKeys.contains(Self.key(kind: kind, requestID: requestID, mediaAssetID: mediaAssetID))
    }

    /// 按需加载图片并返回结果；同一资源并发请求合并。
    func loadImage(kind: NetworkAdsImageKind, requestID: String, mediaAssetID: String) async -> UIImage? {
        let key = Self.key(kind: kind, requestID: requestID, mediaAssetID: mediaAssetID)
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
        guard let loader else { return nil }
        let task = Task { [weak self] in
            let data = try? await loader(kind, requestID)
            let image = data.flatMap(UIImage.init(data:))
            guard let self else { return }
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

    /// 显式重试失败图片：清除失败标记后重新请求。
    func retryLoadImage(kind: NetworkAdsImageKind, requestID: String, mediaAssetID: String) async -> UIImage? {
        let key = Self.key(kind: kind, requestID: requestID, mediaAssetID: mediaAssetID)
        failedKeys.remove(key)
        return await loadImage(kind: kind, requestID: requestID, mediaAssetID: mediaAssetID)
    }

    /// 清空全部缓存与在途任务；切换账号/退出登录/会话失效时调用。
    func clear() {
        for task in tasks.values {
            task.cancel()
        }
        tasks.removeAll()
        images.removeAll()
        failedKeys.removeAll()
    }

    private static func key(
        kind: NetworkAdsImageKind,
        requestID: String,
        mediaAssetID: String
    ) -> String {
        "\(kind.rawValue)|\(requestID.lowercased())|\(mediaAssetID.lowercased())"
    }
}
