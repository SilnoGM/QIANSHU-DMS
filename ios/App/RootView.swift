import DesignSystem
import SwiftUI

/// 根视图：根据 AppSession 状态在启动恢复、登录、强制改密与四 Tab 主界面之间切换。
///
/// 未登录、强制改密与主界面页面各自声明 air mesh 背景；启动加载与失败态在本文件补齐。
struct RootView: View {
    let session: AppSession

    var body: some View {
        Group {
            switch session.state {
            case .loading:
                stateScreen {
                    QsLoadingView("正在恢复登录状态…")
                }

            case .unauthenticated:
                LoginView(session: session)

            case .mustChangePassword:
                PasswordChangeView(mode: .forced, session: session)

            case .authenticated(let context):
                MainShellView(session: session, context: context)

            case .restoreFailed(let message):
                stateScreen {
                    QsEmptyState(
                        title: "无法恢复登录状态",
                        message: message,
                        systemImage: "exclamationmark.triangle",
                        actionTitle: "重试",
                        action: {
                            Task {
                                await session.bootstrap()
                            }
                        }
                    )
                }

            case .configurationError(let message):
                stateScreen {
                    QsEmptyState(
                        title: "无法启动",
                        message: message,
                        systemImage: "exclamationmark.triangle"
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            await session.bootstrapIfNeeded()
        }
    }

    /// 启动加载与失败态的统一 air mesh 容器，内容垂直居中。
    private func stateScreen<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ZStack {
            AirBackground()
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
