import SwiftUI

/// 千树 DMS iOS 语义字体令牌。
///
/// 统一使用系统字体与 Dynamic Type 语义字号；不内嵌 Noto 或其他自定义字体，
/// 需要数据等宽显示时使用这里的 data 角色，不在业务 View 中写死字号。
public enum AppTypography {
    /// 登录页品牌主标题。
    public static let brandTitle = Font.largeTitle.weight(.bold)

    /// 页面标题（改密页、账号页）。
    public static let pageTitle = Font.title2.weight(.semibold)

    /// 账号显示名（个人中心资料卡）。
    public static let accountName = Font.title3.weight(.semibold)

    /// 分区或表单组标题。
    public static let sectionTitle = Font.headline.weight(.semibold)

    /// 正文与输入内容。
    public static let body = Font.body

    /// 次级说明与辅助信息。
    public static let secondary = Font.subheadline

    /// 最小的说明、错误与元信息。
    public static let caption = Font.footnote

    /// 表单字段标签。
    public static let fieldLabel = Font.subheadline.weight(.medium)

    /// 主按钮文字。
    public static let button = Font.headline.weight(.semibold)

    /// 次按钮文字。
    public static let secondaryButton = Font.headline.weight(.medium)

    /// 错误与校验提示。
    public static let error = Font.footnote

    /// 数据展示：金额、日期、数量使用等宽数字，保持纵向对齐。
    public static let data = Font.body.monospacedDigit()

    /// 单号、编码等需要等宽字形的数据。
    public static let dataMonospaced = Font.system(.body, design: .monospaced).monospacedDigit()

    /// 小号元信息中的日期/版本号等数据。
    public static let captionData = Font.system(.footnote, design: .monospaced).monospacedDigit()
}
