import SwiftUI
import UIKit

/// 千树 DMS iOS 语义颜色令牌。
///
/// 视觉规则来自外部 DESIGN.md（亮色为原值，暗色为同视觉语言派生值）：
/// 页面背景统一使用 air mesh，内容卡使用近不透明 `surface`，文字使用 `ink` /
/// `titanium`；`jade` 只表达正向数据，`ember` 只表达错误与危险操作。
/// 业务 View 只消费这里的语义色，不直接写 hex、`Color(red:green:blue:)` 或 `UIColor` 常量。
public enum AppColor {
    // MARK: - 空气背景

    /// 页面空气底基准色：亮色 `#F3F4F6`，暗色 `#0E0F12`；不是纯白，也不是平灰。
    public static let air = dynamicColor(light: 0xF3F4F6, dark: 0x0E0F12)

    /// air mesh 冷色控制点：亮色 `#E4ECF4`，暗色 `#101923`。
    public static let airIce = dynamicColor(light: 0xE4ECF4, dark: 0x101923)

    /// air mesh 暖侧控制点：亮色 `#F1EEEA`，暗色 `#171614`。
    public static let airSilver = dynamicColor(light: 0xF1EEEA, dark: 0x171614)

    /// air mesh 低角控制点：亮色 `#E3F0EA`，暗色 `#0F1B16`。
    public static let airMint = dynamicColor(light: 0xE3F0EA, dark: 0x0F1B16)

    // MARK: - 内容表面

    /// 内容卡片表面：亮色 `#FFFFFF @ 0.90`，暗色 `#1C1C1E @ 0.90`；卡片永远不做玻璃。
    public static let surface = dynamicColor(light: 0xFFFFFF, lightAlpha: 0.90, dark: 0x1C1C1E, darkAlpha: 0.90)

    /// 卡片内嵌块、图标槽、输入框与图表井的表面：亮色 `#F4F4F6`，暗色 `#2C2C2E`。
    public static let tile = dynamicColor(light: 0xF4F4F6, dark: 0x2C2C2E)

    // MARK: - 文字与线条

    /// 标题、正文、数字与图表主线：亮色 `#111114`，暗色 `#F5F5F7`。
    public static let ink = dynamicColor(light: 0x111114, dark: 0xF5F5F7)

    /// 次级文字、说明与未选中标签：亮色 `#63636A`，暗色 `#A1A1A8`。
    public static let titanium = dynamicColor(light: 0x63636A, dark: 0xA1A1A8)

    /// 禁用态与装饰性弱图标：亮色 `#9C9CA3`，暗色 `#7E7E86`；不承载正常字号关键信息。
    public static let titanium2 = dynamicColor(light: 0x9C9CA3, dark: 0x7E7E86)

    /// 正常字号弱元信息（时间戳、占位符）：亮色 `#6E6E75`，暗色 `#7E7E86`，满足 4.5:1。
    public static let titanium2Text = dynamicColor(light: 0x6E6E75, dark: 0x7E7E86)

    /// 卡片内 0.5pt 分割线与默认描边：亮色 `#111114 @ 0.07`，暗色 `#FFFFFF @ 0.08`。
    public static let hair = dynamicColor(light: 0x111114, lightAlpha: 0.07, dark: 0xFFFFFF, darkAlpha: 0.08)

    /// 内容卡顶部轮廓光渐变起点：亮色白 0.90，暗色白 0.16。
    public static let rimStart = dynamicColor(light: 0xFFFFFF, lightAlpha: 0.90, dark: 0xFFFFFF, darkAlpha: 0.16)

    /// 内容卡顶部轮廓光渐变终点：亮色白 0.20，暗色白 0.04。
    public static let rimEnd = dynamicColor(light: 0xFFFFFF, lightAlpha: 0.20, dark: 0xFFFFFF, darkAlpha: 0.04)

    /// 内容卡轻阴影：统一黑色 5%，只允许一层，radius 18、y 8。
    public static let cardShadow = Color.black.opacity(0.05)

    // MARK: - 数据与警示

    /// 只表达正向数据：外部原值 `#1A9E6F`，用于图末点、光晕、图标与大号数字。
    public static let jade = dynamicColor(light: 0x1A9E6F, dark: 0x1A9E6F)

    /// 正向变化胶囊底与图表底部渐变：亮色 jade @ 0.11，暗色 jade @ 0.16。
    public static let jadeWash = dynamicColor(light: 0x1A9E6F, lightAlpha: 0.11, dark: 0x1A9E6F, darkAlpha: 0.16)

    /// 小字号正向文字：亮色 `#157A56`（air 上 4.83:1），暗色 `#1A9E6F`。
    public static let jadeText = dynamicColor(light: 0x157A56, dark: 0x1A9E6F)

    /// 错误、危险与破坏性操作图形：亮色 `#D9480F`，暗色 `#FF6B3D`；不用于装饰。
    public static let ember = dynamicColor(light: 0xD9480F, dark: 0xFF6B3D)

    /// 小字号错误文案：亮色 `#C2410C`（air 上 4.71:1），暗色 `#FF6B3D`。
    public static let emberText = dynamicColor(light: 0xC2410C, dark: 0xFF6B3D)

    /// 语义错误色别名，指向可访问的 ember 文本色，供既有组件迁移使用。
    public static let error = emberText

    /// 语义成功色别名，指向 jade。
    public static let success = jade

    /// 业务状态最小扩展：警告色仅用于小面积状态文字/图标，不用于控件、图表与背景。
    public static let warning = Color(uiColor: .systemOrange)

    /// 业务状态最小扩展：信息色仅用于小面积状态文字/图标，不用于控件、图表与背景。
    public static let info = Color(uiColor: .systemBlue)

    // MARK: - 玻璃与品牌

    /// ink 玻璃主操作的烟墨 tint：亮暗统一 `#111114 @ 0.86`，保留玻璃折射与深色观感。
    public static let glassInk = dynamicColor(light: 0x111114, lightAlpha: 0.86, dark: 0x111114, darkAlpha: 0.86)

    /// Reduce Transparency 下 ink 主操作的实心回退底色：亮暗统一 `#111114`。
    public static let glassInkSolid = Color(uiColor: UIColor(red: 0x11 / 255.0, green: 0x11 / 255.0, blue: 0x14 / 255.0, alpha: 1))

    /// ink 玻璃主操作上的固定白色前景（外部规范 ink glass + white label）。
    public static let onGlassInk = Color.white

    /// ink 填充/选中胶囊上的前景色：亮色白，暗色 `#111114`。
    public static let onInk = dynamicColor(light: 0xFFFFFF, dark: 0x111114)

    /// 品牌绿：仅用于 BrandMark / AppIcon 等品牌资产引用，不参与控件、链接、选中态与头像。
    public static let brand = dynamicColor(light: 0x008236, dark: 0x30D158)

    /// 生成随系统外观解析的动态颜色。
    private static func dynamicColor(
        light: UInt32,
        lightAlpha: CGFloat = 1,
        dark: UInt32,
        darkAlpha: CGFloat = 1
    ) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            let alpha = traits.userInterfaceStyle == .dark ? darkAlpha : lightAlpha
            return color(hex: hex, alpha: alpha)
        })
    }

    /// 将 0xRRGGBB 十六进制色值转换为 `UIColor`。
    private static func color(hex: UInt32, alpha: CGFloat) -> UIColor {
        UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255.0,
            green: CGFloat((hex >> 8) & 0xFF) / 255.0,
            blue: CGFloat(hex & 0xFF) / 255.0,
            alpha: alpha
        )
    }
}
