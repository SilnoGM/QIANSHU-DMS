import DesignSystem
import NetworkAds
import SwiftUI

/// 广告充值详情抽屉：每次打开刷新最新状态/版本，展示账户、收款码、付款与结果信息，支持确认撤回。
struct AdvertisingRechargeDetailSheet: View {
    let imageStore: NetworkAdsImageStore
    let avatarImageStore: CommunityImageStore
    private let onUpdated: @MainActor () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var model: AdvertisingRechargeDetailModel
    @State private var showWithdrawConfirm = false

    init(
        record: AdvertisingRecharge,
        service: (any NetworkAdsServing)?,
        permissions: [String],
        imageStore: NetworkAdsImageStore,
        avatarImageStore: CommunityImageStore,
        onUnauthorized: @escaping @MainActor () -> Void,
        onUpdated: @escaping @MainActor () -> Void
    ) {
        self.imageStore = imageStore
        self.avatarImageStore = avatarImageStore
        self.onUpdated = onUpdated
        _model = State(initialValue: AdvertisingRechargeDetailModel(
            record: record,
            service: service,
            permissions: permissions,
            onUnauthorized: onUnauthorized
        ))
    }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "广告充值详情",
            subtitle: model.displayRecord.rechargeNo,
            maxContentHeight: 680,
            maxSheetHeight: 880
        ) {
            dismiss()
        } content: {
            content
        } footer: {
            footer
        }
        .task {
            await model.load()
        }
        .confirmationDialog(
            "确认撤回这条广告充值申请？",
            isPresented: $showWithdrawConfirm,
            titleVisibility: .visible
        ) {
            Button("撤回申请", role: .destructive) {
                Task {
                    if await model.withdraw() {
                        onUpdated()
                    }
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("撤回后申请将关闭且不可恢复。")
        }
    }

    @ViewBuilder
    private var footer: some View {
        if model.canWithdraw {
            QsSheetFooter {
                QsSecondaryButton("关闭", isDisabled: model.isWithdrawing) {
                    dismiss()
                }
            } trailing: {
                QsDestructiveButton(
                    "撤回申请",
                    isLoading: model.isWithdrawing,
                    isDisabled: model.isWithdrawing
                ) {
                    showWithdrawConfirm = true
                }
            }
        }
        else {
            QsSheetFooterBar {
                QsSecondaryButton("关闭") {
                    dismiss()
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.md)
                .padding(.bottom, AppSpacing.sm)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            if model.isLoading, model.detail == nil {
                QsLoadingView("正在加载广告充值详情…")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, AppSpacing.xl)
            }
            else if let error = model.errorMessage, model.detail == nil {
                QsErrorBanner(error, retryTitle: "重试", onRetry: {
                    Task { await model.load() }
                })
            }
            else {
                let record = model.displayRecord
                if let notice = model.actionNotice {
                    SalesOrderFormNotice(style: .success, message: notice)
                }
                if let error = model.actionError {
                    SalesOrderFormNotice(style: .danger, message: error)
                }
                statusRow(record)
                infoSection(record)
                if NetworkAdsLogic.showsRechargePaymentQR(record.accountType) {
                    if let qr = record.paymentQr {
                        NetworkAdsDetailMediaSection(
                            kind: .advertisingRechargeQR,
                            requestID: record.id,
                            media: qr,
                            imageStore: imageStore
                        )
                    }
                    else {
                        SalesOrderFormSection(title: "收款码") {
                            Text("暂无收款码")
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.titanium2Text)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, AppSpacing.xl)
                        }
                    }
                }
                if let payment = record.payment {
                    paymentSection(payment)
                    NetworkAdsDetailMediaSection(
                        kind: .advertisingRechargeProof,
                        requestID: record.id,
                        media: payment.proof,
                        imageStore: imageStore
                    )
                }
                if let reject = record.reject {
                    resultNotice(title: "申请已驳回", reason: reject.reason)
                }
                if let void = record.void {
                    resultNotice(title: "申请已作废", reason: void.reason)
                }
                if record.withdrawnAt != nil {
                    SalesOrderFormNotice(style: .info, message: "申请已撤回")
                }
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.sm)
        .padding(.bottom, AppSpacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func statusRow(_ record: AdvertisingRecharge) -> some View {
        HStack(spacing: AppSpacing.xs) {
            SalesOrderFormBadge(title: record.status.title, style: record.status.tagStyle)
            Text(record.rechargeNo)
                .font(AppTypography.captionData.weight(.semibold))
                .foregroundStyle(AppColor.ink)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
    }

    private func infoSection(_ record: AdvertisingRecharge) -> some View {
        SalesOrderFormSection(title: "申请信息") {
            LazyVGrid(
                columns: [
                    GridItem(.flexible(), alignment: .topLeading),
                    GridItem(.flexible(), alignment: .topLeading),
                ],
                alignment: .leading,
                spacing: AppSpacing.md
            ) {
                field("广告账户名称", record.adAccountName)
                field("广告账户编号", record.adAccountNo, monospaced: true)
                field("账户类型", record.accountType.title)
                field(
                    "充值金额",
                    NetworkAdsLogic.formatRechargeAmount(record.rechargeAmount, currency: record.rechargeCurrency),
                    monospaced: true
                )
                personField("申请人", person: record.applicant)
                field("提交时间", NetworkAdsLogic.formatDateTime(record.submittedAt), monospaced: true)
                if let remark = record.remark, !remark.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        fieldLabel("备注")
                        Text(remark)
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .gridCellColumns(2)
                }
            }
        }
    }

    private func paymentSection(_ payment: AdvertisingRechargePayment) -> some View {
        SalesOrderFormSection(title: "付款信息") {
            LazyVGrid(
                columns: [
                    GridItem(.flexible(), alignment: .topLeading),
                    GridItem(.flexible(), alignment: .topLeading),
                ],
                alignment: .leading,
                spacing: AppSpacing.md
            ) {
                field("付款金额（CNY）", NetworkAdsLogic.formatCodeAmount(payment.amountCNY, currency: "CNY"), monospaced: true)
                field("付款时间", NetworkAdsLogic.formatDateTime(payment.paidAt), monospaced: true)
                personField("付款人", person: payment.paidBy)
                field("资金批次号", NetworkAdsLogic.displayText(payment.fundPostingBatchNo), monospaced: true)
            }
        }
    }

    private func resultNotice(title: String, reason: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(AppTypography.caption.weight(.semibold))
                .foregroundStyle(AppColor.destructive)
            Text(reason)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(AppSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.destructiveWash, in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                .strokeBorder(AppColor.destructiveBorder, lineWidth: 0.75)
        }
    }

    private func fieldLabel(_ title: String) -> some View {
        Text(title)
            .font(AppTypography.captionSmall)
            .foregroundStyle(AppColor.titanium2Text)
    }

    private func field(_ title: String, _ value: String, monospaced: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            fieldLabel(title)
            Text(value)
                .font(monospaced ? AppTypography.caption.monospacedDigit() : AppTypography.caption)
                .foregroundStyle(AppColor.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func personField(_ title: String, person: NetworkAdsPerson) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            fieldLabel(title)
            SalesOrderPersonLabel(
                name: person.name,
                avatarURL: person.avatarURL ?? "",
                imageStore: avatarImageStore,
                avatarSize: 18,
                font: AppTypography.caption,
                foregroundStyle: AppColor.ink
            )
        }
    }
}
