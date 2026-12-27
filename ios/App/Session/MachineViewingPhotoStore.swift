import Foundation
import Networking
import Observation
import UIKit

/// 看机预约照片的会话级内存缓存。
///
/// 照片接口要求 Bearer 且返回 `private, no-store` 图片，因此仅做内存缓存、不落盘；
/// 同一 `assetId` 的并发请求会合并，失败后本次会话不重复请求，退出登录/切换账号时清空。
@MainActor
@Observable
final class MachineViewingPhotoStore {
    private(set) var images: [String: UIImage] = [:]
    private var failedIDs: Set<String> = []
    private var tasks: [String: Task<Void, Never>] = [:]
    private var loader: (@Sendable (String) async throws -> Data)?

    /// 注入照片读取闭包；由 AppSession 在组合根调用。
    func configure(loader: @escaping @Sendable (String) async throws -> Data) {
        self.loader = loader
    }

    /// 读取已缓存照片；未加载或失败时返回 nil。
    func image(assetID: String) -> UIImage? {
        images[assetID.lowercased()]
    }

    /// 该照片是否已在本次会话内请求失败。
    func didFail(assetID: String) -> Bool {
        failedIDs.contains(assetID.lowercased())
    }

    /// 按需加载照片并返回结果；同一资源并发请求合并。
    func loadImage(assetID: String) async -> UIImage? {
        let key = assetID.lowercased()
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
            let data = try? await loader(assetID)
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

    /// 清空全部缓存与在途任务；切换账号/退出登录时调用。
    func clear() {
        tasks.values.forEach { $0.cancel() }
        tasks.removeAll()
        images.removeAll()
        failedIDs.removeAll()
    }
}
