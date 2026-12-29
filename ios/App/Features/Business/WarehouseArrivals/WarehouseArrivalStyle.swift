import DesignSystem
import PurchaseOrders
import PurchaseShipments
import SwiftUI
import UIKit

extension ShipmentTone {
    /// 复用采购订单状态胶囊语义色。
    var purchaseTone: PurchaseOrderTone {
        switch self {
        case .success: .success
        case .warning: .warning
        case .info: .info
        case .danger: .danger
        case .neutral: .neutral
        }
    }
}

/// 货件字段复制按钮：点击写入剪贴板并短暂切换为勾选图标。
struct WarehouseArrivalCopyButton: View {
    let text: String
    let accessibilityLabel: String

    @State private var copied = false
    @State private var resetTask: Task<Void, Never>?

    var body: some View {
        Button {
            UIPasteboard.general.string = text
            UIAccessibility.post(notification: .announcement, argument: "已复制\(accessibilityLabel)")
            copied = true
            resetTask?.cancel()
            resetTask = Task {
                try? await Task.sleep(for: .milliseconds(1500))
                guard !Task.isCancelled else { return }
                copied = false
            }
        } label: {
            Image(systemName: copied ? "checkmark" : "square.on.square")
                .font(.system(size: 12, weight: copied ? .semibold : .medium))
                .foregroundStyle(copied ? AppColor.brand : AppColor.titanium)
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(copied ? "已复制\(accessibilityLabel)" : "复制\(accessibilityLabel)")
        .onDisappear {
            resetTask?.cancel()
        }
    }
}

/// 货件产品缩略图组：复用采购单主图缓存，1/2 半叠最多 3 张并显示缺失图片数量。
struct WarehouseArrivalProductThumbs: View {
    let orderID: String
    let lineSummary: ShipmentLineSummary
    let imageStore: PurchaseOrderImageStore

    var body: some View {
        let thumbSize: CGFloat = 28
        let step = thumbSize / 2
        let images = lineSummary.visibleImages
        let extraCount = lineSummary.hiddenImageCount
        let totalCards = images.count + (extraCount > 0 ? 1 : 0)
        let stackWidth = thumbSize + CGFloat(max(totalCards - 1, 0)) * step
        let shape = RoundedRectangle(cornerRadius: AppRadius.small, style: .continuous)

        HStack(spacing: AppSpacing.xs) {
            Group {
                if images.isEmpty {
                    Image(systemName: "shippingbox")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(AppColor.titanium2)
                        .frame(width: thumbSize, height: thumbSize)
                        .background(AppColor.surface, in: shape)
                        .overlay {
                            shape.strokeBorder(AppColor.hair, lineWidth: 0.75)
                        }
                }
                else {
                    ZStack(alignment: .leading) {
                        ForEach(Array(images.enumerated()), id: \.element.id) { index, preview in
                            if let image = preview.mainImage {
                                PurchaseOrderPreviewImageView(
                                    orderID: orderID,
                                    lineID: preview.lineID,
                                    mediaID: image.mediaID,
                                    store: imageStore
                                )
                                .frame(width: thumbSize, height: thumbSize)
                                .clipShape(shape)
                                .overlay {
                                    shape.strokeBorder(AppColor.surface, lineWidth: 1.5)
                                }
                                .offset(x: CGFloat(index) * step)
                                .zIndex(Double(index))
                            }
                        }

                        if extraCount > 0 {
                            Text("+\(extraCount)")
                                .font(AppTypography.captionSmall.weight(.semibold))
                                .foregroundStyle(AppColor.ink)
                                .frame(width: thumbSize, height: thumbSize)
                                .background(AppColor.surface, in: shape)
                                .overlay {
                                    shape.strokeBorder(AppColor.hair, lineWidth: 0.75)
                                }
                                .offset(x: CGFloat(images.count) * step)
                                .zIndex(Double(images.count))
                        }
                    }
                    .frame(width: stackWidth, height: thumbSize, alignment: .leading)
                }
            }
            .accessibilityHidden(true)

            if !lineSummary.missingImagePreviews.isEmpty {
                Text("\(lineSummary.missingImagePreviews.count) 项无图片")
                    .font(AppTypography.captionSmall)
                    .foregroundStyle(AppColor.titanium2Text)
                    .lineLimit(1)
            }
        }
    }
}
