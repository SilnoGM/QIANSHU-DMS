import DesignSystem
import PurchaseOrders
import PurchaseShipments
import SwiftUI

/// 到仓货件单列卡片：货件编号/状态、唛头、目的地仓库、产品预览、销售来源、物流单号与时间。
///
/// 主体点击进入货件详情；已到仓视图可展示「复制出货信息」只读动作。
struct WarehouseArrivalCard: View {
    let item: ShipmentListItem
    let view: ShipmentView
    let imageStore: PurchaseOrderImageStore
    let actions: [PurchaseOrderCardAction]
    let onOpen: () -> Void

    private var markText: String? {
        let trimmed = item.shippingMarkText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    private var trackingText: String? {
        let trimmed = item.trackingNo?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    private var shipmentNoText: String {
        ShipmentLogic.shipmentNoText(item.shipmentNo)
    }

    private var hasShipmentNo: Bool {
        !(item.shipmentNo?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    }

    var body: some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                headerRow

                Button(action: onOpen) {
                    VStack(alignment: .leading, spacing: AppSpacing.sm) {
                        markBlock
                        destinationBlock
                        productPanel
                        sourceBlock
                        trackingAndTimingBlock
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(accessibilitySummary)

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

            PurchaseOrderStatusBadge(title: view.title, tone: viewTone)
        }
    }

    private var viewTone: PurchaseOrderTone {
        switch view {
        case .shipped: .info
        case .warehouseReceived: .success
        }
    }

    private var markBlock: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("货件唛头")
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
            HStack(spacing: AppSpacing.xs) {
                Text(markText ?? "未记录唛头")
                    .font(markText == nil ? AppTypography.caption : AppTypography.secondary.weight(.medium))
                    .foregroundStyle(markText == nil ? AppColor.titanium : AppColor.ink)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if let markText {
                    WarehouseArrivalCopyButton(text: markText, accessibilityLabel: "货件唛头")
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var destinationBlock: some View {
        HStack(spacing: 6) {
            Image(systemName: "building.2")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(AppColor.titanium2)
                .accessibilityHidden(true)
            Text("目的地仓库")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
            Text(ShipmentLogic.destinationWarehouseText(for: item))
                .font(AppTypography.caption.weight(.medium))
                .foregroundStyle(AppColor.ink)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private var productPanel: some View {
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: AppSpacing.sm) {
                WarehouseArrivalProductThumbs(
                    orderID: item.purchaseOrder.id,
                    lineSummary: item.lineSummary,
                    imageStore: imageStore
                )
                Spacer(minLength: 0)
            }
            Text(item.lineSummary.summaryText)
                .font(AppTypography.caption.weight(.medium))
                .foregroundStyle(AppColor.titanium)
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, AppSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.tile, in: shape)
        .overlay {
            shape.strokeBorder(AppColor.hair, lineWidth: 0.75)
        }
    }

    @ViewBuilder
    private var sourceBlock: some View {
        if let salesSource = item.salesSource {
            VStack(alignment: .leading, spacing: 3) {
                Text(salesSource.customerName)
                    .font(AppTypography.secondary.weight(.medium))
                    .foregroundStyle(AppColor.ink)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 4) {
                    Image(systemName: "link")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(AppColor.titanium2)
                        .accessibilityHidden(true)
                    Text(salesSource.orderNo)
                        .font(AppTypography.caption.weight(.medium).monospacedDigit())
                        .foregroundStyle(AppColor.titanium)
                        .lineLimit(1)
                }
            }
        }
        else {
            Text(ShipmentLogic.sourceEmptyText(purchaseType: item.purchaseOrder.purchaseType))
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
        }
    }

    private var trackingAndTimingBlock: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: AppSpacing.xs) {
                Text("物流单号")
                    .font(AppTypography.captionSmall)
                    .foregroundStyle(AppColor.titanium2Text)
                Text(trackingText ?? "未填写")
                    .font(trackingText == nil ? AppTypography.caption : AppTypography.caption.monospacedDigit())
                    .foregroundStyle(trackingText == nil ? AppColor.titanium2Text : AppColor.ink)
                    .lineLimit(1)
                if let trackingText {
                    WarehouseArrivalCopyButton(text: trackingText, accessibilityLabel: "物流单号")
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: AppSpacing.xs) {
                Text(view == .shipped ? "发货时间" : "到仓时间")
                    .font(AppTypography.captionSmall)
                    .foregroundStyle(AppColor.titanium2Text)
                Text(ShipmentFormatting.formatDateTime(view == .shipped ? item.shippedAt : item.warehouseReceivedAt))
                    .font(AppTypography.caption.monospacedDigit())
                    .foregroundStyle(AppColor.titanium)
                    .lineLimit(1)

                if view == .warehouseReceived {
                    Spacer(minLength: AppSpacing.xs)
                    if let receiver = item.warehouseReceivedBy {
                        Text(receiver.initial)
                            .font(AppTypography.captionSmall.weight(.semibold))
                            .foregroundStyle(AppColor.titanium)
                            .frame(width: 18, height: 18)
                            .background(AppColor.tile, in: Circle())
                        Text(receiver.displayName)
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                            .lineLimit(1)
                    }
                    else {
                        Text("入仓人 —")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium2Text)
                    }
                }
                else {
                    Spacer(minLength: 0)
                }
            }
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

    private var accessibilitySummary: String {
        let source = item.salesSource.map { "\($0.customerName) \($0.orderNo)" }
            ?? ShipmentLogic.sourceEmptyText(purchaseType: item.purchaseOrder.purchaseType)
        let time = ShipmentFormatting.formatDateTime(view == .shipped ? item.shippedAt : item.warehouseReceivedAt)
        return "\(shipmentNoText)，\(view.title)，唛头 \(markText ?? "未记录")，目的地仓库 \(ShipmentLogic.destinationWarehouseText(for: item))，\(item.lineSummary.summaryText)，\(source)，\(view == .shipped ? "发货时间" : "到仓时间") \(time)"
    }
}
