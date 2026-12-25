import DesignSystem
import SwiftUI
import Testing
import UIKit

@Suite("DesignSystem 令牌")
@MainActor
struct DesignSystemTests {
    /// 校验间距、同心圆角与控件尺寸与 iOS 界面设计规范一致。
    @Test
    func layoutTokensMatchGuidelines() {
        #expect(AppSpacing.xs == 4)
        #expect(AppSpacing.sm == 8)
        #expect(AppSpacing.md == 12)
        #expect(AppSpacing.lg == 16)
        #expect(AppSpacing.xl == 24)
        #expect(AppSpacing.xxl == 32)
        #expect(AppSpacing.pageHorizontal == 16)
        #expect(AppSpacing.cardPaddingCompact == 14)
        #expect(AppSpacing.cardPaddingHero == 20)
        #expect(AppSpacing.cardPaddingForm == 28)
        #expect(AppSpacing.cardGap == 12)
        #expect(AppSpacing.sectionGap == 28)
        #expect(AppRadius.small == 8)
        #expect(AppRadius.control == 12)
        #expect(AppRadius.card == 26)
        #expect(AppRadius.cardHero == 28)
        #expect(AppRadius.innerTile == 12)
        #expect(AppRadius.innerTileLarge == 16)
        #expect(AppRadius.iconWell == 9)
        #expect(AppControlSize.primaryButtonHeight == 54)
        #expect(AppControlSize.secondaryButtonHeight == 52)
        #expect(AppControlSize.inputHeight == 50)
        #expect(AppControlSize.compactHeight == 44)
        #expect(AppControlSize.minimumTouchTarget == 44)
        #expect(AppControlSize.glassCircle == 44)
        #expect(AppControlSize.segmentHeight == 40)
        #expect(AppControlSize.settingsRowHeight == 56)
        #expect(AppControlSize.iconWell == 32)
        #expect(AppControlSize.glassOrb == 64)
    }

    /// 校验品牌绿主按钮的前景与背景在亮暗模式下都保持可读。
    @Test
    func brandColorResolvesPerAppearance() throws {
        try assertDynamicColor(AppColor.brand, light: (0x00, 0x82, 0x36), dark: (0x30, 0xD1, 0x58))
        try assertDynamicColor(AppColor.onBrand, light: (0xFF, 0xFF, 0xFF), dark: (0x00, 0x00, 0x00))
    }

    /// 校验空气底、文字与表面令牌在亮暗模式下解析为规范约定值。
    @Test
    func airAndInkTokensResolvePerAppearance() throws {
        try assertDynamicColor(AppColor.air, light: (0xF3, 0xF4, 0xF6), dark: (0x0E, 0x0F, 0x12))
        try assertDynamicColor(AppColor.airIce, light: (0xE4, 0xEC, 0xF4), dark: (0x10, 0x19, 0x23))
        try assertDynamicColor(AppColor.airSilver, light: (0xF1, 0xEE, 0xEA), dark: (0x17, 0x16, 0x14))
        try assertDynamicColor(AppColor.airMint, light: (0xE3, 0xF0, 0xEA), dark: (0x0F, 0x1B, 0x16))
        try assertDynamicColor(AppColor.ink, light: (0x11, 0x11, 0x14), dark: (0xF5, 0xF5, 0xF7))
        try assertDynamicColor(AppColor.titanium, light: (0x63, 0x63, 0x6A), dark: (0xA1, 0xA1, 0xA8))
        try assertDynamicColor(AppColor.titanium2, light: (0x9C, 0x9C, 0xA3), dark: (0x7E, 0x7E, 0x86))
        try assertDynamicColor(AppColor.titanium2Text, light: (0x6E, 0x6E, 0x75), dark: (0x8A, 0x8A, 0x92))
        try assertDynamicColor(AppColor.tile, light: (0xF4, 0xF4, 0xF6), dark: (0x2C, 0x2C, 0x2E))
    }

    /// 校验内容卡表面与 rim 轮廓光的透明度符合规范。
    @Test
    func surfaceAndRimUseExpectedAlpha() throws {
        let surfaceLight = resolved(AppColor.surface, style: .light)
        let surfaceDark = resolved(AppColor.surface, style: .dark)
        try assertColor(surfaceLight, red: 0xFF, green: 0xFF, blue: 0xFF, alpha: 0.90)
        try assertColor(surfaceDark, red: 0x1C, green: 0x1C, blue: 0x1E, alpha: 0.90)

        let rimStartLight = resolved(AppColor.rimStart, style: .light)
        let rimEndLight = resolved(AppColor.rimEnd, style: .light)
        try assertColor(rimStartLight, red: 0xFF, green: 0xFF, blue: 0xFF, alpha: 0.90)
        try assertColor(rimEndLight, red: 0xFF, green: 0xFF, blue: 0xFF, alpha: 0.20)
    }

