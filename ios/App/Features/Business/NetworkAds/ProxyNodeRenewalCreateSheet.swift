import DesignSystem
import NetworkAds
import SwiftUI

/// 新增静态续费申请抽屉：选择本人可续费节点，按节点来源进入待补收款码或待付款。
struct ProxyNodeRenewalCreateSheet: View {
    let onUnauthorized: @MainActor () -> Void
    let onSubmitted: @MainActor (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var model: ProxyNodeRenewalCreateModel

    init(
        service: (any NetworkAdsServing)?,
        initialNodeID: String?,
        onUnauthorized: @escaping @MainActor () -> Void,
        onSubmitted: @escaping @MainActor (String) -> Void
    ) {
        self.onUnauthorized = onUnauthorized
        self.onSubmitted = onSubmitted
        _model = State(initialValue: ProxyNodeRenewalCreateModel(
            service: service,
            initialNodeID: initialNodeID,
            onUnauthorized: onUnauthorized
        ))
    }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "新增静态续费申请",
            isCloseDisabled: !model.canClose,
            maxContentHeight: 520,
            maxSheetHeight: 760,
            onClose: {
                if model.canClose { dismiss() }
            }
        ) {
            content
        } footer: {
            footer
        }
        .task {
            await model.loadNodes()
        }
        .onChange(of: model.completionMessage) { _, message in
            guard let message else { return }
            dismiss()
            onSubmitted(message)
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            if let error = model.errorMessage {
                SalesOrderFormNotice(
                    style: model.isOutcomeUnknown ? .warning : .danger,
                    message: error
                )
            }
            nodePicker
            if let node = model.selectedNode {
                nodePreview(node)
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.sm)
        .padding(.bottom, AppSpacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var nodePicker: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(spacing: 4) {
                Text("续费节点")
                    .font(AppTypography.fieldLabel)
                    .foregroundStyle(AppColor.ink)
                Text("*")
                    .font(AppTypography.fieldLabel)
                    .foregroundStyle(AppColor.destructive)
                    .accessibilityHidden(true)
            }

            Menu {
                ForEach(model.eligibleNodes) { node in
                    Button(NetworkAdsLogic.eligibleNodeOptionLabel(node)) {
                        model.selectNode(node.id)
                    }
                }
            } label: {
                HStack(spacing: AppSpacing.sm) {
                    Text(model.selectedNode.map(NetworkAdsLogic.eligibleNodeOptionLabel) ?? "请选择本人绑定的静态节点")
                        .font(AppTypography.body)
                        .foregroundStyle(model.selectedNode == nil ? AppColor.titanium2Text : AppColor.ink)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(AppColor.titanium)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, AppSpacing.md)
                .frame(maxWidth: .infinity, minHeight: AppControlSize.inputHeight, alignment: .leading)
                .background(
                    AppColor.tile,
                    in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                        .strokeBorder(
                            model.localError != nil ? AppColor.destructive : AppColor.hair,
                            lineWidth: model.localError != nil ? 1.5 : 1
                        )
                }
                .opacity(model.isFormLocked || model.isLoadingNodes ? 0.55 : 1)
            }
            .disabled(model.isFormLocked || model.isLoadingNodes || model.eligibleNodes.isEmpty)

            if let localError = model.localError {
                QsInlineError(localError)
            }

            if model.isLoadingNodes {
                HStack(spacing: AppSpacing.xs) {
                    ProgressView().controlSize(.small).tint(AppColor.titanium)
                    Text("正在加载可续费节点…")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                }
            }
            else if let nodesError = model.nodesError {
                QsErrorBanner(nodesError, retryTitle: "重试", onRetry: {
                    Task { await model.loadNodes() }
                })
            }
            else if model.eligibleNodes.isEmpty {
                Text("当前没有可提交续费的静态节点，请联系管理员绑定未过期的静态节点")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium2Text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            else {
                Text("只展示本人绑定、未过期且供应商侧可见的节点")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium2Text)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func nodePreview(_ node: EligibleProxyNode) -> some View {
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous)
        return LazyVGrid(
            columns: [
                GridItem(.flexible(), alignment: .topLeading),
                GridItem(.flexible(), alignment: .topLeading),
            ],
            alignment: .leading,
            spacing: AppSpacing.md
        ) {
            previewField("节点地址", "\(node.host):\(node.port)")
            previewField("节点来源", node.source.title)
            previewField("地区", NetworkAdsLogic.eligibleNodeCountryLabel(node))
            previewField("节点类型", "\(NetworkAdsLogic.eligibleNodeTypeLabel(node)) · \(node.ipVersion)")
            previewField("到期时间", NetworkAdsLogic.formatDateTime(node.expiresAt))
        }
        .padding(AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.tile, in: shape)
        .overlay { shape.strokeBorder(AppColor.hair, lineWidth: 0.75) }
    }

    private func previewField(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
            Text(value)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var footer: some View {
        if model.isOutcomeUnknown {
            QsSheetFooterBar {
                QsPrimaryButton(
                    model.submitButtonTitle,
                    isLoading: model.isSubmitting,
                    isDisabled: model.isSubmitting
                ) {
                    Task { await model.submit() }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.md)
                .padding(.bottom, AppSpacing.sm)
            }
        }
        else {
            QsSheetFooter {
                QsSecondaryButton("取消", isDisabled: model.isFormLocked) {
                    dismiss()
                }
            } trailing: {
                QsPrimaryButton(
                    model.submitButtonTitle,
                    isLoading: model.isSubmitting,
                    isDisabled: model.isFormLocked || model.isLoadingNodes || model.eligibleNodes.isEmpty
                ) {
                    Task { await model.submit() }
                }
            }
        }
    }
}
