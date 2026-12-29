import Auth
import DesignSystem
import PurchaseOrders
import SwiftUI
import UIKit

/// 采购订单详情页：压栈整页，按概览、金额、明细、货件、付款、单据与变更记录拆卡。
///
/// Phase 2 按权限与状态展示工厂发货、货物入仓与取消采购单入口；单据进入全屏查看器。
struct PurchaseOrderDetailView: View {
    let orderID: String
    let session: AppSession
    let context: AuthContext
    let entryMode: PurchaseOrderViewMode
    let onOrderChanged: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var model: PurchaseOrderDetailModel
    @State private var viewerTarget: PurchaseOrderFileTarget?
    @State private var writeSheet: PurchaseOrderWriteSheet?
    @State private var isAmountRevisionPresented = false
    @State private var actionNotice: String?
    @State private var noticeDismissTask: Task<Void, Never>?
    @State private var copiedOrderNo = false
    @State private var copyTask: Task<Void, Never>?
    @State private var isLinesExpanded = false
    @State private var isDetachedExpanded = false
    @State private var isChangesExpanded = true
    @State private var changeTab: PurchaseOrderChangeTab = .status

    private static let cardCornerRadius: CGFloat = 16

    init(
        orderID: String,
        session: AppSession,
        context: AuthContext,
        entryMode: PurchaseOrderViewMode,
        onOrderChanged: (() -> Void)? = nil
    ) {
        self.orderID = orderID
        self.session = session
        self.context = context
        self.entryMode = entryMode
        self.onOrderChanged = onOrderChanged
        _model = State(initialValue: PurchaseOrderDetailModel(
            orderID: orderID,
            service: session.purchaseOrders,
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
                    if model.isInitialLoading, model.detail == nil {
                        QsLoadingView("正在加载采购订单详情…")
                            .frame(maxWidth: .infinity)
                            .padding(.top, AppSpacing.xxl)
                    }
                    else if let detail = model.detail {
                        if let actionNotice {
                            SalesOrderFormNotice(style: .success, message: actionNotice)
                        }
                        if let error = model.errorMessage {
                            QsErrorBanner(error, onRetry: {
                                Task { await model.retryInitial() }
                            })
                        }
                        overviewCard(detail)
                        amountCard(detail)
                        linesCard(detail)
                        partsCard(detail)
                        paymentRecipientsCard(detail)
                        paymentsCard(detail)
                        documentsCard(detail)
                        changesCard(detail)
                    }
                    else if let error = model.errorMessage {
                        QsEmptyState(
                            title: model.isNotFound ? "采购订单不存在" : "采购订单详情加载失败",
                            message: error,
                            systemImage: model.isNotFound ? "doc.text" : "exclamationmark.triangle",
                            actionTitle: model.isNotFound ? nil : "重试",
                            action: model.isNotFound ? nil : {
                                Task { await model.retryInitial() }
                            }
                        )
                        .padding(.top, AppSpacing.xl)
                    }
                    else {
                        QsLoadingView("正在加载采购订单详情…")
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
        .safeAreaBar(edge: .bottom, spacing: 0) {
            bottomActionBar
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .qsEnablesInteractivePopGesture()
        .task {
            await model.loadInitialIfNeeded()
        }
        .sheet(item: $writeSheet) { sheet in
            writeSheetView(sheet)
        }
        .sheet(isPresented: $isAmountRevisionPresented) {
            if let detail = model.detail {
                PurchaseOrderAmountRevisionSheet(
                    initialDetail: detail,
                    loader: session.purchaseOrders,
                    service: session.purchaseOrderReviewExtras,
                    onUnauthorized: {
                        session.handleSessionExpiry()
                    },
                    onRefreshRequested: {
                        await model.refresh()
                    },
                    onUpdated: { _, message in
                        handleActionCompleted(message)
                    }
                )
            }
        }
        .fullScreenCover(item: $viewerTarget) { target in
            PurchaseOrderFileViewer(
                target: target,
                service: session.purchaseOrders,
                onUnauthorized: {
                    session.handleSessionExpiry()
                }
            )
        }
        .onDisappear {
            copyTask?.cancel()
            noticeDismissTask?.cancel()
        }
    }

    // MARK: - 顶部导航

    private var topBar: some View {
        ZStack {
            Text("采购单详情")
                .font(AppTypography.sectionTitle.weight(.medium))
                .foregroundStyle(AppColor.ink)
                .accessibilityAddTraits(.isHeader)

            HStack {
                QsGlassIconButton(systemImage: "chevron.left", accessibilityLabel: "返回") {
                    dismiss()
                }
                Spacer(minLength: 0)
                if canCancelPurchase || canRevisePurchase {
                    Menu {
                        if canRevisePurchase {
                            Button {
                                isAmountRevisionPresented = true
                            } label: {
                                Label("修改金额", systemImage: "dollarsign.circle")
                            }
                        }
                        if canCancelPurchase {
                            Button(role: .destructive) {
                                writeSheet = .cancel(orderID: orderID, orderNo: model.detail?.orderNo ?? "")
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "xmark.circle")
                                        .foregroundStyle(AppColor.destructive)
                                    Text("取消采购单")
                                        .foregroundStyle(AppColor.destructive)
                                }
                            }
                            .tint(AppColor.destructive)
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(AppColor.ink)
                            .frame(
                                width: AppControlSize.glassCircle,
                                height: AppControlSize.glassCircle
                            )
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .qsGlassCircle(interactive: true)
                    .accessibilityLabel("更多操作")
                }
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.vertical, AppSpacing.sm)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Phase 2 写操作入口

    private var canCancelPurchase: Bool {
        guard let detail = model.detail else { return false }
        return PurchaseOrdersLogic.canCancelOrder(
            detail: detail,
            permissions: context.permissions,
            entryMode: entryMode
        )
    }

    private var canRevisePurchase: Bool {
        PurchaseOrderAmountRevisionLogic.canReviseAmount(
            detail: model.detail,
            permissions: context.permissions
        )
    }

    @ViewBuilder
    private var bottomActionBar: some View {
        if let detail = model.detail {
            let canShip = PurchaseOrdersLogic.canFactoryShipment(
                detail: detail,
                permissions: context.permissions
            )
            let canReceipt = PurchaseOrdersLogic.canWarehouseReceipt(
                detail: detail,
                permissions: context.permissions
            )
            if canShip || canReceipt {
                QsSheetFooterBar {
                    HStack(spacing: AppSpacing.sm) {
                        if canShip {
                            if canReceipt {
                                QsSecondaryButton("工厂发货", systemImage: "shippingbox.and.arrow.up") {
                                    writeSheet = .factoryShipment(
                                        orderID: detail.id,
                                        orderNo: detail.orderNo
                                    )
                                }
                                .frame(maxWidth: .infinity)
                            }
                            else {
                                QsPrimaryButton("工厂发货", systemImage: "shippingbox.and.arrow.up") {
                                    writeSheet = .factoryShipment(
                                        orderID: detail.id,
                                        orderNo: detail.orderNo
                                    )
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                        if canReceipt {
                            QsPrimaryButton("货物入仓", systemImage: "building.2") {
                                writeSheet = .warehouseReceipt(
                                    orderID: detail.id,
                                    orderNo: detail.orderNo
                                )
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.horizontal, AppSpacing.pageHorizontal)
                    .padding(.top, AppSpacing.sm)
                    .padding(.bottom, AppSpacing.sm)
                }
            }
        }
    }

    @ViewBuilder
    private func writeSheetView(_ sheet: PurchaseOrderWriteSheet) -> some View {
        switch sheet {
        case .factoryShipment(let orderID, let orderNo):
            PurchaseOrderFactoryShipmentSheet(
                orderID: orderID,
                orderNo: orderNo,
                service: session.purchaseOrders,
                onUnauthorized: { @MainActor in
                    session.handleSessionExpiry()
                },
                onCompleted: { message in
                    handleActionCompleted(message)
                },
                onRefreshRequested: {
                    await model.refresh()
                }
            )
        case .warehouseReceipt(let orderID, let orderNo):
            PurchaseOrderWarehouseReceiptSheet(
                orderID: orderID,
                orderNo: orderNo,
                service: session.purchaseOrders,
                onUnauthorized: { @MainActor in
                    session.handleSessionExpiry()
                },
                onUpdated: { _, message in
                    handleActionCompleted(message)
                },
                onRefreshRequested: {
                    await model.refresh()
                }
            )
        case .cancel(let orderID, let orderNo):
            PurchaseOrderCancelSheet(
                orderID: orderID,
                orderNo: orderNo,
                permissions: context.permissions,
                entryMode: entryMode,
                service: session.purchaseOrders,
                onUnauthorized: { @MainActor in
                    session.handleSessionExpiry()
                },
                onUpdated: { _, message in
                    handleActionCompleted(message)
                },
                onRefreshRequested: {
                    await model.refresh()
                }
            )
        }
    }

    private func handleActionCompleted(_ message: String) {
        showActionNotice(message)
        Task {
            await model.refresh()
            onOrderChanged?()
        }
    }

    private func showActionNotice(_ message: String) {
        noticeDismissTask?.cancel()
        actionNotice = message
        noticeDismissTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            if actionNotice == message {
                actionNotice = nil
            }
        }
    }

    // MARK: - 概览

    private func overviewCard(_ detail: PurchaseOrderDetail) -> some View {
        let status = PurchaseOrdersPresentation.orderStatus(
            detail.orderStatus,
            isRejected: detail.isRejected
        )
        let fulfillment = PurchaseOrdersPresentation.fulfillmentStatus(detail.fulfillmentStatus)
        let payment = PurchaseOrdersPresentation.paymentStatus(detail.paymentStatus)
        return QsContentCard(
            padding: AppSpacing.cardPaddingCompact,
            cornerRadius: Self.cardCornerRadius
        ) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: AppSpacing.sm) {
                    Button {
                        copyOrderNo(detail.orderNo)
                    } label: {
                        HStack(spacing: 6) {
                            Text(detail.orderNo)
                                .font(AppTypography.sectionTitle)
                                .foregroundStyle(AppColor.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            Image(systemName: copiedOrderNo ? "checkmark" : "square.on.square")
                                .font(.system(size: 14, weight: copiedOrderNo ? .semibold : .medium))
                                .foregroundStyle(copiedOrderNo ? AppColor.brand : AppColor.titanium)
                        }
                        .frame(minHeight: AppControlSize.minimumTouchTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(copiedOrderNo ? "已复制采购单号" : "复制采购单号")

                    Spacer(minLength: 0)

                    PurchaseOrderStatusBadge(title: status.title, tone: status.tone)
                }

                QsFlowLayout(spacing: 6) {
                    PurchaseOrderMicroTag(title: detail.purchaseType.title, style: detail.purchaseType == .salesLinked ? .brand : .info)
                    PurchaseOrderMicroTag(title: detail.productMode.title, style: .neutral)
                    PurchaseOrderMicroTag(title: fulfillment.title, style: style(for: detail.fulfillmentStatus))
                    PurchaseOrderMicroTag(title: payment.title, style: style(for: detail.paymentStatus))
                }

                if let rejection = detail.rejection {
                    rejectionNotice(rejection)
                }
                else if let review = detail.reviewSummary {
                    reviewNotice(review)
                }

                VStack(alignment: .leading, spacing: 8) {
                    personRow(
                        title: "采购人",
                        person: detail.createdBy,
                        trailing: "\(detail.orderDate) 下单"
                    )
                    detailRow(title: "供应商", value: detail.supplier.label, monospaced: false)
                    HStack(spacing: 6) {
                        Text("销售来源")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium2Text)
                            .fixedSize()
                        Text(detail.sourceSalesOrderDisplayNo)
                            .font(AppTypography.secondary.weight(.medium).monospacedDigit())
                            .foregroundStyle(AppColor.ink)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        Text(detail.customerDisplayName)
                            .font(AppTypography.secondary)
                            .foregroundStyle(AppColor.titanium)
                            .lineLimit(1)
                    }
                    if detail.currencyCode != "CNY" {
                        detailRow(title: "币种", value: detail.currencyCode)
                    }
                    if !detail.shippingMarksDisplay.isEmpty {
                        detailRow(
                            title: "采购唛头",
                            value: detail.shippingMarksDisplay.joined(separator: "\n"),
                            monospaced: false
                        )
                    }
                }

                if let remark = trimmed(detail.remark) {
                    HStack(alignment: .top, spacing: AppSpacing.sm) {
                        Image(systemName: "bubble.left")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(AppColor.titanium)
                            .padding(.top, 1)
                            .accessibilityHidden(true)
                        Text(remark)
                            .font(AppTypography.secondary)
                            .foregroundStyle(AppColor.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, AppSpacing.md)
                    .padding(.vertical, AppSpacing.sm)
                    .background(
                        AppColor.tile,
                        in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func style(for status: PurchaseOrderFulfillmentStatus) -> PurchaseOrderTagStyle {
        switch status {
        case .ordered, .shipped: .info
        case .preparing, .partiallyShipped: .warning
        case .signed: .brand
        }
    }

    private func style(for status: PurchaseOrderPaymentStatus) -> PurchaseOrderTagStyle {
        switch status {
        case .unpaid: .danger
        case .partiallyPaid: .warning
        case .paid: .brand
        }
    }

    private func rejectionNotice(_ rejection: PurchaseOrderRejection) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: AppSpacing.xs) {
                Image(systemName: "xmark.octagon.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AppColor.destructive)
                    .accessibilityHidden(true)
                Text("采购单已被驳回")
                    .font(AppTypography.secondary.weight(.semibold))
                    .foregroundStyle(AppColor.destructive)
            }
            if let reason = trimmed(rejection.reason) {
                Text(reason)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 5) {
                personLabel(rejection.rejectedBy)
                Text("·")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium2Text)
                Text(PurchaseOrdersFormatting.formatDateTime(rejection.rejectedAt))
                    .font(AppTypography.caption.monospacedDigit())
                    .foregroundStyle(AppColor.titanium2Text)
            }
            Text("请基于原单新建修订单后重新提交。")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
        }
        .padding(AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            AppColor.destructiveWash,
            in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
        )
    }

    private func reviewNotice(_ review: PurchaseOrderReviewSummary) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: AppSpacing.xs) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AppColor.brand)
                    .accessibilityHidden(true)
                Text(review.decision.title)
                    .font(AppTypography.caption.weight(.semibold))
                    .foregroundStyle(AppColor.brand)
                Spacer(minLength: 0)
                Text(PurchaseOrdersFormatting.formatShortDateTime(review.reviewedAt))
                    .font(AppTypography.caption.monospacedDigit())
                    .foregroundStyle(AppColor.titanium2Text)
            }
            if let reason = trimmed(review.reason) {
                Text(reason)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            AppColor.brandWash,
            in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
        )
    }

    // MARK: - 金额

    private func amountCard(_ detail: PurchaseOrderDetail) -> some View {
        let amounts = detail.amounts
        let progress = PurchaseOrdersFormatting.progressFraction(
            paid: amounts.paidAmount,
            total: amounts.purchaseTotalAmount
        )
        let percent = Int((progress * 100).rounded())
        let paidTone = isZero(amounts.paidAmount) ? AppColor.titanium2Text : AppColor.ink
        let outstandingTone = isPositive(amounts.outstandingAmount) ? AppColor.warning : AppColor.titanium
        let depositTone = isZero(amounts.depositDueAmount) ? AppColor.titanium2Text : AppColor.ink
        let balanceTone = isZero(amounts.balanceDueAmount) ? AppColor.titanium2Text : AppColor.ink
        return detailCard("金额与付款进度", trailing: detail.currencyCode) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(detail.currencyCode)
                            .font(AppTypography.caption.weight(.medium))
                            .foregroundStyle(AppColor.titanium2Text)
                        Text(PurchaseOrdersFormatting.formatAmount(amounts.purchaseTotalAmount))
                            .font(AppTypography.feedNumber.monospacedDigit())
                            .foregroundStyle(AppColor.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .allowsTightening(true)
                    }
                    Spacer(minLength: 4)
                    Text("已付 \(percent)%")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                        .monospacedDigit()
                        .fixedSize()
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("采购总价 \(detail.currencyCode) \(PurchaseOrdersFormatting.formatAmount(amounts.purchaseTotalAmount))，已付 \(percent)%")

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(AppColor.titanium2.opacity(0.18))
                        Capsule()
                            .fill(detail.paymentStatus == .paid ? AppColor.brand : AppColor.warningFill)
                            .frame(width: progress > 0 ? max(proxy.size.width * progress, 4) : 0)
                    }
                }
                .frame(height: 4)
                .accessibilityHidden(true)

                hairline

                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    HStack(alignment: .top, spacing: AppSpacing.sm) {
                        amountColumn("已付", raw: amounts.paidAmount, currency: detail.currencyCode, tone: paidTone, alignment: .leading)
                        amountColumn("未付", raw: amounts.outstandingAmount, currency: detail.currencyCode, tone: outstandingTone, alignment: .trailing)
                    }
                    HStack(alignment: .top, spacing: AppSpacing.sm) {
                        amountColumn("定金", raw: amounts.depositDueAmount, currency: detail.currencyCode, tone: depositTone, alignment: .leading)
                        amountColumn("尾款", raw: amounts.balanceDueAmount, currency: detail.currencyCode, tone: balanceTone, alignment: .trailing)
                    }
                    if amounts.lineSubtotalAmount != amounts.purchaseTotalAmount {
                        detailRow(title: "明细小计", value: "\(detail.currencyCode) \(PurchaseOrdersFormatting.formatAmount(amounts.lineSubtotalAmount))")
                    }
                }
            }
        }
    }

    private func amountColumn(
        _ title: String,
        raw: String,
        currency: String,
        tone: Color,
        alignment: HorizontalAlignment
    ) -> some View {
        VStack(alignment: alignment, spacing: 3) {
            Text(title)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
            Text(PurchaseOrdersFormatting.formatAmount(raw))
                .font(AppTypography.accountName.weight(.semibold).monospacedDigit())
                .foregroundStyle(tone)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityLabel("\(title) \(currency) \(PurchaseOrdersFormatting.formatAmount(raw))")
        }
        .frame(maxWidth: .infinity, alignment: alignment == .leading ? .leading : .trailing)
    }

    // MARK: - 商品明细

    private func linesCard(_ detail: PurchaseOrderDetail) -> some View {
        let lines = detail.lines
        let hasMore = lines.count > 5
        let visibleLines = isLinesExpanded ? lines : Array(lines.prefix(4))
        let imageByLineID = Dictionary(
            uniqueKeysWithValues: detail.lineSummary.previews.compactMap { preview -> (String, PurchaseOrderLineImage)? in
                guard let mainImage = preview.mainImage else { return nil }
                return (preview.lineID, mainImage)
            }
        )
        return detailCard("商品明细", trailing: "共 \(lines.count) 项") {
            if lines.isEmpty {
                emptyInline("暂无商品明细")
            }
            else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(visibleLines.enumerated()), id: \.element.id) { index, line in
                        if index > 0 {
                            hairline
                        }
                        lineRow(
                            orderID: detail.id,
                            line: line,
                            image: imageByLineID[line.id],
                            currency: detail.currencyCode
                        )
                        .padding(.vertical, AppSpacing.sm)
                    }
                }
                if hasMore {
                    Button {
                        isLinesExpanded.toggle()
                    } label: {
                        HStack(spacing: 4) {
                            Text(isLinesExpanded ? "收起商品" : "展开其余 \(lines.count - 4) 项商品")
                            Image(systemName: isLinesExpanded ? "chevron.up" : "chevron.down")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .font(AppTypography.caption.weight(.medium))
                        .foregroundStyle(AppColor.brand)
                        .frame(maxWidth: .infinity, minHeight: AppControlSize.minimumTouchTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func lineRow(
        orderID: String,
        line: PurchaseOrderLineItem,
        image: PurchaseOrderLineImage?,
        currency: String
    ) -> some View {
        let thumbShape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(alignment: .top, spacing: AppSpacing.sm) {
                Group {
                    if let image {
                        PurchaseOrderPreviewImageView(
                            orderID: orderID,
                            lineID: line.id,
                            mediaID: image.mediaID,
                            store: session.purchaseOrderImages
                        )
                    }
                    else {
                        ZStack {
                            AppColor.tile
                            Image(systemName: line.lineType == .catalog ? "photo" : "hexagon")
                                .font(.system(size: 15, weight: .regular))
                                .foregroundStyle(AppColor.titanium2)
                        }
                    }
                }
                .frame(width: 48, height: 48)
                .clipShape(thumbShape)
                .overlay {
                    thumbShape.strokeBorder(AppColor.hair, lineWidth: 0.75)
                }
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text(line.productName)
                        .font(AppTypography.body.weight(.semibold))
                        .foregroundStyle(AppColor.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 6) {
                        PurchaseOrderMicroTag(
                            title: line.lineType.title,
                            style: line.lineType == .catalog ? .neutral : .warning
                        )
                        if let productNo = trimmed(line.productNo) {
                            Text(productNo)
                                .font(AppTypography.caption.monospacedDigit())
                                .foregroundStyle(AppColor.titanium)
                                .lineLimit(1)
                        }
                    }

                    if !line.attributes.isEmpty {
                        Text(line.attributes.map { "\($0.title)：\($0.value)" }.joined(separator: " · "))
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            HStack(alignment: .center, spacing: AppSpacing.sm) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(PurchaseOrdersFormatting.formatAmount(line.actualPurchaseUnitPriceAmount))
                        .font(AppTypography.body.weight(.semibold).monospacedDigit())
                        .foregroundStyle(isZero(line.actualPurchaseUnitPriceAmount) ? AppColor.titanium2Text : AppColor.ink)
                    if line.hasReferencePriceDifference {
                        Text("参考价 \(currency) \(PurchaseOrdersFormatting.formatReferenceAmount(line.referencePurchaseUnitPriceAmount))")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium2Text)
                    }
                }
                Spacer(minLength: 0)
                Text("× \(line.quantity)")
                    .font(AppTypography.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(AppColor.ink)
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(AppColor.surface, in: Capsule())
                    .overlay {
                        Capsule().strokeBorder(AppColor.hair, lineWidth: 0.75)
                    }
                Text(PurchaseOrdersFormatting.formatAmount(line.lineTotalAmount))
                    .font(AppTypography.body.weight(.semibold).monospacedDigit())
                    .foregroundStyle(isZero(line.lineTotalAmount) ? AppColor.titanium2Text : AppColor.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, AppSpacing.md)
            .padding(.vertical, AppSpacing.sm)
            .background(
                AppColor.tile,
                in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
            )

            if let description = trimmed(line.description) {
                HStack(alignment: .top, spacing: 6) {
                    Text("备注")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                        .fixedSize()
                    Text(description)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: - 货件

    private func partsCard(_ detail: PurchaseOrderDetail) -> some View {
        Group {
            if !detail.parts.isEmpty {
                detailCard("货件", trailing: "\(detail.parts.count) 个") {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(detail.parts.sorted { $0.partNumber < $1.partNumber }) { part in
                            partTile(part)
                        }
                    }
                }
            }
        }
    }

    private func partTile(_ part: PurchaseOrderPart) -> some View {
        let tone: PurchaseOrderTone = switch part.status {
        case .pendingReview: .warning
        case .active: .success
        case .cancelled: .danger
        }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                Text(part.displayNo)
                    .font(AppTypography.body.weight(.semibold).monospacedDigit())
                    .foregroundStyle(AppColor.ink)
                    .lineLimit(1)
                Spacer(minLength: 0)
                PurchaseOrderMicroTag(title: part.status.title, style: PurchaseOrderTagStyle(tone: tone))
            }
            if let mark = trimmed(part.shippingMarkText) {
                detailRow(title: "唛头", value: mark, monospaced: false)
            }
            if !part.itemsSummary.isEmpty {
                detailRow(title: "分配明细", value: part.itemsSummary, monospaced: false)
            }
            if let shippedAt = part.shippedAt {
                detailRow(title: "发货时间", value: PurchaseOrdersFormatting.formatDateTime(shippedAt), monospaced: false)
            }
            if let shippedBy = part.shippedBy {
                HStack(alignment: .center, spacing: 6) {
                    Text("发货人")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                    Spacer(minLength: 0)
                    personLabel(shippedBy)
                }
            }
            if let tracking = trimmed(part.trackingNo) {
                detailRow(title: "物流单号", value: tracking, monospaced: false)
            }
            if let warehouse = trimmed(part.destinationWarehouseValue) {
                detailRow(title: "目的仓", value: warehouse, monospaced: false)
            }
            if let receivedAt = part.warehouseReceivedAt {
                detailRow(title: "入仓时间", value: PurchaseOrdersFormatting.formatDateTime(receivedAt), monospaced: false)
            }
            if let receivedBy = part.warehouseReceivedBy {
                HStack(alignment: .center, spacing: 6) {
                    Text("入仓人")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                    Spacer(minLength: 0)
                    personLabel(receivedBy)
                }
            }
            if let remark = trimmed(part.shipmentRemark) {
                detailRow(title: "发货备注", value: remark, monospaced: false)
            }
            if let remark = trimmed(part.warehouseRemark) {
                detailRow(title: "入仓备注", value: remark, monospaced: false)
            }
        }
        .padding(AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            AppColor.tile,
            in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
        )
    }

    // MARK: - 收款人账户

    @ViewBuilder
    private func paymentRecipientsCard(_ detail: PurchaseOrderDetail) -> some View {
        let accounts = detail.paymentRecipientProfile?.accounts ?? []
        if !accounts.isEmpty {
            detailCard("收款人账户", trailing: "\(accounts.count) 个") {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(accounts) { account in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .center, spacing: AppSpacing.sm) {
                                PurchaseOrderMicroTag(
                                    title: account.paymentMethodTitle,
                                    style: .neutral
                                )
                                Text(account.recipientName)
                                    .font(AppTypography.body.weight(.semibold))
                                    .foregroundStyle(AppColor.ink)
                                Spacer(minLength: 0)
                                if account.qrContentURL != nil {
                                    Text("已配置收款码")
                                        .font(AppTypography.caption)
                                        .foregroundStyle(AppColor.brand)
                                }
                            }
                            if let bankName = trimmed(account.bankName) {
                                detailRow(title: "开户行", value: bankName, monospaced: false)
                            }
                            if let bankAccount = trimmed(account.bankAccount) {
                                detailRow(title: "账号", value: bankAccount, monospaced: false)
                            }
                            if let bankBranch = trimmed(account.bankBranch) {
                                detailRow(title: "支行", value: bankBranch, monospaced: false)
                            }
                        }
                        .padding(AppSpacing.md)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            AppColor.tile,
                            in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                        )
                    }
                }
            }
        }
    }

    // MARK: - 实际付款

    private func paymentsCard(_ detail: PurchaseOrderDetail) -> some View {
        detailCard("实际付款", trailing: "\(detail.payments.count) 笔") {
            if detail.payments.isEmpty {
                emptyInline("暂无付款记录")
            }
            else {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(detail.payments) { payment in
                        paymentTile(payment, orderID: detail.id, documents: detail.documents)
                    }
                }
            }
        }
    }

    private func paymentTile(
        _ payment: PurchaseOrderPayment,
        orderID: String,
        documents: [PurchaseOrderDocument]
    ) -> some View {
        let isVoided = payment.isVoided
        let vouchers = documents.filter { $0.paymentID == payment.id && !$0.isDetached }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                PurchaseOrderMicroTag(
                    title: isVoided ? "已作废" : "已入账",
                    style: isVoided ? .danger : .brand
                )
                Text(payment.paymentType.title)
                    .font(AppTypography.body.weight(.medium))
                    .foregroundStyle(isVoided ? AppColor.titanium : AppColor.ink)
                Spacer(minLength: 0)
                Text(PurchaseOrdersFormatting.formatAmount(payment.amount))
                    .font(AppTypography.accountName.monospacedDigit())
                    .foregroundStyle(isVoided ? AppColor.titanium : AppColor.ink)
                    .strikethrough(isVoided)
            }
            Text("付款 \(PurchaseOrdersFormatting.formatShortDateTime(payment.paidAt))")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
                .monospacedDigit()
            if let method = trimmed(payment.paymentMethod) {
                detailRow(title: "付款方式", value: model.paymentMethodLabel(for: method), monospaced: false)
            }
            if let remark = trimmed(payment.remark) {
                detailRow(title: "备注", value: remark, monospaced: false)
            }
            if isVoided {
                Text("作废原因：\(trimmed(payment.voidReason) ?? "—")")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.destructive)
                    .fixedSize(horizontal: false, vertical: true)
            }
            hairline
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                personLabel(payment.createdBy)
                Text("·")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium2Text)
                Text("\(PurchaseOrdersFormatting.formatShortDateTime(payment.createdAt)) 记录")
                    .font(AppTypography.caption.monospacedDigit())
                    .foregroundStyle(AppColor.titanium2Text)
                    .lineLimit(1)
                Spacer(minLength: 0)
                ForEach(vouchers) { document in
                    Button("查看凭证") {
                        openDocument(document, orderID: orderID)
                    }
                    .font(AppTypography.caption.weight(.medium))
                    .foregroundStyle(AppColor.brand)
                    .frame(minHeight: AppControlSize.minimumTouchTarget)
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            AppColor.tile,
            in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
        )
    }

