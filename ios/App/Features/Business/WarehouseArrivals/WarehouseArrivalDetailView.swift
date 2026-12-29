import Auth
import DesignSystem
import PurchaseOrders
import PurchaseShipments
import SalesOrders
import SwiftUI

/// 货件详情页：压栈整页展示唛头、货件信息、产品、发货/入仓/移仓/装柜/签收记录与关联单据入口。
///
/// 本页只读，不提供释放寄仓、装柜、签收、木架提报或海快出货写操作。
struct WarehouseArrivalDetailView: View {
    let shipmentID: String
    let session: AppSession
    let context: AuthContext

    @Environment(\.dismiss) private var dismiss
    @State private var model: WarehouseArrivalDetailModel
    @State private var route: WarehouseArrivalDetailRoute?

    private static let cardCornerRadius: CGFloat = 16

    init(shipmentID: String, session: AppSession, context: AuthContext) {
        self.shipmentID = shipmentID
        self.session = session
        self.context = context
        _model = State(initialValue: WarehouseArrivalDetailModel(
            shipmentID: shipmentID,
            service: session.purchaseShipments,
            onUnauthorized: { @MainActor in
                session.handleSessionExpiry()
            }
        ))
    }

    var body: some View {
        ZStack {
            AirBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if model.isLoading, model.detail == nil {
                        QsLoadingView("正在加载货件详情…")
                            .frame(maxWidth: .infinity)
                            .padding(.top, AppSpacing.xxl)
                    }
                    else if let detail = model.detail {
                        if let error = model.errorMessage {
                            QsErrorBanner(error, onRetry: {
                                Task { await model.retryInitial() }
                            })
                        }
                        marksSection(detail)
                        identitySection(detail)
                        productsSection(detail)
                        shipmentSection(detail)
                        warehouseReceiptSection(detail)
                        if !detail.warehouseMoves.isEmpty {
                            warehouseMovesSection(detail.warehouseMoves)
                        }
                        containerLoadingSection(detail)
                        deliverySection(detail)
                        relatedOrdersSection(detail)
                    }
                    else if let error = model.errorMessage {
                        QsEmptyState(
                            title: model.isNotFound ? "货件不存在" : "货件详情加载失败",
                            message: error,
                            systemImage: model.isNotFound ? "shippingbox" : "exclamationmark.triangle",
                            actionTitle: model.isNotFound ? nil : "重试",
                            action: model.isNotFound ? nil : {
                                Task { await model.retryInitial() }
                            }
                        )
                        .padding(.top, AppSpacing.xl)
                    }
                    else {
                        QsLoadingView("正在加载货件详情…")
                            .frame(maxWidth: .infinity)
                            .padding(.top, AppSpacing.xxl)
                    }
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.sm)
                .padding(.bottom, AppSpacing.xxl)
            }
            .scrollIndicators(.hidden)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .refreshable {
                await model.refresh()
            }
        }
        .safeAreaBar(edge: .top, spacing: 0) {
            topBar
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .qsEnablesInteractivePopGesture()
        .task {
            await model.loadInitialIfNeeded()
        }
        .navigationDestination(item: $route) { route in
            switch route {
            case .purchase(let orderID):
                PurchaseOrderDetailView(
                    orderID: orderID,
                    session: session,
                    context: context,
                    entryMode: .all
                )
            case .sales(let orderID):
                SalesOrderDetailView(
                    orderID: orderID,
                    session: session,
                    context: context,
                    entryMode: .all
                )
            }
        }
    }

    private var topBar: some View {
        ZStack {
            Text("货件详情")
                .font(AppTypography.sectionTitle.weight(.medium))
                .foregroundStyle(AppColor.ink)
                .accessibilityAddTraits(.isHeader)

            HStack {
                QsGlassIconButton(systemImage: "chevron.left", accessibilityLabel: "返回") {
                    dismiss()
                }
                Spacer(minLength: 0)
                if let detail = model.detail {
                    PurchaseOrderStatusBadge(
                        title: detail.viewStatus.title,
                        tone: detail.viewStatus.tone.purchaseTone
                    )
                }
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.vertical, AppSpacing.sm)
        .frame(maxWidth: .infinity)
    }

    // MARK: - 唛头信息

    private func marksSection(_ detail: ShipmentDetail) -> some View {
        sectionContainer(title: "唛头信息") {
            markTile(
                title: "货件唛头",
                value: detail.shippingMarkText,
                emptyText: ShipmentLogic.missingShippingMarkText(for: detail.viewStatus)
            )
            markTile(
                title: "基础唛头",
                value: detail.purchaseOrder.shippingMarkText,
                emptyText: ShipmentLogic.missingShippingMarkText(for: detail.viewStatus)
            )
        }
    }

    private func markTile(title: String, value: String?, emptyText: String) -> some View {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        return VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
            HStack(alignment: .top, spacing: AppSpacing.xs) {
                Text(trimmed.isEmpty ? emptyText : trimmed)
                    .font(trimmed.isEmpty ? AppTypography.caption : AppTypography.secondary.weight(.medium))
                    .foregroundStyle(trimmed.isEmpty ? AppColor.titanium : AppColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if !trimmed.isEmpty {
                    WarehouseArrivalCopyButton(text: trimmed, accessibilityLabel: title)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.brandWash.opacity(0.55), in: shape)
        .overlay {
            shape.strokeBorder(AppColor.brandBorder.opacity(0.6), lineWidth: 0.75)
        }
    }

    // MARK: - 货件信息

    private func identitySection(_ detail: ShipmentDetail) -> some View {
        let hasShipmentNo = !(detail.shipmentNo?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        return sectionContainer(title: "货件信息") {
            detailRow(
                "货件编号",
                detail.shipmentNoText,
                copyText: hasShipmentNo ? detail.shipmentNoText : nil,
                monospaced: true,
                valueColor: hasShipmentNo ? AppColor.ink : AppColor.titanium2Text
            )
            detailRow(
                "采购订单编号",
                detail.purchaseOrder.orderNo,
                copyText: detail.purchaseOrder.orderNo,
                monospaced: true
            )
            detailRow("供应商", detail.supplier.displayName)
            detailRow("采购日期", detail.purchaseOrder.orderDate, monospaced: true)
            actorRow("采购人", actor: detail.purchaseOrder.createdBy)
            detailRow("采购类型", detail.purchaseOrder.purchaseType.title)
            detailRow("产品类型", detail.purchaseOrder.productMode.title)
            detailRow("目的地仓库", ShipmentLogic.destinationWarehouseText(for: detail))
            detailRow(
                "创建时间",
                ShipmentFormatting.formatDateTime(detail.createdAt),
                monospaced: true
            )
            if let salesSource = detail.salesSource {
                detailRow(
                    "销售来源",
                    salesSource.orderNo,
                    copyText: salesSource.orderNo,
                    monospaced: true
                )
                detailRow("客户", salesSource.customerName)
            }
            else {
                detailRow(
                    "销售来源",
                    ShipmentLogic.sourceEmptyText(purchaseType: detail.purchaseOrder.purchaseType),
                    valueColor: AppColor.titanium
                )
            }
        }
    }

    // MARK: - 货件产品

    private func productsSection(_ detail: ShipmentDetail) -> some View {
        SalesOrderFormSection(
            title: "货件产品",
            subtitle: detail.lineSummary.summaryText
        ) {
            if detail.items.isEmpty {
                emptyTile("暂无货件产品")
            }
            else {
                ForEach(detail.items) { item in
                    productCard(item, orderID: detail.purchaseOrder.id)
                }
            }
        }
    }

    private func productCard(_ item: ShipmentItem, orderID: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        let productNo = trimmed(item.productNo)
        let description = trimmed(item.description)
        return HStack(alignment: .top, spacing: AppSpacing.sm) {
            if let image = item.mainImage {
                PurchaseOrderPreviewImageView(
                    orderID: orderID,
                    lineID: item.purchaseOrderLineID,
                    mediaID: image.mediaID,
                    store: session.purchaseOrderImages
                )
                .frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(AppColor.hair, lineWidth: 0.75)
                }
                .accessibilityLabel("\(item.productName) 产品图片")
            }
            else {
                Image(systemName: "photo")
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(AppColor.titanium2Text)
                    .frame(width: 64, height: 64)
                    .background(AppColor.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(AppColor.hair, lineWidth: 0.75)
                    }
                    .accessibilityLabel("暂无产品图片")
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                    Text(productNo ?? "未记录产品编号")
                        .font(AppTypography.caption.monospacedDigit())
                        .foregroundStyle(productNo == nil ? AppColor.titanium2Text : AppColor.titanium)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Text("本货件数量 \(item.quantity)")
                        .font(AppTypography.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(AppColor.ink)
                        .lineLimit(1)
                }
                Text(item.productName)
                    .font(AppTypography.secondary.weight(.medium))
                    .foregroundStyle(AppColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if item.lineType == .custom {
                    PurchaseOrderMicroTag(title: item.lineType.title, style: .neutral)
                }
                if item.attributes.isEmpty {
                    Text("未记录规格")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                }
                else {
                    Text(item.attributes.map { "\($0.title)：\($0.value)" }.joined(separator: " · "))
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let description {
                    Text("备注：\(description)")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.tile, in: shape)
        .overlay {
            shape.strokeBorder(AppColor.hair, lineWidth: 0.75)
        }
    }

    // MARK: - 发货 / 入仓 / 移仓 / 装柜 / 签收

    private func shipmentSection(_ detail: ShipmentDetail) -> some View {
        sectionContainer(title: "发货信息") {
            if detail.hasShipmentInformation {
                let tracking = trimmed(detail.trackingNo)
                detailRow(
                    "物流单号",
                    tracking ?? "未填写",
                    copyText: tracking,
                    monospaced: true,
                    valueColor: tracking == nil ? AppColor.titanium2Text : AppColor.ink
                )
                detailRow("发货时间", ShipmentFormatting.formatDateTime(detail.shippedAt), monospaced: true)
                actorRow("发货操作人", actor: detail.shippedBy)
                detailRow("发货记录时间", ShipmentFormatting.formatDateTime(detail.shipmentRecordedAt), monospaced: true)
                if let remark = trimmed(detail.shipmentRemark) {
                    detailRow("发货说明", remark)
                }
            }
            else {
                emptyTile("暂无发货记录")
            }
        }
    }

    private func warehouseReceiptSection(_ detail: ShipmentDetail) -> some View {
        sectionContainer(title: "入仓记录") {
            if detail.warehouseReceivedAt != nil {
                detailRow("到仓时间", ShipmentFormatting.formatDateTime(detail.warehouseReceivedAt), monospaced: true)
                actorRow("入仓人", actor: detail.warehouseReceivedBy)
                detailRow("记录时间", ShipmentFormatting.formatDateTime(detail.warehouseRecordedAt), monospaced: true)
                if let remark = trimmed(detail.warehouseRemark) {
                    detailRow("备注", remark)
                }
            }
            else {
                emptyTile("尚未确认入仓")
            }
        }
    }

    private func warehouseMovesSection(_ moves: [ShipmentWarehouseMove]) -> some View {
        sectionContainer(title: "移仓记录") {
            ForEach(moves) { move in
                let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                        Text("\(move.fromWarehouseLabel ?? move.fromWarehouseValue) → \(move.toWarehouseLabel ?? move.toWarehouseValue)")
                            .font(AppTypography.secondary.weight(.medium))
                            .foregroundStyle(AppColor.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Text(ShipmentFormatting.formatDateTime(move.occurredAt))
                            .font(AppTypography.caption.monospacedDigit())
                            .foregroundStyle(AppColor.titanium2Text)
                            .lineLimit(1)
                    }
                    HStack(spacing: AppSpacing.xs) {
                        actorInline(move.actor)
                        Text(move.reason)
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                }
                .padding(AppSpacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AppColor.tile, in: shape)
                .overlay {
                    shape.strokeBorder(AppColor.hair, lineWidth: 0.75)
                }
            }
        }
    }

    private func containerLoadingSection(_ detail: ShipmentDetail) -> some View {
        sectionContainer(title: "装柜记录") {
            if detail.loadedAt != nil {
                detailRow("装柜时间", ShipmentFormatting.formatDateTime(detail.loadedAt), monospaced: true)
                actorRow("装柜操作人", actor: detail.loadedBy)
                detailRow("装柜记录时间", ShipmentFormatting.formatDateTime(detail.loadedRecordedAt), monospaced: true)
            }
            else {
                emptyTile("尚未装柜。货件被装柜明细关联后自动记录，解除最后一条关联后清空")
            }
        }
    }

    private func deliverySection(_ detail: ShipmentDetail) -> some View {
        sectionContainer(title: "签收记录") {
            if detail.deliveredAt != nil {
                detailRow("签收时间", ShipmentFormatting.formatDateTime(detail.deliveredAt), monospaced: true)
                actorRow("签收操作人", actor: detail.deliveredBy)
                detailRow("签收记录时间", ShipmentFormatting.formatDateTime(detail.deliveredRecordedAt), monospaced: true)
                if let remark = trimmed(detail.deliveryRemark) {
                    detailRow("签收备注", remark)
                }
            }
            else {
                emptyTile("暂无签收记录")
            }
        }
    }

    // MARK: - 关联单据

    private func relatedOrdersSection(_ detail: ShipmentDetail) -> some View {
        sectionContainer(title: "关联单据") {
            relatedOrderButton(
                label: "采购单",
                title: detail.purchaseOrder.orderNo,
                subtitle: detail.supplier.displayName
            ) {
                route = .purchase(orderID: detail.purchaseOrder.id)
            }
            if ShipmentLogic.canOpenSalesDetail(
                salesSource: detail.salesSource,
                permissions: context.permissions
            ), let source = detail.salesSource {
                relatedOrderButton(
                    label: "销售单",
                    title: source.orderNo,
                    subtitle: source.customerName
                ) {
                    route = .sales(orderID: source.id)
                }
            }
        }
    }

    private func relatedOrderButton(
        label: String,
        title: String,
        subtitle: String,
        action: @escaping () -> Void
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        return Button(action: action) {
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(label)
                        .font(AppTypography.captionSmall)
                        .foregroundStyle(AppColor.titanium2Text)
                    Text(title)
                        .font(AppTypography.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(AppColor.ink)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AppColor.titanium2)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, AppSpacing.md)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AppColor.tile, in: shape)
            .overlay {
                shape.strokeBorder(AppColor.hair, lineWidth: 0.75)
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("查看\(label) \(title)")
    }

    // MARK: - 布局辅助

    private func sectionContainer<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(AppColor.titanium)
                .padding(.horizontal, 12)
            QsContentCard(padding: AppSpacing.cardPaddingCompact, cornerRadius: Self.cardCornerRadius) {
                VStack(alignment: .leading, spacing: 10) {
                    content()
                }
            }
        }
    }

    private func detailRow(
        _ label: String,
        _ value: String,
        copyText: String? = nil,
        monospaced: Bool = false,
        valueColor: Color = AppColor.ink
    ) -> some View {
        HStack(alignment: .top, spacing: AppSpacing.sm) {
            Text(label)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .frame(width: 96, alignment: .leading)
            Text(value)
                .font(monospaced ? AppTypography.caption.monospacedDigit() : AppTypography.caption)
                .foregroundStyle(valueColor)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let copyText {
                WarehouseArrivalCopyButton(text: copyText, accessibilityLabel: label)
            }
        }
    }

    @ViewBuilder
    private func actorRow(_ label: String, actor: ShipmentPerson?) -> some View {
        HStack(alignment: .center, spacing: AppSpacing.sm) {
            Text(label)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .frame(width: 96, alignment: .leading)
            if let actor {
                actorInline(actor)
            }
            else {
                Text("—")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium2Text)
            }
            Spacer(minLength: 0)
        }
    }

    private func actorInline(_ actor: ShipmentPerson) -> some View {
        HStack(spacing: AppSpacing.xs) {
            Text(actor.initial)
                .font(AppTypography.captionSmall.weight(.semibold))
                .foregroundStyle(AppColor.titanium)
                .frame(width: 20, height: 20)
                .background(AppColor.tile, in: Circle())
            Text(actor.displayName)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.ink)
                .lineLimit(1)
        }
    }

    private func emptyTile(_ text: String) -> some View {
        Text(text)
            .font(AppTypography.caption)
            .foregroundStyle(AppColor.titanium)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, AppSpacing.md)
            .padding(.vertical, 12)
            .background(
                AppColor.tile,
                in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
            )
    }

    private func trimmed(_ value: String?) -> String? {
        let text = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return text.isEmpty ? nil : text
    }
}

private extension ShipmentDetail {
    /// 货件编号展示：缺失回退「未编号」。
    var shipmentNoText: String {
        ShipmentLogic.shipmentNoText(shipmentNo)
    }
}

/// 货件详情关联单据压栈路由。
private enum WarehouseArrivalDetailRoute: Hashable {
    case purchase(orderID: String)
    case sales(orderID: String)
}
