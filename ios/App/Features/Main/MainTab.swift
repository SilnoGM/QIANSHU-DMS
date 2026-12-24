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

    /// 未选中状态的线框 SF Symbol。
    ///
    /// 业务使用 `briefcase` 替代四方格，社群使用 `person.2` 替代双气泡，
    /// 让四个图标的轮廓与视觉重量更统一。
    var systemImage: String {
        switch self {
        case .home:
            "house"
        case .notifications:
            "bell"
        case .business:
            "briefcase"
        case .community:
            "person.2"
        }
    }

    /// 选中状态的实心 SF Symbol，与未选中线框成对使用。
    var selectedSystemImage: String {
        switch self {
        case .home:
            "house.fill"
        case .notifications:
            "bell.fill"
        case .business:
            "briefcase.fill"
        case .community:
            "person.2.fill"
        }
    }
}
