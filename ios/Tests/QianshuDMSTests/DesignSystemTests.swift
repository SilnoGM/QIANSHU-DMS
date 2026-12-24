import DesignSystem
import Testing
import UIKit

@Suite("DesignSystem 令牌")
@MainActor
struct DesignSystemTests {
    /// 校验间距、圆角与控件尺寸与 iOS 界面设计规范一致。
    @Test
    func layoutTokensMatchGuidelines() {
        #expect(AppSpacing.xs == 4)
        #expect(AppSpacing.sm == 8)
        #expect(AppSpacing.md == 12)
        #expect(AppSpacing.lg == 16)
        #expect(AppSpacing.xl == 24)
        #expect(AppSpacing.xxl == 32)
        #expect(AppSpacing.pageHorizontal == 16)
        #expect(AppRadius.small == 8)
        #expect(AppRadius.control == 12)
        #expect(AppRadius.card == 16)
        #expect(AppControlSize.primaryButtonHeight == 50)
        #expect(AppControlSize.inputHeight == 50)
        #expect(AppControlSize.compactHeight == 44)
        #expect(AppControlSize.minimumTouchTarget == 44)
    }

    /// 校验品牌色在亮暗模式下分别解析为规范约定的十六进制值。
    @Test
    func brandColorResolvesPerAppearance() throws {
        let light = UIColor(AppColor.brand)
            .resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        let dark = UIColor(AppColor.brand)
            .resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))

        try assertColor(light, red: 0x00, green: 0x82, blue: 0x36)
        try assertColor(dark, red: 0x30, green: 0xD1, blue: 0x58)
    }

    /// 校验品牌填充上的前景色在亮暗模式保持可读对比。
    @Test
    func onBrandColorResolvesPerAppearance() throws {
        let light = UIColor(AppColor.onBrand)
            .resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        let dark = UIColor(AppColor.onBrand)
            .resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))

        try assertColor(light, red: 0xFF, green: 0xFF, blue: 0xFF)
        try assertColor(dark, red: 0x00, green: 0x00, blue: 0x00)
    }

    /// 校验分组页面表面色与系统分组次级背景一致：亮色白卡、暗色深灰卡。
    @Test
    func groupedSurfaceResolvesPerAppearance() throws {
        let light = UIColor(AppColor.groupedSurface)
            .resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        let dark = UIColor(AppColor.groupedSurface)
            .resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))

        try assertColor(light, red: 0xFF, green: 0xFF, blue: 0xFF)
        try assertColor(dark, red: 0x1C, green: 0x1C, blue: 0x1E)
    }

    private func assertColor(
        _ color: UIColor,
        red: UInt8,
        green: UInt8,
        blue: UInt8,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        var actualRed: CGFloat = 0
        var actualGreen: CGFloat = 0
        var actualBlue: CGFloat = 0
        var alpha: CGFloat = 0
        #expect(color.getRed(&actualRed, green: &actualGreen, blue: &actualBlue, alpha: &alpha))
        #expect(Int((actualRed * 255).rounded()) == Int(red), sourceLocation: sourceLocation)
        #expect(Int((actualGreen * 255).rounded()) == Int(green), sourceLocation: sourceLocation)
        #expect(Int((actualBlue * 255).rounded()) == Int(blue), sourceLocation: sourceLocation)
        #expect(alpha == 1)
    }
}
