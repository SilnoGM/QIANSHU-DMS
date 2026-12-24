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

    /// 与 Tab 标题一一对应的系统图标。
    var systemImage: String {
        switch self {
        case .home:
            "house"
        case .notifications:
            "bell"
        case .business:
            "square.grid.2x2"
        case .community:
            "bubble.left.and.bubble.right"
        }
    }
}
