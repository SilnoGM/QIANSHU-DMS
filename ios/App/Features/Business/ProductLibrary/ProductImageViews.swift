import DesignSystem
import Networking
import SwiftUI
import UIKit

/// 产品图片加载视图：无 `product-media:read` 时不发起请求；优先按指定 variant 加载，
/// 失败时回退原图（仅在指定了 `preferredVariant` 时），最后显示占位。
struct ProductImageView: View {
    let productID: String
    let mediaID: String
    let imageStore: ProductImageStore
    let preferredVariant: ProductImageVariant?
    let canReadMedia: Bool
    let accessibilityLabel: String
    var backgroundColor: Color = AppColor.tile
    var onTap: ((UIImage) -> Void)?

    @State private var image: UIImage?
    @State private var didFinishLoading = false

    var body: some View {
        ZStack {
            backgroundColor

            if let image {
                if let onTap {
                    Button {
                        onTap(image)
                    } label: {
                        imageContent(image)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(accessibilityLabel)
                }
                else {
                    imageContent(image)
                }
            }
            else if canReadMedia {
                if didFinishLoading {
                    placeholder
                }
                else {
                    ProgressView()
                        .controlSize(.small)
                        .tint(AppColor.titanium)
                        .accessibilityHidden(true)
                }
            }
            else {
                placeholder
            }
        }
        .task(id: loadIdentity) {
            await load()
        }
    }

    private var loadIdentity: String {
        "\(productID)-\(mediaID)-\(preferredVariant?.rawValue ?? "original")-\(canReadMedia)"
    }

    private func imageContent(_ image: UIImage) -> some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFit()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var placeholder: some View {
        Image(systemName: canReadMedia ? "photo" : "eye.slash")
            .font(.system(size: 26, weight: .regular))
            .foregroundStyle(AppColor.titanium2)
            .accessibilityLabel(canReadMedia ? "暂无图片" : "无图片权限")
    }

    private func load() async {
        guard canReadMedia else {
            image = nil
            didFinishLoading = true
            return
        }
        didFinishLoading = false
        if let loaded = await imageStore.loadImage(
            productID: productID,
            mediaID: mediaID,
            variant: preferredVariant
        ) {
            image = loaded
            didFinishLoading = true
            return
        }
        if preferredVariant != nil,
           let original = await imageStore.loadImage(
               productID: productID,
               mediaID: mediaID,
               variant: nil
           ) {
            image = original
        }
        else {
            image = nil
        }
        didFinishLoading = true
    }
}

/// 产品无主图/无媒体权限时的方形占位：仅保留居中图标，避免文字占用卡片空间。
struct ProductImagePlaceholder: View {
    let systemImage: String
    let accessibilityLabel: String

    var body: some View {
        ZStack {
            AppColor.tile
            Image(systemName: systemImage)
                .font(.system(size: 26, weight: .regular))
                .foregroundStyle(AppColor.titanium2)
                .accessibilityHidden(true)
        }
        .accessibilityElement()
        .accessibilityLabel(accessibilityLabel)
    }
}

/// 全屏图片查看项（`UIImage` 不满足 Hashable，用媒体 ID 作为标识）。
struct ProductFullscreenImage: Identifiable {
    let id: String
    let image: UIImage
}

/// 全屏产品图片查看器：深色背景、捏合缩放、玻璃圆关闭按钮。
struct ProductImageViewer: View {
    let image: UIImage
    var accessibilityLabel: String = "产品图片"
    @Environment(\.dismiss) private var dismiss

    @State private var scale: CGFloat = 1
    @State private var baseScale: CGFloat = 1

    var body: some View {
        ZStack {
            Color.black
                .ignoresSafeArea()

            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .scaleEffect(scale)
                .gesture(
                    MagnifyGesture()
                        .onChanged { value in
                            scale = min(max(baseScale * value.magnification, 1), 4)
                        }
                        .onEnded { _ in
                            baseScale = scale
                        }
                )
                .accessibilityLabel(accessibilityLabel)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack {
                Spacer()
                QsGlassIconButton(
                    systemImage: "xmark",
                    accessibilityLabel: "关闭图片"
                ) {
                    dismiss()
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.vertical, AppSpacing.sm)
        }
    }
}
