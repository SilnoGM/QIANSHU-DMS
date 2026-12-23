import DesignSystem
import SwiftUI

/// 根视图：根据 AppSession 状态在启动恢复、登录、强制改密、已登录占位页之间切换。
struct RootView: View {
    let session: AppSession

    var body: some View {
        Group {
            switch session.state {
            case .loading:
                QsLoadingView("正在恢复登录状态…")

            case .unauthenticated:
                LoginView(session: session)

            case .mustChangePassword:
                PasswordChangeView(mode: .forced, session: session)

            case .authenticated(let context):
                AuthenticatedHomeView(session: session, context: context)

            case .restoreFailed(let message):
                RestoreFailedView(message: message) {
                    Task {
                        await session.bootstrap()
                    }
                }

            case .configurationError(let message):
                QsEmptyState(
                    title: "无法启动",
                    message: message,
                    systemImage: "exclamationmark.triangle"
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppColor.groupedBackground.ignoresSafeArea())
        .task {
            await session.bootstrapIfNeeded()
        }
    }
}

private struct RestoreFailedView: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        QsEmptyState(
            title: "无法恢复登录状态",
            message: message,
            systemImage: "exclamationmark.triangle",
            actionTitle: "重试",
            action: retry
        )
    }
}