    /// 校验 Web 对齐的红/琥珀/天蓝语义色与危险按钮填充值。
    @Test
    func webSemanticTokensResolvePerAppearance() throws {
        try assertDynamicColor(AppColor.destructive, light: (0xE7, 0x00, 0x0B), dark: (0xFF, 0x64, 0x67))
        try assertDynamicColor(AppColor.warning, light: (0xB7, 0x50, 0x00), dark: (0xFF, 0xD2, 0x36))
        try assertDynamicColor(AppColor.warningFill, light: (0xF9, 0x9C, 0x00), dark: (0xF9, 0x9C, 0x00))
        try assertDynamicColor(AppColor.info, light: (0x00, 0x69, 0xA4), dark: (0x77, 0xD4, 0xFF))
        try assertDynamicColor(AppColor.infoFill, light: (0x00, 0xA5, 0xEF), dark: (0x00, 0xA5, 0xEF))
        try assertDynamicColor(AppColor.onDestructive, light: (0xFF, 0xFF, 0xFF), dark: (0xFF, 0xFF, 0xFF))
        try assertDynamicColor(AppColor.onWarningFill, light: (0x11, 0x11, 0x14), dark: (0x11, 0x11, 0x14))
        try assertDynamicColor(AppColor.onInfoFill, light: (0x11, 0x11, 0x14), dark: (0x11, 0x11, 0x14))

        let fillLight = resolved(AppColor.destructiveButtonFill, style: .light)
        let fillDark = resolved(AppColor.destructiveButtonFill, style: .dark)
        try assertColor(fillLight, red: 0xE7, green: 0x00, blue: 0x0B, alpha: 1)
        try assertColor(fillDark, red: 0xFF, green: 0x64, blue: 0x67, alpha: 0.60)
    }

    /// 正常字号正文令牌在亮暗空气底上必须满足 4.5:1 对比度。
    @Test
    func textTokensMeetContrastOnAir() throws {
        for style in [UIUserInterfaceStyle.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            let background = resolvedRGB(AppColor.air, traits: traits)
            let textTokens: [(String, Color)] = [
                ("ink", AppColor.ink),
                ("titanium", AppColor.titanium),
                ("titanium2Text", AppColor.titanium2Text),
            ]
            for (name, token) in textTokens {
                let foreground = resolvedRGB(token, traits: traits)
                let ratio = contrastRatio(foreground, background)
                #expect(ratio >= 4.5, "\(name) on air in \(style == .dark ? "dark" : "light") = \(ratio)")
            }
        }
    }

    /// 品牌绿、Web 红、琥珀与天蓝标签文字在内容卡表面上满足 4.5:1。
    @Test
    func semanticToneTextMeetsContrastOnSurface() throws {
        for style in [UIUserInterfaceStyle.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            let air = resolvedTuple(AppColor.air, traits: traits)
            let surface = resolvedTuple(AppColor.surface, traits: traits)
            let background = composite(surface, over: air)
            let tokens: [(String, Color)] = [
                ("brand", AppColor.brand),
                ("destructive", AppColor.destructive),
                ("warning", AppColor.warning),
                ("info", AppColor.info),
            ]
            for (name, token) in tokens {
                let foreground = resolvedRGB(token, traits: traits)
                let ratio = contrastRatio(foreground, background)
                #expect(ratio >= 4.5, "\(name) on surface in \(style == .dark ? "dark" : "light") = \(ratio)")
            }
        }
    }

    /// 主操作与危险按钮的前景/填充组合满足对比度要求。
    @Test
    func filledButtonsMeetContrast() throws {
        for style in [UIUserInterfaceStyle.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            let brandBackground = resolvedRGB(AppColor.brand, traits: traits)
            let brandForeground = resolvedRGB(AppColor.onBrand, traits: traits)
            #expect(contrastRatio(brandForeground, brandBackground) >= 4.5)

            let air = resolvedTuple(AppColor.air, traits: traits)
            let surface = composite(resolvedTuple(AppColor.surface, traits: traits), over: air)
            let destructiveFill = composite(resolvedTuple(AppColor.destructiveButtonFill, traits: traits), over: surface)
            let destructiveForeground = resolvedRGB(AppColor.onDestructive, traits: traits)
            #expect(contrastRatio(destructiveForeground, destructiveFill) >= 4.5)

            let warningFill = resolvedRGB(AppColor.warningFill, traits: traits)
            let warningForeground = resolvedRGB(AppColor.onWarningFill, traits: traits)
            #expect(contrastRatio(warningForeground, warningFill) >= 4.5)

            let infoFill = resolvedRGB(AppColor.infoFill, traits: traits)
            let infoForeground = resolvedRGB(AppColor.onInfoFill, traits: traits)
            #expect(contrastRatio(infoForeground, infoFill) >= 4.5)
        }
    }

