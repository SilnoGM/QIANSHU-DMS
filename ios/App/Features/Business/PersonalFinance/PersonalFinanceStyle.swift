import DesignSystem
import PersonalFinance
import SwiftUI

extension FundTone {
    /// 资金/流水/提款语义色胶囊样式。
    var tagStyle: SalesOrderTagStyle {
        switch self {
        case .success:
            SalesOrderTagStyle(
                foreground: AppColor.brand,
                background: AppColor.brandWash,
                border: AppColor.brandBorder
            )
        case .warning:
            SalesOrderTagStyle(
                foreground: AppColor.warning,
                background: AppColor.warningWash,
                border: AppColor.warningBorder
            )
        case .danger:
            SalesOrderTagStyle(
                foreground: AppColor.destructive,
                background: AppColor.destructiveWash,
                border: AppColor.destructiveBorder
            )
        case .accent:
            SalesOrderTagStyle(
                foreground: AppColor.accentViolet,
                background: AppColor.accentVioletWash,
                border: AppColor.accentVioletBorder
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

extension FundWithdrawalStatus {
    /// 提款状态胶囊样式。
    var tagStyle: SalesOrderTagStyle {
        tone.tagStyle
    }
}
