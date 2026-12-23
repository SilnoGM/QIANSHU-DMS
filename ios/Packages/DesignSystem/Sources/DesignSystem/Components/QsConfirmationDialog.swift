import SwiftUI

/// 系统确认弹窗封装，用于退出全部登录等危险操作。
///
/// 复用系统 `confirmationDialog`，不手写仿系统弹窗；`isDestructive` 只影响按钮角色。
public struct QsConfirmationDialog: ViewModifier {
    @Binding private var isPresented: Bool
    private let title: String
    private let message: String?
    private let confirmTitle: String
    private let isDestructive: Bool
    private let onConfirm: () -> Void

    public init(
        isPresented: Binding<Bool>,
        title: String,
        message: String? = nil,
        confirmTitle: String,
        isDestructive: Bool = false,
        onConfirm: @escaping () -> Void
    ) {
        self._isPresented = isPresented
        self.title = title
        self.message = message
        self.confirmTitle = confirmTitle
        self.isDestructive = isDestructive
        self.onConfirm = onConfirm
    }

    public func body(content: Content) -> some View {
        content
            .confirmationDialog(
                title,
                isPresented: $isPresented,
                titleVisibility: .visible
            ) {
                if isDestructive {
                    Button(confirmTitle, role: .destructive) {
                        onConfirm()
                    }
                }
                else {
                    Button(confirmTitle) {
                        onConfirm()
                    }
                }
                Button("取消", role: .cancel) {}
            } message: {
                if let message, !message.isEmpty {
                    Text(message)
                }
            }
    }
}

public extension View {
    /// 挂接统一确认弹窗；标题、说明、确认文案与危险语义由调用方显式提供。
    func qsConfirmationDialog(
        isPresented: Binding<Bool>,
        title: String,
        message: String? = nil,
        confirmTitle: String,
        isDestructive: Bool = false,
        onConfirm: @escaping () -> Void
    ) -> some View {
        modifier(QsConfirmationDialog(
            isPresented: isPresented,
            title: title,
            message: message,
            confirmTitle: confirmTitle,
            isDestructive: isDestructive,
            onConfirm: onConfirm
        ))
    }
}
