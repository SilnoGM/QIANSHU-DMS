import Foundation

/// 登录后主导航的入口集合。
///
/// 底部左侧 glass 胶囊固定三个 Tab：首页、业务、社群；通知是胶囊右侧独立圆形按钮；
/// 个人中心不占底部导航，由首页右上角头像+用户名椭圆入口压栈进入。
/// 不在客户端按角色增删入口，具体内容可见性由权限决定。
enum MainTab: String, CaseIterable, Hashable {
    case home
    case business
    case community
    case notifications

    /// 底部左侧胶囊内的三个 Tab；通知为右侧独立圆形按钮。
    static let bottomTabs: [MainTab] = [.home, .business, .community]

    /// 底部入口标题。
    var title: String {
        switch self {
        case .home:
            "首页"
        case .business:
            "业务"
        case .community:
            "社群"
        case .notifications:
            "通知"
        }
    }

    /// 定制图标的未选中线框资源名（24×24 矢量 PDF，模板渲染）。
    var iconName: String {
        switch self {
        case .home:
            "TabIconHome"
        case .business:
            "TabIconBusiness"
        case .community:
            "TabIconCommunity"
        case .notifications:
            "TabIconNotifications"
        }
    }

    /// 定制图标的选中实心资源名。
    var selectedIconName: String {
        switch self {
        case .home:
            "TabIconHomeFill"
        case .business:
            "TabIconBusinessFill"
        case .community:
            "TabIconCommunityFill"
        case .notifications:
            "TabIconNotificationsFill"
        }
    }
}
