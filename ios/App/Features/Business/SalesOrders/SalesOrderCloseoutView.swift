import Auth
import DesignSystem
import Observation
import SalesOrders
import SwiftUI

/// 结单核算页签。
private enum SalesOrderCloseoutTab: String, Hashable, CaseIterable, Identifiable {
    case sales
    case purchases
    case receipts
    case settlements
    case invoices
    case funds

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sales: "销售情况"
        case .purchases: "采购情况"
        case .receipts: "收款情况"
        case .settlements: "结算情况"
        case .invoices: "开发票成本"
        case .funds: "资金账户变更"
        }
    }
}

/// 结单核算整页：展示利润摘要与销售/采购/收款/结算/开票页签，资金账户变更页签懒加载。
struct SalesOrderCloseoutView: View {
    let orderID: String
    let session: AppSession
    let context: AuthContext
    let onOrderChanged: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var closeout: SalesOrderCloseout?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var selectedTab: SalesOrderCloseoutTab = .sales

    private var availableTabs: [SalesOrderCloseoutTab] {
        var tabs: [SalesOrderCloseoutTab] = [.sales]
        if closeout?.purchases != nil {
            tabs.append(.purchases)
        }
        tabs.append(.receipts)
        tabs.append(.settlements)
        if closeout?.invoices != nil {
            tabs.append(.invoices)
        }
        tabs.append(.funds)
        return tabs
    }

