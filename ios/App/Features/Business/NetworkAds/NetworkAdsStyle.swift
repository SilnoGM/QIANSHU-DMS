import DesignSystem
import NetworkAds
import SwiftUI

extension NetworkAdsTone {
    /// 语义色胶囊样式。
    var tagStyle: SalesOrderTagStyle {
        switch self {
        case .success:
            SalesOrderTagStyle(foreground: AppColor.brand, background: AppColor.brandWash, border: AppColor.brandBorder)
        case .warning:
            SalesOrderTagStyle(foreground: AppColor.warning, background: AppColor.warningWash, border: AppColor.warningBorder)
        case .danger:
            SalesOrderTagStyle(foreground: AppColor.destructive, background: AppColor.destructiveWash, border: AppColor.destructiveBorder)
        case .info:
            SalesOrderTagStyle(foreground: AppColor.info, background: AppColor.infoWash, border: AppColor.infoBorder)
        case .neutral:
            SalesOrderTagStyle(
                foreground: AppColor.titanium,
                background: AppColor.titanium2.opacity(0.16),
                border: AppColor.hair
            )
        }
    }

    /// 语义色前景色。
    var foreground: Color {
        switch self {
        case .success: AppColor.brand
        case .warning: AppColor.warning
        case .danger: AppColor.destructive
        case .info: AppColor.info
        case .neutral: AppColor.titanium2Text
        }
    }
}

extension ProxyNodeStatus {
    var tagStyle: SalesOrderTagStyle { tone.tagStyle }
}

extension ProxyNodeRenewalStatus {
    var tagStyle: SalesOrderTagStyle { tone.tagStyle }
}

extension AdvertisingRechargeStatus {
    var tagStyle: SalesOrderTagStyle { tone.tagStyle }
}

extension AdAccountBalanceTier {
    /// 余额文字与进度条共用色。
    var foreground: Color {
        switch self {
        case .healthy: AppColor.brand
        case .warning: AppColor.warning
        case .danger: AppColor.destructive
        case .unknown: AppColor.titanium2Text
        }
    }
}
