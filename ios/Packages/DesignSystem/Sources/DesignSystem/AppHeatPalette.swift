import SwiftUI

/// 出单日历热力档位：无出单与低/中/高/金四档。
public enum AppHeatLevel: Sendable, CaseIterable {
    case none
    case low
    case mid
    case high
    case gold
}

/// 单个热力档位对应的格子表面、描边与金额前景色。
public struct AppHeatStyle: Sendable {
    public let background: Color
    public let border: Color
    public let amountForeground: Color

    public init(background: Color, border: Color, amountForeground: Color) {
        self.background = background
        self.border = border
        self.amountForeground = amountForeground
    }
}

/// 出单日历热力配色表。
///
/// 业务视图只按 `AppHeatLevel` 取样式，不直接写色值；档位阈值由业务领域层
/// （运营/管理两套金额区间）决定，这里只负责视觉令牌映射。
public enum AppHeatPalette {
    /// 按档位返回完整热力样式。
    public static func style(for level: AppHeatLevel) -> AppHeatStyle {
        switch level {
        case .none:
            AppHeatStyle(
                background: AppColor.heatNone,
                border: AppColor.heatNoneBorder,
                amountForeground: AppColor.ink
            )
        case .low:
            AppHeatStyle(
                background: AppColor.heatLow,
                border: AppColor.heatLowBorder,
                amountForeground: AppColor.ink
            )
        case .mid:
            AppHeatStyle(
                background: AppColor.heatMid,
                border: AppColor.heatMidBorder,
                amountForeground: AppColor.ink
            )
        case .high:
            AppHeatStyle(
                background: AppColor.heatHigh,
                border: AppColor.heatHighBorder,
                amountForeground: AppColor.ink
            )
        case .gold:
            AppHeatStyle(
                background: AppColor.heatGold,
                border: AppColor.heatGoldBorder,
                amountForeground: AppColor.heatGoldForeground
            )
        }
    }
}
