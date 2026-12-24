import Foundation

/// 登录后主导航的四个一级 Tab。
///
/// 顺序为产品确认的固定结构：首页、通知、业务、社群；个人中心不占 Tab，
/// 由首页右上角入口压栈进入。不在客户端按角色增删 Tab，具体内容可见性由权限决定。
enum MainTab: String, CaseIterable, Hashable {
    case home
    case notifications
    case business
    case community

    /// 底部 Tab 标题。
    var title: String {
        switch self {
        case .home:
            "首页"
        case .notifications:
            "通知"
        case .business:
            "业务"
        case .community:
            "社群"
        }
    }

    /// 定制 Tab 图标的未选中线框资源名（24×24 矢量 PDF，模板渲染）。
    var iconName: String {
        switch self {
        case .home:
            "TabIconHome"
        case .notifications:
            "TabIconNotifications"
        case .business:
            "TabIconBusiness"
        case .community:
            "TabIconCommunity"
        }
    }

    /// 定制 Tab 图标的选中实心资源名。
    var selectedIconName: String {
        switch self {
        case .home:
            "TabIconHomeFill"
        case .notifications:
            "TabIconNotificationsFill"
        case .business:
            "TabIconBusinessFill"
        case .community:
            "TabIconCommunityFill"
        }
    }
}
