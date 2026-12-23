import CoreGraphics

/// 千树 DMS iOS 间距与布局令牌。
///
/// 以 8pt 为基础网格；页面边距与表单间距使用这里的值，不在业务 View 中写魔法数字。
public enum AppSpacing {
    /// 图标与文字紧邻间距。
    public static let xs: CGFloat = 4

    /// 标签与控件、列表行内间距。
    public static let sm: CGFloat = 8

    /// 常规控件间间距。
    public static let md: CGFloat = 12

    /// 页面边距、字段组间距、卡片内边距。
    public static let lg: CGFloat = 16

    /// 页面主要分区间距。
    public static let xl: CGFloat = 24

    /// 登录页品牌区与表单区的大间距。
    public static let xxl: CGFloat = 32

    /// 页面水平安全边距。
    public static let pageHorizontal: CGFloat = 16
}

/// 统一圆角令牌；系统 Sheet/Alert 保持系统默认形状。
public enum AppRadius {
    /// 小控件圆角。
    public static let small: CGFloat = 8

    /// 输入框、按钮圆角。
    public static let control: CGFloat = 12

    /// 卡片与分组容器圆角。
    public static let card: CGFloat = 16
}

/// 统一控件尺寸令牌。
public enum AppControlSize {
    /// 表单主操作按钮高度。
    public static let primaryButtonHeight: CGFloat = 50

    /// 输入框高度。
    public static let inputHeight: CGFloat = 50

    /// 紧凑控件与可点击行的最小高度。
    public static let compactHeight: CGFloat = 44

    /// 最小触控命中尺寸。
    public static let minimumTouchTarget: CGFloat = 44
}
