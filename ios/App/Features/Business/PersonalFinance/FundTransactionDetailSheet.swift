import DesignSystem
import PersonalFinance
import SwiftUI

/// 个人流水只读详情抽屉：直接使用列表行数据，不额外请求。
struct FundTransactionDetailSheet: View {
    let transaction: FundTransaction

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "流水详情",
            subtitle: "#\(transaction.accountSequence) · \(transaction.batchNo)",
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
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            sourceSection
            postingSection
            amountSection
            infoSection
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.sm)
        .padding(.bottom, AppSpacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var sourceSection: some View {
        SalesOrderFormSection(title: "来源说明") {
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                HStack(spacing: AppSpacing.xs) {
                    Text(PersonalFinanceLogic.transactionHeadline(transaction))
                        .font(AppTypography.secondary.weight(.semibold))
                        .foregroundStyle(AppColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    if transaction.source?.resolved == false {
                        SalesOrderFormBadge(title: "仅摘要（待回填）", style: .warning)
                    }
                }
                if let source = transaction.source {
                    if let documentNo = source.documentNo, !documentNo.isEmpty {
                        Text(documentNo)
                            .font(AppTypography.caption.monospacedDigit())
                            .foregroundStyle(AppColor.titanium2Text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(spacing: AppSpacing.md) {
                        if let customer = source.customerName, !customer.isEmpty {
                            Text("客户：\(customer)")
                        }
                        if let supplier = source.supplierName, !supplier.isEmpty {
                            Text("供应商：\(supplier)")
                        }
                    }
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                    .fixedSize(horizontal: false, vertical: true)
                    if !source.details.isEmpty {
                        LazyVGrid(
                            columns: [
                                GridItem(.flexible(), alignment: .topLeading),
                                GridItem(.flexible(), alignment: .topLeading),
                            ],
                            alignment: .leading,
                            spacing: AppSpacing.md
                        ) {
                            ForEach(Array(source.details.enumerated()), id: \.offset) { _, detail in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(detail.label)
                                        .font(AppTypography.captionSmall)
                                        .foregroundStyle(AppColor.titanium2Text)
                                    Text(detail.value)
                                        .font(AppTypography.caption)
                                        .foregroundStyle(AppColor.ink)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                }
                else {
                    Text(transaction.summary)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var postingSection: some View {
        SalesOrderFormSection(title: "入账信息") {
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                HStack(spacing: AppSpacing.xs) {
                    Text(transaction.postingTypeName)
                        .font(AppTypography.caption.weight(.semibold))
                        .foregroundStyle(AppColor.ink)
                    if let batchTitle = transaction.batchKind.title {
                        SalesOrderFormBadge(title: batchTitle, style: transaction.batchKind.tone.tagStyle)
                    }
                    if let reversalTitle = transaction.reversalStatus.title {
                        SalesOrderFormBadge(title: reversalTitle, style: transaction.reversalStatus.tone.tagStyle)
                    }
                }
                Text("\(transaction.businessSourceName) · \(transaction.businessCategory.title)")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var amountSection: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return VStack(alignment: .leading, spacing: AppSpacing.md) {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                HStack(spacing: AppSpacing.xs) {
                    SalesOrderFormBadge(title: transaction.direction.title, style: transaction.direction.tone.tagStyle)
                    Text(PersonalFinanceLogic.formatLedgerAmount(direction: transaction.direction, amount: transaction.amount))
                        .font(AppTypography.sectionTitle.weight(.semibold).monospacedDigit())
                        .foregroundStyle(transaction.direction == .debit ? AppColor.destructive : AppColor.brand)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                Spacer(minLength: 0)
            }
            Rectangle()
                .fill(AppColor.hair)
                .frame(height: 0.5)
            HStack(alignment: .top, spacing: AppSpacing.md) {
                balanceColumn(title: "账户余额", value: transaction.balanceAfter)
                balanceColumn(title: "变动前余额", value: transaction.balanceBefore)
                balanceColumn(title: "业务核算基准", value: transaction.businessAmount)
            }
        }
        .padding(AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.tile, in: shape)
        .overlay {
            shape.strokeBorder(AppColor.hair, lineWidth: 0.75)
        }
    }

    private func balanceColumn(title: String, value: String) -> some View {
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

    private var infoSection: some View {
        SalesOrderFormSection(title: "时间与单据") {
            field("记账时间", PersonalFinanceLogic.formatDateTime(transaction.postedAt), monospaced: true)
            field("业务发生时间", PersonalFinanceLogic.formatDateTime(transaction.businessOccurredAt), monospaced: true)
            field("业务核算基准", PersonalFinanceLogic.formatCNY(transaction.businessAmount), monospaced: true)
            field("摘要", transaction.summary)
            field(
                "业务单号",
                PersonalFinanceLogic.transactionDocumentNo(transaction) ?? "无关联业务单",
                monospaced: true
            )
            field("批次号", transaction.batchNo, monospaced: true)
            if let reversalTitle = transaction.reversalStatus.title {
                field("冲账状态", reversalTitle)
            }
        }
    }

    private func field(_ title: String, _ value: String, monospaced: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
            Text(value)
                .font(monospaced ? AppTypography.caption.monospacedDigit() : AppTypography.caption)
                .foregroundStyle(AppColor.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
