import DesignSystem
import ShipmentStorage
import SwiftUI
import UIKit

/// 寄仓详情抽屉：每次打开重新读取详情，展示基础信息与装柜信息两个页签。
struct GoodsStorageDetailSheet: View {
    let avatarImageStore: CommunityImageStore
    let imageStore: ShipmentStorageImageStore
    let onUnauthorized: @MainActor () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var model: GoodsStorageDetailModel
    @State private var previewImage: ProductFullscreenImage?

    init(
        record: ShipmentStorageRecord,
        service: (any ShipmentStorageServing)?,
        avatarImageStore: CommunityImageStore,
        imageStore: ShipmentStorageImageStore,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.avatarImageStore = avatarImageStore
        self.imageStore = imageStore
        self.onUnauthorized = onUnauthorized
        _model = State(initialValue: GoodsStorageDetailModel(
            record: record,
            service: service,
            onUnauthorized: onUnauthorized
        ))
    }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "寄仓详情",
            subtitle: subtitle,
            isCloseDisabled: false,
            maxContentHeight: 660,
            maxSheetHeight: 860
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
        .fullScreenCover(item: $previewImage) { item in
            ProductImageViewer(image: item.image)
        }
    }

    private var subtitle: String? {
        let value = model.displayRecord.shipmentNo?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return value.isEmpty ? nil : value
    }

    @ViewBuilder
    private var content: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            if model.isLoading, model.detail == nil {
                QsLoadingView("正在加载寄仓详情…")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, AppSpacing.xl)
            }
            else if let error = model.errorMessage, model.detail == nil {
                QsErrorBanner(error, retryTitle: "重试", onRetry: {
                    Task { await model.load() }
                })
            }
            else if let detail = model.detail {
                statusRow(detail.record)
                detailTabs
                switch model.selectedTab {
                case .basic:
                    basicContent(detail)
                case .container:
                    containerContent(detail)
                }
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.sm)
        .padding(.bottom, AppSpacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func statusRow(_ record: ShipmentStorageRecord) -> some View {
        HStack(spacing: AppSpacing.sm) {
            SalesOrderFormBadge(
                title: record.status.title,
                style: record.status.tone.tagStyle
            )
            Spacer(minLength: 0)
        }
    }

    private var detailTabs: some View {
        QsSegmentedTabs(
            options: [
                QsSegmentedTabOption(title: GoodsStorageDetailTab.basic.title, value: GoodsStorageDetailTab.basic),
                QsSegmentedTabOption(title: model.containerTabTitle, value: GoodsStorageDetailTab.container),
            ],
            selection: Binding(
                get: { model.selectedTab },
                set: { model.selectTab($0) }
            ),
            layout: .equalWidth,
            style: .brand
        )
    }

    // MARK: - 基础信息

    private func basicContent(_ detail: ShipmentStorageDetail) -> some View {
        let record = detail.record
        return VStack(alignment: .leading, spacing: AppSpacing.lg) {
            overviewSection(record)
            productsSection(record)
            markSourceSection(detail)
            costSection(record)
            if !detail.costTransfers.isEmpty {
                costTransfersSection(detail.costTransfers)
            }
            locationHistorySection(detail.locationEvents)
        }
    }

    private func overviewSection(_ record: ShipmentStorageRecord) -> some View {
        SalesOrderFormSection(title: "概览") {
            LazyVGrid(
                columns: [
                    GridItem(.flexible(), alignment: .topLeading),
                    GridItem(.flexible(), alignment: .topLeading),
                ],
                alignment: .leading,
                spacing: AppSpacing.md
            ) {
                shipmentNoField(record.shipmentNo)
                field(
                    title: "寄仓位置",
                    value: ShipmentStorageLogic.locationLabel(record)
                )
                field(title: "原单客户", value: record.originCustomerName)
                field(
                    title: "转入寄仓",
                    value: ShipmentStorageLogic.formatDateTime(record.createdAt),
                    monospaced: true
                )
            }
        }
    }

    private func shipmentNoField(_ raw: String?) -> some View {
        let value = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return VStack(alignment: .leading, spacing: 3) {
            Text("货件编号")
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
            if value.isEmpty {
                Text("—")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium2Text)
            }
            else {
                HStack(spacing: 2) {
                    Text(value)
                        .font(AppTypography.captionData.weight(.semibold))
                        .foregroundStyle(AppColor.ink)
                        .lineLimit(1)
                    WarehouseArrivalCopyButton(text: value, accessibilityLabel: "货件编号")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func productsSection(_ record: ShipmentStorageRecord) -> some View {
        SalesOrderFormSection(title: "产品") {
            if record.lineSummary.previews.isEmpty {
                Text("暂无产品。")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
            }
            else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(record.lineSummary.previews.enumerated()), id: \.element.id) { index, product in
                        if index > 0 {
                            Rectangle()
                                .fill(AppColor.hair)
                                .frame(height: 0.5)
                                .padding(.vertical, AppSpacing.sm)
                        }
                        productRow(record: record, product: product)
                    }
                }
            }
        }
    }

    private func productRow(
        record: ShipmentStorageRecord,
        product: ShipmentStorageProductPreview
    ) -> some View {
        HStack(alignment: .center, spacing: AppSpacing.md) {
            if let image = product.mainImage {
                GoodsStorageProductThumbnail(
                    storageRecordID: record.id,
                    lineID: product.lineID,
                    mediaID: image.id,
                    imageStore: imageStore,
                    size: 56,
                    accessibilityLabel: product.productName,
                    onPreview: { loaded in
                        previewImage = ProductFullscreenImage(id: image.id, image: loaded)
                    }
                )
            }
            else {
                ZStack {
                    AppColor.tile
                    Image(systemName: "photo")
                        .font(.system(size: 15, weight: .regular))
                        .foregroundStyle(AppColor.titanium2)
                        .accessibilityLabel("暂无产品图片")
                }
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                        .strokeBorder(AppColor.hair, lineWidth: 0.75)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                SalesOrderFormBadge(
                    title: ShipmentStorageLogic.productNoText(product),
                    style: SalesOrderTagStyle(
                        foreground: AppColor.brand,
                        background: AppColor.brandWash,
                        border: AppColor.brandBorder
                    )
                )
                Text(product.productName)
                    .font(AppTypography.secondary.weight(.medium))
                    .foregroundStyle(AppColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Text("×\(product.quantity)")
                .font(AppTypography.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(AppColor.ink)
                .lineLimit(1)
        }
    }

    private func markSourceSection(_ detail: ShipmentStorageDetail) -> some View {
        let record = detail.record
        let shippingMark = ShipmentStorageLogic.displayText(record.shippingMarkText)
        let containerMarkText = ShipmentStorageLogic.detailContainerMarkText(
            items: detail.containerLoadingItems
        )
        return SalesOrderFormSection(title: "唛头与来源") {
            detailRow(label: "货件唛头") {
                copyableText(shippingMark, copyValue: shippingMark == "—" ? nil : shippingMark, label: "货件唛头")
            }
            detailRow(label: "装柜唛头") {
                copyableText(
                    containerMarkText ?? "—",
                    copyValue: containerMarkText,
                    label: "装柜唛头"
                )
            }
            detailRow(label: "来源销售单") {
                sourceValue(person: record.originIssuer, orderNo: record.originSalesOrderNo, label: "销售单号")
            }
            detailRow(label: "来源采购单") {
                sourceValue(
                    person: record.originPurchaseCreator,
                    orderNo: record.originPurchaseOrderNo,
                    label: "采购单号"
                )
            }
        }
    }

    private func copyableText(_ text: String, copyValue: String?, label: String) -> some View {
        HStack(spacing: AppSpacing.xs) {
            Text(text)
                .font(AppTypography.caption)
                .foregroundStyle(text == "—" ? AppColor.titanium2Text : AppColor.ink)
                .fixedSize(horizontal: false, vertical: true)
            if let copyValue {
                WarehouseArrivalCopyButton(text: copyValue, accessibilityLabel: label)
            }
        }
    }

    private func sourceValue(
        person: ShipmentStoragePerson?,
        orderNo: String,
        label: String
    ) -> some View {
        HStack(spacing: AppSpacing.xs) {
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
            copyableText(
                ShipmentStorageLogic.displayText(orderNo),
                copyValue: orderNo.isEmpty ? nil : orderNo,
                label: label
            )
            Spacer(minLength: 0)
        }
    }

    private func costSection(_ record: ShipmentStorageRecord) -> some View {
        let totalShape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        return SalesOrderFormSection(title: "成本快照") {
            VStack(alignment: .leading, spacing: 4) {
                Text("成本合计")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                Text(ShipmentStorageLogic.displayAmount(record.cost.totalCostCny, currencyCode: "CNY"))
                    .font(AppTypography.feedNumber)
                    .foregroundStyle(AppColor.brand)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(AppSpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AppColor.brandWash, in: totalShape)
            .overlay {
                totalShape.strokeBorder(AppColor.brandBorder, lineWidth: 0.75)
            }

            HStack(alignment: .top, spacing: AppSpacing.sm) {
                costTile(
                    title: "采购成本",
                    value: ShipmentStorageLogic.displayAmount(record.cost.purchaseCostCny, currencyCode: "CNY")
                )
                costTile(
                    title: "包装成本",
                    value: ShipmentStorageLogic.hasPositiveAmount(record.cost.packagingCostCny)
                        ? ShipmentStorageLogic.displayAmount(record.cost.packagingCostCny, currencyCode: "CNY")
                        : "—"
                )
            }
        }
    }

    private func costTile(title: String, value: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        return VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
            Text(value)
                .font(AppTypography.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(value == "—" ? AppColor.titanium2Text : AppColor.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, AppSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.tile, in: shape)
        .overlay {
            shape.strokeBorder(AppColor.hair, lineWidth: 0.75)
        }
    }

    private func costTransfersSection(_ transfers: [ShipmentStorageCostTransfer]) -> some View {
        SalesOrderFormSection(title: "成本转移") {
            VStack(spacing: AppSpacing.sm) {
                ForEach(transfers) { transfer in
                    costTransferRow(transfer)
                }
            }
        }
    }

    private func costTransferRow(_ transfer: ShipmentStorageCostTransfer) -> some View {
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        let amountColor = transfer.direction == .release ? AppColor.brand : AppColor.destructive
        return HStack(alignment: .top, spacing: AppSpacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                Text(transfer.direction.title)
                    .font(AppTypography.secondary.weight(.medium))
                    .foregroundStyle(AppColor.ink)
                Text(ShipmentStorageLogic.costTransferBatchText(transfer.batchNos))
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium2Text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 2) {
                Text(ShipmentStorageLogic.displayAmount(transfer.amountCny, currencyCode: "CNY"))
                    .font(AppTypography.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(amountColor)
                Text(ShipmentStorageLogic.formatDateTime(transfer.occurredAt))
                    .font(AppTypography.captionSmall.monospacedDigit())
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

    private func locationHistorySection(_ events: [ShipmentStorageLocationEvent]) -> some View {
        SalesOrderFormSection(title: "位置历史") {
            if events.isEmpty {
                Text("暂无移动记录。")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
            }
            else {
                VStack(spacing: AppSpacing.sm) {
                    ForEach(events) { event in
                        locationEventRow(event)
                    }
                }
            }
        }
    }

    private func locationEventRow(_ event: ShipmentStorageLocationEvent) -> some View {
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        return HStack(alignment: .top, spacing: AppSpacing.sm) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                    Text(ShipmentStorageLogic.locationEventFromLabel(event))
                        .foregroundStyle(AppColor.titanium)
                    Image(systemName: "arrow.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(AppColor.titanium2)
                        .accessibilityHidden(true)
                    Text(ShipmentStorageLogic.locationEventToLabel(event))
                        .foregroundStyle(AppColor.ink)
                }
                .font(AppTypography.caption)
                .fixedSize(horizontal: false, vertical: true)
                Text(event.reason)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium2Text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Text(ShipmentStorageLogic.formatDateTime(event.occurredAt))
                .font(AppTypography.captionSmall.monospacedDigit())
                .foregroundStyle(AppColor.titanium2Text)
                .lineLimit(1)
        }
        .padding(AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.tile, in: shape)
        .overlay {
            shape.strokeBorder(AppColor.hair, lineWidth: 0.75)
        }
    }

    private func detailRow<Content: View>(
        label: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(alignment: .top, spacing: AppSpacing.sm) {
            Text(label)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .frame(width: 72, alignment: .leading)
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func field(title: String, value: String, monospaced: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
            Text(value)
                .font(monospaced ? AppTypography.caption.monospacedDigit() : AppTypography.caption)
                .foregroundStyle(value == "—" ? AppColor.titanium2Text : AppColor.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 装柜信息

    @ViewBuilder
    private func containerContent(_ detail: ShipmentStorageDetail) -> some View {
        if model.containerGroups.isEmpty {
            Text("当前未装柜。")
                .font(AppTypography.secondary)
                .foregroundStyle(AppColor.titanium)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, AppSpacing.md)
        }
        else {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                ForEach(model.containerGroups) { group in
                    containerGroupCard(group)
                }
            }
        }
    }

    private func containerGroupCard(_ group: ShipmentStorageContainerGroup) -> some View {
        QsContentCard(padding: 14, cornerRadius: 16) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                containerGroupHeader(group)
                ForEach(Array(group.items.enumerated()), id: \.element.id) { index, item in
                    if index > 0 {
                        Rectangle()
                            .fill(AppColor.hair)
                            .frame(height: 0.5)
                    }
                    containerItemView(item)
                }
            }
        }
    }

    private func containerGroupHeader(_ group: ShipmentStorageContainerGroup) -> some View {
        let isMissingMark = group.mark == ShipmentStorageLogic.missingContainerMarkText
        return HStack(alignment: .top, spacing: AppSpacing.sm) {
            VStack(alignment: .leading, spacing: 3) {
                Text("装柜唛头")
                    .font(AppTypography.captionSmall)
                    .foregroundStyle(AppColor.titanium2Text)
                HStack(spacing: AppSpacing.xs) {
                    Text(group.mark)
                        .font(AppTypography.captionData.weight(.semibold))
                        .foregroundStyle(isMissingMark ? AppColor.titanium2Text : AppColor.ink)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    if !isMissingMark {
                        WarehouseArrivalCopyButton(text: group.mark, accessibilityLabel: "装柜唛头")
                    }
                }
                if let batch = group.items.first?.containerBatch {
                    Text("柜次：\(batch.containerBatchName) / \(batch.containerBatchNo)")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("装柜日期 \(batch.loadingDate)")
                        .font(AppTypography.caption.monospacedDigit())
                        .foregroundStyle(AppColor.titanium2Text)
                }
            }
            Spacer(minLength: 0)
            Text("\(group.items.count) 条明细")
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
                .lineLimit(1)
        }
    }

    private func containerItemView(_ item: ShipmentStorageContainerItem) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text("\(item.goodsName) · \(ShipmentStorageLogic.containerQuantity(count: item.packageCount, unit: item.packageUnit))")
                .font(AppTypography.secondary.weight(.medium))
                .foregroundStyle(AppColor.ink)
                .fixedSize(horizontal: false, vertical: true)

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), alignment: .topLeading),
                    GridItem(.flexible(), alignment: .topLeading),
                ],
                alignment: .leading,
                spacing: AppSpacing.md
            ) {
                field(
                    title: "毛重",
                    value: ShipmentStorageLogic.containerWeightText(item.grossWeightKg),
                    monospaced: true
                )
                field(
                    title: "尺寸",
                    value: ShipmentStorageLogic.containerDimensions(
                        lengthCm: item.lengthCm,
                        widthCm: item.widthCm,
                        heightCm: item.heightCm
                    ),
                    monospaced: true
                )
                field(
                    title: "材积",
                    value: ShipmentStorageLogic.displayText(item.volumeCai),
                    monospaced: true
                )
                field(
                    title: "计费材积",
                    value: ShipmentStorageLogic.formatChargeableVolume(item.chargeableVolumeCai),
                    monospaced: true
                )
                field(
                    title: "来源材积",
                    value: ShipmentStorageLogic.displayText(item.reportedVolumeCai),
                    monospaced: true
                )
                field(
                    title: "入仓参考号",
                    value: ShipmentStorageLogic.displayText(item.warehouseReceiptReference)
                )
            }

            recipientBlock(item)
            field(
                title: "代收金额",
                value: item.codAmountTwd.map {
                    ShipmentStorageLogic.displayAmount($0, currencyCode: "TWD")
                } ?? "—",
                monospaced: true
            )
            field(
                title: "备注",
                value: ShipmentStorageLogic.displayText(item.remark)
            )
        }
    }

    private func recipientBlock(_ item: ShipmentStorageContainerItem) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("收件人")
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                Text(ShipmentStorageLogic.displayText(item.recipientName))
                    .font(AppTypography.caption)
                    .foregroundStyle(
                        ShipmentStorageLogic.displayText(item.recipientName) == "—"
                            ? AppColor.titanium2Text
                            : AppColor.ink
                    )
                if let phone = item.recipientPhone?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !phone.isEmpty
                {
                    Text(phone)
                        .font(AppTypography.caption.monospacedDigit())
                        .foregroundStyle(AppColor.ink)
                }
            }
            if let address = item.recipientAddress?.trimmingCharacters(in: .whitespacesAndNewlines),
               !address.isEmpty
            {
                Text(address)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