    var body: some View {
        ZStack {
            AirBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if isLoading, closeout == nil {
                        QsLoadingView("正在加载结单核算…")
                            .frame(maxWidth: .infinity)
                            .padding(.top, AppSpacing.xxl)
                    }
                    else if let errorMessage, closeout == nil {
                        QsErrorBanner(errorMessage, onRetry: {
                            Task { await loadCloseout() }
                        })
                    }
                    else if let closeout {
                        if let errorMessage {
                            QsErrorBanner(errorMessage, onRetry: {
                                Task { await loadCloseout() }
                            })
                        }
                        headerCard(closeout)
                        profitCard(closeout)
                        QsSegmentedTabs(
                            options: availableTabs.map {
                                QsSegmentedTabOption(title: $0.title, value: $0)
                            },
                            selection: $selectedTab,
                            layout: .scrollable,
                            style: .light
                        )
                        tabContent(closeout)
                    }
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.sm)
                .padding(.bottom, AppSpacing.xxl)
            }
            .scrollIndicators(.hidden)
            .refreshable {
                await loadCloseout()
            }
        }
        .safeAreaBar(edge: .top, spacing: 0) {
            topBar
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .qsEnablesInteractivePopGesture()
        .task {
            await loadCloseout()
        }
        .onChange(of: availableTabs) { _, tabs in
            if !tabs.contains(selectedTab) {
                selectedTab = .sales
            }
        }
    }

    private var topBar: some View {
        ZStack {
            Text("结单核算")
                .font(AppTypography.sectionTitle.weight(.medium))
                .foregroundStyle(AppColor.ink)
                .accessibilityAddTraits(.isHeader)
            HStack {
                QsGlassIconButton(systemImage: "chevron.left", accessibilityLabel: "返回") {
                    dismiss()
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.vertical, AppSpacing.sm)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func headerCard(_ closeout: SalesOrderCloseout) -> some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact, cornerRadius: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: AppSpacing.sm) {
                    Text(closeout.order.orderNo)
                        .font(AppTypography.sectionTitle)
                        .foregroundStyle(AppColor.ink)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    SalesOrderStatusBadge(
                        title: closeout.order.orderStatus.title,
                        tone: SalesOrdersPresentation.orderStatus(closeout.order.orderStatus).tone
                    )
                }
                HStack(alignment: .center, spacing: 4) {
                    Text("\(closeout.order.orderDate) 下单 · \(closeout.order.customerName) · 出单人")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                        .lineLimit(1)
                    SalesOrderPersonLabel(
                        name: SalesOrdersLogic.displayName(closeout.order.issuer),
                        avatarURL: closeout.order.issuer.avatarURL,
                        imageStore: session.communityImages,
                        avatarSize: 18,
                        font: AppTypography.caption,
                        foregroundStyle: AppColor.titanium2Text
                    )
                }
                if let completedAt = closeout.order.completedAt {
                    Text("完成时间 \(SalesOrdersFormatting.formatDateTime(completedAt))")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func profitCard(_ closeout: SalesOrderCloseout) -> some View {
        if let profit = closeout.profit, profit.convertible {
            QsContentCard(padding: AppSpacing.cardPaddingCompact, cornerRadius: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("毛利润")
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.titanium2Text)
                            Text("CNY \(SalesOrdersFormatting.formatAmount(profit.grossProfitCNY))")
                                .font(AppTypography.feedNumber.monospacedDigit())
                                .foregroundStyle(profit.grossProfitCNY.hasPrefix("-") ? AppColor.destructive : AppColor.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                        }
                        Spacer(minLength: 0)
                        if let margin = profit.grossMarginPercent {
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("毛利率")
                                    .font(AppTypography.caption)
                                    .foregroundStyle(AppColor.titanium2Text)
                                Text("\(margin)%")
                                    .font(AppTypography.sectionTitle.monospacedDigit())
                                    .foregroundStyle(AppColor.ink)
                            }
                        }
                    }

                    hairline

                    SalesOrderInfoRow(title: "销售收入", value: "CNY \(SalesOrdersFormatting.formatAmount(profit.revenueCNY))")
                    SalesOrderInfoRow(title: "采购成本", value: "CNY \(SalesOrdersFormatting.formatAmount(profit.purchaseCostCNY))")
                    SalesOrderInfoRow(title: "包装成本", value: "CNY \(SalesOrdersFormatting.formatAmount(profit.packagingCostCNY))")
                    SalesOrderInfoRow(title: "运费应付", value: "CNY \(SalesOrdersFormatting.formatAmount(profit.freightPayableCNY))")
                    SalesOrderInfoRow(title: "扣损", value: "CNY \(SalesOrdersFormatting.formatAmount(profit.ntdSurchargeCNY))")
                    SalesOrderInfoRow(title: "支付手续费", value: "CNY \(SalesOrdersFormatting.formatAmount(profit.paymentFeeCNY))")
                    SalesOrderInfoRow(
                        title: "开发票成本",
                        value: "CNY \(SalesOrdersFormatting.formatAmount(profit.effectiveInvoiceCostCNY))"
                    )
                    if let rateNote = profit.rateNoteTitle {
                        Text(rateNote)
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                    }
                    if profit.purchaseCostIncomplete {
                        SalesOrderFormNotice(style: .warning, message: "部分货件采购成本尚未核算，利润为暂估结果。")
                    }
                    if SalesOrderPhase4Logic.hasCloseoutReceiptDiscrepancy(closeout) {
                        SalesOrderFormNotice(
                            style: .warning,
                            message: "约定合计 − 已收与未结金额不一致，请核对收款记录与结算数据。"
                        )
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        else {
            SalesOrderFormNotice(
                style: .info,
                message: closeout.profit == nil
                    ? "当前账号缺少采购读取权限，或订单尚不可折算，未展示利润摘要。"
                    : "当前订单币种或结算汇率暂不满足折算条件，未展示利润摘要。"
            )
        }
    }

    @ViewBuilder
    private func tabContent(_ closeout: SalesOrderCloseout) -> some View {
        switch selectedTab {
        case .sales:
            salesTab(closeout)
        case .purchases:
            if let purchases = closeout.purchases {
                purchasesTab(purchases)
            }
        case .receipts:
            receiptsTab(closeout.receipts)
        case .settlements:
            settlementsTab(closeout.settlements)
        case .invoices:
            if let invoices = closeout.invoices {
                invoicesTab(invoices)
            }
        case .funds:
            SalesOrderFundChangesTabView(
                orderID: orderID,
                service: session.salesOrdersPhase4,
                onUnauthorized: {
                    session.handleSessionExpiry()
                }
            )
        }
    }

    // MARK: - 销售情况

    @ViewBuilder
    private func salesTab(_ closeout: SalesOrderCloseout) -> some View {
        let sales = closeout.sales
        let currency = closeout.order.currency
        detailSection("销售金额") {
            SalesOrderInfoRow(title: "标准小计", value: "\(currency.rawValue) \(SalesOrdersFormatting.formatAmount(sales.standardSubtotalAmount))")
            SalesOrderInfoRow(title: "明细小计", value: "\(currency.rawValue) \(SalesOrdersFormatting.formatAmount(sales.lineSubtotalAmount))")
            SalesOrderInfoRow(title: "约定合计", value: "\(currency.rawValue) \(SalesOrdersFormatting.formatAmount(sales.agreedTotalAmount))")
            SalesOrderInfoRow(title: "约定定金", value: "\(currency.rawValue) \(SalesOrdersFormatting.formatAmount(sales.depositDueAmount))")
            SalesOrderInfoRow(title: "约定尾款", value: "\(currency.rawValue) \(SalesOrdersFormatting.formatAmount(sales.balanceDueAmount))")
            hairline
            SalesOrderInfoRow(title: "已收", value: "\(currency.rawValue) \(SalesOrdersFormatting.formatAmount(sales.receivedAmount))")
            SalesOrderInfoRow(
                title: "未结",
                value: "\(currency.rawValue) \(SalesOrdersFormatting.formatAmount(sales.outstandingAmount))",
                valueColor: SalesOrderPhase4Logic.hasCloseoutReceiptDiscrepancy(closeout) ? AppColor.destructive : AppColor.ink
            )
        }
    }

    // MARK: - 采购情况

    @ViewBuilder
    private func purchasesTab(_ purchases: SalesOrderCloseoutPurchases) -> some View {
        detailSection("采购汇总") {
            SalesOrderInfoRow(title: "采购总额", value: "CNY \(SalesOrdersFormatting.formatAmount(purchases.totals.purchaseTotalAmount))")
            SalesOrderInfoRow(title: "已付", value: "CNY \(SalesOrdersFormatting.formatAmount(purchases.totals.paidAmount))")
            SalesOrderInfoRow(title: "未付", value: "CNY \(SalesOrdersFormatting.formatAmount(purchases.totals.outstandingAmount))")
            SalesOrderInfoRow(title: "归属货件成本", value: "CNY \(SalesOrdersFormatting.formatAmount(purchases.totals.ownedCostAmount))")
            if purchases.costIncompleteShipmentCount > 0 {
                SalesOrderFormNotice(
                    style: .warning,
                    message: "有 \(purchases.costIncompleteShipmentCount) 个货件采购成本尚未核算完整"
                )
            }
        }
        if !purchases.orders.isEmpty {
            detailSection("采购订单（\(purchases.orders.count)）") {
                ForEach(purchases.orders) { order in
                    SalesOrderPhase4Tile {
                        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                            Text(order.orderNo)
                                .font(AppTypography.secondary.weight(.semibold).monospacedDigit())
                                .foregroundStyle(AppColor.ink)
                            Spacer(minLength: 0)
                            Text("CNY \(SalesOrdersFormatting.formatAmount(order.purchaseTotalAmount))")
                                .font(AppTypography.secondary.weight(.medium).monospacedDigit())
                                .foregroundStyle(AppColor.ink)
                        }
                        Text("\(order.purchaseType) · \(order.orderStatus) · \(order.paymentStatus)")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                        SalesOrderInfoRow(title: "已付", value: "CNY \(SalesOrdersFormatting.formatAmount(order.paidAmount))")
                        SalesOrderInfoRow(title: "未付", value: "CNY \(SalesOrdersFormatting.formatAmount(order.outstandingAmount))")
                        SalesOrderInfoRow(title: "归属货件", value: "\(order.ownedShipmentCount) 个 · CNY \(SalesOrdersFormatting.formatAmount(order.ownedCostAmount))")
                    }
                }
            }
        }
        if !purchases.shipments.isEmpty {
            detailSection("货件成本（\(purchases.shipments.count)）") {
                ForEach(purchases.shipments) { shipment in
                    SalesOrderPhase4Tile {
                        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                            Text(shipment.shipmentNo?.nonEmpty ?? "货件 \(shipment.id.prefix(8))")
                                .font(AppTypography.secondary.weight(.semibold).monospacedDigit())
                                .foregroundStyle(AppColor.ink)
                            Spacer(minLength: 0)
                            Text(shipment.costAmount.map { "CNY \(SalesOrdersFormatting.formatAmount($0))" } ?? "未核算")
                                .font(AppTypography.secondary.weight(.medium).monospacedDigit())
                                .foregroundStyle(shipment.costAmount == nil ? AppColor.warning : AppColor.ink)
                        }
                        Text("采购单 \(shipment.purchaseOrderNo)")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                    }
                }
            }
        }
        detailSection("包装费（\(purchases.packagingCosts.count)）") {
            SalesOrderInfoRow(title: "包装费合计", value: "CNY \(SalesOrdersFormatting.formatAmount(purchases.packagingTotals.amount))")
            SalesOrderInfoRow(title: "待付款", value: "CNY \(SalesOrdersFormatting.formatAmount(purchases.packagingTotals.pendingAmount))")
            ForEach(purchases.packagingCosts) { cost in
                SalesOrderPhase4Tile {
                    HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                        Text(cost.packagingTypeName)
                            .font(AppTypography.secondary.weight(.medium))
                            .foregroundStyle(AppColor.ink)
                        Spacer(minLength: 0)
                        Text("CNY \(SalesOrdersFormatting.formatAmount(cost.amount))")
                            .font(AppTypography.secondary.weight(.medium).monospacedDigit())
                            .foregroundStyle(AppColor.ink)
                    }
                    Text("\(cost.shipmentNo?.nonEmpty ?? "未关联货件") · \(cost.statusTitle)")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                }
            }
        }
    }

    // MARK: - 收款情况

    @ViewBuilder
    private func receiptsTab(_ receipts: SalesOrderCloseoutReceipts) -> some View {
        detailSection("收款汇总") {
            SalesOrderInfoRow(title: "已收", value: "CNY \(SalesOrdersFormatting.formatAmount(receipts.receivedAmount))")
            SalesOrderInfoRow(title: "未结", value: "CNY \(SalesOrdersFormatting.formatAmount(receipts.outstandingAmount))")
            SalesOrderInfoRow(title: "在途申请", value: "\(receipts.inFlightCount) 笔 · CNY \(SalesOrdersFormatting.formatAmount(receipts.inFlightAmount))")
            SalesOrderInfoRow(
                title: "在途状态",
                value: "待发群 \(receipts.inFlightStatusCounts.pendingReview) · 待确认 \(receipts.inFlightStatusCounts.pendingConfirm) · 待入账 \(receipts.inFlightStatusCounts.pendingPosting)",
                monospaced: false
            )
        }
        detailSection("收款记录（\(receipts.payments.count)）") {
            if receipts.payments.isEmpty {
                Text("暂无收款记录")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
            }
            ForEach(receipts.payments) { payment in
                SalesOrderPhase4Tile {
                    HStack(alignment: .center, spacing: AppSpacing.sm) {
                        SalesOrderFormBadge(
                            title: payment.isVoided ? "已作废" : "已入账",
                            style: payment.isVoided ? phase4DangerTagStyle : phase4SuccessTagStyle
                        )
                        Text(payment.paymentType.title)
                            .font(AppTypography.secondary.weight(.medium))
                            .foregroundStyle(payment.isVoided ? AppColor.titanium : AppColor.ink)
                        Spacer(minLength: 0)
                        Text("CNY \(SalesOrdersFormatting.formatAmount(payment.amount))")
                            .font(AppTypography.accountName.monospacedDigit())
                            .foregroundStyle(payment.isVoided ? AppColor.titanium : AppColor.ink)
                    }
                    Text("\(payment.originTitle) · 收款 \(SalesOrdersFormatting.formatDateTime(payment.receivedAt))")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                    if let method = payment.paymentMethod?.nonEmpty {
                        Text("方式 \(method)")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                    }
                    if let remark = payment.remark?.nonEmpty {
                        Text("备注 \(remark)")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if payment.isVoided {
                        Text("作废原因：\(payment.voidReason?.nonEmpty ?? "—")")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.destructive)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    // MARK: - 结算情况

    @ViewBuilder
    private func settlementsTab(_ settlements: SalesOrderCloseoutSettlements) -> some View {
        let totals = settlements.totals
        let attribution = settlements.attribution
        detailSection("结算汇总") {
            SalesOrderInfoRow(title: "代收金额", value: "TWD \(SalesOrdersFormatting.formatAmount(totals.codAmountTWD))")
            SalesOrderInfoRow(title: "扣损金额", value: "TWD \(SalesOrdersFormatting.formatAmount(totals.ntdSurchargeAmountTWD))")
            SalesOrderInfoRow(title: "应付金额", value: "CNY \(SalesOrdersFormatting.formatAmount(totals.payableAmountCNY))")
            SalesOrderInfoRow(title: "结算金额", value: "CNY \(SalesOrdersFormatting.formatAmount(totals.settlementAmountCNY))")
            SalesOrderInfoRow(title: "一次性手续费", value: "CNY \(SalesOrdersFormatting.formatAmount(settlements.paymentFeeOnceCNY))")
            if settlements.supersededCount > 0 {
                Text("已替换的旧结算 \(settlements.supersededCount) 条，不计入汇总")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
            }
        }
        detailSection("NTD 归属") {
            SalesOrderInfoRow(title: "合计", value: "TWD \(SalesOrdersFormatting.formatAmount(attribution.ntd.totalTWD))")
            SalesOrderInfoRow(title: "本单出单人", value: "TWD \(SalesOrdersFormatting.formatAmount(attribution.ntd.currentTWD))")
            SalesOrderInfoRow(title: "原单", value: "TWD \(SalesOrdersFormatting.formatAmount(attribution.ntd.originTWD))")
            SalesOrderInfoRow(title: "公司", value: "TWD \(SalesOrdersFormatting.formatAmount(attribution.ntd.companyTWD))")
            SalesOrderInfoRow(
                title: "历史收款",
                value: "TWD \(SalesOrdersFormatting.formatAmount(attribution.ntd.legacyTWD))（\(attribution.ntd.legacyCount) 笔）"
            )
            if !attribution.ntd.originIssuerNames.isEmpty {
                SalesOrderInfoRow(
                    title: "原单出单人",
                    value: attribution.ntd.originIssuerNames.joined(separator: "、"),
                    monospaced: false
                )
            }
        }
        detailSection("结算金额归属") {
            SalesOrderInfoRow(title: "合计", value: "CNY \(SalesOrdersFormatting.formatAmount(attribution.settlementAmount.totalCNY))")
            SalesOrderInfoRow(title: "本单出单人", value: "CNY \(SalesOrdersFormatting.formatAmount(attribution.settlementAmount.currentCNY))")
            SalesOrderInfoRow(title: "原单", value: "CNY \(SalesOrdersFormatting.formatAmount(attribution.settlementAmount.originCNY))")
            SalesOrderInfoRow(title: "公司", value: "CNY \(SalesOrdersFormatting.formatAmount(attribution.settlementAmount.companyCNY))")
            SalesOrderInfoRow(
                title: "历史收款",
                value: "CNY \(SalesOrdersFormatting.formatAmount(attribution.settlementAmount.legacyCNY))（\(attribution.settlementAmount.legacyCount) 笔）"
            )
        }
        detailSection("结算明细（\(settlements.items.count)）") {
            if settlements.items.isEmpty {
                Text("暂无结算记录")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
            }
            ForEach(settlements.items) { item in
                SalesOrderPhase4Tile {
                    HStack(alignment: .center, spacing: AppSpacing.sm) {
                        Text(item.slhBillNo)
                            .font(AppTypography.secondary.weight(.semibold).monospacedDigit())
                            .foregroundStyle(AppColor.ink)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        SalesOrderFormBadge(
                            title: item.statusTitle,
                            style: item.status == "ACTIVE" ? phase4SuccessTagStyle : phase4NeutralTagStyle
                        )
                    }
                    Text("批次 \(item.containerBatchNo) · 采购单 \(item.purchaseOrderNo)")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                    if let shipmentNo = item.shipmentNo?.nonEmpty {
                        Text("货件 \(shipmentNo)")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                    }
                    SalesOrderInfoRow(
                        title: "代收金额",
                        value: "TWD \(SalesOrdersFormatting.formatAmount(item.codAmountTWD ?? "0.00"))"
                    )
                    SalesOrderInfoRow(
                        title: "扣损金额",
                        value: "TWD \(SalesOrdersFormatting.formatAmount(item.ntdSurchargeAmountTWD ?? "0.00"))"
                    )
                    SalesOrderInfoRow(
                        title: "结算金额",
                        value: "CNY \(SalesOrdersFormatting.formatAmount(item.settlementAmountCNY ?? "0.00"))"
                    )
                    if let salesAmount = item.salesAmount?.nonEmpty {
                        SalesOrderInfoRow(
                            title: "销售金额（单行展示）",
                            value: "\(item.salesCurrency) \(SalesOrdersFormatting.formatAmount(salesAmount))"
                        )
                    }
                    if let fee = item.paymentFeeAmountCNY?.nonEmpty {
                        SalesOrderInfoRow(title: "手续费", value: "CNY \(SalesOrdersFormatting.formatAmount(fee))")
                    }
                    SalesOrderInfoRow(title: "汇率", value: "1 CNY = \(item.foreignUnitsPerCNY) \(item.salesCurrency) · \(item.rateSource)")
                    Text("结算时间 \(SalesOrdersFormatting.formatDateTime(item.createdAt))")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                }
            }
        }
    }

    // MARK: - 开票情况

    @ViewBuilder
    private func invoicesTab(_ invoices: SalesOrderCloseoutInvoices) -> some View {
        let totals = invoices.totals
        detailSection("开票汇总") {
            SalesOrderInfoRow(title: "开发票成本", value: "CNY \(SalesOrdersFormatting.formatAmount(totals.invoiceCostCNY))")
            SalesOrderInfoRow(title: "关联申请", value: "\(totals.linkedCount) 张", monospaced: false)
            SalesOrderInfoRow(
                title: "结算状态",
                value: "已结算 \(totals.settledCount) · 未结算 \(totals.unsettledCount) · 已取消 \(totals.cancelledCount)",
                monospaced: false
            )
        }
        detailSection("发票记录（\(invoices.items.count)）") {
            if invoices.items.isEmpty {
                Text("暂无关联发票")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
            }
            ForEach(invoices.items) { invoice in
                SalesOrderPhase4Tile {
                    HStack(alignment: .center, spacing: AppSpacing.sm) {
                        Text(invoice.invoiceNo)
                            .font(AppTypography.secondary.weight(.semibold).monospacedDigit())
                            .foregroundStyle(AppColor.ink)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        SalesOrderFormBadge(title: invoice.statusTitle, style: phase4NeutralTagStyle)
                    }
                    SalesOrderInfoRow(title: "发票金额", value: "CNY \(SalesOrdersFormatting.formatAmount(invoice.totalAmount))")
                    if let settledAmount = invoice.settleAmountCNY {
                        SalesOrderInfoRow(title: "结算金额", value: "CNY \(SalesOrdersFormatting.formatAmount(settledAmount))")
                    }
                    Text("提交人 \(invoice.creatorName) · 提交 \(SalesOrdersFormatting.formatDateTime(invoice.submittedAt))")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                    if let settledAt = invoice.settledAt {
                        Text("结算时间 \(SalesOrdersFormatting.formatDateTime(settledAt))")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                    }
                }
            }
        }
    }

    // MARK: - 公共与加载

    private func detailSection<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(AppColor.titanium)
                .padding(.horizontal, 12)
            QsContentCard(padding: 16, cornerRadius: 16) {
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    content()
                }
            }
        }
    }

    private var hairline: some View {
        Rectangle()
            .fill(AppColor.hair)
            .frame(height: 0.75)
    }

    private func loadCloseout() async {
        guard let service = session.salesOrdersPhase4 else {
            isLoading = false
            errorMessage = SalesOrderError.notConfigured.userMessage
            return
        }
        if closeout == nil { isLoading = true }
        errorMessage = nil
        do {
            closeout = try await service.closeout(orderID: orderID)
            isLoading = false
        }
        catch is CancellationError {
            return
        }
        catch {
            isLoading = false
            if let salesError = error as? SalesOrderError, salesError.isUnauthorized {
                session.handleSessionExpiry()
                return
            }
            errorMessage = SalesOrderPhase4ErrorMapper.message(for: error, fallback: "结单核算加载失败，请重试")
        }
    }
}

// MARK: - 资金账户变更

/// 资金账户变更分页模型：分类筛选、分页加载、总量与引用只读展示。
@MainActor
@Observable
private final class SalesOrderFundChangesModel {
    let orderID: String
    let service: (any SalesOrdersPhase4Serving)?
    private let onUnauthorized: @MainActor () -> Void
    private let pageSize = 20

    private(set) var items: [SalesOrderFundChangeItem] = []
    private(set) var page = 1
    private(set) var total = 0
    private(set) var totals: SalesOrderFundChangeTotals?
    private(set) var categoryCounts: [SalesOrderFundChangeCategory: Int] = [:]
    private(set) var hiddenCategories: [SalesOrderFundChangeCategory] = []
    private(set) var references: SalesOrderFundChangeReferences?
    private(set) var isLoading = false
    private(set) var isLoadingMore = false
    private(set) var errorMessage: String?
    private(set) var hasLoaded = false
    var selectedCategory: SalesOrderFundChangeCategoryFilter = .all

    private var generation = 0

    init(
        orderID: String,
        service: (any SalesOrdersPhase4Serving)?,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.orderID = orderID
        self.service = service
        self.onUnauthorized = onUnauthorized
    }

    var hasMore: Bool {
        items.count < total
    }

    /// 类别筛选项（含计数，隐藏类别不展示）。
    var categoryFilters: [SalesOrderFundChangeCategoryFilter] {
        SalesOrderPhase4Logic.fundChangeCategoryFilters(
            categoryCounts: categoryCounts,
            hiddenCategories: hiddenCategories
        )
    }

    func categoryCount(for filter: SalesOrderFundChangeCategoryFilter) -> Int {
        if let category = filter.category {
            return categoryCounts[category] ?? 0
        }
        return categoryCounts.values.reduce(0, +)
    }

    func loadInitialIfNeeded() async {
        guard !hasLoaded else { return }
        hasLoaded = true
        await reload()
    }

    func selectCategory(_ filter: SalesOrderFundChangeCategoryFilter) async {
        guard selectedCategory != filter else { return }
        selectedCategory = filter
        await reload()
    }

    /// 重载当前筛选第一页。
    func reload() async {
        guard let service else {
            errorMessage = SalesOrderError.notConfigured.userMessage
            isLoading = false
            return
        }
        generation += 1
        let current = generation
        isLoading = true
        isLoadingMore = false
        errorMessage = nil
        do {
            let response = try await service.fundChanges(
                orderID: orderID,
                page: 1,
                pageSize: pageSize,
                category: selectedCategory,
                direction: .all
            )
            guard current == generation else { return }
            items = response.items
            page = response.page
            total = response.total
            totals = response.totals
            categoryCounts = response.categoryCounts
            hiddenCategories = response.hiddenCategories
            references = response.references
            isLoading = false
        }
        catch is CancellationError {
            return
        }
        catch {
            guard current == generation else { return }
            isLoading = false
            if SalesOrderPhase4ErrorMapper.isUnauthorized(error) {
                onUnauthorized()
                return
            }
            errorMessage = SalesOrderPhase4ErrorMapper.message(for: error, fallback: "资金账户变更加载失败，请重试")
        }
    }

    /// 加载下一页并追加；失败保留已加载内容。
    func loadMoreIfNeeded() async {
        guard let service, !isLoading, !isLoadingMore, hasMore else { return }
        let current = generation
        isLoadingMore = true
        errorMessage = nil
        do {
            let nextPage = page + 1
            let response = try await service.fundChanges(
                orderID: orderID,
                page: nextPage,
                pageSize: pageSize,
                category: selectedCategory,
                direction: .all
            )
            guard current == generation else { return }
            let existing = Set(items.map(\.id))
            items.append(contentsOf: response.items.filter { !existing.contains($0.id) })
            page = response.page
            total = response.total
            totals = response.totals
            categoryCounts = response.categoryCounts
            hiddenCategories = response.hiddenCategories
            references = response.references
            isLoadingMore = false
        }
        catch is CancellationError {
            return
        }
        catch {
            guard current == generation else { return }
            isLoadingMore = false
            if SalesOrderPhase4ErrorMapper.isUnauthorized(error) {
                onUnauthorized()
                return
            }
            errorMessage = SalesOrderPhase4ErrorMapper.message(for: error, fallback: "加载更多资金变更失败，请重试")
        }
    }
}

/// 结单核算「资金账户变更」页签：懒加载分页、分类筛选、展开详情与分录。
private struct SalesOrderFundChangesTabView: View {
    let orderID: String
    let service: (any SalesOrdersPhase4Serving)?
    let onUnauthorized: @MainActor () -> Void

    @State private var model: SalesOrderFundChangesModel?
    @State private var expandedIDs: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if let model {
                content(model)
            }
            else {
                QsLoadingView("正在加载资金账户变更…")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, AppSpacing.xl)
            }
        }
        .task {
            if model == nil {
                model = SalesOrderFundChangesModel(
                    orderID: orderID,
                    service: service,
                    onUnauthorized: onUnauthorized
                )
            }
            await model?.loadInitialIfNeeded()
        }
    }

    @ViewBuilder
    private func content(_ model: SalesOrderFundChangesModel) -> some View {
        if model.isLoading, model.totals == nil {
            QsLoadingView("正在加载资金账户变更…")
                .frame(maxWidth: .infinity)
                .padding(.vertical, AppSpacing.xl)
        }
        else if let error = model.errorMessage, model.totals == nil {
            QsErrorBanner(error, onRetry: {
                Task { await model.reload() }
            })
        }
        else {
            if let error = model.errorMessage {
                QsErrorBanner(error, onRetry: {
                    Task { await model.reload() }
                })
            }
            if let totals = model.totals {
                totalsSection(totals)
            }
            if !model.hiddenCategories.isEmpty {
                SalesOrderFormNotice(
                    style: .info,
                    message: "因权限限制未展示类别：\(model.hiddenCategories.map(\.title).joined(separator: "、"))"
                )
            }
            if let references = model.references,
               !references.sharedPurchases.isEmpty || !references.originTransfers.isEmpty {
                referencesSection(references)
            }
            let filters = model.categoryFilters
            if filters.count > 1 {
                QsSegmentedTabs(
                    options: filters.map {
                        QsSegmentedTabOption(
                            title: "\($0.title) \(model.categoryCount(for: $0))",
                            value: $0
                        )
                    },
                    selection: Binding(
                        get: { model.selectedCategory },
                        set: { filter in
                            Task { await model.selectCategory(filter) }
                        }
                    ),
                    layout: .scrollable,
                    style: .light
                )
            }
            itemsSection(model)
        }
    }

    @ViewBuilder
    private func totalsSection(_ totals: SalesOrderFundChangeTotals) -> some View {
        detailSection("资金变动汇总") {
            Text("业务口径（含公司及其他账户）")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
            SalesOrderInfoRow(title: "流入", value: "CNY \(SalesOrdersFormatting.formatAmount(totals.businessInflowCNY))")
            SalesOrderInfoRow(title: "流出", value: "CNY \(SalesOrdersFormatting.formatAmount(totals.businessOutflowCNY))")
            SalesOrderInfoRow(title: "净额", value: "CNY \(SalesOrdersFormatting.formatAmount(totals.businessNetCNY))")
            if totals.personalHasEntries {
                hairline
                Text("个人口径（仅本单出单人分录）")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                SalesOrderInfoRow(title: "流入", value: "CNY \(SalesOrdersFormatting.formatAmount(totals.personalInflowCNY))")
                SalesOrderInfoRow(title: "流出", value: "CNY \(SalesOrdersFormatting.formatAmount(totals.personalOutflowCNY))")
                SalesOrderInfoRow(title: "净额", value: "CNY \(SalesOrdersFormatting.formatAmount(totals.personalNetCNY))")
            }
        }
    }

    @ViewBuilder
    private func referencesSection(_ references: SalesOrderFundChangeReferences) -> some View {
        detailSection("关联引用") {
            ForEach(references.sharedPurchases) { item in
                SalesOrderPhase4Tile {
                    HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                        Text("共享采购 \(item.purchaseOrderNo)")
                            .font(AppTypography.secondary.weight(.medium).monospacedDigit())
                            .foregroundStyle(AppColor.ink)
                        Spacer(minLength: 0)
                        Text("CNY \(SalesOrdersFormatting.formatAmount(item.paidAmountCNY))")
                            .font(AppTypography.secondary.weight(.medium).monospacedDigit())
                            .foregroundStyle(AppColor.ink)
                    }
                    Text("\(item.paymentCount) 笔付款 · 最近 \(SalesOrdersFormatting.formatDateTime(item.latestPaidAt))")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                }
            }
            ForEach(references.originTransfers) { item in
                SalesOrderPhase4Tile {
                    HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                        Text("原单转账 · \(item.issuerDisplayName)")
                            .font(AppTypography.secondary.weight(.medium))
                            .foregroundStyle(AppColor.ink)
                        Spacer(minLength: 0)
                        Text("CNY \(SalesOrdersFormatting.formatAmount(item.amountCNY))")
                            .font(AppTypography.secondary.weight(.medium).monospacedDigit())
                            .foregroundStyle(AppColor.ink)
                    }
                    Text("\(item.count) 笔")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                }
            }
        }
    }

    @ViewBuilder
    private func itemsSection(_ model: SalesOrderFundChangesModel) -> some View {
        detailSection("变更条目（\(model.total)）") {
            if model.items.isEmpty, !model.isLoading {
                Text("当前筛选下暂无资金变更记录")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
            }
            ForEach(model.items) { item in
                itemCard(item, isExpanded: expandedIDs.contains(item.id)) {
                    if expandedIDs.contains(item.id) {
                        expandedIDs.remove(item.id)
                    }
                    else {
                        expandedIDs.insert(item.id)
                    }
                }
            }
            if model.hasMore {
                QsSecondaryButton(
                    "加载更多",
                    isLoading: model.isLoadingMore,
                    isDisabled: model.isLoadingMore
                ) {
                    Task { await model.loadMoreIfNeeded() }
                }
            }
            if model.isLoadingMore {
                HStack(spacing: AppSpacing.xs) {
                    ProgressView()
                        .controlSize(.small)
                        .tint(AppColor.titanium)
                    Text("正在加载更多…")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                }
            }
        }
    }

    private func itemCard(
        _ item: SalesOrderFundChangeItem,
        isExpanded: Bool,
        onToggle: @escaping () -> Void
    ) -> some View {
        let directionColor: Color = switch item.direction {
        case .inbound: AppColor.brand
        case .outbound: AppColor.destructive
        case .none: AppColor.titanium
        }
        return SalesOrderPhase4Tile {
            Button(action: onToggle) {
                HStack(alignment: .top, spacing: AppSpacing.sm) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            SalesOrderFormBadge(title: item.category.title, style: phase4NeutralTagStyle)
                            if item.reversalStatus != .none {
                                SalesOrderFormBadge(title: item.reversalStatus.title, style: phase4DangerTagStyle)
                            }
                        }
                        Text(item.summary)
                            .font(AppTypography.secondary.weight(.medium))
                            .foregroundStyle(AppColor.ink)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(item.batchNo + (item.businessNo?.nonEmpty.map { " · \($0)" } ?? ""))
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                    }
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: 4) {
                        Text("CNY \(SalesOrdersFormatting.formatAmount(item.signedAmountCNY))")
                            .font(AppTypography.secondary.weight(.semibold).monospacedDigit())
                            .foregroundStyle(directionColor)
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(AppColor.titanium)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(item.category.title) \(item.summary)")
            .accessibilityValue(isExpanded ? "已展开" : "已收起")

            if isExpanded {
                hairline
                SalesOrderInfoRow(title: "业务日期", value: SalesOrdersFormatting.formatDateTime(item.businessOccurredAt), monospaced: false)
                SalesOrderInfoRow(title: "入账时间", value: SalesOrdersFormatting.formatDateTime(item.postedAt), monospaced: false)
                SalesOrderInfoRow(title: "方向", value: "\(item.direction.title) · \(item.sourceRoleTitle)", monospaced: false)
                SalesOrderInfoRow(title: "归属账户", value: item.accountSummary.title, monospaced: false)
                if let reason = item.reversalReason?.nonEmpty {
                    SalesOrderInfoRow(title: "冲正原因", value: reason, monospaced: false, valueColor: AppColor.destructive)
                }
                if let source = item.source {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("来源")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium2Text)
                        if let action = source.actionLabel?.nonEmpty {
                            Text(action)
                                .font(AppTypography.secondary.weight(.medium))
                                .foregroundStyle(AppColor.ink)
                        }
                        Text(source.headline)
                            .font(AppTypography.secondary)
                            .foregroundStyle(AppColor.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        if let subject = source.subjectName?.nonEmpty {
                            Text("对象：\(subject)")
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.titanium)
                        }
                        if let documentNo = source.documentNo?.nonEmpty {
                            Text("单据：\(documentNo)")
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.titanium)
                        }
                        ForEach(source.details) { detail in
                            Text("\(detail.label)：\(detail.value)")
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.titanium)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                if !item.entries.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("资金分录（\(item.entries.count)）")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium2Text)
                        ForEach(item.entries) { entry in
                            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                                Text("\(entry.lineNo). \(entry.accountDisplayName?.nonEmpty ?? entry.accountTarget.title)")
                                    .font(AppTypography.secondary)
                                    .foregroundStyle(AppColor.ink)
                                    .lineLimit(2)
                                Spacer(minLength: 0)
                                Text("\(entry.direction.title) CNY \(SalesOrdersFormatting.formatAmount(entry.amount))")
                                    .font(AppTypography.caption.weight(.medium).monospacedDigit())
                                    .foregroundStyle(entry.direction == .credit ? AppColor.brand : AppColor.destructive)
                            }
                        }
                    }
                }
                if let note = item.note?.nonEmpty {
                    Text("备注：\(note)")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func detailSection<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(AppColor.titanium)
                .padding(.horizontal, 12)
            QsContentCard(padding: 16, cornerRadius: 16) {
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    content()
                }
            }
        }
    }

    private var hairline: some View {
        Rectangle()
            .fill(AppColor.hair)
            .frame(height: 0.75)
    }
}

private extension String {
    var nonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
