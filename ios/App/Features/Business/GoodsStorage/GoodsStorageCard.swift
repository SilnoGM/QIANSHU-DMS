import DesignSystem
import ShipmentStorage
import SwiftUI

/// 货物寄仓卡片：状态/位置、货件与客户、首项产品与成本合计、唛头来源、进行中申请锁定态与详情入口。
struct GoodsStorageCard: View {
    let record: ShipmentStorageRecord
    let imageStore: ShipmentStorageImageStore
    let avatarImageStore: CommunityImageStore
    let onOpenDetail: () -> Void

    private var productSummary: ShipmentStorageProductSummary {
        ShipmentStorageLogic.productSummary(record.lineSummary)
    }

    private var markSummary: ShipmentStorageMarkSummary {
        ShipmentStorageLogic.markSummary(record.containerMarks)
    }

    private var shipmentNoText: String {
        let value = record.shipmentNo?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return value.isEmpty ? "寄仓记录" : value
    }

    private var hasShipmentNo: Bool {
        !(record.shipmentNo?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "").isEmpty
    }

    private var shippingMarkText: String {
        ShipmentStorageLogic.displayText(record.shippingMarkText)
    }

    var body: some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                header
                metaSection
                productSection
                costSection
                factsPanel
                if let claimRequest = record.claimRequest {
                    claimRequestStrip(claimRequest)
                }
                Rectangle()
                    .fill(AppColor.hair)
                    .frame(height: 0.5)
                HStack(spacing: AppSpacing.sm) {
                    Spacer(minLength: 0)
                    detailButton
                }
            }
        }
    }

    // MARK: - 头部

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: AppSpacing.xs) {
                SalesOrderFormBadge(
                    title: record.status.title,
                    style: record.status.tone.tagStyle
                )
                HStack(spacing: 2) {
                    Text(shipmentNoText)
                        .font(hasShipmentNo ? AppTypography.captionData.weight(.semibold) : AppTypography.caption)
                        .foregroundStyle(hasShipmentNo ? AppColor.ink : AppColor.titanium2Text)
                        .lineLimit(1)
                    if hasShipmentNo {
                        WarehouseArrivalCopyButton(
                            text: shipmentNoText,
                            accessibilityLabel: "货件编号"
                        )
                    }
                }
                Spacer(minLength: 0)
                SalesOrderFormBadge(
                    title: record.locationScope.title,
                    style: record.locationScope.tagStyle
                )
            }
            HStack(alignment: .top, spacing: AppSpacing.xs) {
                Image(systemName: "mappin.and.ellipse")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(AppColor.titanium2Text)
                    .padding(.top, 2)
                    .accessibilityHidden(true)
                Text(ShipmentStorageLogic.locationLabel(record))
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var metaSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            metaRow(
                label: "转入寄仓",
                value: ShipmentStorageLogic.formatDateTime(record.createdAt),
                monospaced: true
            )
            metaRow(label: "原单客户", value: record.originCustomerName)
        }
    }

    private func metaRow(label: String, value: String, monospaced: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            Text(label)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .frame(width: 64, alignment: .leading)
            Text(value)
                .font(monospaced ? AppTypography.caption.monospacedDigit() : AppTypography.caption)
                .foregroundStyle(AppColor.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    // MARK: - 产品与成本

    private var productSection: some View {
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        let summary = productSummary
        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            if let first = summary.first {
                HStack(alignment: .center, spacing: AppSpacing.md) {
                    productThumbnail(first)
                    VStack(alignment: .leading, spacing: 4) {
                        SalesOrderFormBadge(
                            title: ShipmentStorageLogic.productNoText(first),
                            style: SalesOrderTagStyle(
                                foreground: AppColor.brand,
                                background: AppColor.brandWash,
                                border: AppColor.brandBorder
                            )
                        )
                        Text(first.productName)
                            .font(AppTypography.caption.weight(.medium))
                            .foregroundStyle(AppColor.ink)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Text("×\(first.quantity)")
                        .font(AppTypography.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(AppColor.ink)
                        .lineLimit(1)
                }
                productHint(summary)
            }
            else {
                Text("—")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium2Text)
                Text("本货件暂无产品")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium2Text)
            }
        }
        .padding(AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.tile, in: shape)
        .overlay {
            shape.strokeBorder(AppColor.hair, lineWidth: 0.75)
        }
    }

    @ViewBuilder
    private func productThumbnail(_ product: ShipmentStorageProductPreview) -> some View {
        if let image = product.mainImage {
            GoodsStorageProductThumbnail(
                storageRecordID: record.id,
                lineID: product.lineID,
                mediaID: image.id,
                imageStore: imageStore,
                size: 44,
                accessibilityLabel: product.productName
            )
        }
        else {
            ZStack {
                AppColor.surface
                Image(systemName: "photo")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(AppColor.titanium2)
                    .accessibilityLabel("暂无产品图片")
            }
            .frame(width: 44, height: 44)
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                    .strokeBorder(AppColor.hair, lineWidth: 0.75)
            }
        }
    }

    @ViewBuilder
    private func productHint(_ summary: ShipmentStorageProductSummary) -> some View {
        if summary.extraCount > 0 {
            HStack(spacing: 0) {
                Text("另有 ")
                Text("\(summary.extraCount) 项产品")
                    .fontWeight(.semibold)
                    .foregroundStyle(AppColor.ink)
                Text("，可在详情中查看")
            }
            .font(AppTypography.caption)
            .foregroundStyle(AppColor.titanium2Text)
            .fixedSize(horizontal: false, vertical: true)
        }
        else if summary.totalCount == 1 {
            HStack(spacing: 0) {
                Text("只有 ")
                Text("1 项产品")
                    .fontWeight(.semibold)
                    .foregroundStyle(AppColor.brand)
                Text("，可在详情中查看")
            }
            .font(AppTypography.caption)
            .foregroundStyle(AppColor.titanium2Text)
        }
        else {
            Text("本货件暂无产品")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
        }
    }

    private var costSection: some View {
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        return HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            Text("成本合计")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
            Spacer(minLength: 0)
            Text(ShipmentStorageLogic.displayAmount(record.cost.totalCostCny, currencyCode: "CNY"))
                .font(AppTypography.sectionTitle.monospacedDigit())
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

    // MARK: - 唛头与来源

    private var factsPanel: some View {
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            factRow(label: "货件唛头") {
                HStack(spacing: AppSpacing.xs) {
                    Text(shippingMarkText)
                        .font(AppTypography.caption)
                        .foregroundStyle(shippingMarkText == "—" ? AppColor.titanium2Text : AppColor.ink)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    if shippingMarkText != "—" {
                        WarehouseArrivalCopyButton(
                            text: shippingMarkText,
                            accessibilityLabel: "货件唛头"
                        )
                    }
                }
            }
            factRow(label: "装柜唛头") {
                HStack(spacing: AppSpacing.xs) {
                    Text(markSummary.visibleText)
                        .font(AppTypography.caption)
                        .foregroundStyle(markSummary.fullText == "—" ? AppColor.titanium2Text : AppColor.ink)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    if markSummary.hiddenCount > 0 {
                        Text("+\(markSummary.hiddenCount)")
                            .font(AppTypography.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(AppColor.titanium)
                    }
                    if markSummary.fullText != "—" {
                        WarehouseArrivalCopyButton(
                            text: markSummary.fullText,
                            accessibilityLabel: "装柜唛头"
                        )
                    }
                }
            }
            factRow(label: "来源销售单") {
                sourceValue(
                    person: record.originIssuer,
                    orderNo: record.originSalesOrderNo,
                    orderLabel: "销售单号"
                )
            }
            factRow(label: "来源采购单") {
                sourceValue(
                    person: record.originPurchaseCreator,
                    orderNo: record.originPurchaseOrderNo,
                    orderLabel: "采购单号"
                )
            }
        }
        .padding(AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.tile, in: shape)
        .overlay {
            shape.strokeBorder(AppColor.hair, lineWidth: 0.75)
        }
    }

    private func factRow<Content: View>(
        label: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(alignment: .top, spacing: AppSpacing.sm) {
            Text(label)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
                .frame(width: 64, alignment: .leading)
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func sourceValue(
        person: ShipmentStoragePerson?,
        orderNo: String,
        orderLabel: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if let person {
                SalesOrderPersonLabel(
                    name: person.displayName,
                    avatarURL: person.avatarURL ?? "",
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
            HStack(spacing: 2) {
                Text(ShipmentStorageLogic.displayText(orderNo))
                    .font(AppTypography.caption.monospacedDigit())
                    .foregroundStyle(orderNo.isEmpty ? AppColor.titanium2Text : AppColor.ink)
                    .lineLimit(1)
                if !orderNo.isEmpty {
                    WarehouseArrivalCopyButton(text: orderNo, accessibilityLabel: orderLabel)
                }
            }
        }
    }

    // MARK: - 申请锁定态与详情入口

    private func claimRequestStrip(_ request: ShipmentStorageClaimRequestSummary) -> some View {
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        return HStack(alignment: .center, spacing: AppSpacing.sm) {
            SalesOrderPersonLabel(
                name: request.applicant.displayName,
                avatarURL: request.applicant.avatarURL ?? "",
                imageStore: avatarImageStore,
                avatarSize: 18,
                font: AppTypography.caption,
                foregroundStyle: AppColor.ink
            )
            Text(ShipmentStorageLogic.claimLockText)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, AppSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.tile, in: shape)
        .overlay {
            shape.strokeBorder(AppColor.hair, lineWidth: 0.75)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(request.applicant.displayName)，\(ShipmentStorageLogic.claimLockText)")
    }

    private var detailButton: some View {
        Button(action: onOpenDetail) {
            Text("详情")
                .font(AppTypography.caption.weight(.semibold))
                .foregroundStyle(AppColor.brand)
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
        .accessibilityLabel("\(shipmentNoText)：详情")
    }
}
