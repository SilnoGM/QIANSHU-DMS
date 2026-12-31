import DesignSystem
import PersonalFinance
import SwiftUI

/// 提款申请卡片：状态/单号、金额、付款截图缩略图、提交/审核信息与详情入口。
struct FundWithdrawalCard: View {
    let record: FundWithdrawal
    let imageStore: FundWithdrawalProofImageStore
    let avatarImageStore: CommunityImageStore
    let onOpenDetail: () -> Void
    let onPreviewProof: () -> Void

    var body: some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                header
                if record.rejectReason != nil, record.status == .rejected {
                    rejectStrip
                }
                if record.paymentProof != nil {
                    proofRow
                }
                metaRow
                Rectangle()
                    .fill(AppColor.hair)
                    .frame(height: 0.5)
                footer
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            // 状态徽标与金额独占首行，单号与复制按钮放次行，避免大额金额挤压导致单号截断。
            HStack(alignment: .center, spacing: AppSpacing.xs) {
                SalesOrderFormBadge(title: record.status.title, style: record.status.tagStyle)
                Spacer(minLength: 0)
                Text(PersonalFinanceLogic.formatCNY(record.amount))
                    .font(AppTypography.sectionTitle.weight(.semibold).monospacedDigit())
                    .foregroundStyle(AppColor.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            HStack(spacing: 2) {
                Text(record.withdrawalNo)
                    .font(AppTypography.captionData.weight(.semibold))
                    .foregroundStyle(AppColor.ink)
                    .lineLimit(1)
                WarehouseArrivalCopyButton(text: record.withdrawalNo, accessibilityLabel: "申请单号")
                Spacer(minLength: 0)
            }
        }
    }

    private var rejectStrip: some View {
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        return HStack(alignment: .top, spacing: AppSpacing.sm) {
            Image(systemName: "xmark.circle.fill")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(AppColor.destructive)
                .accessibilityHidden(true)
            Text("拒绝原因：\(record.rejectReason ?? "—")")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, AppSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.destructiveWash, in: shape)
        .overlay {
            shape.strokeBorder(AppColor.destructiveBorder, lineWidth: 0.75)
        }
    }

    private var proofRow: some View {
        Button(action: onPreviewProof) {
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                FundWithdrawalProofThumbnailView(
                    withdrawalID: record.id,
                    imageStore: imageStore,
                    size: 48
                )
                VStack(alignment: .leading, spacing: 2) {
                    Text("付款截图")
                        .font(AppTypography.caption.weight(.medium))
                        .foregroundStyle(AppColor.ink)
                    if let proof = record.paymentProof {
                        Text(proof.fileName)
                            .font(AppTypography.captionSmall)
                            .foregroundStyle(AppColor.titanium2Text)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AppColor.titanium2)
                    .accessibilityHidden(true)
            }
            .padding(AppSpacing.sm)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                AppColor.tile,
                in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("查看付款截图 \(record.withdrawalNo)")
    }

    private var metaRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                Text("提交时间")
                    .font(AppTypography.captionSmall)
                    .foregroundStyle(AppColor.titanium2Text)
                Text(PersonalFinanceLogic.formatDateTime(record.submittedAt))
                    .font(AppTypography.caption.monospacedDigit())
                    .foregroundStyle(AppColor.ink)
                Spacer(minLength: 0)
            }
            if let reviewerName = record.reviewerName, !reviewerName.isEmpty {
                HStack(alignment: .center, spacing: AppSpacing.xs) {
                    Text("审核人")
                        .font(AppTypography.captionSmall)
                        .foregroundStyle(AppColor.titanium2Text)
                    SalesOrderPersonLabel(
                        name: reviewerName,
                        avatarURL: record.reviewerAvatarURL ?? "",
                        imageStore: avatarImageStore,
                        avatarSize: 18,
                        font: AppTypography.captionSmall,
                        foregroundStyle: AppColor.ink
                    )
                    if let reviewedAt = record.reviewedAt {
                        Text(PersonalFinanceLogic.formatDateTime(reviewedAt))
                            .font(AppTypography.captionSmall.monospacedDigit())
                            .foregroundStyle(AppColor.titanium2Text)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
            }
            else if record.reviewedAt != nil {
                HStack(spacing: AppSpacing.xs) {
                    Text("审核时间")
                        .font(AppTypography.captionSmall)
                        .foregroundStyle(AppColor.titanium2Text)
                    Text(PersonalFinanceLogic.formatDateTime(record.reviewedAt))
                        .font(AppTypography.captionSmall.monospacedDigit())
                        .foregroundStyle(AppColor.ink)
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private var footer: some View {
        HStack(alignment: .center, spacing: AppSpacing.sm) {
            Text("当前余额 \(PersonalFinanceLogic.formatCNY(record.accountBalance))")
                .font(AppTypography.captionSmall.monospacedDigit())
                .foregroundStyle(AppColor.titanium2Text)
                .lineLimit(1)
            Spacer(minLength: 0)
            Button(action: onOpenDetail) {
                Text("详情")
                    .font(AppTypography.caption.weight(.semibold))
                    .foregroundStyle(AppColor.brand)
                    .lineLimit(1)
                    .padding(.horizontal, 16)
                    .frame(height: 30)
                    .background(AppColor.surface, in: Capsule())
                    .overlay {
                        Capsule()
                            .strokeBorder(AppColor.hair, lineWidth: 0.75)
                    }
                    .padding(.vertical, 7)
                    .contentShape(Rectangle())
                    .padding(.vertical, -7)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(record.withdrawalNo)：详情")
        }
    }
}
