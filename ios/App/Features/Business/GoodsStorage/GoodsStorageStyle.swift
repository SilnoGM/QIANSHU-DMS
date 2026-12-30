import DesignSystem
import ShipmentStorage

extension ShipmentStorageTone {
    /// 状态胶囊样式：寄仓中琥珀 / 已预留天蓝 / 已调货品牌绿 / 已作废中性。
    var tagStyle: SalesOrderTagStyle {
        switch self {
        case .warning:
            SalesOrderTagStyle(
                foreground: AppColor.warning,
                background: AppColor.warningWash,
                border: AppColor.warningBorder
            )
        case .info:
            SalesOrderTagStyle(
                foreground: AppColor.info,
                background: AppColor.infoWash,
                border: AppColor.infoBorder
            )
        case .success:
            SalesOrderTagStyle(
                foreground: AppColor.brand,
                background: AppColor.brandWash,
                border: AppColor.brandBorder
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

extension ShipmentStorageLocationScope {
    /// 位置范围标签样式：内地琥珀 / 海外天蓝。
    var tagStyle: SalesOrderTagStyle {
        switch self {
        case .mainland:
            SalesOrderTagStyle(
                foreground: AppColor.warning,
                background: AppColor.warningWash,
                border: AppColor.warningBorder
            )
        case .overseas:
            SalesOrderTagStyle(
                foreground: AppColor.info,
                background: AppColor.infoWash,
                border: AppColor.infoBorder
            )
        }
    }
}
