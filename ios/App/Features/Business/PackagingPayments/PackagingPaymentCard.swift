import DesignSystem
import PurchaseOrders
import PurchaseShipments
import SwiftUI
import UIKit

/// 凭证预览目标：记录、货件编号与图片类别。
struct PackagingProofPreviewItem: Identifiable, Hashable {
    let recordID: String
    let shipmentNo: String
    let kind: PackagingProofKind

    var id: String {
        "\(recordID)|\(kind.rawValue)"
    }
}

/// 木架付款卡片：货件/状态、包装信息、关联单据、归属人与提报/付款信息、凭证缩略图与行内动作。
struct PackagingPaymentCard: View {
    let record: PackagingPaymentRecord
    let imageStore: PackagingCostImageStore
    let avatarImageStore: CommunityImageStore
    let proofKinds: [PackagingProofKind]
    let actions: [PurchaseOrderCardAction]
    let onPreview: (PackagingProofKind) -> Void

    private var shipmentNoText: String {
        let trimmed = record.shipmentNo.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "—" : trimmed
    }

    private var hasShipmentNo: Bool {
        !record.shipmentNo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var markText: String {
        let trimmed = record.shippingMarkText.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "—" : trimmed
    }

    private var remarkText: String? {
        let trimmed = record.remark?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    private var paymentRemarkText: String? {
        let trimmed = record.paymentReceipt?.remark?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    var body: some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                headerRow
                markBlock
                packagingPanel
                orderInfo
                personInfo
                if record.status == .paid {
                    paidInfo
                }
                if let remarkText {
                    remarkBlock(title: "备注", text: remarkText)
                }
                if let paymentRemarkText {
                    remarkBlock(title: "付款备注", text: paymentRemarkText)
                }
                if !proofKinds.isEmpty {
                    proofsBlock
                }
                if !actions.isEmpty {
                    Rectangle()
                        .fill(AppColor.hair)
                        .frame(height: 0.5)
                    HStack(spacing: AppSpacing.sm) {
                        Spacer(minLength: 0)
                        ForEach(actions) { action in
                            cardActionButton(action)
                        }
                    }
                }
            }
        }
    }

    private var headerRow: some View {
        HStack(alignment: .center, spacing: AppSpacing.sm) {
            HStack(spacing: AppSpacing.xs) {
                Text(shipmentNoText)
                    .font(AppTypography.captionData.weight(.semibold))
                    .foregroundStyle(hasShipmentNo ? AppColor.ink : AppColor.titanium2Text)
                    .lineLimit(1)
                if hasShipmentNo {
                    WarehouseArrivalCopyButton(text: shipmentNoText, accessibilityLabel: "货件编号")
                }
            }
            Spacer(minLength: 0)
            PurchaseOrderStatusBadge(title: record.status.paymentTitle, tone: statusTone)
        }
    }

    private var statusTone: PurchaseOrderTone {
        switch record.status {
        case .pendingPayment: .warning
        case .paid: .success
        case .cancelled: .neutral
        }
    }

