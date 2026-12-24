import Community
import Foundation
import Testing
import UIKit

private final class LockedCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    func increment() {
        lock.lock()
        value += 1
        lock.unlock()
    }
    var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
}

@testable import QianshuDMS

@Suite("CommunityImageStore")
@MainActor
struct CommunityImageStoreTests {
    private nonisolated static func samplePNG() -> Data {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8))
        return renderer.image { context in
            UIColor.systemGreen.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }.pngData() ?? Data()
    }

    @Test
    func concurrentLoadsAreCoalescedAndCacheCleared() async {
        let store = CommunityImageStore()
        let png = Self.samplePNG()
        let assetID = "11111111-1111-4111-8111-111111111111"
        let imageCalls = LockedCounter()
        store.configureImageLoader { _ in
            imageCalls.increment()
            try await Task.sleep(for: .milliseconds(20))
            return png
        }

        async let first: Void = store.loadImage(assetID: assetID)
        async let second: Void = store.loadImage(assetID: assetID)
        _ = await (first, second)

        #expect(imageCalls.count == 1)
        #expect(store.image(for: assetID) != nil)

        store.clear()
        #expect(store.image(for: assetID) == nil)
        await store.loadImage(assetID: assetID)
        #expect(imageCalls.count == 2)
    }

    @Test
    func failedImageIsNotRetriedUntilCacheClear() async {
        let store = CommunityImageStore()
        let assetID = "22222222-2222-4222-8222-222222222222"
        let calls = LockedCounter()
        store.configureImageLoader { _ in
            calls.increment()
            return Data([0x00, 0x01])
        }

        await store.loadImage(assetID: assetID)
        await store.loadImage(assetID: assetID)
        #expect(calls.count == 1)
        #expect(store.image(for: assetID) == nil)

        store.clear()
        await store.loadImage(assetID: assetID)
        #expect(calls.count == 2)
    }

    @Test
    func avatarURLEmptyOrMissingReturnsNilWithoutLoading() async {
        let store = CommunityImageStore()
        let calls = LockedCounter()
        let png = Self.samplePNG()
        store.configureAvatarLoader { _ in
            calls.increment()
            return png
        }
        await store.loadAvatar(url: "   ")
        await store.loadAvatar(url: nil)
        #expect(calls.count == 0)
        #expect(store.avatar(for: nil) == nil)

        let url = "http://127.0.0.1:3000/api/profile/avatars/11111111-1111-4111-8111-111111111111/content"
        await store.loadAvatar(url: url)
        #expect(calls.count == 1)
        #expect(store.avatar(for: url) != nil)
    }
}
