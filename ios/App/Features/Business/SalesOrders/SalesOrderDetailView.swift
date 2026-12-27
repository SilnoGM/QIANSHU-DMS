import Auth
import DesignSystem
import SalesOrders
import SwiftUI
import UIKit

/// 销售订单详情页（压栈整页，只读）。
///
/// 信息按业务域拆卡：订单概览、客户信息、金额与收款进度、商品明细、收款记录与收款申请、
/// 单据附件、变更记录；主详情与收款申请独立失败，单据/凭证点击进入全屏查看器。
/// 首期不包含写操作与底部操作栏。
struct SalesOrderDetailView: View {
    let orderID: String
    let session: AppSession
    let context: AuthContext

    @Environment(\.dismiss) private var dismiss
    @State private var model: SalesOrderDetailModel
    @State private var viewerTarget: SalesOrderFileTarget?
    @State private var copiedOrderNo = false
    @State private var copyTask: Task<Void, Never>?
    @State private var copiedAddress = false
    @State private var addressCopyTask: Task<Void, Never>?
    @State private var isChangesExpanded = true
    @State private var changeTab: SalesOrderChangeTab = .status
    @State private var isLinesExpanded = false
    @State private var isDetachedExpanded = false

    init(orderID: String, session: AppSession, context: AuthContext) {
        self.orderID = orderID
        self.session = session
        self.context = context
        _model = State(initialValue: SalesOrderDetailModel(
            orderID: orderID,
            service: session.salesOrders,
            onUnauthorized: { @MainActor in
                session.handleSessionExpiry()
            }
        ))
    }