    /// 公告紫与领奖台强调色按约定亮暗值解析。
    @Test
    func homeAccentTokensResolvePerAppearance() throws {
        try assertDynamicColor(AppColor.accentViolet, light: (0x6D, 0x28, 0xD9), dark: (0xA7, 0x8B, 0xFA))
        try assertDynamicColor(AppColor.podiumGold, light: (0xD9, 0x77, 0x06), dark: (0xFB, 0xBF, 0x24))
        try assertDynamicColor(AppColor.podiumSilver, light: (0x64, 0x74, 0x8B), dark: (0xCB, 0xD5, 0xE1))
        try assertDynamicColor(AppColor.podiumBronze, light: (0xA0, 0x62, 0x2D), dark: (0xE0, 0xA9, 0x7B))
    }

    /// 领奖台奖牌浅底与前景色按约定亮暗值解析，前景在卡片表面上满足 4.5:1。
    @Test
    func podiumColorTokensResolveAndMeetContrast() throws {
        try assertColor(
            resolved(AppColor.podiumGoldWash, style: .light),
            red: 0xD9, green: 0x77, blue: 0x06, alpha: 0.14
        )
        try assertColor(
            resolved(AppColor.podiumGoldWash, style: .dark),
            red: 0xFB, green: 0xBF, blue: 0x24, alpha: 0.18
        )
        try assertColor(
            resolved(AppColor.podiumSilverWash, style: .light),
            red: 0x64, green: 0x74, blue: 0x8B, alpha: 0.12
        )
        try assertColor(
            resolved(AppColor.podiumSilverWash, style: .dark),
            red: 0xCB, green: 0xD5, blue: 0xE1, alpha: 0.16
        )
        try assertColor(
            resolved(AppColor.podiumBronzeWash, style: .light),
            red: 0xA0, green: 0x62, blue: 0x2D, alpha: 0.14
        )
        try assertColor(
            resolved(AppColor.podiumBronzeWash, style: .dark),
            red: 0xE0, green: 0xA9, blue: 0x7B, alpha: 0.16
        )

        try assertDynamicColor(AppColor.podiumGoldForeground, light: (0xA1, 0x62, 0x07), dark: (0xFC, 0xD3, 0x4D))
        try assertDynamicColor(AppColor.podiumSilverForeground, light: (0x47, 0x55, 0x69), dark: (0xCB, 0xD5, 0xE1))
        try assertDynamicColor(AppColor.podiumBronzeForeground, light: (0x7C, 0x4A, 0x24), dark: (0xF0, 0xB7, 0x8A))

        for style in [UIUserInterfaceStyle.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            let air = resolvedTuple(AppColor.air, traits: traits)
            let surface = composite(resolvedTuple(AppColor.surface, traits: traits), over: air)
            let foregrounds: [(String, Color)] = [
                ("podiumGoldForeground", AppColor.podiumGoldForeground),
                ("podiumSilverForeground", AppColor.podiumSilverForeground),
                ("podiumBronzeForeground", AppColor.podiumBronzeForeground),
            ]
            for (name, token) in foregrounds {
                let ratio = contrastRatio(resolvedRGB(token, traits: traits), surface)
                #expect(ratio >= 4.5, "\(name) on surface in \(style == .dark ? "dark" : "light") = \(ratio)")
            }
        }
    }

    /// 热力五档按档位映射到表面、描边与金额前景色，金档金额使用深金前景。
    @Test
    func heatPaletteMapsLevelsToTokens() throws {
        #expect(AppHeatLevel.allCases == [.none, .low, .mid, .high, .gold])

        let none = AppHeatPalette.style(for: .none)
        try assertDynamicColor(none.background, light: (0xFF, 0xFF, 0xFF), dark: (0x24, 0x24, 0x28))
        try assertDynamicColor(none.border, light: (0xE8, 0xEB, 0xE9), dark: (0x3A, 0x3A, 0x3F))

        let low = AppHeatPalette.style(for: .low)
        try assertDynamicColor(low.background, light: (0xFE, 0xF2, 0xF2), dark: (0x3A, 0x1D, 0x1F))
        try assertDynamicColor(low.border, light: (0xFE, 0xCA, 0xCA), dark: (0x7F, 0x2A, 0x2E))

        let mid = AppHeatPalette.style(for: .mid)
        try assertDynamicColor(mid.background, light: (0xFF, 0xFB, 0xEB), dark: (0x3A, 0x2E, 0x16))
        try assertDynamicColor(mid.border, light: (0xFD, 0xE6, 0x8A), dark: (0x7A, 0x5B, 0x1A))

        let high = AppHeatPalette.style(for: .high)
        try assertDynamicColor(high.background, light: (0xD9, 0xF1, 0xE2), dark: (0x16, 0x3A, 0x2A))
        try assertDynamicColor(high.border, light: (0xA9, 0xD8, 0xBD), dark: (0x2F, 0x6B, 0x4F))

        let gold = AppHeatPalette.style(for: .gold)
        try assertDynamicColor(gold.background, light: (0xFE, 0xF3, 0xC7), dark: (0x3D, 0x31, 0x16))
        try assertDynamicColor(gold.border, light: (0xFB, 0xBF, 0x24), dark: (0xB8, 0x8A, 0x22))
        try assertDynamicColor(gold.amountForeground, light: (0xA1, 0x62, 0x07), dark: (0xFC, 0xD3, 0x4D))
    }

