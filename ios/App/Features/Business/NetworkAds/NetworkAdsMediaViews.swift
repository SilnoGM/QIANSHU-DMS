import DesignSystem
import NetworkAds
import SwiftUI

/// 续费/充值列表上的私有图片缩略图：按需加载，失败保留占位不阻塞列表。
struct NetworkAdsMediaThumbnailView: View {
    let kind: NetworkAdsImageKind
    let requestID: String
    let mediaAssetID: String
    let imageStore: NetworkAdsImageStore
    var size: CGFloat = 48

    private var image: UIImage? {
        imageStore.image(kind: kind, requestID: requestID, mediaAssetID: mediaAssetID)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: AppRadius.small, style: .continuous)
        ZStack {
            AppColor.tile
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(shape)
            }
            else {
                Image(systemName: "photo")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(AppColor.titanium2Text)
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(AppColor.hair, lineWidth: 0.75)
        }
        .task(id: "\(kind.rawValue)|\(requestID)|\(mediaAssetID)") {
            await imageStore.loadImage(kind: kind, requestID: requestID, mediaAssetID: mediaAssetID)
        }
        .accessibilityLabel(kind == .proxyNodeRenewalQR || kind == .advertisingRechargeQR ? "收款码" : "付款凭证")
    }
}

/// 私有图片预览抽屉：读取内存缓存，失败可显式重试，支持全屏查看。
struct NetworkAdsProofPreviewSheet: View {
    let kind: NetworkAdsImageKind
    let requestID: String
    let mediaAssetID: String
    let subtitle: String?
    let imageStore: NetworkAdsImageStore

    @Environment(\.dismiss) private var dismiss
    @State private var previewImage: ProductFullscreenImage?
    @State private var isRetrying = false

    private var title: String {
        kind == .proxyNodeRenewalQR || kind == .advertisingRechargeQR ? "收款码" : "付款凭证"
    }

    private var image: UIImage? {
        imageStore.image(kind: kind, requestID: requestID, mediaAssetID: mediaAssetID)
    }

    private var failed: Bool {
        imageStore.didFail(kind: kind, requestID: requestID, mediaAssetID: mediaAssetID)
    }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: title,
            subtitle: subtitle,
            maxContentHeight: 620,
            maxSheetHeight: 820
        ) {
            dismiss()
        } content: {
            VStack(alignment: .center, spacing: AppSpacing.md) {
                if let image {
                    Button {
                        previewImage = ProductFullscreenImage(
                            id: "network-ads-\(kind.rawValue)-\(requestID)",
                            image: image
                        )
                    } label: {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous)
                                    .strokeBorder(AppColor.hair, lineWidth: 0.75)
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("查看\(title)大图")
                }
                else if failed {
                    QsErrorBanner("图片加载失败，请重试", onRetry: {
                        Task { await retry() }
                    })
                }
                else {
                    QsLoadingView("正在加载\(title)…")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, AppSpacing.xxl)
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
            .padding(.bottom, AppSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
        } footer: {
            QsSheetFooter {
                QsSecondaryButton("关闭") {
                    dismiss()
                }
            } trailing: {
                if failed {
                    QsSecondaryButton(
                        "重试",
                        systemImage: "arrow.clockwise",
                        isLoading: isRetrying,
                        isDisabled: isRetrying
                    ) {
                        Task { await retry() }
                    }
                }
                else {
                    Color.clear
                        .frame(height: 1)
                        .accessibilityHidden(true)
                }
            }
        }
        .task(id: "\(kind.rawValue)|\(requestID)|\(mediaAssetID)") {
            await imageStore.loadImage(kind: kind, requestID: requestID, mediaAssetID: mediaAssetID)
        }
        .fullScreenCover(item: $previewImage) { item in
            ProductImageViewer(image: item.image, accessibilityLabel: title)
        }
    }

    private func retry() async {
        guard !isRetrying else { return }
        isRetrying = true
        _ = await imageStore.retryLoadImage(kind: kind, requestID: requestID, mediaAssetID: mediaAssetID)
        isRetrying = false
    }
}

/// 详情抽屉里的私有图片区：展示加载中/失败重试/图片（点击全屏）与空态。
struct NetworkAdsDetailMediaSection: View {
    let kind: NetworkAdsImageKind
    let requestID: String
    let media: NetworkAdsMedia
    let imageStore: NetworkAdsImageStore
    @State private var previewImage: ProductFullscreenImage?

    private var title: String {
        kind == .proxyNodeRenewalQR || kind == .advertisingRechargeQR ? "收款码" : "付款凭证"
    }

    private var image: UIImage? {
        imageStore.image(kind: kind, requestID: requestID, mediaAssetID: media.mediaAssetID)
    }

    private var failed: Bool {
        imageStore.didFail(kind: kind, requestID: requestID, mediaAssetID: media.mediaAssetID)
    }

    var body: some View {
        SalesOrderFormSection(title: title) {
            Text(media.fileName)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
                .fixedSize(horizontal: false, vertical: true)
            Group {
                if let image {
                    Button {
                        previewImage = ProductFullscreenImage(
                            id: "network-ads-detail-\(kind.rawValue)-\(requestID)",
                            image: image
                        )
                    } label: {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                                    .strokeBorder(AppColor.hair, lineWidth: 0.75)
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("查看\(title)大图")
                }
                else if failed {
                    QsErrorBanner("图片加载失败，请重试", onRetry: {
                        Task { _ = await imageStore.retryLoadImage(kind: kind, requestID: requestID, mediaAssetID: media.mediaAssetID) }
                    })
                }
                else {
                    QsLoadingView("正在加载\(title)…")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, AppSpacing.xl)
                }
            }
        }
        .task(id: "\(kind.rawValue)|\(requestID)|\(media.mediaAssetID)") {
            await imageStore.loadImage(kind: kind, requestID: requestID, mediaAssetID: media.mediaAssetID)
        }
        .fullScreenCover(item: $previewImage) { item in
            ProductImageViewer(image: item.image, accessibilityLabel: title)
        }
    }
}
