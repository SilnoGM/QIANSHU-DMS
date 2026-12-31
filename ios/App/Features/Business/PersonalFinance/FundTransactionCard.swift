import DesignSystem
import PersonalFinance
import SwiftUI

/// 个人流水卡片：入账类型/来源、摘要与单号、方向金额与余额、批次/冲账标签与详情入口。
struct FundTransactionCard: View {
    let transaction: FundTransaction
    let onOpenDetail: () -> Void

    var body: some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                header
                sourceRow
                amountRow
                footer
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: AppSpacing.sm) {
            Image(systemName: categoryIcon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(transaction.businessCategory.tone.tagStyle.foreground)
                .frame(width: 34, height: 34)
                .background(
                    transaction.businessCategory.tone.tagStyle.background,
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                )
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: AppSpacing.xs) {
                    Text(transaction.batchNo)
                        .font(AppTypography.captionData.weight(.semibold))
                        .foregroundStyle(AppColor.ink)
                        .lineLimit(1)
                    Text(PersonalFinanceLogic.formatDateTime(transaction.postedAt))
                        .font(AppTypography.captionSmall.monospacedDigit())
                        .foregroundStyle(AppColor.titanium2Text)
                        .lineLimit(1)
                }
                HStack(spacing: AppSpacing.xs) {
                    Text(transaction.postingTypeName)
                        .font(AppTypography.caption.weight(.medium))
                        .foregroundStyle(AppColor.ink)
                        .lineLimit(1)
                    if let batchTitle = transaction.batchKind.title {
                        SalesOrderFormBadge(title: batchTitle, style: transaction.batchKind.tone.tagStyle)
                    }
                    if let reversalTitle = transaction.reversalStatus.title {
                        SalesOrderFormBadge(title: reversalTitle, style: transaction.reversalStatus.tone.tagStyle)
                    }
                }
                Text("\(transaction.businessSourceName) · \(transaction.businessCategory.title)")
                    .font(AppTypography.captionSmall)
                    .foregroundStyle(AppColor.titanium2Text)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }

    private var categoryIcon: String {
        switch transaction.businessCategory {
        case .revenue: "arrow.up.right"
        case .cost: "cart"
        case .adjustment: "slider.horizontal.3"
        case .neutral: "circle"
        }
    }

    private var sourceRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                Text(PersonalFinanceLogic.transactionHeadline(transaction))
                    .font(AppTypography.caption.weight(.medium))
                    .foregroundStyle(AppColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if transaction.source?.resolved == false {
                    SalesOrderFormBadge(title: "仅摘要（待回填）", style: .warning)
                }
            }
            if let documentNo = PersonalFinanceLogic.transactionDocumentNo(transaction) {
                Text("业务单：\(documentNo)")
                    .font(AppTypography.captionSmall.monospacedDigit())
                    .foregroundStyle(AppColor.titanium)
                    .lineLimit(1)
            }
            else {
                Text("无关联业务单")
                    .font(AppTypography.captionSmall)
                    .foregroundStyle(AppColor.titanium2Text)
            }
            if let source = transaction.source {
                HStack(spacing: AppSpacing.md) {
                    if let customer = source.customerName, !customer.isEmpty {
                        Text("客户：\(customer)")
                    }
                    if let supplier = source.supplierName, !supplier.isEmpty {
                        Text("供应商：\(supplier)")
                    }
                }
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
                .lineLimit(1)
                if let details = PersonalFinanceLogic.sourceDetailsText(source.details) {
                    Text(details)
                        .font(AppTypography.captionSmall)
                        .foregroundStyle(AppColor.titanium2Text)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var amountRow: some View {
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                SalesOrderFormBadge(title: transaction.direction.title, style: transaction.direction.tone.tagStyle)
                Text(PersonalFinanceLogic.formatLedgerAmount(direction: transaction.direction, amount: transaction.amount))
                    .font(AppTypography.sectionTitle.weight(.semibold).monospacedDigit())
                    .foregroundStyle(transaction.direction == .debit ? AppColor.destructive : AppColor.brand)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
            }
            Rectangle()
                .fill(AppColor.hair)
                .frame(height: 0.5)
            HStack(alignment: .top, spacing: AppSpacing.md) {
                amountColumn(title: "账户余额", value: transaction.balanceAfter)
                amountColumn(title: "变动前余额", value: transaction.balanceBefore)
                amountColumn(title: "业务核算基准", value: transaction.businessAmount)
            }
        }
        .padding(AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.tile, in: shape)
        .overlay {
            shape.strokeBorder(AppColor.hair, lineWidth: 0.75)
        }
    }

    private func amountColumn(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
                .lineLimit(2)
            Text(PersonalFinanceLogic.formatCNY(value))
                .font(AppTypography.caption.weight(.medium).monospacedDigit())
                .foregroundStyle(AppColor.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var footer: some View {
        HStack(alignment: .center, spacing: AppSpacing.sm) {
            Text("摘要：\(transaction.summary)")
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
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
            .accessibilityLabel("流水详情 \(transaction.batchNo)")
        }
    }
}
