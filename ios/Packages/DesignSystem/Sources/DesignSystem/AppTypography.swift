import SwiftUI

/// 千树 DMS iOS 语义字体令牌。
///
/// 默认档视觉对齐外部 DESIGN.md 的层级（大标题 32–34、分区 20–22、卡片标题 17、
/// 正文 15–16、说明 12–13），全部通过系统语义文本样式随 Dynamic Type 缩放；
/// 不在业务 View 中写死字号，Hero 数字由 `QsHeroNumber` 单独提供受控缩放。
public enum AppTypography {
    /// 页面大标题：系统 `.largeTitle` bold（34pt 基准）。
    public static let largeTitle = Font.largeTitle.weight(.bold)

    /// 登录页品牌主标题。
    public static let brandTitle = Font.largeTitle.weight(.bold)

    /// 次级页面标题、空态卡内标题（22pt 基准）。
    public static let pageTitle = Font.title2.weight(.semibold)

    /// 个人资料姓名、卡片主标题（17pt 基准）。
    public static let accountName = Font.headline.weight(.semibold)

    /// 分区或表单组标题（20pt 基准）。
    public static let sectionTitle = Font.title3.weight(.semibold)

    /// 正文、表单输入内容（16pt 基准）。
    public static let body = Font.callout

    /// 次级说明与辅助信息（15pt 基准）。
    public static let secondary = Font.subheadline

    /// 说明、错误与元信息（13pt 基准）。
    public static let caption = Font.footnote

    /// 最小号标签（12pt 基准）；默认档不得小于 12pt。
    public static let captionSmall = Font.caption

    /// 表单字段标签。
    public static let fieldLabel = Font.subheadline.weight(.medium)

    /// 主按钮文字。
    public static let button = Font.headline.weight(.semibold)

    /// 次按钮文字。
    public static let secondaryButton = Font.headline.weight(.medium)

    /// 错误与校验提示。
    public static let error = Font.footnote

    /// 卡片关键数值（26–28pt 基准，等宽数字）。
    public static let feedNumber = Font.title2.weight(.semibold).monospacedDigit()

    /// 数据展示：金额、日期、数量使用等宽数字，保持纵向对齐。
    public static let data = Font.callout.monospacedDigit()

    /// 单号、编码等需要等宽字形的数据。
    public static let dataMonospaced = Font.system(.callout, design: .monospaced).monospacedDigit()

    /// 小号元信息中的日期/版本号等数据。
    public static let captionData = Font.system(.footnote, design: .monospaced).monospacedDigit()
}
