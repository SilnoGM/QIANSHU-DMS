import DesignSystem
import SwiftUI
import UIKit

/// 寄仓产品主图缩略图：会话缓存加载，失败/无图展示占位；可选的点击预览回调。
struct GoodsStorageProductThumbnail: View {
    let storageRecordID: String
    let lineID: String
    let mediaID: String
    let imageStore: ShipmentStorageImageStore
    let size: CGFloat
    var accessibilityLabel = "产品图片"
    var onPreview: ((UIImage) -> Void)?

    var body: some View {
        ZStack {
            AppColor.tile

            if let image = imageStore.image(
                storageRecordID: storageRecordID,
                lineID: lineID,
                mediaID: mediaID
            ) {
                if let onPreview {
                    Button {
                        onPreview(image)
                    } label: {
                        imageContent(image)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("预览\(accessibilityLabel)")
                }
                else {
                    imageContent(image)
                        .accessibilityLabel(accessibilityLabel)
                }
            }
            else if imageStore.didFail(
                storageRecordID: storageRecordID,
                lineID: lineID,
                mediaID: mediaID
            ) {
                Image(systemName: "photo")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(AppColor.titanium2)
                    .accessibilityLabel("产品图片加载失败")
            }
            else {
                ProgressView()
                    .controlSize(.mini)
                    .tint(AppColor.titanium)
                    .accessibilityLabel("正在加载产品图片")
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                .strokeBorder(AppColor.hair, lineWidth: 0.75)
        }
        .task(id: "\(storageRecordID)-\(lineID)-\(mediaID)") {
            _ = await imageStore.loadImage(
                storageRecordID: storageRecordID,
                lineID: lineID,
                mediaID: mediaID
            )
        }
    }

    private func imageContent(_ image: UIImage) -> some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFill()
            .frame(width: size, height: size)
            .clipped()
    }
}
