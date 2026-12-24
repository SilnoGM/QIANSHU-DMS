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

    /// 校验品牌色仍按原值解析，仅用于品牌资产。
    @Test
    func brandColorResolvesPerAppearance() throws {
        try assertDynamicColor(AppColor.brand, light: (0x00, 0x82, 0x36), dark: (0x30, 0xD1, 0x58))
    }

    /// 校验空气底与文字令牌在亮暗模式下解析为规范约定值。
    @Test
    func airAndInkTokensResolvePerAppearance() throws {
        try assertDynamicColor(AppColor.air, light: (0xF3, 0xF4, 0xF6), dark: (0x0E, 0x0F, 0x12))
        try assertDynamicColor(AppColor.airIce, light: (0xE4, 0xEC, 0xF4), dark: (0x10, 0x19, 0x23))
        try assertDynamicColor(AppColor.airSilver, light: (0xF1, 0xEE, 0xEA), dark: (0x17, 0x16, 0x14))
        try assertDynamicColor(AppColor.airMint, light: (0xE3, 0xF0, 0xEA), dark: (0x0F, 0x1B, 0x16))
        try assertDynamicColor(AppColor.ink, light: (0x11, 0x11, 0x14), dark: (0xF5, 0xF5, 0xF7))
        try assertDynamicColor(AppColor.titanium, light: (0x63, 0x63, 0x6A), dark: (0xA1, 0xA1, 0xA8))
        try assertDynamicColor(AppColor.titanium2, light: (0x9C, 0x9C, 0xA3), dark: (0x7E, 0x7E, 0x86))
        try assertDynamicColor(AppColor.titanium2Text, light: (0x6E, 0x6E, 0x75), dark: (0x7E, 0x7E, 0x86))
        try assertDynamicColor(AppColor.tile, light: (0xF4, 0xF4, 0xF6), dark: (0x2C, 0x2C, 0x2E))
    }

    /// 校验内容卡表面与 rim 轮廓光的透明度符合外部规范。
    @Test
    func surfaceAndRimUseExpectedAlpha() throws {
        let surfaceLight = UIColor(AppColor.surface)
            .resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        let surfaceDark = UIColor(AppColor.surface)
            .resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
        try assertColor(surfaceLight, red: 0xFF, green: 0xFF, blue: 0xFF, alpha: 0.90)
        try assertColor(surfaceDark, red: 0x1C, green: 0x1C, blue: 0x1E, alpha: 0.90)

        let rimStartLight = UIColor(AppColor.rimStart)
            .resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        let rimEndLight = UIColor(AppColor.rimEnd)
            .resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        try assertColor(rimStartLight, red: 0xFF, green: 0xFF, blue: 0xFF, alpha: 0.90)
        try assertColor(rimEndLight, red: 0xFF, green: 0xFF, blue: 0xFF, alpha: 0.20)

        let glassLight = UIColor(AppColor.glassInk)
            .resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        let glassDark = UIColor(AppColor.glassInk)
            .resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
        try assertColor(glassLight, red: 0x11, green: 0x11, blue: 0x14, alpha: 0.86)
        try assertColor(glassDark, red: 0x11, green: 0x11, blue: 0x14, alpha: 0.86)
    }

    /// 校验 jade、ember 与其小字号可访问文本变体。
    @Test
    func dataAndAlertTokensResolvePerAppearance() throws {
        try assertDynamicColor(AppColor.jade, light: (0x1A, 0x9E, 0x6F), dark: (0x1A, 0x9E, 0x6F))
        try assertDynamicColor(AppColor.jadeText, light: (0x15, 0x7A, 0x56), dark: (0x1A, 0x9E, 0x6F))
        try assertDynamicColor(AppColor.ember, light: (0xD9, 0x48, 0x0F), dark: (0xFF, 0x6B, 0x3D))
        try assertDynamicColor(AppColor.emberText, light: (0xC2, 0x41, 0x0C), dark: (0xFF, 0x6B, 0x3D))
        try assertDynamicColor(AppColor.onInk, light: (0xFF, 0xFF, 0xFF), dark: (0x11, 0x11, 0x14))
    }

    /// 正常字号文字令牌在亮暗空气底上必须满足 4.5:1 对比度。
    @Test
    func textTokensMeetContrastOnAir() throws {
        for style in [UIUserInterfaceStyle.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            let background = resolvedRGB(AppColor.air, traits: traits)
            let textTokens: [(String, Color)] = [
                ("ink", AppColor.ink),
                ("titanium", AppColor.titanium),
                ("titanium2Text", AppColor.titanium2Text),
                ("jadeText", AppColor.jadeText),
                ("emberText", AppColor.emberText),
            ]
            for (name, token) in textTokens {
                let foreground = resolvedRGB(token, traits: traits)
                let ratio = contrastRatio(foreground, background)
                #expect(ratio >= 4.5, "\(name) on air in \(style == .dark ? "dark" : "light") = \(ratio)")
            }
        }
    }

    private func assertDynamicColor(
        _ color: Color,
        light: (UInt8, UInt8, UInt8),
        dark: (UInt8, UInt8, UInt8),
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        let lightColor = UIColor(color)
            .resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        let darkColor = UIColor(color)
            .resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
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
        let resolved = UIColor(color).resolvedColor(with: traits)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        #expect(resolved.getRed(&red, green: &green, blue: &blue, alpha: &alpha))
        return (red, green, blue)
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
