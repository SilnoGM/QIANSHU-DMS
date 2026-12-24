import Community
import CoreKit
import Foundation
import Observation
import UIKit

/// 社群头像与正文图片的会话级内存缓存。
///
/// 图片接口要求 Bearer 且响应为 `private, no-store`，因此只做内存缓存、不做磁盘缓存；
/// 同一资源的并发请求会合并；退出登录、切换账号或会话失效时由 `AppSession` 清空，
/// 避免把上一个账号可见的图片留给下一个账号。
@MainActor
@Observable
final class CommunityImageStore {
    private(set) var avatars: [String: UIImage] = [:]
    private(set) var images: [String: UIImage] = [:]
    private var failedAvatars: Set<String> = []
    private var failedImages: Set<String> = []
    private var avatarTasks: [String: Task<Void, Never>] = [:]
    private var imageTasks: [String: Task<Void, Never>] = [:]

    private var avatarLoader: (@Sendable (String) async throws -> Data?)?
    private var imageLoader: (@Sendable (String) async throws -> Data?)?

    /// 注入头像与正文图片的读取闭包；由 AppSession 在组合根调用。
    func configure(
        avatarLoader: @escaping @Sendable (String) async throws -> Data?,
        imageLoader: @escaping @Sendable (String) async throws -> Data?
    ) {
        self.avatarLoader = avatarLoader
        self.imageLoader = imageLoader
    }

    func configureAvatarLoader(_ loader: @escaping @Sendable (String) async throws -> Data) {
        avatarLoader = { url in try await loader(url) }
    }

    func configureImageLoader(_ loader: @escaping @Sendable (String) async throws -> Data) {
        imageLoader = { assetID in try await loader(assetID) }
    }

    /// 读取已缓存的头像；未加载或失败时返回 nil，由界面回退首字头像。
    func avatar(for url: String?) -> UIImage? {
        guard let key = Self.normalized(url) else {
            return nil
        }
        return avatars[key]
    }

    /// 读取已缓存的正文图片；未加载或失败时返回 nil。
    func image(for assetID: String) -> UIImage? {
        let key = assetID.lowercased()
        return images[key]
    }

    /// 按需加载头像；同一 URL 的并发请求合并，失败后本次会话不再重复请求。
    func loadAvatar(url: String?) async {
        guard
            let key = Self.normalized(url),
            avatars[key] == nil,
            !failedAvatars.contains(key),
            let avatarLoader
        else {
            return
        }
        if let existing = avatarTasks[key] {
            await existing.value
            return
        }
        let task = Task { [weak self] in
            let data = try? await avatarLoader(key)
            let image = data.flatMap(UIImage.init(data:))
            guard let self else {
                return
            }
            if let image {
                self.avatars[key] = image
            }
            else {
                self.failedAvatars.insert(key)
            }
            self.avatarTasks[key] = nil
        }
        avatarTasks[key] = task
        await task.value
    }

    /// 按需加载社群正文图片；合并并发请求并限制失败后的重复加载。
    func loadImage(assetID: String) async {
        let key = assetID.lowercased()
        guard
            images[key] == nil,
            !failedImages.contains(key),
            let imageLoader
        else {
            return
        }
        if let existing = imageTasks[key] {
            await existing.value
            return
        }
        let task = Task { [weak self] in
            let data = try? await imageLoader(key)
            let image = data.flatMap(UIImage.init(data:))
            guard let self else {
                return
            }
            if let image {
                self.images[key] = image
            }
            else {
                self.failedImages.insert(key)
            }
            self.imageTasks[key] = nil
        }
        imageTasks[key] = task
        await task.value
    }

    /// 清空全部缓存与在途任务；切换账号/退出登录时调用。
    func clear() {
        avatarTasks.values.forEach { $0.cancel() }
        imageTasks.values.forEach { $0.cancel() }
        avatarTasks.removeAll()
        imageTasks.removeAll()
        avatars.removeAll()
        images.removeAll()
        failedAvatars.removeAll()
        failedImages.removeAll()
    }

    private static func normalized(_ url: String?) -> String? {
        guard let url else {
            return nil
        }
        let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
