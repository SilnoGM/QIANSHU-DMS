import DesignSystem
import InvoiceRequests
import SwiftUI

/// 开票记录卡片上的发票照片缩略图：加载 WebP 缩略变体，失败展示占位不阻塞卡片。
struct InvoiceDocumentThumbnailView: View {
    let requestID: String
    let imageStore: InvoiceDocumentImageStore
    var size: CGFloat = 44

    private var image: UIImage? {
        imageStore.image(requestID: requestID, variant: .thumb)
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
        .task(id: requestID) {
            await imageStore.loadImage(requestID: requestID, variant: .thumb)
        }
        .accessibilityLabel("发票照片")
    }
}

/// 发票照片预览抽屉：读取原件，失败可显式重试，支持全屏查看。
struct InvoiceDocumentPreviewSheet: View {
    let requestID: String
    let subtitle: String?
    let imageStore: InvoiceDocumentImageStore

    @Environment(\.dismiss) private var dismiss
    @State private var previewImage: ProductFullscreenImage?
    @State private var isRetrying = false

    private var image: UIImage? {
        imageStore.image(requestID: requestID, variant: .original)
    }

    private var failed: Bool {
        imageStore.didFail(requestID: requestID, variant: .original)
    }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "发票照片",
            subtitle: subtitle,
            maxContentHeight: 620,
            maxSheetHeight: 820
        ) {
            dismiss()
        } content: {
            VStack(alignment: .center, spacing: AppSpacing.md) {
                if let image {
                    Button {
                        previewImage = ProductFullscreenImage(id: "invoice-\(requestID)", image: image)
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
                    .accessibilityLabel("查看发票照片大图")
                }
                else if failed {
                    QsErrorBanner("发票照片加载失败，请重试", onRetry: {
                        Task { await retry() }
                    })
                }
                else {
                    QsLoadingView("正在加载发票照片…")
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
        .task(id: requestID) {
            await imageStore.loadImage(requestID: requestID, variant: .original)
        }
        .fullScreenCover(item: $previewImage) { item in
            ProductImageViewer(image: item.image, accessibilityLabel: "发票照片")
        }
    }

    private func retry() async {
        guard !isRetrying else { return }
        isRetrying = true
        _ = await imageStore.retryLoadImage(requestID: requestID, variant: .original)
        isRetrying = false
    }
}
