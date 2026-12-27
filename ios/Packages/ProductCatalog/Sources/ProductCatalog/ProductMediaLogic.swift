import Foundation

/// 产品媒体展示逻辑：统一主图与图片列表，避免详情页画廊重复展示主图。
public enum ProductMediaLogic {
    /// 合并 `media.images` 与 `media.mainImage` 并按媒体 ID 保序去重。
    ///
    /// 服务端图片列表通常已包含主图；旧详情页把主图与图片列表分开展示会造成重复。
    /// 以图片列表顺序优先，仅在主图缺失于列表时追加到末尾。
    public static func galleryImages(for product: Product) -> [ProductMediaItem] {
        var seen = Set<String>()
        var result: [ProductMediaItem] = []
        var candidates = product.media.images
        if let mainImage = product.media.mainImage {
            candidates.append(mainImage)
        }
        for item in candidates where seen.insert(item.id).inserted {
            result.append(item)
        }
        return result
    }
}
