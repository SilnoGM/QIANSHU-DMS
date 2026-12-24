import Foundation
import Observation

/// 通知未读数共享状态：由主导航壳持有，通知 Tab 角标读取统一计数。
///
/// 站内通知接口接入后由通知模块写入真实未读数；当前正式壳阶段没有数据来源，
/// 初始为 0（`badge(0)` 不显示角标）。退出登录或切换账号时必须重置，避免残留上一个账号的数字。
@MainActor
@Observable
final class NotificationBadgeStore {
    private(set) var unreadCount: Int = 0

    /// 写入服务端返回的未读数；负数按 0 处理，防止角标出现异常值。
    func update(unreadCount: Int) {
        self.unreadCount = max(0, unreadCount)
    }

    /// 清理未读角标。
    func reset() {
        unreadCount = 0
    }
}
