import Foundation

/// 登录后主导航的五个一级 Tab。
///
/// 顺序为产品确认的固定结构：首页、业务、通知、社群、我的；「我的」即个人中心，
/// 不再由首页右上角入口压栈进入。不在客户端按角色增删 Tab，具体内容可见性由权限决定。
enum MainTab: String, CaseIterable, Hashable {
    case home
    case business
    case notifications
    case community
    case profile

    /// 底部玻璃胶囊内的四个 Tab；「我的」拆为胶囊右侧的独立圆形按钮。
    static let bottomTabs: [MainTab] = [.home, .business, .notifications, .community]

    /// 底部 Tab 标题。
    var title: String {
        switch self {
        case .home:
            "首页"
        case .business:
            "业务"
        case .notifications:
            "通知"
        case .community:
            "社群"
        case .profile:
            "我的"
        }
    }

    /// 定制 Tab 图标的未选中线框资源名（24×24 矢量 PDF，模板渲染）。
    var iconName: String {
        switch self {
        case .home:
            "TabIconHome"
        case .business:
            "TabIconBusiness"
        case .notifications:
            "TabIconNotifications"
        case .community:
            "TabIconCommunity"
        case .profile:
            "TabIconProfile"
        }
    }

    /// 定制 Tab 图标的选中实心资源名。
    var selectedIconName: String {
        switch self {
        case .home:
            "TabIconHomeFill"
        case .business:
            "TabIconBusinessFill"
        case .notifications:
            "TabIconNotificationsFill"
        case .community:
            "TabIconCommunityFill"
        case .profile:
            "TabIconProfileFill"
        }
    }
}
