import DesignSystem
import SwiftUI
import UIKit

/// 修改密码页；强制模式不要求当前密码，正常模式要求校验当前密码。
struct PasswordChangeView: View {
    let session: AppSession
    let onSuccess: (() -> Void)?
    @State private var model: PasswordChangeModel

    init(
        mode: PasswordChangeModel.Mode,
        session: AppSession,
        onSuccess: (() -> Void)? = nil
    ) {
        self.session = session
        self.onSuccess = onSuccess
        self._model = State(initialValue: PasswordChangeModel(mode: mode))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.xl) {
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    Text(model.mode == .forced ? "修改初始密码" : "修改密码")
                        .font(AppTypography.pageTitle)
                        .foregroundStyle(AppColor.textPrimary)

                    Text(model.mode == .forced
                        ? "首次登录需要先修改密码，修改成功后会自动进入应用。"
                        : "请输入当前密码和新密码；修改成功后其他设备上的登录会失效。")
                        .font(AppTypography.secondary)
                        .foregroundStyle(AppColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    if model.requiresCurrentPassword {
                        QsSecureField(
                            "当前密码",
                            text: $model.currentPassword,
                            placeholder: "请输入当前密码",
                            errorMessage: model.currentPasswordError,
                            isDisabled: model.isSubmitting,
                            textContentType: .password,
                            submitLabel: .next
                        )
                    }

                    QsSecureField(
                        "新密码",
                        text: $model.newPassword,
                        placeholder: "请输入新密码",
                        helperText: "密码规则以服务端要求为准",
                        errorMessage: model.newPasswordError,
                        isDisabled: model.isSubmitting,
                        textContentType: .newPassword,
                        submitLabel: .next
                    )

                    QsSecureField(
                        "确认新密码",
                        text: $model.confirmPassword,
                        placeholder: "请再次输入新密码",
                        errorMessage: model.confirmPasswordError,
                        isDisabled: model.isSubmitting,
                        textContentType: .newPassword,
                        submitLabel: .done,
                        onSubmit: submit
                    )

                    if let message = model.bannerMessage {
                        QsErrorBanner(
                            message,
                            onRetry: submit,
                            onDismiss: { model.bannerMessage = nil }
                        )
                    }

                    QsPrimaryButton(
                        model.mode == .forced ? "确认修改并登录" : "保存新密码",
                        isLoading: model.isSubmitting
                    ) {
                        submit()
                    }

                    if model.mode == .forced {
                        QsSecondaryButton("退出登录") {
                            Task {
                                await session.logout()
                            }
                        }
                        .disabled(model.isSubmitting)
                    }
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.vertical, AppSpacing.xl)
        }
        .background(AppColor.groupedBackground.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
    }

    private func submit() {
        Task {
            let succeeded = await model.submit(session: session)
            if succeeded {
                onSuccess?()
            }
        }
    }
}
