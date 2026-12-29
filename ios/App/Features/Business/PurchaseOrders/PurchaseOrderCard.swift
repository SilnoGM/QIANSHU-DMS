import DesignSystem
import PurchaseOrders
import SwiftUI
import UIKit

/// 采购订单列表行内轻动作（发货/入仓/取消）。
struct PurchaseOrderCardAction: Identifiable {
    let id: String
    let title: String
    let systemImage: String
    let isDestructive: Bool
    let action: () -> Void
}

/// 批量审核选择状态：卡片进入选择模式后点击整卡切换勾选。
struct PurchaseOrderCardSelection {
    let isSelected: Bool
    let isSelectable: Bool
    let onToggle: () -> Void
}

/// 采购订单单列卡片：编号复制、类型/状态、来源与供应商、产品/金额/履约看板、动作、唛头与审计栏。
///
/// 主体点击进入压栈详情页；行内动作独立按钮，不嵌套在主体按钮内。
/// 传入 `selection` 时隐藏行内动作并改为整卡切换批量勾选。
struct PurchaseOrderCard: View {
    let item: PurchaseOrderListItem
    let imageStore: PurchaseOrderImageStore
    let actions: [PurchaseOrderCardAction]
    let showsReviewSummary: Bool
    let selection: PurchaseOrderCardSelection?
    let onOpen: () -> Void

    @State private var copiedOrderNo = false
    @State private var copyTask: Task<Void, Never>?

    /// 显式初始化以保证 `showsReviewSummary` 默认关闭，不影响待办/全部采购列表调用方。
    init(
        item: PurchaseOrderListItem,
        imageStore: PurchaseOrderImageStore,
        actions: [PurchaseOrderCardAction],
        showsReviewSummary: Bool = false,
        selection: PurchaseOrderCardSelection? = nil,
        onOpen: @escaping () -> Void
    ) {
        self.item = item
        self.imageStore = imageStore
        self.actions = actions
        self.showsReviewSummary = showsReviewSummary
        self.selection = selection
        self.onOpen = onOpen
    }

    private var primaryStatus: (title: String, tone: PurchaseOrderTone) {
        PurchaseOrdersPresentation.primaryStatus(for: item)
    }

