import CoreGraphics

/// 千树 DMS iOS 间距与布局令牌。
///
/// 以 8pt 为基础网格；页面边距、卡片内边距与表单间距使用这里的值，不在业务 View 中写魔法数字。
public enum AppSpacing {
    /// 图标与文字紧邻间距。
    public static let xs: CGFloat = 4

    /// 标签与控件、列表行内间距。
    public static let sm: CGFloat = 8

    /// 常规控件间间距。
    public static let md: CGFloat = 12

    /// 页面边距、字段组间距。
    public static let lg: CGFloat = 16

    /// 页面主要分区间距。
    public static let xl: CGFloat = 24

    /// 登录页品牌区与表单区的大间距、大区块间距。
    public static let xxl: CGFloat = 32

    /// 页面水平安全边距。
    public static let pageHorizontal: CGFloat = 16

    /// 列表/Feed 内容卡内边距（26pt 卡片配 14pt 内边距）。
    public static let cardPaddingCompact: CGFloat = 14

    /// 数据 Hero 卡与普通表单卡内边距。
    public static let cardPaddingHero: CGFloat = 20

    /// 登录/改密等表单卡内边距，增大垂直呼吸感。
    public static let cardPaddingForm: CGFloat = 24

    /// 卡片之间的垂直间距。
    public static let cardGap: CGFloat = 12

    /// 页面主要分区之间的间距（外部规范 28–32pt）。
    public static let sectionGap: CGFloat = 28
}

/// 统一同心圆角令牌；系统 Sheet/Alert 保持系统默认形状。
///
/// 公式：内圆角 = 外圆角 − 内边距；所有自定义圆角使用 `.continuous` 连续曲线。
public enum AppRadius {
    /// 小控件圆角。
    public static let small: CGFloat = 8

    /// 表单输入框与紧凑控件圆角。
    public static let control: CGFloat = 12

    /// 内容卡片圆角（列表卡、表单卡、分组卡）。
    public static let card: CGFloat = 26

    /// 数据 Hero 卡片圆角。
    public static let cardHero: CGFloat = 28

    /// 14pt 内边距卡片中的内嵌 tile 圆角（26 − 14）。
    public static let innerTile: CGFloat = 12

    /// 10pt 内边距内嵌块圆角（26 − 10）。
    public static let innerTileLarge: CGFloat = 16

    /// 设置行 32pt 图标槽圆角。
    public static let iconWell: CGFloat = 9
}

/// 统一控件尺寸令牌。
public enum AppControlSize {
    /// ink 玻璃主操作胶囊高度。
    public static let primaryButtonHeight: CGFloat = 54

    /// regular glass 次操作胶囊高度。
    public static let secondaryButtonHeight: CGFloat = 52

    /// 输入框高度。
    public static let inputHeight: CGFloat = 50

    /// 紧凑控件与可点击行的最小高度。
    public static let compactHeight: CGFloat = 44

    /// 最小触控命中尺寸。
    public static let minimumTouchTarget: CGFloat = 44

    /// 顶部/返回玻璃圆按钮直径。
    public static let glassCircle: CGFloat = 44

    /// 分段胶囊高度。
    public static let segmentHeight: CGFloat = 40

    /// 设置行高度。
    public static let settingsRowHeight: CGFloat = 56

    /// 设置行图标槽尺寸。
    public static let iconWell: CGFloat = 32

    /// 空态/加载玻璃圆直径。
    public static let glassOrb: CGFloat = 64
}
