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
    @State private var isChangesExpanded = false
    @State private var changeTab: SalesOrderChangeTab = .status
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
        }
    }

    private var topBar: some View {
        ZStack {
            Text("订单详情")
                .font(AppTypography.accountName)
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
        let fulfillment = SalesOrdersPresentation.fulfillmentStatus(detail.fulfillmentStatus)
        let payment = SalesOrdersPresentation.paymentStatus(detail.paymentStatus)
        return detailCard("订单概览") {
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                Button {
                    copyOrderNo(detail.orderNo)
                } label: {
                    HStack(spacing: AppSpacing.xs) {
                        Text(detail.orderNo)
                            .font(AppTypography.captionData)
                            .foregroundStyle(AppColor.titanium)
                            .lineLimit(1)
                        Image(systemName: copiedOrderNo ? "checkmark" : "square.on.square")
                            .font(.system(size: 12, weight: copiedOrderNo ? .semibold : .medium))
                            .foregroundStyle(copiedOrderNo ? AppColor.brand : AppColor.titanium)
                    }
                    .frame(minHeight: AppControlSize.minimumTouchTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(copiedOrderNo ? "已复制订单编号" : "复制订单编号")

                Text(detail.currency.rawValue)
                    .font(AppTypography.captionSmall.weight(.semibold))
                    .foregroundStyle(AppColor.titanium)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(AppColor.tile, in: Capsule())

                Spacer(minLength: 0)

                SalesOrderStatusBadge(title: orderStatus.title, tone: orderStatus.tone)
            }

            QsFlowLayout(spacing: AppSpacing.xs) {
                QsStatusTag(fulfillment.title, tone: fulfillment.tone.tagTone)
                QsStatusTag(payment.title, tone: payment.tone.tagTone)
                if detail.isReplacementParts {
                    SalesOrderReplacementTag()
                }
            }

            if let hold = detail.completionHold {
                noticeRow(text: hold.message)
            }

            hairline

            detailRow("下单日期", SalesOrdersFormatting.formatOrderDate(detail.orderDate))
            hairline
            detailRow(
                "出单人",
                SalesOrdersLogic.displayName(detail.issuer),
                showsHairline: !detail.remark.isEmpty
            )

            if !detail.remark.isEmpty {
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
    }

    // MARK: - 客户信息

    private func customerCard(_ detail: SalesOrderDetail) -> some View {
        let customer = detail.customer
        return detailCard("客户信息") {
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                Text(customer.name)
                    .font(AppTypography.accountName)
                    .foregroundStyle(AppColor.ink)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)

                SalesOrderPhoneButton(phone: customer.phone)
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(1)
            }

            if let socialNames = customer.socialNames {
                hairline
                detailRow("联系平台", socialNames)
            }

            hairline
            detailRow("地区", customer.regionText.isEmpty ? "未填写" : customer.regionText)
            hairline

            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                detailTitle("详细地址")
                Text(customerAddressText(customer))
                    .font(AppTypography.secondary)
                    .foregroundStyle(AppColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
        }
    }

    /// 详细地址优先使用独立的街道地址字段，避免与上方「地区」行重复省市；
    /// 历史数据缺少 addressDetail 时回退完整地址，仍为空则显示未填写占位。
    private func customerAddressText(_ customer: SalesOrderCustomer) -> String {
        let detail = customer.addressDetail.trimmingCharacters(in: .whitespacesAndNewlines)
        if !detail.isEmpty {
            return detail
        }
        let full = customer.fullAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        return full.isEmpty ? "未填写地址" : full
    }

    // MARK: - 金额与收款进度

    private func amountCard(_ detail: SalesOrderDetail) -> some View {
        let amounts = detail.amounts
        let fraction = SalesOrdersFormatting.progressFraction(
            received: amounts.receivedAmount,
            agreed: amounts.agreedTotalAmount
        )
        let percent = Int((fraction * 100).rounded())
        let receivedTone = isZero(amounts.receivedAmount) ? AppColor.titanium2Text : AppColor.brand
        return detailCard("金额与收款进度", trailing: detail.currency.rawValue) {
            HStack(alignment: .top, spacing: 0) {
                primaryAmountColumn(
                    "约定合计",
                    raw: amounts.agreedTotalAmount,
                    currency: detail.currency,
                    tone: AppColor.ink,
                    emphasized: true
                )
                amountDivider(height: 36)
                primaryAmountColumn(
                    "已收",
                    raw: amounts.receivedAmount,
                    currency: detail.currency,
                    tone: receivedTone,
                    emphasized: false
                )
                amountDivider(height: 36)
                primaryAmountColumn(
                    "未结",
                    raw: amounts.outstandingAmount,
                    currency: detail.currency,
                    tone: isPositive(amounts.outstandingAmount) ? AppColor.warning : AppColor.titanium,
                    emphasized: true
                )
            }
            .padding(.horizontal, AppSpacing.md)
            .padding(.vertical, 10)
            .background(
                AppColor.tile,
                in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
            )

            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                    Text("收款进度")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                    Spacer(minLength: 0)
                    Text("\(percent)%")
                        .font(AppTypography.caption.weight(.semibold))
                        .foregroundStyle(AppColor.ink)
                        .monospacedDigit()
                }

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(AppColor.tile)
                        Capsule()
                            .fill(AppColor.brand)
                            .frame(width: max(proxy.size.width * fraction, fraction > 0 ? 6 : 0))
                    }
                }
                .frame(height: 6)
                .accessibilityHidden(true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("收款进度 \(percent)%")

            hairline

            HStack(alignment: .top, spacing: 0) {
                secondaryAmountColumn(
                    "行小计",
                    raw: amounts.lineSubtotalAmount,
                    currency: detail.currency
                )
                amountDivider(height: 28)
                secondaryAmountColumn(
                    "定金",
                    raw: amounts.depositDueAmount,
                    currency: detail.currency
                )
                amountDivider(height: 28)
                secondaryAmountColumn(
                    "尾款",
                    raw: amounts.balanceDueAmount,
                    currency: detail.currency
                )
            }
            .padding(.horizontal, AppSpacing.md)
            .padding(.top, AppSpacing.xs)
        }
    }

    private func primaryAmountColumn(
        _ title: String,
        raw: String,
        currency: SalesOrderCurrency,
        tone: Color,
        emphasized: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
                .lineLimit(1)
            Text(SalesOrdersFormatting.formatAmount(raw))
                .font(
                    (emphasized
                        ? AppTypography.accountName.weight(.bold)
                        : AppTypography.accountName)
                        .monospacedDigit()
                )
                .foregroundStyle(tone)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title) \(currency.rawValue) \(raw)")
    }

    private func secondaryAmountColumn(
        _ title: String,
        raw: String,
        currency: SalesOrderCurrency
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
                .lineLimit(1)
            Text(SalesOrdersFormatting.formatAmount(raw))
                .font(AppTypography.secondary.weight(.semibold).monospacedDigit())
                .foregroundStyle(AppColor.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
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
        detailCard("商品明细", trailing: "\(detail.lines.count) 项") {
            if detail.lines.isEmpty {
                emptyInline("暂无商品明细")
            }
            else {
                ForEach(Array(detail.lines.enumerated()), id: \.element.id) { index, line in
                    lineRow(line)
                    if index < detail.lines.count - 1 {
                        hairline
                            .padding(.vertical, AppSpacing.xs)
                    }
                }
            }
        }
    }

    private func lineRow(_ line: SalesOrderLine) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                Text("#\(line.lineNumber)")
                    .font(AppTypography.captionData)
                    .foregroundStyle(AppColor.titanium2Text)

                Text(line.productName)
                    .font(AppTypography.secondary.weight(.semibold))
                    .foregroundStyle(AppColor.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 0)

                QsStatusTag(
                    line.lineType.title,
                    tone: line.lineType == .catalog ? .info : .neutral
                )
            }

            if !line.productNo.isEmpty {
                Text("产品编号 \(line.productNo)")
                    .font(AppTypography.captionData)
                    .foregroundStyle(AppColor.titanium)
                    .lineLimit(1)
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

            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                Text("\(line.quantity) × \(SalesOrdersFormatting.formatAmount(line.actualUnitPriceAmount))")
                    .font(AppTypography.caption.monospacedDigit())
                    .foregroundStyle(AppColor.titanium)

                if line.hasPriceDifference {
                    Text("标准价 \(SalesOrdersFormatting.formatAmount(line.standardUnitPriceAmount))")
                        .font(AppTypography.captionSmall.monospacedDigit())
                        .foregroundStyle(AppColor.titanium2Text)
                        .strikethrough()
                }

                Spacer(minLength: 0)

                Text(SalesOrdersFormatting.formatAmount(line.lineTotalAmount))
                    .font(AppTypography.secondary.weight(.semibold))
                    .foregroundStyle(AppColor.ink)
                    .monospacedDigit()
            }
            .padding(.top, 2)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - 收款记录与申请

    private func receiptsCard(_ detail: SalesOrderDetail) -> some View {
        detailCard("收款与申请", trailing: detail.currency.rawValue) {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                detailTitle("收款记录")
                Spacer(minLength: 0)
                if !detail.payments.isEmpty {
                    Text("\(detail.payments.count) 笔")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                        .monospacedDigit()
                }
            }
            if detail.payments.isEmpty {
                emptyInline("暂无收款记录")
            }
            else {
                ForEach(Array(detail.payments.enumerated()), id: \.element.id) { index, payment in
                    paymentRow(payment)
                    if index < detail.payments.count - 1 {
                        hairline
                    }
                }
            }

            hairline
                .padding(.vertical, AppSpacing.xs)

            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                detailTitle("收款申请")
                Spacer(minLength: 0)
                if let pendingAmount = model.receiptPage?.pendingAmount,
                   let value = SalesOrdersFormatting.parseDecimal(pendingAmount),
                   value > 0 {
                    Text("在途金额 \(SalesOrdersFormatting.formatAmount(pendingAmount, currency: detail.currency))")
                        .font(AppTypography.caption.weight(.medium))
                        .foregroundStyle(AppColor.info)
                        .monospacedDigit()
                }
            }

            receiptRequestSection(detail)
        }
    }

    private func paymentRow(_ payment: SalesOrderPayment) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: AppSpacing.xs) {
                Text(payment.paymentType.title)
                    .font(AppTypography.secondary.weight(.semibold))
                    .foregroundStyle(payment.isVoided ? AppColor.titanium : AppColor.ink)

                if payment.isVoided {
                    QsStatusTag("已作废", tone: .danger)
                }

                Spacer(minLength: 0)

                Text(SalesOrdersFormatting.formatAmount(payment.amount))
                    .font(AppTypography.secondary.weight(.semibold))
                    .foregroundStyle(payment.isVoided ? AppColor.titanium : AppColor.ink)
                    .monospacedDigit()
            }

            Text(metaLine([
                SalesOrdersFormatting.formatDateTime(payment.receivedAt),
                payment.paymentMethod.isEmpty ? nil : payment.paymentMethod,
                payment.createdBy.name.isEmpty ? nil : "登记人 \(payment.createdBy.name)",
            ]))
            .font(AppTypography.caption)
            .foregroundStyle(AppColor.titanium)
            .fixedSize(horizontal: false, vertical: true)

            if !payment.remark.isEmpty {
                Text(payment.remark)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if payment.isVoided, !payment.voidReason.isEmpty {
                Text("作废原因：\(payment.voidReason)")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.destructive)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let voucher = payment.voucher {
                Button {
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
                } label: {
                    Label("查看凭证", systemImage: "doc.text.image")
                }
                .font(AppTypography.caption.weight(.semibold))
                .foregroundStyle(AppColor.brand)
                .frame(minHeight: AppControlSize.minimumTouchTarget)
                .buttonStyle(.plain)
                .accessibilityLabel("查看收款凭证")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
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

            if page.items.isEmpty, model.receiptErrorMessage == nil {
                emptyInline("暂无收款申请")
            }
            else if !page.items.isEmpty {
                ForEach(Array(page.items.enumerated()), id: \.element.id) { index, request in
                    receiptRequestRow(request)
                    if index < page.items.count - 1 {
                        hairline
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
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: AppSpacing.xs) {
                Text(request.displayNo)
                    .font(AppTypography.captionData)
                    .foregroundStyle(AppColor.titanium)
                    .lineLimit(1)

                QsStatusTag(request.status.title, tone: tone.tagTone)

                Spacer(minLength: 0)

                Text(SalesOrdersFormatting.formatAmount(request.amount))
                    .font(AppTypography.secondary.weight(.semibold))
                    .foregroundStyle(AppColor.ink)
                    .monospacedDigit()
            }

            Text(metaLine([
                request.paymentType.title,
                "收款 \(SalesOrdersFormatting.formatDateTime(request.receivedAt))",
            ]))
            .font(AppTypography.caption)
            .foregroundStyle(AppColor.titanium)
            .fixedSize(horizontal: false, vertical: true)

            Text(metaLine([
                request.paymentMethodName.isEmpty ? nil : request.paymentMethodName,
                "提交 \(SalesOrdersFormatting.formatDateTime(request.submittedAt))",
                request.submittedBy.name.isEmpty ? nil : request.submittedBy.name,
            ]))
            .font(AppTypography.caption)
            .foregroundStyle(AppColor.titanium)
            .fixedSize(horizontal: false, vertical: true)

            if !request.remark.isEmpty {
                Text(request.remark)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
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
                    .foregroundStyle(AppColor.titanium)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let voucher = request.voucher {
                Button {
                    viewerTarget = SalesOrderFileTarget(
                        id: "voucher-\(request.id)",
                        orderID: orderID,
                        title: voucher.title.isEmpty ? "收款申请凭证" : voucher.title,
                        source: .receiptVoucher(requestID: request.id, mimeType: voucher.mimeType)
                    )
                } label: {
                    Label("查看凭证", systemImage: "doc.text.image")
                }
                .font(AppTypography.caption.weight(.semibold))
                .foregroundStyle(AppColor.brand)
                .frame(minHeight: AppControlSize.minimumTouchTarget)
                .buttonStyle(.plain)
                .accessibilityLabel("查看收款申请凭证")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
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
        Button {
            openDocument(document)
        } label: {
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                Image(systemName: document.documentType.systemImage)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(AppColor.titanium)
                    .frame(width: 36, height: 36)
                    .background(AppColor.tile, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: AppSpacing.xs) {
                        Text(document.title.isEmpty ? document.documentType.title : document.title)
                            .font(AppTypography.secondary.weight(.medium))
                            .foregroundStyle(AppColor.ink)
                            .lineLimit(1)
                        if document.isDetached {
                            QsStatusTag("已解除", tone: .neutral)
                        }
                    }

                    Text(metaLine([
                        document.documentType.title,
                        document.createdBy.name.isEmpty ? nil : document.createdBy.name,
                        SalesOrdersFormatting.formatShortDateTime(document.createdAt),
                    ]))
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                    .lineLimit(1)

                    if !document.originalFilename.isEmpty || !document.sizeBytes.isEmpty {
                        Text(metaLine([
                            document.originalFilename.isEmpty ? nil : document.originalFilename,
                            document.sizeBytes.isEmpty ? nil : SalesOrdersFormatting.formatFileSize(document.sizeBytes),
                        ]))
                        .font(AppTypography.captionSmall)
                        .foregroundStyle(AppColor.titanium2Text)
                        .lineLimit(1)
                    }
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AppColor.titanium2)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("查看单据 \(document.title.isEmpty ? document.documentType.title : document.title)")
    }

    private func openDocument(_ document: SalesOrderDocument) {
        viewerTarget = SalesOrderFileTarget(
            id: "doc-\(document.id)",
            orderID: orderID,
            title: document.title.isEmpty ? document.documentType.title : document.title,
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
        return detailCard("变更记录", trailing: total == 0 ? nil : "\(total) 条") {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    isChangesExpanded.toggle()
                }
            } label: {
                HStack(spacing: AppSpacing.xs) {
                    Text(isChangesExpanded ? "收起变更记录" : "展开状态与金额变更")
                        .font(AppTypography.caption.weight(.medium))
                        .foregroundStyle(AppColor.titanium)
                    Spacer(minLength: 0)
                    Image(systemName: isChangesExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(AppColor.titanium2)
                }
                .frame(minHeight: AppControlSize.minimumTouchTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isChangesExpanded ? "收起变更记录" : "展开变更记录")

            if isChangesExpanded {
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
        }
    }

    @ViewBuilder
    private func statusHistoryContent(_ items: [SalesOrderStatusHistory]) -> some View {
        if items.isEmpty {
            emptyInline("暂无状态变更")
        }
        else {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .center, spacing: AppSpacing.xs) {
                            QsStatusTag(item.dimension.title, tone: .neutral)
                            Text(SalesOrdersLogic.historyTransition(
                                from: item.fromStatus,
                                to: item.toStatus,
                                dimension: item.dimension
                            ))
                            .font(AppTypography.secondary.weight(.medium))
                            .foregroundStyle(AppColor.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        if !item.reason.isEmpty {
                            Text(item.reason)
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

    private func detailCard<Content: View>(
        _ title: String,
        trailing: String? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                    Text(title)
                        .font(AppTypography.accountName)
                        .foregroundStyle(AppColor.ink)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    if let trailing {
                        Text(trailing)
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                            .monospacedDigit()
                    }
                }
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func detailTitle(_ title: String) -> some View {
        Text(title)
            .font(AppTypography.secondary.weight(.semibold))
            .foregroundStyle(AppColor.ink)
    }

    private func detailRow(
        _ title: String,
        _ value: String,
        showsHairline: Bool = true
    ) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.md) {
                Text(title)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                Spacer(minLength: AppSpacing.sm)
                Text(value)
                    .font(AppTypography.secondary.weight(.medium))
                    .foregroundStyle(AppColor.ink)
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(minHeight: 32)
            .accessibilityElement(children: .combine)

            if showsHairline {
                hairline
            }
        }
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