    private func assertDynamicColor(
        _ color: Color,
        light: (UInt8, UInt8, UInt8),
        dark: (UInt8, UInt8, UInt8),
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        let lightColor = resolved(color, style: .light)
        let darkColor = resolved(color, style: .dark)
        try assertColor(
            lightColor,
            red: light.0, green: light.1, blue: light.2,
            sourceLocation: sourceLocation
        )
        try assertColor(
            darkColor,
            red: dark.0, green: dark.1, blue: dark.2,
            sourceLocation: sourceLocation
        )
    }

    private func resolved(_ color: Color, style: UIUserInterfaceStyle) -> UIColor {
        UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
    }

    private func assertColor(
        _ color: UIColor,
        red: UInt8,
        green: UInt8,
        blue: UInt8,
        alpha: CGFloat = 1,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        var actualRed: CGFloat = 0
        var actualGreen: CGFloat = 0
        var actualBlue: CGFloat = 0
        var actualAlpha: CGFloat = 0
        #expect(color.getRed(&actualRed, green: &actualGreen, blue: &actualBlue, alpha: &actualAlpha))
        #expect(Int((actualRed * 255).rounded()) == Int(red), sourceLocation: sourceLocation)
        #expect(Int((actualGreen * 255).rounded()) == Int(green), sourceLocation: sourceLocation)
        #expect(Int((actualBlue * 255).rounded()) == Int(blue), sourceLocation: sourceLocation)
        #expect(abs(actualAlpha - alpha) < 0.002, sourceLocation: sourceLocation)
    }

    private func resolvedRGB(_ color: Color, traits: UITraitCollection) -> (CGFloat, CGFloat, CGFloat) {
        let tuple = resolvedTuple(color, traits: traits)
        return (tuple.0, tuple.1, tuple.2)
    }

    private func resolvedTuple(
        _ color: Color,
        traits: UITraitCollection
    ) -> (CGFloat, CGFloat, CGFloat, CGFloat) {
        let resolved = UIColor(color).resolvedColor(with: traits)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        #expect(resolved.getRed(&red, green: &green, blue: &blue, alpha: &alpha))
        return (red, green, blue, alpha)
    }

    /// 将半透明前景色叠加到不透明背景上，得到实际显示颜色。
    private func composite(
        _ foreground: (CGFloat, CGFloat, CGFloat, CGFloat),
        over background: (CGFloat, CGFloat, CGFloat, CGFloat)
    ) -> (CGFloat, CGFloat, CGFloat) {
        composite(foreground, over: (background.0, background.1, background.2))
    }

    /// 将半透明前景色叠加到已合成的 RGB 背景上。
    private func composite(
        _ foreground: (CGFloat, CGFloat, CGFloat, CGFloat),
        over background: (CGFloat, CGFloat, CGFloat)
    ) -> (CGFloat, CGFloat, CGFloat) {
        let alpha = foreground.3
        return (
            foreground.0 * alpha + background.0 * (1 - alpha),
            foreground.1 * alpha + background.1 * (1 - alpha),
            foreground.2 * alpha + background.2 * (1 - alpha)
        )
    }

    /// 按 WCAG 相对亮度计算对比度。
    private func contrastRatio(
        _ lhs: (CGFloat, CGFloat, CGFloat),
        _ rhs: (CGFloat, CGFloat, CGFloat)
    ) -> Double {
        let first = relativeLuminance(lhs)
        let second = relativeLuminance(rhs)
        let lighter = max(first, second)
        let darker = min(first, second)
        return (lighter + 0.05) / (darker + 0.05)
    }

    private func relativeLuminance(_ rgb: (CGFloat, CGFloat, CGFloat)) -> Double {
        func linear(_ value: CGFloat) -> Double {
            let component = Double(value)
            return component <= 0.04045
                ? component / 12.92
                : pow((component + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(rgb.0) + 0.7152 * linear(rgb.1) + 0.0722 * linear(rgb.2)
    }
}
