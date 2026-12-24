import UIKit

/// 通过 VoiceOver 播报一次表单错误或状态变化。
///
/// 仅在出现新的错误/提示时调用，避免在输入过程中连续播报打扰用户。
@MainActor
func announceAccessibility(_ message: String) {
    guard !message.isEmpty else {
        return
    }
    UIAccessibility.post(notification: .announcement, argument: message)
}
