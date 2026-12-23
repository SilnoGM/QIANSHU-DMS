import SwiftUI

/// 骨架期品牌视觉令牌兼容入口。
///
/// 新代码统一使用 `AppColor`、`AppTypography`、`AppSpacing` 与 `Qs` 组件；
/// 这里保留 `brand` 供既有骨架引用，值指向统一的 `AppColor.brand`。
public enum AppTheme {
    /// 品牌强调色，等价于 `AppColor.brand`。
    public static let brand = AppColor.brand
}
