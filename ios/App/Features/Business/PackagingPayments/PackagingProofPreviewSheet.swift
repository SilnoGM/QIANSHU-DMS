import DesignSystem
import PurchaseShipments
import SwiftUI
import UIKit

/// 凭证图片全屏预览抽屉：读取会话缓存图片，失败可显式重试。
struct PackagingProofPreviewSheet: View {
    let item: PackagingProofPreviewItem
    let imageStore: PackagingCostImageStore

    @Environment(\.dismiss) private var dismiss
    @State private var isRetrying = false

    private var image: UIImage? {
        imageStore.image(requestID: item.recordID, kind: item.kind)
    }

    private var failed: Bool {
        imageStore.didFail(requestID: item.recordID, kind: item.kind)
    }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: item.kind.title,
            subtitle: item.shipmentNo,
            isCloseDisabled: false,
            maxContentHeight: 620,
            maxSheetHeight: 800
        ) {
            dismiss()
        } content: {
            VStack(alignment: .center, spacing: AppSpacing.md) {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous)
                                .strokeBorder(AppColor.hair, lineWidth: 0.75)
                        }
                        .accessibilityLabel(item.kind.title)
                }
                else if failed {
                    QsErrorBanner("图片加载失败，请重试", onRetry: {
                        Task { await retry() }
                    })
                }
                else {
                    QsLoadingView("正在加载图片…")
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
        .task(id: item.id) {
            await imageStore.loadImage(requestID: item.recordID, kind: item.kind)
        }
    }

    private func retry() async {
        guard !isRetrying else { return }
        isRetrying = true
        _ = await imageStore.retryLoadImage(requestID: item.recordID, kind: item.kind)
        isRetrying = false
    }
}