    private var markBlock: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("货件唛头")
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
            Text(markText)
                .font(markText == "—" ? AppTypography.caption : AppTypography.secondary.weight(.medium))
                .foregroundStyle(markText == "—" ? AppColor.titanium : AppColor.ink)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var packagingPanel: some View {
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        return HStack(alignment: .center, spacing: AppSpacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                Text(record.packagingTypeName)
                    .font(AppTypography.secondary.weight(.medium))
                    .foregroundStyle(AppColor.ink)
                    .lineLimit(2)
                Text(record.packagingVendor.title)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
            }
            Spacer(minLength: 0)
            Text(PackagingPaymentLogic.displayAmount(record))
                .font(AppTypography.secondary.weight(.semibold).monospacedDigit())
                .foregroundStyle(AppColor.ink)
                .lineLimit(1)
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, AppSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.tile, in: shape)
        .overlay {
            shape.strokeBorder(AppColor.hair, lineWidth: 0.75)
        }
    }

    private var orderInfo: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            infoRow(label: "采购订单编号", value: valueText(record.purchaseOrderNo))
            infoRow(label: "销售来源编号", value: valueText(record.salesOrderNo))
        }
    }

    private var personInfo: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            personRow(label: "归属人", person: record.owner)
            personRow(label: "提报人", person: record.submittedBy)
            infoRow(label: "提报时间", value: ShipmentFormatting.formatDateTime(record.submittedAt))
        }
    }

    private var paidInfo: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            if let paidBy = record.paidBy {
                personRow(label: "付款人", person: paidBy)
            }
            else {
                infoRow(label: "付款人", value: "—")
            }
            infoRow(label: "付款时间", value: ShipmentFormatting.formatDateTime(record.paidAt))
        }
    }

    private var proofsBlock: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text("截图凭证")
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
            HStack(alignment: .top, spacing: AppSpacing.md) {
                ForEach(proofKinds) { kind in
                    PackagingPaymentProofThumbnail(
                        requestID: record.id,
                        kind: kind,
                        imageStore: imageStore,
                        onPreview: {
                            onPreview(kind)
                        }
                    )
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func remarkBlock(title: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
            Text(text)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func infoRow(label: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            Text(label)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .frame(width: 88, alignment: .leading)
            Text(value)
                .font(AppTypography.caption.monospacedDigit())
                .foregroundStyle(value == "—" ? AppColor.titanium2Text : AppColor.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private func personRow(label: String, person: PackagingPerson) -> some View {
        HStack(alignment: .center, spacing: AppSpacing.sm) {
            Text(label)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .frame(width: 88, alignment: .leading)
            SalesOrderPersonLabel(
                name: person.displayName,
                avatarURL: person.avatarURL,
                imageStore: avatarImageStore,
                avatarSize: 18,
                font: AppTypography.caption,
                foregroundStyle: AppColor.ink
            )
            Spacer(minLength: 0)
        }
    }

    private func cardActionButton(_ action: PurchaseOrderCardAction) -> some View {
        Button(action: action.action) {
            HStack(spacing: 5) {
                Image(systemName: action.systemImage)
                    .font(.system(size: 12, weight: .medium))
                Text(action.title)
                    .font(AppTypography.caption.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(action.isDestructive ? AppColor.destructive : AppColor.brand)
            .padding(.horizontal, 12)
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
        .fixedSize()
        .accessibilityLabel(action.title)
    }

    private func valueText(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "—" : trimmed
    }
}

/// 凭证缩略图：会话缓存加载、失败占位、点击已加载图片预览。
private struct PackagingPaymentProofThumbnail: View {
    let requestID: String
    let kind: PackagingProofKind
    let imageStore: PackagingCostImageStore
    let onPreview: () -> Void

    private var image: UIImage? {
        imageStore.image(requestID: requestID, kind: kind)
    }

    private var failed: Bool {
        imageStore.didFail(requestID: requestID, kind: kind)
    }

    var body: some View {
        VStack(spacing: 4) {
            Group {
                if let image {
                    Button(action: onPreview) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 56, height: 56)
                            .clipShape(RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                                    .strokeBorder(AppColor.hair, lineWidth: 0.75)
                            }
                            .contentShape(RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("查看\(kind.title)")
                }
                else {
                    VStack(spacing: 3) {
                        Image(systemName: failed ? "exclamationmark.triangle" : "photo")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(AppColor.titanium2)
                        if failed {
                            Text("读取失败")
                                .font(.system(size: 9, weight: .medium))
                                .foregroundStyle(AppColor.titanium)
                                .lineLimit(1)
                        }
                    }
                    .frame(width: 56, height: 56)
                    .background(
                        AppColor.tile,
                        in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                            .strokeBorder(AppColor.hair, lineWidth: 0.75)
                    }
                    .accessibilityLabel(failed ? "\(kind.title)读取失败" : kind.title)
                }
            }
            .frame(width: 56, height: 56)
            Text(kind.shortTitle)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
                .lineLimit(1)
        }
        .task(id: "\(requestID)|\(kind.rawValue)") {
            await imageStore.loadImage(requestID: requestID, kind: kind)
        }
    }
}
