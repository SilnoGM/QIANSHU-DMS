import DesignSystem
import PurchaseOrders
import SwiftUI
import UIKit

/// 采购信息复制抽屉：展示可复制的采购单文本与当前审核图片，支持复制文本/图片到系统剪贴板。
///
/// 图片仅使用当前待审核订单已加载且版本匹配的草稿预览；终态订单无图片可复制。
struct PurchaseOrderCopyInfoSheet: View {
    let detail: PurchaseOrderDetail
    let previewImage: UIImage?
    let draft: PurchaseOrderImageDraft?
    let isPendingReview: Bool
    let imageError: String?

    @Environment(\.dismiss) private var dismiss
    @State private var notice: String?
    @State private var noticeTask: Task<Void, Never>?

    private var copyText: String {
        PurchaseOrderCopyTextBuilder.build(detail: detail)
    }

    private var isDraftCurrent: Bool {
        PurchaseOrderReviewLogic.isImageDraftUsable(draft, for: detail)
    }

    /// 图片不可复制的原因；nil 表示可以复制。
    private var copyImageHint: String? {
        if isPendingReview, isDraftCurrent, previewImage != nil {
            return nil
        }
        if !isPendingReview {
            return "当前订单不在审核中，无采购单图片可复制"
        }
        if draft == nil {
            return "请先生成采购单图片，再复制图片"
        }
        if !isDraftCurrent {
            return "采购单内容已变化，请重新生成图片后再复制"
        }
        if previewImage == nil {
            return imageError ?? "采购单图片加载失败，请重新加载"
        }
        return nil
    }

    private var canCopyImage: Bool {
        copyImageHint == nil && previewImage != nil
    }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "复制采购信息",
            subtitle: "\(detail.orderNo) · \(detail.supplier.label)",
            maxContentHeight: 640,
            maxSheetHeight: 840
        ) {
            dismiss()
        } content: {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                if let notice {
                    SalesOrderFormNotice(style: .success, message: notice)
                }

                SalesOrderFormSection(title: "采购信息文本") {
                    Text(copyText)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.ink)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(AppSpacing.md)
                        .background(
                            AppColor.tile,
                            in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                        )
                }

                SalesOrderFormSection(title: "采购单图片") {
                    if let draft {
                        HStack(spacing: AppSpacing.xs) {
                            PurchaseOrderMicroTag(
                                title: isDraftCurrent ? "待确认" : "已过期",
                                style: isDraftCurrent ? .brand : .danger
                            )
                            Text("版本 v\(draft.orderVersion)")
                                .font(AppTypography.caption.monospacedDigit())
                                .foregroundStyle(AppColor.titanium)
                            Spacer(minLength: 0)
                        }
                    }

                    if let image = previewImage {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(AppColor.hair, lineWidth: 0.75)
                            }
                            .accessibilityLabel("采购单图片预览")
                    }
                    else {
                        VStack(spacing: AppSpacing.sm) {
                            Image(systemName: "photo.on.rectangle.angled")
                                .font(.system(size: 26, weight: .regular))
                                .foregroundStyle(AppColor.titanium2)
                                .accessibilityHidden(true)
                            Text(copyImageHint ?? "暂无采购单图片")
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.titanium)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, AppSpacing.xl)
                        .padding(.horizontal, AppSpacing.md)
                        .background(
                            AppColor.tile,
                            in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                        )
                    }

                    if previewImage != nil, let copyImageHint {
                        Text(copyImageHint)
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium2Text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
            .padding(.bottom, AppSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
        } footer: {
            QsSheetFooterBar {
                HStack(spacing: AppSpacing.sm) {
                    QsSecondaryButton("复制文本", systemImage: "doc.on.doc") {
                        copyPurchaseText()
                    }
                    .frame(maxWidth: .infinity)

                    QsPrimaryButton("复制图片", systemImage: "photo", isDisabled: !canCopyImage) {
                        copyPurchaseImage()
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.md)
                .padding(.bottom, AppSpacing.sm)
            }
        }
        .onDisappear {
            noticeTask?.cancel()
        }
    }

    private func copyPurchaseText() {
        UIPasteboard.general.string = copyText
        showNotice("采购信息已复制")
        UIAccessibility.post(notification: .announcement, argument: "采购信息已复制")
    }

    private func copyPurchaseImage() {
        guard canCopyImage, let previewImage else {
            showNotice("复制图片失败，请重试")
            return
        }
        UIPasteboard.general.image = previewImage
        showNotice("采购单图片已复制")
        UIAccessibility.post(notification: .announcement, argument: "采购单图片已复制")
    }

    private func showNotice(_ message: String) {
        noticeTask?.cancel()
        notice = message
        noticeTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            if notice == message {
                notice = nil
            }
        }
    }
}