    var body: some View {
        ZStack {
            AirBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.cardGap) {
                    if model.isInitialLoading, model.detail == nil {
                        QsLoadingView("正在加载订单详情…")
                            .frame(maxWidth: .infinity)
                            .padding(.top, AppSpacing.xxl)
                    }
                    else if let detail = model.detail {
                        if let error = model.errorMessage {
                            QsErrorBanner(error, onRetry: {
                                Task {
                                    await model.retryInitial()
                                }
                            })
                        }
                        overviewCard(detail)
                        customerCard(detail)
                        amountCard(detail)
                        linesCard(detail)
                        receiptsCard(detail)
                        documentsCard(detail)
                        changesCard(detail)
                    }
                    else if let error = model.errorMessage {
                        QsEmptyState(
                            title: model.isNotFound ? "订单不存在" : "订单详情加载失败",
                            message: error,
                            systemImage: model.isNotFound ? "doc.text" : "exclamationmark.triangle",
                            actionTitle: model.isNotFound ? nil : "重试",
                            action: model.isNotFound ? nil : {
                                Task {
                                    await model.retryInitial()
                                }
                            }
                        )
                        .padding(.top, AppSpacing.xl)
                    }
                    else {
                        QsLoadingView("正在加载订单详情…")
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
        .fullScreenCover(item: $viewerTarget) { target in
            SalesOrderFileViewer(
                target: target,
                service: session.salesOrders,
                onUnauthorized: {
                    session.handleSessionExpiry()
                }
            )
        }
        .onDisappear {
            copyTask?.cancel()
            addressCopyTask?.cancel()
        }
    }

    private var topBar: some View {
        ZStack {
            Text("订单详情")
                .font(AppTypography.sectionTitle)
                .foregroundStyle(AppColor.ink)
                .accessibilityAddTraits(.isHeader)

            HStack(spacing: AppSpacing.sm) {
                QsGlassIconButton(
                    systemImage: "chevron.left",
                    accessibilityLabel: "返回"
                ) {
                    dismiss()
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.vertical, AppSpacing.sm)
        .frame(maxWidth: .infinity)
    }

    // MARK: - 订单概览

    private func overviewCard(_ detail: SalesOrderDetail) -> some View {
        let orderStatus = SalesOrdersPresentation.orderStatus(detail.orderStatus)
        return QsContentCard(padding: AppSpacing.cardPaddingCompact) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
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
                    .accessibilityLabel(copiedOrderNo ? "已复制订单编号" : "复制订单编号")

                    Spacer(minLength: 0)

                    SalesOrderStatusBadge(title: orderStatus.title, tone: orderStatus.tone)
                }

                QsFlowLayout(spacing: 6) {
                    SalesOrderMicroTag(
                        title: detail.fulfillmentStatus.title,
                        style: detail.fulfillmentStatus.microTagStyle
                    )
                    SalesOrderMicroTag(
                        title: detail.paymentStatus.title,
                        style: detail.paymentStatus.microTagStyle
                    )
                    if detail.isReplacementParts {
                        SalesOrderReplacementTag()
                    }
                }

                if let hold = detail.completionHold {
                    noticeRow(text: hold.message)
                }

                hairline

                HStack(alignment: .top, spacing: 0) {
                    overviewMeta("下单日期", value: detail.orderDate.isEmpty ? "—" : detail.orderDate)
                    Rectangle()
                        .fill(AppColor.hair)
                        .frame(width: 0.5, height: 38)
                        .padding(.horizontal, AppSpacing.md)
                    overviewMeta("出单人", value: SalesOrdersLogic.displayName(detail.issuer))
                }

                if !detail.remark.isEmpty {
                    hairline
                    VStack(alignment: .leading, spacing: AppSpacing.xs) {
                        detailTitle("业务备注")
                        Text(detail.remark)
                            .font(AppTypography.secondary)
                            .foregroundStyle(AppColor.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(AppSpacing.md)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                AppColor.tile,
                                in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                            )
                            .textSelection(.enabled)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func overviewMeta(_ title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
            Text(value)
                .font(AppTypography.accountName)
                .foregroundStyle(AppColor.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title) \(value)")
    }

    // MARK: - 客户信息

    private func customerCard(_ detail: SalesOrderDetail) -> some View {
        let customer = detail.customer
        let address = customerAddressLine(customer)
        return detailCard("客户信息") {
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                Text(customer.name)
                    .font(AppTypography.sectionTitle)
                    .foregroundStyle(AppColor.ink)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)

                SalesOrderPhoneButton(phone: customer.phone)
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(1)
            }

            hairline

            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: AppSpacing.xs) {
                    Text("收货地址")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                    Spacer(minLength: 0)
                    Button {
                        copyAddress(address)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: copiedAddress ? "checkmark" : "square.on.square")
                                .font(.system(size: 11, weight: copiedAddress ? .semibold : .medium))
                            Text(copiedAddress ? "已复制" : "复制")
                                .font(AppTypography.caption.weight(.medium))
                        }
                        .foregroundStyle(copiedAddress ? AppColor.brand : AppColor.titanium)
                        .frame(minHeight: AppControlSize.minimumTouchTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(copiedAddress ? "已复制收货地址" : "复制收货地址")
                }

                Text(address)
                    .font(AppTypography.body)
                    .foregroundStyle(AppColor.ink)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .padding(.top, AppSpacing.xs)

                if let socialNames = customer.socialNames {
                    Text(socialNames)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 6)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// 合并地区与完整地址并去重省市前缀，空地址回退未填写占位。
    private func customerAddressLine(_ customer: SalesOrderCustomer) -> String {
        let full = customer.fullAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        if !full.isEmpty {
            return SalesOrdersFormatting.formatAddressLine(
                province: customer.provinceStateName,
                city: customer.cityName,
                fullAddress: full
            )
        }
        let detail = customer.addressDetail.trimmingCharacters(in: .whitespacesAndNewlines)
        if !detail.isEmpty {
            return detail
        }
        return "未填写地址"
    }

    // MARK: - 金额与收款进度

    private func amountCard(_ detail: SalesOrderDetail) -> some View {
        let amounts = detail.amounts
        let agreed = amounts.agreedTotalAmount
        let receivedFraction = SalesOrdersFormatting.progressFraction(
            received: amounts.receivedAmount,
            agreed: agreed
        )
        let pendingAmount = model.receiptPage?.pendingAmount ?? ""
        let pendingFraction = SalesOrdersFormatting.progressFraction(
            received: pendingAmount,
            agreed: agreed
        )
        let hasPending = (SalesOrdersFormatting.parseDecimal(pendingAmount) ?? 0) > 0
        let receivedPercent = Int((receivedFraction * 100).rounded())
        let pendingPercent = Int((pendingFraction * 100).rounded())
        let receivedTone = isZero(amounts.receivedAmount) ? AppColor.titanium2Text : AppColor.brand
        let balanceTone = isZero(amounts.balanceDueAmount) ? AppColor.titanium2Text : AppColor.titanium
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)

        return detailCard("金额与收款进度", trailingBadge: detail.currency.rawValue) {
            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: 0) {
                    primaryAmountColumn(
                        "约定合计",
                        raw: agreed,
                        currency: detail.currency,
                        tone: AppColor.ink
                    )
                    amountDivider(height: 40)
                    primaryAmountColumn(
                        "已收",
                        raw: amounts.receivedAmount,
                        currency: detail.currency,
                        tone: receivedTone
                    )
                    amountDivider(height: 40)
                    primaryAmountColumn(
                        "未结",
                        raw: amounts.outstandingAmount,
                        currency: detail.currency,
                        tone: isPositive(amounts.outstandingAmount) ? AppColor.warning : AppColor.titanium
                    )
                }
                .padding(.horizontal, AppSpacing.md)
                .padding(.vertical, 10)

                Rectangle()
                    .fill(AppColor.hair)
                    .frame(height: 0.5)
                    .padding(.horizontal, AppSpacing.md)

                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("收款进度")
                            .font(AppTypography.secondary)
                            .foregroundStyle(AppColor.titanium)
                        Spacer(minLength: 0)
                        Text("已收 \(receivedPercent)%")
                            .font(AppTypography.caption.weight(.medium))
                            .foregroundStyle(AppColor.titanium)
                        if hasPending {
                            Text("·")
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.titanium2Text)
                            Text("在途 \(pendingPercent)%")
                                .font(AppTypography.caption.weight(.semibold))
                                .foregroundStyle(AppColor.info)
                        }
                    }
                    .monospacedDigit()

                    GeometryReader { proxy in
                        let width = proxy.size.width
                        let receivedWidth = min(max(width * receivedFraction, 0), width)
                        let pendingCapacity = max(1 - receivedFraction, 0)
                        let pendingWidth = min(max(width * min(pendingFraction, pendingCapacity), 0), max(width - receivedWidth, 0))
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(AppColor.titanium2.opacity(0.18))
                            HStack(spacing: 0) {
                                if receivedWidth > 0 {
                                    Rectangle()
                                        .fill(AppColor.brand)
                                        .frame(width: max(receivedWidth, 6))
                                }
                                if hasPending, pendingWidth > 0 {
                                    Rectangle()
                                        .fill(AppColor.info)
                                        .frame(width: max(pendingWidth, 6))
                                }
                            }
                            .clipShape(Capsule())
                        }
                    }
                    .frame(height: 8)
                    .accessibilityHidden(true)
                }
                .padding(.horizontal, AppSpacing.md)
                .padding(.vertical, 10)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(
                    "收款进度 已收 \(receivedPercent)%"
                        + (hasPending ? "，在途 \(pendingPercent)%" : "")
                )
            }
            .background(AppColor.tile)
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(AppColor.hair, lineWidth: 0.75)
            }

            HStack(alignment: .top, spacing: AppSpacing.md) {
                secondaryAmountColumn(
                    "行小计",
                    raw: amounts.lineSubtotalAmount,
                    currency: detail.currency
                )
                secondaryAmountColumn(
                    "定金",
                    raw: amounts.depositDueAmount,
                    currency: detail.currency
                )
                secondaryAmountColumn(
                    "尾款",
                    raw: amounts.balanceDueAmount,
                    currency: detail.currency,
                    tone: balanceTone
                )
            }
            .padding(.top, AppSpacing.xs)
        }
    }

    private func primaryAmountColumn(
        _ title: String,
        raw: String,
        currency: SalesOrderCurrency,
        tone: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(AppTypography.secondary)
                .foregroundStyle(AppColor.titanium2Text)
                .lineLimit(1)
            Text(SalesOrdersFormatting.formatAmount(raw))
                .font(AppTypography.sectionTitle.weight(.bold).monospacedDigit())
                .foregroundStyle(tone)
                .lineLimit(1)
                .minimumScaleFactor(0.45)
                .allowsTightening(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.trailing, 2)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title) \(currency.rawValue) \(raw)")
    }

    private func secondaryAmountColumn(
        _ title: String,
        raw: String,
        currency: SalesOrderCurrency,
        tone: Color = AppColor.titanium
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(AppTypography.secondary)
                .foregroundStyle(AppColor.titanium2Text)
                .lineLimit(1)
            Text(SalesOrdersFormatting.formatAmount(raw))
                .font(AppTypography.accountName.weight(.medium).monospacedDigit())
                .foregroundStyle(tone)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title) \(currency.rawValue) \(raw)")
    }

    private func amountDivider(height: CGFloat) -> some View {
        Rectangle()
            .fill(AppColor.hair)
            .frame(width: 0.5, height: height)
            .padding(.horizontal, AppSpacing.sm)
    }

    // MARK: - 商品明细

    private func linesCard(_ detail: SalesOrderDetail) -> some View {
        let total = detail.lines.count
        let shouldCollapse = total > 5
        let visibleCount = shouldCollapse && !isLinesExpanded ? 4 : total
        let displayedLines = Array(detail.lines.prefix(visibleCount))
        return detailCard("商品明细", trailing: "共 \(total) 项") {
            if detail.lines.isEmpty {
                emptyInline("暂无商品明细")
            }
            else {
                ForEach(Array(displayedLines.enumerated()), id: \.element.id) { index, line in
                    lineRow(line)
                    if index < displayedLines.count - 1 {
                        hairline
                            .padding(.vertical, AppSpacing.sm)
                    }
                }

                if shouldCollapse {
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            isLinesExpanded.toggle()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(isLinesExpanded ? "收起商品" : "展开其余 \(total - 4) 项商品")
                                .font(AppTypography.caption.weight(.semibold))
                            Image(systemName: isLinesExpanded ? "chevron.up" : "chevron.down")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(AppColor.brand)
                        .frame(maxWidth: .infinity, minHeight: AppControlSize.minimumTouchTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, AppSpacing.xs)
                    .accessibilityLabel(
                        isLinesExpanded ? "收起商品明细" : "展开其余 \(total - 4) 项商品"
                    )
                }
            }
        }
    }

    private func lineRow(_ line: SalesOrderLine) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                Text("#\(line.lineNumber)")
                    .font(AppTypography.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(AppColor.titanium)
                    .padding(.horizontal, 6)
                    .frame(height: 24)
                    .background(
                        AppColor.tile,
                        in: RoundedRectangle(cornerRadius: AppRadius.small, style: .continuous)
                    )
                    .fixedSize()

                Text(line.productName)
                    .font(AppTypography.accountName)
                    .foregroundStyle(AppColor.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 8)

                Text(SalesOrdersFormatting.formatAmount(line.lineTotalAmount))
                    .font(AppTypography.accountName.weight(.bold).monospacedDigit())
                    .foregroundStyle(
                        isZero(line.lineTotalAmount) ? AppColor.titanium2Text : AppColor.ink
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            HStack(alignment: .center, spacing: AppSpacing.xs) {
                if !line.productNo.isEmpty {
                    Text(line.productNo)
                        .font(AppTypography.secondary.monospacedDigit())
                        .foregroundStyle(AppColor.titanium)
                        .lineLimit(1)
                }

                SalesOrderMicroTag(
                    title: line.lineType.title,
                    style: .neutral
                )
            }

            if !line.attributes.isEmpty {
                QsFlowLayout(spacing: 6) {
                    ForEach(line.attributes) { attribute in
                        Text("\(attribute.title)：\(attribute.value)")
                            .font(AppTypography.captionSmall)
                            .foregroundStyle(AppColor.titanium)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(AppColor.tile, in: Capsule())
                    }
                }
            }

            if !line.description.isEmpty {
                Text(line.description)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                Text("\(line.quantity) × \(SalesOrdersFormatting.formatAmount(line.actualUnitPriceAmount))")
                    .font(AppTypography.secondary.monospacedDigit())
                    .foregroundStyle(AppColor.titanium)

                if line.hasPriceDifference {
                    Text("标准价 \(SalesOrdersFormatting.formatAmount(line.standardUnitPriceAmount))")
                        .font(AppTypography.secondary.monospacedDigit())
                        .foregroundStyle(AppColor.titanium2Text)
                }

                Spacer(minLength: 0)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - 收款记录与申请

    private func receiptsCard(_ detail: SalesOrderDetail) -> some View {
        detailCard("收款与申请", trailingBadge: detail.currency.rawValue) {
            HStack(alignment: .center, spacing: AppSpacing.xs) {
                Text("收款记录")
                    .font(AppTypography.secondary)
                    .foregroundStyle(AppColor.titanium)
                Spacer(minLength: 0)
                if detail.payments.isEmpty {
                    Text("暂无记录")
                        .font(AppTypography.secondary)
                        .foregroundStyle(AppColor.titanium2Text)
                }
                else {
                    Text("\(detail.payments.count) 笔")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                        .monospacedDigit()
                }
            }
            if !detail.payments.isEmpty {
                VStack(spacing: AppSpacing.sm) {
                    ForEach(detail.payments) { payment in
                        paymentRow(payment)
                    }
                }
            }

            hairline

            if isReceiptRequestsEmpty {
                HStack(alignment: .center, spacing: AppSpacing.xs) {
                    Text("收款申请")
                        .font(AppTypography.secondary)
                        .foregroundStyle(AppColor.titanium)
                    Spacer(minLength: 0)
                    Text("暂无申请")
                        .font(AppTypography.secondary)
                        .foregroundStyle(AppColor.titanium2Text)
                }
            }
            else {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                    detailTitle("收款申请")
                    Spacer(minLength: 0)
                    if let pendingAmount = model.receiptPage?.pendingAmount,
                       let value = SalesOrdersFormatting.parseDecimal(pendingAmount),
                       value > 0 {
                        Text("在途 \(SalesOrdersFormatting.formatAmount(pendingAmount))")
                            .font(AppTypography.secondary.weight(.semibold))
                            .foregroundStyle(AppColor.info)
                            .monospacedDigit()
                    }
                }

                receiptRequestSection(detail)
            }
        }
    }

    /// 收款申请已加载为空且无错误时，与「收款记录」保持同一单行左右对齐空态。
    private var isReceiptRequestsEmpty: Bool {
        model.receiptPage?.items.isEmpty == true
            && model.receiptErrorMessage == nil
            && !model.isReceiptLoading
    }

    private func paymentRow(_ payment: SalesOrderPayment) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: AppSpacing.xs) {
                Text(payment.paymentType.title)
                    .font(AppTypography.accountName)
                    .foregroundStyle(payment.isVoided ? AppColor.titanium : AppColor.ink)

                if payment.isVoided {
                    SalesOrderMicroTag(title: "已作废", style: SalesOrderTone.danger.microTagStyle)
                }

                Spacer(minLength: 0)

                Text(SalesOrdersFormatting.formatAmount(payment.amount))
                    .font(AppTypography.accountName.weight(.bold).monospacedDigit())
                    .foregroundStyle(payment.isVoided ? AppColor.titanium : AppColor.ink)
            }

            Text(metaLine([
                payment.paymentMethod.isEmpty ? nil : payment.paymentMethod,
                "收款于 \(SalesOrdersFormatting.formatShortDateTime(payment.receivedAt))",
            ]))
            .font(AppTypography.secondary)
            .foregroundStyle(AppColor.titanium)
            .fixedSize(horizontal: false, vertical: true)

            if !payment.createdBy.name.isEmpty {
                Text(payment.createdBy.name)
                    .font(AppTypography.secondary)
                    .foregroundStyle(AppColor.titanium2Text)
            }

            if !payment.remark.isEmpty {
                Text(payment.remark)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium2Text)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if payment.isVoided, !payment.voidReason.isEmpty {
                Text("作废原因：\(payment.voidReason)")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.destructive)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let voucher = payment.voucher {
                hairline
                voucherButton(accessibilityLabel: "查看收款凭证") {
                    viewerTarget = SalesOrderFileTarget(
                        id: "doc-\(voucher.id)",
                        orderID: orderID,
                        title: voucher.title.isEmpty ? "收款凭证" : voucher.title,
                        source: .document(
                            documentID: voucher.id,
                            filename: voucher.originalFilename,
                            mimeType: voucher.mimeType
                        )
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AppSpacing.md)
        .background(
            AppColor.tile,
            in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                .strokeBorder(AppColor.hair, lineWidth: 0.75)
        }
    }

    @ViewBuilder
    private func receiptRequestSection(_ detail: SalesOrderDetail) -> some View {
        if model.isReceiptLoading, model.receiptPage == nil {
            HStack(spacing: AppSpacing.xs) {
                ProgressView()
                    .controlSize(.small)
                    .tint(AppColor.titanium)
                Text("正在加载收款申请…")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
            }
        }
        else if let page = model.receiptPage {
            if let error = model.receiptErrorMessage {
                retryRow(error) {
                    Task {
                        await model.retryReceiptRequests()
                    }
                }
            }

            if !page.items.isEmpty {
                VStack(spacing: AppSpacing.sm) {
                    ForEach(page.items) { request in
                        receiptRequestRow(request)
                    }
                }
                if page.total > page.items.count {
                    Text("共 \(page.total) 条，显示最近 \(page.items.count) 条")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                        .padding(.top, 2)
                }
            }
        }
        else if let error = model.receiptErrorMessage {
            retryRow(error) {
                Task {
                    await model.retryReceiptRequests()
                }
            }
        }
        else {
            emptyInline("暂无收款申请")
        }
    }

    private func receiptRequestRow(_ request: SalesReceiptRequest) -> some View {
        let tone = SalesOrdersLogic.receiptStatusTone(request.status)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: AppSpacing.xs) {
                Text(request.displayNo)
                    .font(AppTypography.accountName.monospacedDigit())
                    .foregroundStyle(AppColor.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                SalesOrderMicroTag(title: request.status.title, style: tone.microTagStyle)

                Spacer(minLength: 4)

                Text(SalesOrdersFormatting.formatAmount(request.amount))
                    .font(AppTypography.accountName.weight(.bold).monospacedDigit())
                    .foregroundStyle(AppColor.ink)
            }

            Text(metaLine([
                request.paymentType.title,
                request.paymentMethodName.isEmpty ? nil : request.paymentMethodName,
                "收款于 \(SalesOrdersFormatting.formatShortDateTime(request.receivedAt))",
            ]))
            .font(AppTypography.secondary)
            .foregroundStyle(AppColor.titanium)
            .fixedSize(horizontal: false, vertical: true)

            Text(submittedMetaLine(request))
                .font(AppTypography.secondary)
                .foregroundStyle(AppColor.titanium2Text)
                .fixedSize(horizontal: false, vertical: true)

            if !request.remark.isEmpty {
                Text(request.remark)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium2Text)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if request.status == .rejected, !request.reviewRemark.isEmpty {
                Text("驳回备注：\(request.reviewRemark)")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.destructive)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if request.status == .cancelled, !request.cancelReason.isEmpty {
                Text("取消原因：\(request.cancelReason)")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium2Text)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let voucher = request.voucher {
                hairline
                voucherButton(accessibilityLabel: "查看收款申请凭证") {
                    viewerTarget = SalesOrderFileTarget(
                        id: "voucher-\(request.id)",
                        orderID: orderID,
                        title: voucher.title.isEmpty ? "收款申请凭证" : voucher.title,
                        source: .receiptVoucher(requestID: request.id, mimeType: voucher.mimeType)
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AppSpacing.md)
        .background(
            AppColor.tile,
            in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                .strokeBorder(AppColor.hair, lineWidth: 0.75)
        }
    }

    /// 收款申请提交行：`提交人 提交于 MM-dd HH:mm`，无提交人时仅显示提交时间。
    private func submittedMetaLine(_ request: SalesReceiptRequest) -> String {
        let submitted = "提交于 \(SalesOrdersFormatting.formatShortDateTime(request.submittedAt))"
        let name = request.submittedBy.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? submitted : "\(name) \(submitted)"
    }

    /// 凭证入口：品牌绿浅底描边胶囊，视觉高 32pt，外层保留 44pt 命中区。
    private func voucherButton(accessibilityLabel: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label("查看凭证", systemImage: "doc.text.image")
                .font(AppTypography.caption.weight(.semibold))
                .foregroundStyle(AppColor.brand)
                .padding(.horizontal, 10)
                .frame(height: 32)
                .background(AppColor.brandWash, in: Capsule())
                .overlay {
                    Capsule()
                        .strokeBorder(AppColor.brandBorder, lineWidth: 0.75)
                }
                .padding(.vertical, 6)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }

    // MARK: - 单据与附件

    private func documentsCard(_ detail: SalesOrderDetail) -> some View {
        let active = detail.activeDocuments
        let detached = detail.detachedDocuments
        return detailCard("单据与附件", trailing: "\(active.count) 份") {
            if active.isEmpty {
                emptyInline("暂无单据")
            }
            else {
                ForEach(Array(active.enumerated()), id: \.element.id) { index, document in
                    documentRow(document)
                    if index < active.count - 1 {
                        hairline
                    }
                }
            }

            if !detached.isEmpty {
                hairline
                    .padding(.vertical, AppSpacing.xs)

                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        isDetachedExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: AppSpacing.xs) {
                        Text("已解除单据 \(detached.count)")
                            .font(AppTypography.caption.weight(.medium))
                            .foregroundStyle(AppColor.titanium)
                        Spacer(minLength: 0)
                        Image(systemName: isDetachedExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(AppColor.titanium2)
                    }
                    .frame(minHeight: AppControlSize.minimumTouchTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isDetachedExpanded ? "收起已解除单据" : "展开已解除单据")

                if isDetachedExpanded {
                    ForEach(Array(detached.enumerated()), id: \.element.id) { index, document in
                        documentRow(document)
                            .opacity(0.72)
                        if index < detached.count - 1 {
                            hairline
                        }
                    }
                }
            }
        }
    }

    private func documentRow(_ document: SalesOrderDocument) -> some View {
        let title = documentDisplayTitle(document)
        let meta = metaLine([
            document.createdBy.name.isEmpty ? nil : document.createdBy.name,
            SalesOrdersFormatting.formatShortDateTime(document.createdAt),
            document.sizeBytes.isEmpty ? nil : SalesOrdersFormatting.formatFileSize(document.sizeBytes),
        ])
        return Button {
            openDocument(document)
        } label: {
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                Image(systemName: document.documentType.systemImage)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(AppColor.titanium)
                    .frame(width: 40, height: 40)
                    .background(
                        AppColor.tile,
                        in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                    )
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 5) {
                    Text(title)
                        .font(AppTypography.accountName)
                        .foregroundStyle(AppColor.ink)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    HStack(alignment: .center, spacing: 6) {
                        SalesOrderMicroTag(title: document.documentType.title, style: .neutral)
                        if document.isDetached {
                            SalesOrderMicroTag(title: "已解除", style: .neutral)
                        }
                        if !meta.isEmpty {
                            Text(meta)
                                .font(AppTypography.secondary)
                                .foregroundStyle(AppColor.titanium)
                                .lineLimit(1)
                        }
                    }
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AppColor.titanium2)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("查看单据 \(title)")
    }

    private func documentDisplayTitle(_ document: SalesOrderDocument) -> String {
        let title = document.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !title.isEmpty {
            return title
        }
        let filename = document.originalFilename.trimmingCharacters(in: .whitespacesAndNewlines)
        return filename.isEmpty ? document.documentType.title : filename
    }

    private func openDocument(_ document: SalesOrderDocument) {
        viewerTarget = SalesOrderFileTarget(
            id: "doc-\(document.id)",
            orderID: orderID,
            title: documentDisplayTitle(document),
            source: .document(
                documentID: document.id,
                filename: document.originalFilename,
                mimeType: document.mimeType
            )
        )
    }

    // MARK: - 变更记录

    private func changesCard(_ detail: SalesOrderDetail) -> some View {
        let total = detail.statusHistory.count + detail.amountRevisions.count
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    isChangesExpanded.toggle()
                }
            } label: {
                sectionHeader(
                    "变更记录",
                    trailing: "\(total) 条",
                    trailingChevron: isChangesExpanded ? "chevron.up" : "chevron.down"
                )
                .frame(minHeight: AppControlSize.minimumTouchTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isChangesExpanded ? "收起变更记录" : "展开变更记录")

            if isChangesExpanded {
                QsContentCard(padding: AppSpacing.cardPaddingCompact) {
                    VStack(alignment: .leading, spacing: AppSpacing.sm) {
                        QsSegmentedTabs(
                            options: [
                                QsSegmentedTabOption(title: "状态变更 \(detail.statusHistory.count)", value: SalesOrderChangeTab.status),
                                QsSegmentedTabOption(title: "金额变更 \(detail.amountRevisions.count)", value: SalesOrderChangeTab.amount),
                            ],
                            selection: $changeTab,
                            layout: .equalWidth,
                            style: .light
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
                .padding(.top, 2)
            }
        }
    }

    @ViewBuilder
    private func statusHistoryContent(_ items: [SalesOrderStatusHistory]) -> some View {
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
            .padding(.top, AppSpacing.xs)
        }
    }

    private func statusHistoryRow(
        _ item: SalesOrderStatusHistory,
        isFirst: Bool,
        isLast: Bool
    ) -> some View {
        let transition = SalesOrdersLogic.historyTransition(
            from: item.fromStatus,
            to: item.toStatus,
            dimension: item.dimension
        )
        let isValueDimension = item.dimension == .customer || item.dimension == .salesInfo
        let title = statusHistoryTitle(item, transition: transition)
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
                HStack(alignment: .center, spacing: 6) {
                    SalesOrderMicroTag(
                        title: item.dimension.title,
                        style: .neutral
                    )
                    Text(title)
                        .font(AppTypography.accountName)
                        .foregroundStyle(AppColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if isValueDimension {
                    ForEach(valueHistoryLines(item, transition: transition), id: \.self) { line in
                        Text(line)
                            .font(AppTypography.secondary)
                            .foregroundStyle(AppColor.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                else if !item.reason.isEmpty {
                    Text(item.reason)
                        .font(AppTypography.secondary)
                        .foregroundStyle(AppColor.titanium)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text(metaLine([
                    item.changedBy.name.isEmpty ? nil : item.changedBy.name,
                    SalesOrdersFormatting.formatDateTime(item.changedAt),
                ]))
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, isLast ? 0 : AppSpacing.md)
        }
    }

    private func statusHistoryTitle(
        _ item: SalesOrderStatusHistory,
        transition: String
    ) -> String {
        switch item.dimension {
        case .salesInfo:
            return item.reason.contains("出单日期") ? "出单日期变更" : "销售信息变更"
        case .customer:
            return "客户信息变更"
        case .order, .fulfillment, .payment:
            return transition.isEmpty ? "\(item.dimension.title)变更" : transition
        }
    }

    /// 客户/销售信息编辑历史的变更内容在 reason 中（分号分隔）；出单日期去掉字段前缀直接展示日期变化。
    private func valueHistoryLines(
        _ item: SalesOrderStatusHistory,
        transition: String
    ) -> [String] {
        var lines: [String] = []
        if !transition.isEmpty, transition != "—" {
            lines.append(transition)
        }
        let segments = item.reason
            .split(separator: "；")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if item.dimension == .salesInfo {
            for segment in segments {
                let text = segment.hasPrefix("出单日期：")
                    ? String(segment.dropFirst("出单日期：".count))
                    : segment
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty, trimmed != transition, !lines.contains(trimmed) {
                    lines.append(trimmed)
                }
            }
        }
        else if !item.reason.isEmpty, item.reason != transition, !lines.contains(item.reason) {
            lines.append(item.reason)
        }
        return lines
    }

    @ViewBuilder
    private func amountRevisionContent(_ items: [SalesOrderAmountRevision]) -> some View {
        if items.isEmpty {
            emptyInline("暂无金额变更")
        }
        else {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        revisionLine("约定合计", old: item.oldAgreedTotalAmount, new: item.newAgreedTotalAmount)
                        revisionLine("定金", old: item.oldDepositDueAmount, new: item.newDepositDueAmount)
                        revisionLine("尾款", old: item.oldBalanceDueAmount, new: item.newBalanceDueAmount)
                        revisionLine("行小计", old: item.oldLineSubtotalAmount, new: item.newLineSubtotalAmount)

                        if !item.reason.isEmpty {
                            Text("原因：\(item.reason)")
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.titanium)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Text(metaLine([
                            item.changedBy.name.isEmpty ? nil : item.changedBy.name,
                            SalesOrdersFormatting.formatDateTime(item.changedAt),
                        ]))
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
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
            Text("\(SalesOrdersFormatting.formatAmount(old)) → \(SalesOrdersFormatting.formatAmount(new))")
                .font(AppTypography.caption.monospacedDigit())
                .foregroundStyle(AppColor.ink)
        }
    }

    // MARK: - 通用组件

    /// iOS 分组风格内容卡：13pt 浅灰分组标题位于白卡上方，卡片内部只承载业务数据。
    private func detailCard<Content: View>(
        _ title: String,
        trailing: String? = nil,
        trailingBadge: String? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionHeader(title, trailing: trailing, trailingBadge: trailingBadge)
            QsContentCard(padding: AppSpacing.cardPaddingCompact) {
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    content()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    /// 卡片外部分组标题行：左侧 13pt 浅灰标题，右侧可选数量/币种徽标。
    private func sectionHeader(
        _ title: String,
        trailing: String? = nil,
        trailingBadge: String? = nil,
        trailingChevron: String? = nil
    ) -> some View {
        HStack(alignment: .center, spacing: AppSpacing.xs) {
            Text(title)
                .font(AppTypography.caption.weight(.semibold))
                .foregroundStyle(AppColor.titanium)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if let trailingBadge {
                sectionBadge(trailingBadge)
            }
            else if let trailing {
                Text(trailing)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium2Text)
                    .monospacedDigit()
            }
            if let trailingChevron {
                Image(systemName: trailingChevron)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(AppColor.titanium)
            }
        }
    }

    /// 分组标题右侧币种徽标：air 背景上使用白色 surface + hair 描边，避免 tile 与背景融为一体。
    private func sectionBadge(_ text: String) -> some View {
        Text(text)
            .font(AppTypography.caption.weight(.semibold))
            .foregroundStyle(AppColor.titanium)
            .padding(.horizontal, 8)
            .frame(height: 24)
            .background(
                AppColor.surface,
                in: RoundedRectangle(cornerRadius: AppRadius.small, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.small, style: .continuous)
                    .strokeBorder(AppColor.hair, lineWidth: 0.75)
            }
    }

    private func detailTitle(_ title: String) -> some View {
        Text(title)
            .font(AppTypography.secondary.weight(.semibold))
            .foregroundStyle(AppColor.ink)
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

    private func noticeRow(text: String) -> some View {
        HStack(spacing: AppSpacing.xs) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(AppColor.warning)
                .accessibilityHidden(true)
            Text(text)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.warning)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, AppSpacing.sm)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            AppColor.warningWash,
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
    }

    private func retryRow(_ message: String, onRetry: @escaping () -> Void) -> some View {
        HStack(spacing: AppSpacing.xs) {
            Text(message)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.destructive)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("重试", action: onRetry)
                .font(AppTypography.caption.weight(.semibold))
                .foregroundStyle(AppColor.brand)
                .frame(minHeight: AppControlSize.minimumTouchTarget)
                .buttonStyle(.plain)
        }
    }

    private func metaLine(_ parts: [String?]) -> String {
        parts
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    private func copyOrderNo(_ orderNo: String) {
        UIPasteboard.general.string = orderNo
        copiedOrderNo = true
        UIAccessibility.post(notification: .announcement, argument: "已复制订单编号")
        copyTask?.cancel()
        copyTask = Task {
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else { return }
            copiedOrderNo = false
        }
    }

    private func copyAddress(_ address: String) {
        UIPasteboard.general.string = address
        copiedAddress = true
        UIAccessibility.post(notification: .announcement, argument: "已复制收货地址")
        addressCopyTask?.cancel()
        addressCopyTask = Task {
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else { return }
            copiedAddress = false
        }
    }

    private func isPositive(_ raw: String) -> Bool {
        guard let value = SalesOrdersFormatting.parseDecimal(raw) else {
            return false
        }
        return value > 0
    }

    private func isZero(_ raw: String) -> Bool {
        guard let value = SalesOrdersFormatting.parseDecimal(raw) else {
            return false
        }
        return value == 0
    }
}

private enum SalesOrderChangeTab: Hashable {
    case status
    case amount
}
