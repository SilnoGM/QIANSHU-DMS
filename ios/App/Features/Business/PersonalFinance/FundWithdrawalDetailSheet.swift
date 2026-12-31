import DesignSystem
import PersonalFinance
import SwiftUI

/// 提款申请详情抽屉：每次打开重新读取最新状态/余额/付款截图，只读展示。
struct FundWithdrawalDetailSheet: View {
    let imageStore: FundWithdrawalProofImageStore
    let avatarImageStore: CommunityImageStore

    @Environment(\.dismiss) private var dismiss
    @State private var model: FundWithdrawalDetailModel
    @State private var previewImage: ProductFullscreenImage?
    @State private var isRetryingProof = false

    init(
        record: FundWithdrawal,
        service: (any PersonalFinanceServing)?,
        imageStore: FundWithdrawalProofImageStore,
        avatarImageStore: CommunityImageStore,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.imageStore = imageStore
        self.avatarImageStore = avatarImageStore
        _model = State(initialValue: FundWithdrawalDetailModel(
            record: record,
            service: service,
            onUnauthorized: onUnauthorized
        ))
    }

    private var proofTaskKey: String {
        "\(model.displayRecord.id)|\(model.displayRecord.paymentProof?.mediaAssetID ?? "none")"
    }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "提款申请详情",
            subtitle: model.displayRecord.withdrawalNo,
            maxContentHeight: 680,
            maxSheetHeight: 880
        ) {
            dismiss()
        } content: {
            content
        } footer: {
            QsSheetFooterBar {
                QsSecondaryButton("关闭") {
                    dismiss()
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.md)
                .padding(.bottom, AppSpacing.sm)
            }
        }
        .task {
            await model.load()
        }
        .task(id: proofTaskKey) {
            guard model.displayRecord.paymentProof != nil else { return }
            await imageStore.loadImage(withdrawalID: model.displayRecord.id)
        }
        .fullScreenCover(item: $previewImage) { item in
            ProductImageViewer(image: item.image, accessibilityLabel: "付款截图")
        }
    }

    @ViewBuilder
    private var content: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            if model.isLoading, model.detail == nil {
                QsLoadingView("正在加载提款申请详情…")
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
                statusRow(record)
                infoSection(record)
                proofSection(record)
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.sm)
        .padding(.bottom, AppSpacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func statusRow(_ record: FundWithdrawal) -> some View {
        HStack(alignment: .center, spacing: AppSpacing.xs) {
            SalesOrderFormBadge(title: record.status.title, style: record.status.tagStyle)
            HStack(spacing: 2) {
                Text(record.withdrawalNo)
                    .font(AppTypography.captionData.weight(.semibold))
                    .foregroundStyle(AppColor.ink)
                    .lineLimit(1)
                WarehouseArrivalCopyButton(text: record.withdrawalNo, accessibilityLabel: "申请单号")
            }
            Spacer(minLength: 0)
        }
    }

    private func infoSection(_ record: FundWithdrawal) -> some View {
        SalesOrderFormSection(title: "申请信息") {
            LazyVGrid(
                columns: [
                    GridItem(.flexible(), alignment: .topLeading),
                    GridItem(.flexible(), alignment: .topLeading),
                ],
                alignment: .leading,
                spacing: AppSpacing.md
            ) {
                VStack(alignment: .leading, spacing: 4) {
                    fieldLabel("申请人")
                    SalesOrderPersonLabel(
                        name: record.applicantName,
                        avatarURL: record.applicantAvatarURL ?? "",
                        imageStore: avatarImageStore,
                        avatarSize: 18,
                        font: AppTypography.caption,
                        foregroundStyle: AppColor.ink
                    )
                }
                field("提款金额", PersonalFinanceLogic.formatCNY(record.amount), monospaced: true)
                field("当前余额", PersonalFinanceLogic.formatCNY(record.accountBalance), monospaced: true)
                field("提交时间", PersonalFinanceLogic.formatDateTime(record.submittedAt), monospaced: true)
                field("审核时间", PersonalFinanceLogic.formatDateTime(record.reviewedAt), monospaced: true)
                reviewerField(record)
                field("资金批次", PersonalFinanceLogic.displayText(record.fundPostingBatchNo), monospaced: true)
                if record.status == .rejected {
                    VStack(alignment: .leading, spacing: 3) {
                        fieldLabel("拒绝原因")
                        Text(PersonalFinanceLogic.displayText(record.rejectReason))
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .gridCellColumns(2)
                }
            }
        }
    }

    private func reviewerField(_ record: FundWithdrawal) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            fieldLabel("审核人")
            if let reviewerName = record.reviewerName, !reviewerName.isEmpty {
                SalesOrderPersonLabel(
                    name: reviewerName,
                    avatarURL: record.reviewerAvatarURL ?? "",
                    imageStore: avatarImageStore,
                    avatarSize: 18,
                    font: AppTypography.caption,
                    foregroundStyle: AppColor.ink
                )
            }
            else {
                Text("—")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium2Text)
            }
        }
    }

    private func proofSection(_ record: FundWithdrawal) -> some View {
        SalesOrderFormSection(title: "付款截图") {
            if let proof = record.paymentProof {
                Text(proof.fileName)
                    .font(AppTypography.captionSmall)
                    .foregroundStyle(AppColor.titanium2Text)
                    .fixedSize(horizontal: false, vertical: true)
                if let image = imageStore.image(withdrawalID: record.id) {
                    Button {
                        previewImage = ProductFullscreenImage(id: "withdrawal-\(record.id)", image: image)
                    } label: {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                                    .strokeBorder(AppColor.hair, lineWidth: 0.75)
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("查看付款截图大图")
                }
                else if imageStore.didFail(withdrawalID: record.id) {
                    QsErrorBanner("付款截图加载失败，请重试", onRetry: {
                        Task { await retryProof(record.id) }
                    })
                }
                else {
                    QsLoadingView("正在加载付款截图…")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, AppSpacing.xl)
                }
            }
            else {
                VStack(spacing: AppSpacing.xs) {
                    Image(systemName: "photo")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(AppColor.titanium2)
                    Text("暂无付款截图")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, AppSpacing.xl)
                .background(
                    AppColor.tile,
                    in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                )
            }
        }
    }

    private func retryProof(_ id: String) async {
        guard !isRetryingProof else { return }
        isRetryingProof = true
        _ = await imageStore.retryLoadImage(withdrawalID: id)
        isRetryingProof = false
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
}
