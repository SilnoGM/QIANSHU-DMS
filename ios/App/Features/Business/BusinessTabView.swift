import Auth
import DesignSystem
import SwiftUI

/// 业务 Tab 的正式壳占位页：展示当前账号权限摘要，业务目录与模块页面后续分批接入。
struct BusinessTabView: View {
    let context: AuthContext

    var body: some View {
        NavigationStack {
            ScrollView {
                QsEmptyState(
                    title: "业务模块将在后续版本提供",
                    message: permissionMessage,
                    systemImage: "square.grid.2x2"
                )
                .padding(.top, AppSpacing.xxl)
                .padding(.horizontal, AppSpacing.pageHorizontal)
            }
            .background(AppColor.groupedBackground)
            .navigationTitle("业务")
            .navigationBarTitleDisplayMode(.large)
        }
    }

    private var permissionMessage: String {
        context.permissions.isEmpty
            ? "当前账号暂无可用权限，请联系管理员分配。"
            : "当前账号已授权 \(context.permissions.count) 项权限，业务目录与模块页面将在后续版本分批接入。"
    }
}
