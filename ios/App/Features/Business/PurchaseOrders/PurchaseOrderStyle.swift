import DesignSystem
import PurchaseOrders
import SwiftUI

/// 采购订单语义色与标签样式映射。
extension PurchaseOrderTone {
    var foreground: Color {
        switch self {
        case .success: AppColor.brand
        case .warning: AppColor.warning
        case .info: AppColor.info
        case .danger: AppColor.destructive
        case .neutral: AppColor.titanium
        }
    }

    var dot: Color {
        switch self {
        case .success: AppColor.brand
        case .warning: AppColor.warningFill
        case .info: AppColor.infoFill
        case .danger: AppColor.destructive
        case .neutral: AppColor.titanium2
        }
    }

    var background: Color {
        switch self {
        case .success: AppColor.brandWash
        case .warning: AppColor.warningWash
        case .info: AppColor.infoWash
        case .danger: AppColor.destructiveWash
        case .neutral: AppColor.titanium2.opacity(0.16)
        }
    }

    var border: Color {
        switch self {
        case .success: AppColor.brandBorder
        case .warning: AppColor.warningBorder
        case .info: AppColor.infoBorder
        case .danger: AppColor.destructiveBorder
        case .neutral: AppColor.hair
        }
    }
}

/// 采购订单标签配色（样式与销售订单微标签一致）。
struct PurchaseOrderTagStyle {
    let foreground: Color
    let background: Color
    let border: Color

    init(tone: PurchaseOrderTone) {
        foreground = tone.foreground
        background = tone.background
        border = tone.border
    }

    static let warning = PurchaseOrderTagStyle(tone: .warning)
    static let info = PurchaseOrderTagStyle(tone: .info)
    static let brand = PurchaseOrderTagStyle(tone: .success)
    static let danger = PurchaseOrderTagStyle(tone: .danger)
    static let neutral = PurchaseOrderTagStyle(tone: .neutral)
}

/// 采购订单核心状态胶囊：带 6pt 圆点的全圆角胶囊。
struct PurchaseOrderStatusBadge: View {
    let title: String
    let tone: PurchaseOrderTone

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(tone.dot)
                .frame(width: 6, height: 6)
            Text(title)
                .font(AppTypography.caption.weight(.medium))
                .foregroundStyle(tone.foreground)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(tone.background, in: Capsule())
        .overlay {
            Capsule()
                .strokeBorder(tone.border, lineWidth: 0.75)
        }
        .fixedSize()
        .accessibilityLabel(title)
    }
}

/// 采购订单微标签：圆角矩形、无圆点。
struct PurchaseOrderMicroTag: View {
    let title: String
    let style: PurchaseOrderTagStyle

    var body: some View {
        Text(title)
            .font(AppTypography.captionSmall.weight(.medium))
            .foregroundStyle(style.foreground)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .frame(height: 22)
            .background(
                style.background,
                in: RoundedRectangle(cornerRadius: AppRadius.small, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.small, style: .continuous)
                    .strokeBorder(style.border, lineWidth: 0.75)
            }
            .fixedSize()
            .accessibilityLabel(title)
    }
}

/// 采购订单列表/详情产品主图缩略图：会话缓存加载，失败展示占位。
struct PurchaseOrderPreviewImageView: View {
    let orderID: String
    let lineID: String
    let mediaID: String
    let store: PurchaseOrderImageStore

    var body: some View {
        ZStack {
            AppColor.surface

            if let image = store.image(orderID: orderID, lineID: lineID, mediaID: mediaID) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
            }
            else if store.didFail(orderID: orderID, lineID: lineID, mediaID: mediaID) {
                Image(systemName: "photo")
                    .font(.system(size: 12, weight: .regular))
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
        .task(id: "\(orderID)-\(lineID)-\(mediaID)") {
            _ = await store.loadImage(orderID: orderID, lineID: lineID, mediaID: mediaID)
        }
    }
}