    // MARK: - 单据附件

    private func documentsCard(_ detail: PurchaseOrderDetail) -> some View {
        let active = detail.activeDocuments
        let detached = detail.detachedDocuments
        return detailCard("单据与附件", trailing: "\(active.count) 份") {
            if active.isEmpty {
                emptyInline("暂无单据")
            }
            else {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(active) { document in
                        documentRow(document, orderID: detail.id)
                    }
                }
            }
            if !detached.isEmpty {
                hairline
                Button {
                    isDetachedExpanded.toggle()
                } label: {
                    HStack(spacing: 4) {
                        Text("已解除单据 \(detached.count) 份")
                        Image(systemName: isDetachedExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .font(AppTypography.caption.weight(.medium))
                    .foregroundStyle(AppColor.titanium)
                    .frame(maxWidth: .infinity, minHeight: AppControlSize.minimumTouchTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if isDetachedExpanded {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(detached) { document in
                            documentRow(document, orderID: detail.id)
                                .opacity(0.65)
                        }
                    }
                }
            }
        }
    }

    private func documentRow(_ document: PurchaseOrderDocument, orderID: String) -> some View {
        let typeTone = PurchaseOrdersPresentation.documentTypeTone(document.documentType)
        return Button {
            openDocument(document, orderID: orderID)
        } label: {
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                Image(systemName: document.mediaType == .image ? "photo" : "doc.text")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(typeTone.foreground)
                    .frame(width: 38, height: 38)
                    .background(typeTone.background, in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text(document.displayTitle)
                        .font(AppTypography.secondary.weight(.medium))
                        .foregroundStyle(AppColor.ink)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    HStack(spacing: 6) {
                        PurchaseOrderMicroTag(
                            title: document.documentType.title,
                            style: PurchaseOrderTagStyle(tone: typeTone)
                        )
                        Text(PurchaseOrdersFormatting.formatShortDateTime(document.createdAt))
                            .font(AppTypography.caption.monospacedDigit())
                            .foregroundStyle(AppColor.titanium2Text)
                    }
                    HStack(spacing: 4) {
                        Text(document.createdBy.initial)
                            .font(AppTypography.captionSmall.weight(.semibold))
                            .foregroundStyle(AppColor.titanium)
                            .frame(width: 16, height: 16)
                            .background(AppColor.tile, in: Circle())
                        Text(document.createdBy.displayName)
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                            .lineLimit(1)
                        if let size = trimmed(document.sizeBytes) {
                            Text("· \(PurchaseOrdersFormatting.formatFileSize(size))")
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.titanium2Text)
                        }
                    }
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(AppColor.titanium2)
                    .accessibilityHidden(true)
            }
            .padding(AppSpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                AppColor.tile,
                in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("查看单据 \(document.displayTitle)")
    }

    private func openDocument(_ document: PurchaseOrderDocument, orderID: String) {
        viewerTarget = PurchaseOrderFileTarget(
            id: "purchase-doc-\(document.id)",
            orderID: orderID,
            documentID: document.id,
            title: document.displayTitle,
            originalFilename: document.originalFilename,
            mimeType: document.mimeType ?? "application/octet-stream"
        )
    }

    // MARK: - 变更记录

    /// 变更记录卡：参考销售订单详情，使用可折叠标题 + 轻量分段器分离“状态变更 / 金额变更”。
    private func changesCard(_ detail: PurchaseOrderDetail) -> some View {
        let total = detail.statusHistory.count + detail.amountRevisions.count
        return VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    isChangesExpanded.toggle()
                }
            } label: {
                // 视觉保持 13pt 标题紧贴卡片，纵向热区通过负 padding 扩展到 44pt，不撑开间距。
                expandedVerticalHitArea(expansion: 13) {
                    HStack(alignment: .center, spacing: AppSpacing.xs) {
                        Text("变更记录")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(AppColor.titanium)
                        Spacer(minLength: 0)
                        Text("\(total) 条")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium2Text)
                            .monospacedDigit()
                        Image(systemName: isChangesExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(AppColor.titanium2)
                    }
                    .padding(.horizontal, 12)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isChangesExpanded ? "收起变更记录" : "展开变更记录")

            if isChangesExpanded {
                QsContentCard(
                    padding: AppSpacing.cardPaddingCompact,
                    cornerRadius: Self.cardCornerRadius
                ) {
                    // 轻量分段器与下方正文保持 14pt 呼吸间距。
                    VStack(alignment: .leading, spacing: 14) {
                        PurchaseOrderCompactSegmentedTabs(
                            options: [
                                QsSegmentedTabOption(
                                    title: "状态变更 \(detail.statusHistory.count)",
                                    value: PurchaseOrderChangeTab.status
                                ),
                                QsSegmentedTabOption(
                                    title: "金额变更 \(detail.amountRevisions.count)",
                                    value: PurchaseOrderChangeTab.amount
                                ),
                            ],
                            selection: $changeTab
                        )

                        switch changeTab {
                        case .status:
                            statusHistoryContent(detail.statusHistory)
                        case .amount:
                            amountRevisionContent(detail.amountRevisions)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    @ViewBuilder
    private func statusHistoryContent(_ items: [PurchaseOrderStatusHistory]) -> some View {
        if items.isEmpty {
            emptyInline("暂无状态变更")
        }
        else {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    statusHistoryRow(
                        item,
                        isFirst: index == 0,
                        isLast: index == items.count - 1
                    )
                }
            }
        }
    }

    private func statusHistoryRow(
        _ item: PurchaseOrderStatusHistory,
        isFirst: Bool,
        isLast: Bool
    ) -> some View {
        let transition = PurchaseOrdersLogic.historyTransition(
            from: item.fromStatus,
            to: item.toStatus,
            dimension: item.dimension
        )
        let title = transition.isEmpty
            ? "\(item.dimension.title)变更"
            : transition
        return HStack(alignment: .top, spacing: AppSpacing.sm) {
            ZStack(alignment: .top) {
                if !isLast {
                    Rectangle()
                        .fill(AppColor.hair)
                        .frame(width: 1)
                        .padding(.top, 16)
                        .frame(maxHeight: .infinity, alignment: .top)
                }
                Circle()
                    .fill(isFirst ? AppColor.brand : AppColor.titanium2)
                    .frame(width: 8, height: 8)
                    .padding(.top, 6)
            }
            .frame(width: 8)

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(item.dimension.title)
                        .font(AppTypography.caption.weight(.medium))
                        .foregroundStyle(AppColor.titanium2Text)
                        .fixedSize()
                    Text("·")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                    Text(title)
                        .font(AppTypography.body.weight(.medium))
                        .foregroundStyle(AppColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let reason = trimmed(item.reason) {
                    Text(reason)
                        .font(AppTypography.secondary)
                        .foregroundStyle(AppColor.titanium)
                        .fixedSize(horizontal: false, vertical: true)
                }

                personTimestampRow(
                    person: item.changedBy,
                    timestamp: PurchaseOrdersFormatting.formatDateTime(item.changedAt)
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, isLast ? 0 : AppSpacing.md)
        }
    }

    @ViewBuilder
    private func amountRevisionContent(_ items: [PurchaseOrderAmountRevision]) -> some View {
        if items.isEmpty {
            emptyInline("暂无金额变更")
        }
        else {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        revisionLine(
                            "采购总价",
                            old: item.oldPurchaseTotalAmount,
                            new: item.newPurchaseTotalAmount
                        )
                        revisionLine(
                            "定金",
                            old: item.oldDepositDueAmount,
                            new: item.newDepositDueAmount
                        )
                        revisionLine(
                            "尾款",
                            old: item.oldBalanceDueAmount,
                            new: item.newBalanceDueAmount
                        )
                        revisionLine(
                            "明细小计",
                            old: item.oldLineSubtotalAmount,
                            new: item.newLineSubtotalAmount
                        )

                        if !item.lineChanges.isEmpty {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("行级调价")
                                    .font(AppTypography.caption.weight(.medium))
                                    .foregroundStyle(AppColor.titanium2Text)
                                ForEach(item.lineChanges) { change in
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("\(change.productName) × \(change.quantity)")
                                            .font(AppTypography.caption.weight(.medium))
                                            .foregroundStyle(AppColor.ink)
                                        Text("单价 \(PurchaseOrdersFormatting.formatAmount(change.oldUnitPriceAmount)) → \(PurchaseOrdersFormatting.formatAmount(change.newUnitPriceAmount)) · 小计 \(PurchaseOrdersFormatting.formatAmount(change.oldLineTotalAmount)) → \(PurchaseOrdersFormatting.formatAmount(change.newLineTotalAmount))")
                                            .font(AppTypography.caption.monospacedDigit())
                                            .foregroundStyle(AppColor.titanium)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                            }
                            .padding(.top, 4)
                        }

                        if let reason = trimmed(item.reason) {
                            Text("原因：\(reason)")
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.titanium)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        personTimestampRow(
                            person: item.changedBy,
                            timestamp: PurchaseOrdersFormatting.formatDateTime(item.changedAt)
                        )
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func revisionLine(_ title: String, old: String, new: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            Text(title)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
            Spacer(minLength: 0)
            Text("\(PurchaseOrdersFormatting.formatAmount(old)) → \(PurchaseOrdersFormatting.formatAmount(new))")
                .font(AppTypography.caption.monospacedDigit())
                .foregroundStyle(AppColor.ink)
        }
    }

    // MARK: - 公共辅助

    private func detailCard<Content: View>(
        _ title: String,
        trailing: String? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(AppColor.titanium)
                Spacer(minLength: 0)
                if let trailing {
                    Text(trailing)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                        .monospacedDigit()
                }
            }
            .padding(.horizontal, 12)

            QsContentCard(
                padding: AppSpacing.cardPaddingCompact,
                cornerRadius: Self.cardCornerRadius
            ) {
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    content()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func detailRow(title: String, value: String, monospaced: Bool = true) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.md) {
            Text(title)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: 0)
            Text(value)
                .font(
                    monospaced
                        ? AppTypography.secondary.weight(.medium).monospacedDigit()
                        : AppTypography.secondary.weight(.medium)
                )
                .foregroundStyle(AppColor.ink)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func personLabel(_ person: PurchaseOrderActor) -> some View {
        SalesOrderPersonLabel(
            name: person.displayName,
            avatarURL: person.avatarURL,
            imageStore: session.communityImages,
            avatarSize: 18,
            font: AppTypography.caption,
            foregroundStyle: AppColor.titanium2Text
        )
    }

    private func personRow(
        title: String,
        person: PurchaseOrderActor,
        trailing: String
    ) -> some View {
        HStack(alignment: .center, spacing: AppSpacing.sm) {
            Text(title)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .fixedSize()
            personLabel(person)
            Spacer(minLength: 0)
            Text(trailing)
                .font(AppTypography.caption.monospacedDigit())
                .foregroundStyle(AppColor.titanium2Text)
        }
    }

    private func personTimestampRow(person: PurchaseOrderActor, timestamp: String) -> some View {
        HStack(alignment: .center, spacing: 5) {
            personLabel(person)
            Text("·")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
            Text(timestamp)
                .font(AppTypography.caption.monospacedDigit())
                .foregroundStyle(AppColor.titanium2Text)
        }
    }

    private func expandedVerticalHitArea<Content: View>(
        expansion: CGFloat,
        @ViewBuilder content: () -> Content
    ) -> some View {
        content()
            .padding(.vertical, expansion)
            .contentShape(Rectangle())
            .padding(.vertical, -expansion)
    }

    private var hairline: some View {
        Rectangle()
            .fill(AppColor.hair)
            .frame(height: 0.5)
    }

    private func emptyInline(_ text: String) -> some View {
        Text(text)
            .font(AppTypography.secondary)
            .foregroundStyle(AppColor.titanium)
            .padding(.vertical, AppSpacing.xs)
    }

    private func trimmed(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func copyOrderNo(_ orderNo: String) {
        UIPasteboard.general.string = orderNo
        copiedOrderNo = true
        UIAccessibility.post(notification: .announcement, argument: "已复制采购单号")
        copyTask?.cancel()
        copyTask = Task {
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else { return }
            copiedOrderNo = false
        }
    }

    private func isZero(_ raw: String) -> Bool {
        PurchaseOrdersFormatting.parseDecimal(raw) == 0
    }

    private func isPositive(_ raw: String) -> Bool {
        guard let value = PurchaseOrdersFormatting.parseDecimal(raw) else { return false }
        return value > 0
    }
}


/// 采购详情页变更记录专用轻量分段器：32pt 浅灰轨道、13pt 小字号、白色选中胶囊。
///
/// 与销售订单详情变更分段器保持同一视觉与交互：`matchedGeometryEffect` + 隐式动画，
/// Reduce Motion 时直接切换。
private struct PurchaseOrderCompactSegmentedTabs<Value: Hashable>: View {
    let options: [QsSegmentedTabOption<Value>]
    @Binding var selection: Value

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selectionNamespace

    private let trackHeight: CGFloat = 32

    var body: some View {
        ZStack {
            Capsule()
                .fill(AppColor.titanium2.opacity(0.18))
                .overlay {
                    Capsule()
                        .strokeBorder(AppColor.hair, lineWidth: 0.5)
                }

            HStack(spacing: 0) {
                ForEach(options) { option in
                    tabButton(option)
                }
            }
            .padding(.horizontal, 3)
        }
        .frame(maxWidth: .infinity)
        .frame(height: trackHeight)
        .animation(reduceMotion ? nil : selectionSpring, value: selection)
    }

    private var selectionSpring: Animation {
        .spring(response: 0.32, dampingFraction: 0.82)
    }

    private func tabButton(_ option: QsSegmentedTabOption<Value>) -> some View {
        let isSelected = option.value == selection
        return Button {
            selection = option.value
        } label: {
            Text(option.title)
                .font(AppTypography.caption.weight(isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? AppColor.brand : AppColor.titanium)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: trackHeight - 6)
                .background {
                    if isSelected {
                        Capsule()
                            .fill(AppColor.surface)
                            .overlay {
                                Capsule()
                                    .strokeBorder(AppColor.hair, lineWidth: 0.5)
                            }
                            .shadow(color: AppColor.cardShadow, radius: 3, x: 0, y: 1)
                            .matchedGeometryEffect(
                                id: "purchaseOrderCompactChangeTabSelection",
                                in: selectionNamespace
                            )
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private enum PurchaseOrderChangeTab: Hashable {
    case status
    case amount
}
