import DesignSystem
import InvoiceRequests
import SwiftUI

/// 开票记录卡片：申请单号与状态、开票主体/照片、关联销售单、金额摘要、寄送与提交信息、详情与补开入口。
struct InvoiceRequestCard: View {
    let record: InvoiceRequestRecord
    let imageStore: InvoiceDocumentImageStore
    let avatarImageStore: CommunityImageStore
    let canCreate: Bool
    let onOpenDetail: () -> Void
    let onPreviewDocument: () -> Void
    let onRefill: () -> Void

    private var salesOrderStatusTitle: String? {
        InvoiceRequestLogic.salesOrderStatusTitle(record.salesOrderStatus)
    }

    var body: some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                header
                buyerSection
                salesOrderSection
                amountSection
                recipientSection
                if record.status == .returned, let reason = record.latestReturnReason, !reason.isEmpty {
                    returnReasonStrip(reason)
                }
                Rectangle()
                    .fill(AppColor.hair)
                    .frame(height: 0.5)
                actionRow
            }
        }
    }

    // MARK: - 头部

    private var header: some View {
        HStack(alignment: .center, spacing: AppSpacing.xs) {
            SalesOrderFormBadge(title: record.status.title, style: record.status.tagStyle)
            HStack(spacing: 2) {
                Text(record.invoiceNo)
                    .font(AppTypography.captionData.weight(.semibold))
                    .foregroundStyle(AppColor.ink)
                    .lineLimit(1)
                WarehouseArrivalCopyButton(text: record.invoiceNo, accessibilityLabel: "申请单号")
            }
            Spacer(minLength: 0)
            if record.lineCount > 0 {
                SalesOrderFormBadge(
                    title: "\(record.lineCount) 项明细",
                    style: SalesOrderTagStyle(
                        foreground: AppColor.titanium,
                        background: AppColor.tile,
                        border: AppColor.hair
                    )
                )
            }
        }
    }

    // MARK: - 开票主体与照片

    private var buyerSection: some View {
        HStack(alignment: .top, spacing: AppSpacing.md) {
            if record.hasDocument {
                Button(action: onPreviewDocument) {
                    InvoiceDocumentThumbnailView(
                        requestID: record.id,
                        imageStore: imageStore,
                        size: 56
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("查看 \(record.invoiceNo) 的发票照片")
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(record.buyerName)
                    .font(AppTypography.secondary.weight(.semibold))
                    .foregroundStyle(AppColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 2) {
                    Text(record.buyerTaxID)
                        .font(AppTypography.caption.monospacedDigit())
                        .foregroundStyle(AppColor.titanium)
                    WarehouseArrivalCopyButton(text: record.buyerTaxID, accessibilityLabel: "统一编号")
                }
                if let remark = record.invoiceRemark, !remark.isEmpty {
                    Text(remark)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: - 关联销售单

    private var salesOrderSection: some View {
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        return HStack(alignment: .center, spacing: AppSpacing.sm) {
            Image(systemName: "link")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(AppColor.titanium2Text)
                .accessibilityHidden(true)
            if let orderNo = record.salesOrderNo, !orderNo.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text(orderNo)
                        .font(AppTypography.caption.monospacedDigit().weight(.medium))
                        .foregroundStyle(AppColor.ink)
                        .lineLimit(1)
                    HStack(spacing: 4) {
                        Text(InvoiceRequestLogic.displayText(record.salesOrderCustomerName))
                            .font(AppTypography.captionSmall)
                            .foregroundStyle(AppColor.titanium2Text)
                            .lineLimit(1)
                        if let status = salesOrderStatusTitle {
                            Text("· \(status)")
                                .font(AppTypography.captionSmall)
                                .foregroundStyle(AppColor.titanium2Text)
                                .lineLimit(1)
                        }
                    }
                }
            }
            else {
                Text("未关联销售单")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium2Text)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, AppSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.tile, in: shape)
        .overlay {
            shape.strokeBorder(AppColor.hair, lineWidth: 0.75)
        }
    }

    // MARK: - 金额

    private var amountSection: some View {
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            if let summary = record.lineSummary, !summary.isEmpty {
                Text(summary)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                Text("总计")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium2Text)
                Spacer(minLength: 0)
                Text(InvoiceRequestLogic.formatTWD(record.totalAmount))
                    .font(AppTypography.sectionTitle.monospacedDigit())
                    .foregroundStyle(AppColor.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Rectangle()
                .fill(AppColor.hair)
                .frame(height: 0.5)
            HStack(alignment: .top, spacing: AppSpacing.md) {
                amountColumn(title: "销售额合计", value: record.salesAmount)
                amountColumn(title: "营业税应税", value: record.taxAmount)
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
            Text(InvoiceRequestLogic.formatTWD(value))
                .font(AppTypography.caption.weight(.medium).monospacedDigit())
                .foregroundStyle(AppColor.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 寄送与提交信息

    private var recipientSection: some View {
        HStack(alignment: .top, spacing: AppSpacing.sm) {
            Image(systemName: "shippingbox")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(AppColor.titanium2Text)
                .padding(.top, 2)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(record.recipientName) · \(record.recipientPhone)")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.ink)
                    .lineLimit(1)
                Text(record.recipientAddress)
                    .font(AppTypography.captionSmall)
                    .foregroundStyle(AppColor.titanium2Text)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    private func returnReasonStrip(_ reason: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        return HStack(alignment: .top, spacing: AppSpacing.sm) {
            Image(systemName: "arrow.uturn.backward.circle.fill")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(AppColor.destructive)
                .accessibilityHidden(true)
            Text("退回原因：\(reason)")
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

    // MARK: - 底部操作

    private var actionRow: some View {
        HStack(alignment: .center, spacing: AppSpacing.sm) {
            SalesOrderPersonLabel(
                name: record.creatorName,
                avatarURL: record.creatorAvatarURL ?? "",
                imageStore: avatarImageStore,
                avatarSize: 18,
                font: AppTypography.captionSmall,
                foregroundStyle: AppColor.titanium
            )
            Text(InvoiceRequestLogic.formatDateTime(record.submittedAt))
                .font(AppTypography.captionSmall.monospacedDigit())
                .foregroundStyle(AppColor.titanium2Text)
                .lineLimit(1)
            Spacer(minLength: 0)
            footerActionButton(
                title: "详情",
                accessibilityLabel: "\(record.invoiceNo)：详情",
                action: onOpenDetail
            )
            if record.status == .returned && canCreate {
                footerActionButton(
                    title: "重新填写",
                    accessibilityLabel: "\(record.invoiceNo)：重新填写",
                    action: onRefill
                )
            }
        }
    }

    private func footerActionButton(
        title: String,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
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
        .accessibilityLabel(accessibilityLabel)
    }
}
