import SwiftUI
import UIKit

/// 千树 DMS iOS 语义颜色令牌。
///
/// 业务 View 只消费这里的语义色，不直接写 hex、`Color(red:green:blue:)` 或
/// `UIColor` 常量；亮暗色差异统一在本文件随系统外观解析。
public enum AppColor {
    /// 品牌强调色；Light 沿用 Web 主色 `#008236`，Dark 使用对比度更高的系统绿基调 `#30D158`。
    public static let brand = dynamicColor(light: 0x008236, dark: 0x30D158)

    /// 品牌填充上的文字与图标；Light 使用白色，Dark 使用黑色以保证对比度。
    public static let onBrand = dynamicColor(light: 0xFFFFFF, dark: 0x000000)

    /// 页面主背景。
    public static let background = Color(uiColor: .systemBackground)

    /// 次级页面/分组背景。
    public static let secondaryBackground = Color(uiColor: .secondarySystemBackground)

    /// Form 与设置列表常用的分组背景。
    public static let groupedBackground = Color(uiColor: .systemGroupedBackground)

    /// 卡片、输入框等普通表面；避免在内容层叠加多层阴影或玻璃。
    public static let surface = Color(uiColor: .secondarySystemBackground)

    /// 分组页面（`groupedBackground`）上的卡片与输入框表面。
    ///
    /// `secondarySystemBackground` 在亮色下与 `systemGroupedBackground` 同色，
    /// 分组页面必须使用系统分组次级背景，才能保持亮暗外观下卡片与底色可区分。
    public static let groupedSurface = Color(uiColor: .secondarySystemGroupedBackground)

    /// 主文字：标题、正文与关键值。
    public static let textPrimary = Color(uiColor: .label)

    /// 次文字：说明、辅助信息。
    public static let textSecondary = Color(uiColor: .secondaryLabel)

    /// 弱文字：占位符与非关键元信息。
    public static let textTertiary = Color(uiColor: .tertiaryLabel)

    /// 分割线与轻量边框。
    public static let separator = Color(uiColor: .separator)

    /// 错误与危险操作语义色。
    public static let error = Color(uiColor: .systemRed)

    /// 警告与待处理提醒语义色。
    public static let warning = Color(uiColor: .systemOrange)

    /// 成功状态语义色；与 `brand` 语义区分，不因颜色接近而混用。
    public static let success = Color(uiColor: .systemGreen)

    /// 中性信息提示语义色。
    public static let info = Color(uiColor: .systemBlue)

    /// 卡片轻阴影：亮暗外观统一使用低透明度黑色，避免深色模式出现白色泛光。
    public static let cardShadow = Color.black.opacity(0.08)

    private static func dynamicColor(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            color(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }

    private static func color(hex: UInt32) -> UIColor {
        UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255.0,
            green: CGFloat((hex >> 8) & 0xFF) / 255.0,
            blue: CGFloat(hex & 0xFF) / 255.0,
            alpha: 1.0
        )
    }
}
