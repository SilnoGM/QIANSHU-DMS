import SwiftUI
import UIKit

/// 千树 DMS iOS 语义颜色令牌。
///
/// 视觉语言延续 air mesh + Liquid Glass 内容/控制分层；品牌绿对齐 Web 主色
/// `#008236`（暗色使用对比度更高的 `#30D158`），用于主操作、选中态、链接、头像、图标与标签；
/// 红/琥珀/天蓝标签对齐 Web `status-tag-tone` 的 destructive / amber / sky token。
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

    /// 正常字号弱元信息（时间戳、占位符）：亮色 `#6E6E75`，暗色 `#8A8A92`，在空气底与卡片上满足 4.5:1。
    public static let titanium2Text = dynamicColor(light: 0x6E6E75, dark: 0x8A8A92)

    /// 卡片内 0.5pt 分割线与默认描边：亮色 `#111114 @ 0.07`，暗色 `#FFFFFF @ 0.08`。
    public static let hair = dynamicColor(light: 0x111114, lightAlpha: 0.07, dark: 0xFFFFFF, darkAlpha: 0.08)

    /// 内容卡顶部轮廓光渐变起点：亮色白 0.90，暗色白 0.16。
    public static let rimStart = dynamicColor(light: 0xFFFFFF, lightAlpha: 0.90, dark: 0xFFFFFF, darkAlpha: 0.16)

    /// 内容卡顶部轮廓光渐变终点：亮色白 0.20，暗色白 0.04。
    public static let rimEnd = dynamicColor(light: 0xFFFFFF, lightAlpha: 0.20, dark: 0xFFFFFF, darkAlpha: 0.04)

    /// 内容卡轻阴影：统一黑色 5%，只允许一层，radius 18、y 8。
    public static let cardShadow = Color.black.opacity(0.05)

    // MARK: - 品牌绿与主操作

    /// 品牌绿：对齐 Web 主色 `#008236`，暗色使用对比度更高的 `#30D158`。
    /// 用于主按钮、选中态、链接、头像、图标与成功标签。
    public static let brand = dynamicColor(light: 0x008236, dark: 0x30D158)

    /// 品牌绿填充上的前景色：亮色白，暗色黑，保证主按钮对比度。
    public static let onBrand = dynamicColor(light: 0xFFFFFF, dark: 0x000000)

    /// 品牌绿标签底色（对齐 Web `bg-primary/10`）。
    public static let brandWash = dynamicColor(light: 0x008236, lightAlpha: 0.10, dark: 0x30D158, darkAlpha: 0.16)

    /// 品牌绿标签描边（对齐 Web `border-primary/35`）。
    public static let brandBorder = dynamicColor(light: 0x008236, lightAlpha: 0.35, dark: 0x30D158, darkAlpha: 0.35)

    // MARK: - Web 语义色（status-tag-tone）

    /// Web 危险红（`--destructive`）：亮色 `#E7000B`，暗色 `#FF6467`；用于错误文案、危险图标与红标签。
    public static let destructive = dynamicColor(light: 0xE7000B, dark: 0xFF6467)

    /// 危险标签底色（对齐 Web `bg-destructive/10`）。
    public static let destructiveWash = dynamicColor(light: 0xE7000B, lightAlpha: 0.10, dark: 0xFF6467, darkAlpha: 0.10)

    /// 危险标签描边（对齐 Web `border-destructive/35`）。
    public static let destructiveBorder = dynamicColor(light: 0xE7000B, lightAlpha: 0.35, dark: 0xFF6467, darkAlpha: 0.35)

    /// 危险按钮填充：亮色 Web 红 `#E7000B`，暗色对齐 Web `dark:bg-destructive/60`（`#FF6467 @ 0.60`）。
    public static let destructiveButtonFill = dynamicColor(
        light: 0xE7000B,
        dark: 0xFF6467,
        darkAlpha: 0.60
    )

    /// 危险按钮上的白色前景。
    public static let onDestructive = Color.white

    /// Web 琥珀警示文字（amber-700 / dark:amber-300）：亮色 `#B75000`，暗色 `#FFD236`。
    public static let warning = dynamicColor(light: 0xB75000, dark: 0xFFD236)

    /// Web 琥珀填充（amber-500）：`#F99C00`，用于标签底色/描边与实心环境胶囊。
    public static let warningFill = dynamicColor(light: 0xF99C00, dark: 0xF99C00)

    /// 警示标签底色（对齐 Web `bg-amber-500/10`）。
    public static let warningWash = dynamicColor(light: 0xF99C00, lightAlpha: 0.10, dark: 0xF99C00, darkAlpha: 0.10)

    /// 警示标签描边（对齐 Web `border-amber-500/35`）。
    public static let warningBorder = dynamicColor(light: 0xF99C00, lightAlpha: 0.35, dark: 0xF99C00, darkAlpha: 0.35)

    /// 琥珀实心填充上的深色前景。
    public static let onWarningFill = fixedColor(0x111114)

    /// Web 天蓝信息文字（sky-700 / dark:sky-300）：亮色 `#0069A4`，暗色 `#77D4FF`。
    public static let info = dynamicColor(light: 0x0069A4, dark: 0x77D4FF)

    /// Web 天蓝填充（sky-500）：`#00A5EF`，用于标签底色/描边与实心环境胶囊。
    public static let infoFill = dynamicColor(light: 0x00A5EF, dark: 0x00A5EF)

    /// 信息标签底色（对齐 Web `bg-sky-500/10`）。
    public static let infoWash = dynamicColor(light: 0x00A5EF, lightAlpha: 0.10, dark: 0x00A5EF, darkAlpha: 0.10)

    /// 信息标签描边（对齐 Web `border-sky-500/35`）。
    public static let infoBorder = dynamicColor(light: 0x00A5EF, lightAlpha: 0.35, dark: 0x00A5EF, darkAlpha: 0.35)

    /// 天蓝实心填充上的深色前景。
    public static let onInfoFill = fixedColor(0x111114)

    /// 语义错误色别名，指向 Web 危险红。
    public static let error = destructive

    /// 语义成功色别名，指向品牌绿。
    public static let success = brand

    // MARK: - 公告主题与首页数据可视化

    /// 公告紫色主题：亮色 `#6D28D9`，暗色 `#A78BFA`；只用于小面积主题强调，不铺整卡背景。
    public static let accentViolet = dynamicColor(light: 0x6D28D9, dark: 0xA78BFA)

    /// 公告紫色主题浅底（对齐语义色 10% wash）。
    public static let accentVioletWash = dynamicColor(
        light: 0x6D28D9,
        lightAlpha: 0.10,
        dark: 0xA78BFA,
        darkAlpha: 0.16
    )

    /// 公告紫色主题描边（对齐语义色 35% border）。
    public static let accentVioletBorder = dynamicColor(
        light: 0x6D28D9,
        lightAlpha: 0.35,
        dark: 0xA78BFA,
        darkAlpha: 0.35
    )

    /// 出单日历热力「无」档背景：对齐 Web 白格，暗色使用接近 tile 的中性表面。
    public static let heatNone = dynamicColor(light: 0xFFFFFF, dark: 0x242428)

    /// 出单日历热力「无」档描边。
    public static let heatNoneBorder = dynamicColor(light: 0xE8EBE9, dark: 0x3A3A3F)

    /// 出单日历热力「低」档背景（红）。
    public static let heatLow = dynamicColor(light: 0xFEF2F2, dark: 0x3A1D1F)

    /// 出单日历热力「低」档描边。
    public static let heatLowBorder = dynamicColor(light: 0xFECACA, dark: 0x7F2A2E)

    /// 出单日历热力「中」档背景（琥珀）。
    public static let heatMid = dynamicColor(light: 0xFFFBEB, dark: 0x3A2E16)

    /// 出单日历热力「中」档描边。
    public static let heatMidBorder = dynamicColor(light: 0xFDE68A, dark: 0x7A5B1A)

    /// 出单日历热力「高」档背景（绿）。
    public static let heatHigh = dynamicColor(light: 0xD9F1E2, dark: 0x163A2A)

    /// 出单日历热力「高」档描边。
    public static let heatHighBorder = dynamicColor(light: 0xA9D8BD, dark: 0x2F6B4F)

    /// 出单日历热力「金」档背景（暖金）。
    public static let heatGold = dynamicColor(light: 0xFEF3C7, dark: 0x3D3116)

    /// 出单日历热力「金」档描边。
    public static let heatGoldBorder = dynamicColor(light: 0xFBBF24, dark: 0xB88A22)

    /// 出单日历热力「金」档金额前景：亮色 `#A16207` 在 `#FEF3C7` 上约 5:1。
    public static let heatGoldForeground = dynamicColor(light: 0xA16207, dark: 0xFCD34D)

    /// 业绩排行榜领奖台金档强调色（第一名环与名次徽标）。
    public static let podiumGold = dynamicColor(light: 0xD97706, dark: 0xFBBF24)

    /// 业绩排行榜领奖台银档强调色（第二名）。
    public static let podiumSilver = dynamicColor(light: 0x64748B, dark: 0xCBD5E1)

    /// 业绩排行榜领奖台铜档强调色（第三名）：偏棕铜色，避免与金档同属橙色系。
    public static let podiumBronze = dynamicColor(light: 0xA0622D, dark: 0xE0A97B)

    /// 领奖台奖牌内盘与第一名背光柔光使用的金档浅底。
    public static let podiumGoldWash = dynamicColor(
        light: 0xD97706,
        lightAlpha: 0.14,
        dark: 0xFBBF24,
        darkAlpha: 0.18
    )

    /// 领奖台奖牌内盘使用的银档浅底。
    public static let podiumSilverWash = dynamicColor(
        light: 0x64748B,
        lightAlpha: 0.12,
        dark: 0xCBD5E1,
        darkAlpha: 0.16
    )

    /// 领奖台奖牌内盘使用的铜档浅底。
    public static let podiumBronzeWash = dynamicColor(
        light: 0xA0622D,
        lightAlpha: 0.14,
        dark: 0xE0A97B,
        darkAlpha: 0.16
    )

    /// 领奖台金档姓名首字与第一名金额前景：比环色更深，满足小字号对比度。
    public static let podiumGoldForeground = dynamicColor(light: 0xA16207, dark: 0xFCD34D)

    /// 领奖台银档姓名首字前景。
    public static let podiumSilverForeground = dynamicColor(light: 0x475569, dark: 0xCBD5E1)

    /// 领奖台铜档姓名首字前景。
    public static let podiumBronzeForeground = dynamicColor(light: 0x7C4A24, dark: 0xF0B78A)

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

    /// 生成不随外观变化、无透明度的固定颜色。
    private static func fixedColor(_ hex: UInt32) -> Color {
        Color(uiColor: color(hex: hex, alpha: 1))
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
