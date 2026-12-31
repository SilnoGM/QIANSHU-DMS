import DesignSystem
import PersonalFinance
import SwiftUI

/// 提款卡片上的付款截图缩略图：加载失败保持占位，不阻塞列表。
struct FundWithdrawalProofThumbnailView: View {
    let withdrawalID: String
    let imageStore: FundWithdrawalProofImageStore
    var size: CGFloat = 52

    private var image: UIImage? {
        imageStore.image(withdrawalID: withdrawalID)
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
        .task(id: withdrawalID) {
            await imageStore.loadImage(withdrawalID: withdrawalID)
        }
        .accessibilityLabel("付款截图")
    }
}

/// 提款付款截图预览抽屉：读取缓存原件，失败可显式重试，支持全屏查看。
struct FundWithdrawalProofPreviewSheet: View {
    let withdrawalID: String
    let subtitle: String?
    let imageStore: FundWithdrawalProofImageStore

    @Environment(\.dismiss) private var dismiss
    @State private var previewImage: ProductFullscreenImage?
    @State private var isRetrying = false

    private var image: UIImage? {
        imageStore.image(withdrawalID: withdrawalID)
    }

    private var failed: Bool {
        imageStore.didFail(withdrawalID: withdrawalID)
    }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "付款截图",
            subtitle: subtitle,
            maxContentHeight: 620,
            maxSheetHeight: 820
        ) {
            dismiss()
        } content: {
            VStack(alignment: .center, spacing: AppSpacing.md) {
                if let image {
                    Button {
                        previewImage = ProductFullscreenImage(id: "fund-withdrawal-\(withdrawalID)", image: image)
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
                    .accessibilityLabel("查看付款截图大图")
                }
                else if failed {
                    QsErrorBanner("付款截图加载失败，请重试", onRetry: {
                        Task { await retry() }
                    })
                }
                else {
                    QsLoadingView("正在加载付款截图…")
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
        .task(id: withdrawalID) {
            await imageStore.loadImage(withdrawalID: withdrawalID)
        }
        .fullScreenCover(item: $previewImage) { item in
            ProductImageViewer(image: item.image, accessibilityLabel: "付款截图")
        }
    }

    private func retry() async {
        guard !isRetrying else { return }
        isRetrying = true
        _ = await imageStore.retryLoadImage(withdrawalID: withdrawalID)
        isRetrying = false
    }
}
