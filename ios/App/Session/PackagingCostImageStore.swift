import Foundation
import Observation
import PurchaseShipments
import UIKit

/// 木架提报/付款凭证图片的会话级内存缓存。
///
/// 凭证图片接口要求 Bearer 且内容随提报状态可能变化，只做内存缓存、不落盘；
/// 同一 `(requestID, kind)` 的并发请求合并，失败后本次会话不重复自动请求；
/// 预览抽屉可显式重试。退出登录、切换账号或会话失效时由 `AppSession` 清空，避免跨账号残留。
@MainActor
@Observable
final class PackagingCostImageStore {
    private(set) var images: [String: UIImage] = [:]
    private var failedKeys: Set<String> = []
    private var tasks: [String: Task<Void, Never>] = [:]
    private var loader: (@Sendable (String, PackagingProofKind) async throws -> Data)?

    /// 注入图片读取闭包；由 AppSession 在组合根调用。
    func configure(loader: @escaping @Sendable (String, PackagingProofKind) async throws -> Data) {
        self.loader = loader
    }

    /// 读取已缓存图片；未加载或失败返回 nil。
    func image(requestID: String, kind: PackagingProofKind) -> UIImage? {
        images[Self.key(requestID: requestID, kind: kind)]
    }

    /// 该凭证图片是否已在本次会话内请求失败。
    func didFail(requestID: String, kind: PackagingProofKind) -> Bool {
        failedKeys.contains(Self.key(requestID: requestID, kind: kind))
    }

    /// 按需加载图片并返回结果；同一资源并发请求合并。
    func loadImage(requestID: String, kind: PackagingProofKind) async -> UIImage? {
        let key = Self.key(requestID: requestID, kind: kind)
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
            let data = try? await loader(requestID, kind)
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

    /// 显式重试失败图片（供预览抽屉使用）：清除失败标记后重新请求。
    func retryLoadImage(requestID: String, kind: PackagingProofKind) async -> UIImage? {
        failedKeys.remove(Self.key(requestID: requestID, kind: kind))
        return await loadImage(requestID: requestID, kind: kind)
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

    private static func key(requestID: String, kind: PackagingProofKind) -> String {
        "\(requestID.lowercased())|\(kind.rawValue)"
    }
}