    private var remarkText: String? {
        let trimmed = item.remark?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    private var isPaidZero: Bool {
        guard let value = PurchaseOrdersFormatting.parseDecimal(item.paidAmount) else { return false }
        return value == 0
    }

    private var isOutstandingPositive: Bool {
        guard let value = PurchaseOrdersFormatting.parseDecimal(item.outstandingAmount) else { return false }
        return value > 0
    }

    private var paymentProgress: Double {
        PurchaseOrdersFormatting.progressFraction(paid: item.paidAmount, total: item.purchaseTotalAmount)
    }

    var body: some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                headerRow

                Button {
                    if let selection {
                        selection.onToggle()
                    }
                    else {
                        onOpen()
                    }
                } label: {
                    VStack(alignment: .leading, spacing: AppSpacing.sm) {
                        sourceBlock
                        insightPanel
                        if showsReviewSummary {
                            reviewSummaryBlock
                        }
                        if let remarkText {
                            remarkQuote(remarkText)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    selection.map { "\($0.isSelected ? "已选择" : "选择") \(item.orderNo)" }
                        ?? accessibilitySummary
                )

                if selection == nil, !actions.isEmpty {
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

                Rectangle()
                    .fill(AppColor.hair)
                    .frame(height: 0.5)

                footerRow
            }
        }
        .opacity(selection?.isSelectable == false ? 0.55 : 1)
        .onDisappear {
            copyTask?.cancel()
        }
    }

    // MARK: - 顶部

    private var headerRow: some View {
        HStack(alignment: .center, spacing: AppSpacing.sm) {
            if let selection {
                Image(systemName: selection.isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(selection.isSelected ? AppColor.brand : AppColor.titanium2)
                    .accessibilityHidden(true)
            }

            PurchaseOrderMicroTag(
                title: item.purchaseType.shortTitle,
                style: item.purchaseType == .salesLinked ? .brand : .info
            )

            if selection != nil {
                Text(item.orderNo)
                    .font(AppTypography.captionData)
                    .foregroundStyle(AppColor.titanium)
                    .lineLimit(1)
            }
            else {
                Button {
                    copyOrderNo()
                } label: {
                    HStack(spacing: AppSpacing.xs) {
                        Text(item.orderNo)
                            .font(AppTypography.captionData)
                            .foregroundStyle(AppColor.titanium)
                            .lineLimit(1)
                        Image(systemName: copiedOrderNo ? "checkmark" : "square.on.square")
                            .font(.system(size: 12, weight: copiedOrderNo ? .semibold : .medium))
                            .foregroundStyle(copiedOrderNo ? AppColor.brand : AppColor.titanium)
                    }
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(copiedOrderNo ? "已复制采购单号 \(item.orderNo)" : "复制采购单号 \(item.orderNo)")
            }

            Spacer(minLength: 0)

            PurchaseOrderStatusBadge(title: primaryStatus.title, tone: primaryStatus.tone)
        }
        .contentShape(Rectangle())
        .simultaneousGesture(TapGesture().onEnded {
            selection?.onToggle()
        })
    }

    // MARK: - 来源、供应商与采购人

    private var sourceBlock: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                Text(item.customerDisplayName)
                    .font(AppTypography.accountName)
                    .foregroundStyle(AppColor.ink)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 4) {
                    Image(systemName: "link")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(AppColor.titanium2)
                        .accessibilityHidden(true)
                    Text(item.sourceSalesOrderText)
                        .font(AppTypography.caption.weight(.medium).monospacedDigit())
                        .foregroundStyle(item.salesOrderNo?.isEmpty == false ? AppColor.titanium : AppColor.titanium2Text)
                        .lineLimit(1)
                }
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(1)
            }

            HStack(alignment: .center, spacing: AppSpacing.sm) {
                Image(systemName: "building.2")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(AppColor.titanium2)
                    .accessibilityHidden(true)
                Text(item.supplier.label)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    Text(item.createdBy.initial)
                        .font(AppTypography.captionSmall.weight(.semibold))
                        .foregroundStyle(AppColor.titanium)
                        .frame(width: 18, height: 18)
                        .background(AppColor.tile, in: Circle())
                    Text(item.createdBy.displayName)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .lineLimit(1)
                }
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(1)
            }
        }
    }

    // MARK: - 看板

    private var insightPanel: some View {
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        let fulfillment = PurchaseOrdersPresentation.fulfillmentStatus(item.fulfillmentStatus)
        let payment = PurchaseOrdersPresentation.paymentStatus(item.paymentStatus)
        let fulfillmentStyle: PurchaseOrderTagStyle = switch item.fulfillmentStatus {
        case .ordered, .shipped: .info
        case .preparing, .partiallyShipped: .warning
        case .signed: .brand
        }
        let paymentStyle: PurchaseOrderTagStyle = switch item.paymentStatus {
        case .unpaid: .danger
        case .partiallyPaid: .warning
        case .paid: .brand
        }
        return VStack(spacing: 0) {
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                HStack(spacing: 6) {
                    productThumbs
                    Text(item.lineSummary.summaryText)
                        .font(AppTypography.caption.weight(.medium))
                        .foregroundStyle(AppColor.titanium)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }

                Spacer(minLength: 4)

                HStack(spacing: 5) {
                    PurchaseOrderMicroTag(title: fulfillment.title, style: fulfillmentStyle)
                    PurchaseOrderMicroTag(title: payment.title, style: paymentStyle)
                }
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(1)
            }
            .padding(.horizontal, AppSpacing.md)
            .padding(.vertical, AppSpacing.sm)

            divider

            amountRow

            if item.partCount > 0 {
                divider
                shipmentProgressRow
            }
        }
        .background(AppColor.tile)
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(AppColor.hair, lineWidth: 0.75)
        }
    }

    private var divider: some View {
        Rectangle()
            .fill(AppColor.hair)
            .frame(height: 0.5)
    }

    private var productThumbs: some View {
        let thumbSize: CGFloat = 28
        let step = thumbSize / 2
        let images = item.lineSummary.visibleImages
        let extraCount = item.lineSummary.hiddenImageCount
        let totalCards = images.count + (extraCount > 0 ? 1 : 0)
        let stackWidth = thumbSize + CGFloat(max(totalCards - 1, 0)) * step
        let shape = RoundedRectangle(cornerRadius: AppRadius.small, style: .continuous)

        return Group {
            if images.isEmpty {
                Image(systemName: "shippingbox")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(AppColor.titanium2)
                    .frame(width: thumbSize, height: thumbSize)
                    .background(AppColor.surface, in: shape)
                    .overlay {
                        shape.strokeBorder(AppColor.hair, lineWidth: 0.75)
                    }
            }
            else {
                ZStack(alignment: .leading) {
                    ForEach(Array(images.enumerated()), id: \.element.id) { index, preview in
                        if let image = preview.mainImage {
                            PurchaseOrderPreviewImageView(
                                orderID: item.id,
                                lineID: preview.lineID,
                                mediaID: image.mediaID,
                                store: imageStore
                            )
                            .frame(width: thumbSize, height: thumbSize)
                            .clipShape(shape)
                            .overlay {
                                shape.strokeBorder(AppColor.surface, lineWidth: 1.5)
                            }
                            .offset(x: CGFloat(index) * step)
                            .zIndex(Double(index))
                        }
                    }

                    if extraCount > 0 {
                        Text("+\(extraCount)")
                            .font(AppTypography.captionSmall.weight(.semibold))
                            .foregroundStyle(AppColor.ink)
                            .frame(width: thumbSize, height: thumbSize)
                            .background(AppColor.surface, in: shape)
                            .overlay {
                                shape.strokeBorder(AppColor.hair, lineWidth: 0.75)
                            }
                            .offset(x: CGFloat(images.count) * step)
                            .zIndex(Double(images.count))
                    }
                }
                .frame(width: stackWidth, height: thumbSize, alignment: .leading)
            }
        }
        .accessibilityHidden(true)
    }

    private var amountRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 0) {
                amountColumn(
                    title: "采购总价",
                    currency: item.currencyCode,
                    raw: item.purchaseTotalAmount,
                    tone: AppColor.ink,
                    isEmphasized: true
                )

                amountDivider

                amountColumn(
                    title: "已付",
                    raw: item.paidAmount,
                    tone: isPaidZero ? AppColor.titanium2Text : AppColor.ink,
                    isEmphasized: false
                )

                amountDivider

                amountColumn(
                    title: "未付",
                    raw: item.outstandingAmount,
                    tone: isOutstandingPositive ? AppColor.warning : AppColor.titanium,
                    isEmphasized: true
                )
            }

            if let total = PurchaseOrdersFormatting.parseDecimal(item.purchaseTotalAmount), total > 0 {
                HStack(spacing: 8) {
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(AppColor.titanium2.opacity(0.18))
                            Capsule()
                                .fill(item.paymentStatus == .paid ? AppColor.brand : AppColor.warningFill)
                                .frame(width: max(proxy.size.width * paymentProgress, paymentProgress > 0 ? 4 : 0))
                        }
                    }
                    .frame(height: 4)
                    .accessibilityHidden(true)

                    Text("已付 \(Int((paymentProgress * 100).rounded()))%")
                        .font(AppTypography.captionSmall.monospacedDigit())
                        .foregroundStyle(AppColor.titanium)
                        .fixedSize()
                }
            }
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, AppSpacing.sm)
    }

    private var amountDivider: some View {
        Rectangle()
            .fill(AppColor.hair)
            .frame(width: 0.5, height: 34)
            .padding(.horizontal, AppSpacing.sm)
    }

    private func amountColumn(
        title: String,
        currency: String? = nil,
        raw: String,
        tone: Color,
        isEmphasized: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(title)
                    .font(AppTypography.captionSmall)
                    .foregroundStyle(AppColor.titanium2Text)
                    .lineLimit(1)
                if let currency {
                    Text(currency)
                        .font(AppTypography.captionSmall.weight(.semibold))
                        .foregroundStyle(AppColor.titanium2)
                        .lineLimit(1)
                }
            }

            Text(PurchaseOrdersFormatting.formatAmount(raw))
                .font(
                    (isEmphasized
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
        .accessibilityLabel("\(title) \(currency ?? item.currencyCode) \(raw)")
    }

    private var shipmentProgressRow: some View {
        HStack(spacing: AppSpacing.xs) {
            Image(systemName: "shippingbox")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(AppColor.titanium2)
                .accessibilityHidden(true)
            Text(item.shipmentProgressText)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
                .lineLimit(1)
            Spacer(minLength: 0)
            let marks = item.shippingMarksDisplay
            if let first = marks.first {
                Text(marks.count > 1 ? "唛头 \(first) 等 \(marks.count) 个" : "唛头 \(first)")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium2Text)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, AppSpacing.sm)
    }

    /// 卡片动作按钮：白胶囊品牌/危险红文字，视觉 30pt、热区 44pt 不撑高操作行。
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

    // MARK: - 备注与审计

    /// 审核工作台卡片展示的审核/驳回结果摘要；其他入口默认不展示。
    @ViewBuilder
    private var reviewSummaryBlock: some View {
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        if let rejection = item.rejection {
            let reason = rejection.reason.trimmingCharacters(in: .whitespacesAndNewlines)
            reviewSummaryCard(
                title: "审核驳回",
                systemImage: "xmark.circle.fill",
                color: AppColor.destructive,
                actor: rejection.rejectedBy,
                timestamp: rejection.rejectedAt,
                reason: reason.isEmpty ? nil : reason,
                shape: shape
            )
        }
        else if let summary = item.reviewSummary {
            let reason = summary.reason.trimmingCharacters(in: .whitespacesAndNewlines)
            let isApproved = summary.decision == .approved
            reviewSummaryCard(
                title: summary.decision.title,
                systemImage: isApproved ? "checkmark.seal.fill" : "xmark.circle.fill",
                color: isApproved ? AppColor.brand : AppColor.destructive,
                actor: summary.reviewedBy,
                timestamp: summary.reviewedAt,
                reason: reason.isEmpty ? nil : reason,
                shape: shape
            )
        }
        else if item.orderStatus == .cancelled {
            reviewSummaryCard(
                title: "采购单已取消",
                systemImage: "slash.circle.fill",
                color: AppColor.titanium,
                actor: nil,
                timestamp: nil,
                reason: nil,
                shape: shape
            )
        }
    }

    private func reviewSummaryCard(
        title: String,
        systemImage: String,
        color: Color,
        actor: PurchaseOrderActor?,
        timestamp: Date?,
        reason: String?,
        shape: RoundedRectangle
    ) -> some View {
        HStack(alignment: .top, spacing: AppSpacing.sm) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 26, height: 26)
                .background(color.opacity(0.12), in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                    Text(title)
                        .font(AppTypography.caption.weight(.semibold))
                        .foregroundStyle(AppColor.ink)
                    Spacer(minLength: 0)
                    if let timestamp {
                        Text(PurchaseOrdersFormatting.formatShortDateTime(timestamp))
                            .font(AppTypography.captionSmall.monospacedDigit())
                            .foregroundStyle(AppColor.titanium2Text)
                            .lineLimit(1)
                    }
                }
                if let actor {
                    Text(actor.displayName)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .lineLimit(1)
                }
                if let reason {
                    Text(reason)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.horizontal, AppSpacing.sm)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.tile, in: shape)
        .overlay {
            shape.strokeBorder(AppColor.hair, lineWidth: 0.75)
        }
    }

    private func remarkQuote(_ text: String) -> some View {
        HStack(alignment: .top, spacing: AppSpacing.xs) {
            Image(systemName: "text.bubble")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(AppColor.titanium2)
                .padding(.top, 2)
                .accessibilityHidden(true)
            Text(text)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
                .lineLimit(1)
        }
        .padding(.horizontal, AppSpacing.sm)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.tile, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var footerRow: some View {
        HStack(spacing: AppSpacing.xs) {
            Text(item.createdBy.initial)
                .font(AppTypography.captionSmall.weight(.semibold))
                .foregroundStyle(AppColor.titanium)
                .frame(width: 22, height: 22)
                .background(AppColor.tile, in: Circle())
                .accessibilityHidden(true)

            Text(item.createdBy.displayName)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
                .lineLimit(1)

            Text("·")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .accessibilityHidden(true)

            Text("下单 \(PurchaseOrdersFormatting.formatShortOrderDate(item.orderDate))")
                .font(AppTypography.caption.monospacedDigit())
                .foregroundStyle(AppColor.titanium2Text)
                .lineLimit(1)

            Spacer(minLength: 0)

            Text(PurchaseOrdersFormatting.formatShortDateTime(item.updatedAt))
                .font(AppTypography.caption.monospacedDigit())
                .foregroundStyle(AppColor.titanium2Text)
                .lineLimit(1)
        }
        .frame(minHeight: 28)
    }

    private func copyOrderNo() {
        UIPasteboard.general.string = item.orderNo
        copiedOrderNo = true
        UIAccessibility.post(notification: .announcement, argument: "已复制采购单号")
        copyTask?.cancel()
        copyTask = Task {
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else { return }
            copiedOrderNo = false
        }
    }

    private var accessibilitySummary: String {
        "\(item.orderNo)，\(primaryStatus.title)，\(item.customerDisplayName)，供应商 \(item.supplier.label)，履约 \(item.fulfillmentStatus.title)，付款 \(item.paymentStatus.title)，采购总价 \(item.currencyCode) \(item.purchaseTotalAmount)，未付 \(item.outstandingAmount)"
    }
}
