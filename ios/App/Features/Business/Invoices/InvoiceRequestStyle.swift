import DesignSystem
import InvoiceRequests
import SwiftUI

extension InvoiceRequestTone {
    /// 状态胶囊样式：审核中/已通知开票琥珀、已开出/已结算品牌绿、已退回危险红、已取消中性。
    var tagStyle: SalesOrderTagStyle {
        switch self {
        case .warning:
            SalesOrderTagStyle(
                foreground: AppColor.warning,
                background: AppColor.warningWash,
                border: AppColor.warningBorder
            )
        case .success:
            SalesOrderTagStyle(
                foreground: AppColor.brand,
                background: AppColor.brandWash,
                border: AppColor.brandBorder
            )
        case .danger:
            SalesOrderTagStyle(
                foreground: AppColor.destructive,
                background: AppColor.destructiveWash,
                border: AppColor.destructiveBorder
            )
        case .neutral:
            SalesOrderTagStyle(
                foreground: AppColor.titanium,
                background: AppColor.titanium2.opacity(0.16),
                border: AppColor.hair
            )
        }
    }
}

extension InvoiceRequestStatus {
    /// 状态胶囊样式快捷入口。
    var tagStyle: SalesOrderTagStyle {
        tone.tagStyle
    }
}

/// 开票记录/详情共用的小节标题（与销售订单表单分组标题视觉一致）。
struct InvoiceRequestSectionTitle: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(AppColor.titanium)
            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium2Text)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 12)
    }
}
