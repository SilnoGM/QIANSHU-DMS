import DesignSystem
import SalesOrders
import SwiftUI

/// 销售订单语义色与 SF Symbol 映射：领域层只输出语义色，App 层映射到设计系统令牌。
extension SalesOrderTone {
    /// 映射到 `QsStatusTag` 的色调。
    var tagTone: QsStatusTagTone {
        switch self {
        case .success: .success
        case .warning: .warning
        case .info: .info
        case .danger: .danger
        case .neutral: .neutral
        }
    }

    /// 状态徽标文字/圆点色。
    var foreground: Color {
        switch self {
        case .success: AppColor.brand
        case .warning: AppColor.warning
        case .info: AppColor.info
        case .danger: AppColor.destructive
        case .neutral: AppColor.titanium
        }
    }

    /// 状态徽标圆点填充色（与文字色区分，保持 6pt 小圆点柔和）。
    var dot: Color {
        switch self {
        case .success: AppColor.brand
        case .warning: AppColor.warningFill
        case .info: AppColor.infoFill
        case .danger: AppColor.destructive
        case .neutral: AppColor.titanium2
        }
    }

    /// 状态徽标底色。
    var background: Color {
        switch self {
        case .success: AppColor.brandWash
        case .warning: AppColor.warningWash
        case .info: AppColor.infoWash
        case .danger: AppColor.destructiveWash
        case .neutral: AppColor.titanium2.opacity(0.16)
        }
    }

    /// 状态徽标描边色。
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

extension SalesOrderDocumentType {
    /// 单据类型对应的 SF Symbol。
    var systemImage: String {
        switch self {
        case .orderIssuanceVoucher: "doc.text.image"
        case .paymentVoucher: "banknote"
        case .deliveryReceipt: "shippingbox"
        }
    }
}

/// 销售订单主要状态徽标：6pt 圆点 + 语义色文字 + 浅色胶囊（沿用看机预约状态徽标）。
struct SalesOrderStatusBadge: View {
    let title: String
    let tone: SalesOrderTone

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(tone.dot)
                .frame(width: 6, height: 6)
                .accessibilityHidden(true)

            Text(title)
                .font(AppTypography.caption.weight(.semibold))
                .foregroundStyle(tone.foreground)
                .lineLimit(1)
        }
        .padding(.horizontal, AppSpacing.sm)
        .frame(height: 28)
        .background(tone.background, in: Capsule())
        .overlay {
            Capsule()
                .strokeBorder(tone.border, lineWidth: 0.75)
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("状态：\(title)")
    }
}
