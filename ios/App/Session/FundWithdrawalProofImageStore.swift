import Foundation
import Observation
import UIKit

/// 提款申请付款截图的会话级内存缓存。
///
/// 付款截图接口要求 Bearer 且仅本人/有权限的财务可读，只做内存缓存、不落盘；
/// 同一 `withdrawalID` 的并发请求合并，失败后本次会话不重复自动请求，详情/预览可显式重试。
/// 退出登录、切换账号或会话失效时由 `AppSession` 清空，避免跨账号残留。
@MainActor
@Observable
final class FundWithdrawalProofImageStore {
    private(set) var images: [String: UIImage] = [:]
    private var failedIDs: Set<String> = []
    private var tasks: [String: Task<Void, Never>] = [:]
    private var loader: (@Sendable (String) async throws -> Data)?

    /// 注入图片读取闭包；由 AppSession 在组合根调用。
    func configure(loader: @escaping @Sendable (String) async throws -> Data) {
        self.loader = loader
    }

    /// 读取已缓存图片；未加载或失败返回 nil。
    func image(withdrawalID: String) -> UIImage? {
        images[Self.key(withdrawalID)]
    }

    /// 该截图是否已在本次会话内请求失败。
    func didFail(withdrawalID: String) -> Bool {
        failedIDs.contains(Self.key(withdrawalID))
    }

    /// 按需加载截图并返回结果；同一资源并发请求合并。
    func loadImage(withdrawalID: String) async -> UIImage? {
        let key = Self.key(withdrawalID)
        if let image = images[key] {
            return image
        }
        if failedIDs.contains(key) || loader == nil {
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
            let data = try? await loader(withdrawalID)
            let image = data.flatMap(UIImage.init(data:))
            guard let self else {
                return
            }
            if let image {
                self.images[key] = image
            }
            else {
                self.failedIDs.insert(key)
            }
            self.tasks[key] = nil
        }
        tasks[key] = task
        await task.value
        return images[key]
    }

    /// 显式重试失败截图：清除失败标记后重新请求。
    func retryLoadImage(withdrawalID: String) async -> UIImage? {
        failedIDs.remove(Self.key(withdrawalID))
        return await loadImage(withdrawalID: withdrawalID)
    }

    /// 清空全部缓存与在途任务；切换账号/退出登录/会话失效时调用。
    func clear() {
        for task in tasks.values {
            task.cancel()
        }
        tasks.removeAll()
        images.removeAll()
        failedIDs.removeAll()
    }

    private static func key(_ withdrawalID: String) -> String {
        withdrawalID.lowercased()
    }
}
