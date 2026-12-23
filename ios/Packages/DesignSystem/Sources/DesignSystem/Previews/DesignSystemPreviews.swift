import SwiftUI
import UIKit

#Preview("DesignSystem 亮色") {
    DesignSystemPreviewContent()
        .preferredColorScheme(.light)
}

#Preview("DesignSystem 暗色") {
    DesignSystemPreviewContent()
        .preferredColorScheme(.dark)
}

#Preview("DesignSystem 大字体") {
    DesignSystemPreviewContent()
        .dynamicTypeSize(.accessibility3)
}

private struct DesignSystemPreviewContent: View {
    @State private var username = ""
    @State private var password = ""
    @State private var showConfirmation = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                Text("千树DMS")
                    .font(AppTypography.brandTitle)
                    .foregroundStyle(AppColor.brand)

                Text("界面令牌与基础组件预览")
                    .font(AppTypography.secondary)
                    .foregroundStyle(AppColor.textSecondary)

                QsTextField(
                    "用户名",
                    text: $username,
                    placeholder: "请输入用户名",
                    helperText: "使用测试环境账号",
                    textContentType: .username
                )

                QsSecureField(
                    "密码",
                    text: $password,
                    placeholder: "请输入密码",
                    errorMessage: "用户名或密码错误",
                    textContentType: .password
                )

                QsPrimaryButton("登录") {}

                QsPrimaryButton("登录中", isLoading: true) {}

                QsPrimaryButton("不可用", isDisabled: true) {}

                QsSecondaryButton("次要操作") {}

                QsDestructiveButton("退出全部登录") {
                    showConfirmation = true
                }

                QsErrorBanner(
                    "网络异常，请检查后重试",
                    onRetry: {},
                    onDismiss: {}
                )

                QsEmptyState(
                    title: "暂无数据",
                    message: "这里会显示后续加载的内容。",
                    systemImage: "tray",
                    actionTitle: "重试",
                    action: {}
                )

                QsSettingsRow(
                    "修改密码",
                    subtitle: "定期更新登录密码",
                    systemImage: "lock",
                    action: {}
                )

                QsSettingsRow(
                    "当前版本",
                    value: "0.0.1",
                    systemImage: "info.circle"
                )

                QsLoadingView("正在恢复会话…")
            }
            .padding(AppSpacing.pageHorizontal)
        }
        .background(AppColor.groupedBackground)
        .qsConfirmationDialog(
            isPresented: $showConfirmation,
            title: "退出全部登录？",
            message: "此操作会使当前账号在所有设备上的登录失效。",
            confirmTitle: "退出全部登录",
            isDestructive: true,
            onConfirm: {}
        )
    }
}
