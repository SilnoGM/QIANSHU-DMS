import DesignSystem
import SalesOrders
import SwiftUI
import UIKit

/// 销售订单列表金额概览卡：按币种展示整组筛选结果的订单数、约定/已收/未结合计。
struct SalesOrderSummaryCard: View {
    let summaries: [SalesOrderCurrencySummary]

    var body: some View {
        QsContentCard(padding: AppSpacing.md) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                Text("金额概览")
                    .font(AppTypography.caption.weight(.semibold))
                    .foregroundStyle(AppColor.titanium)

                ForEach(Array(summaries.enumerated()), id: \.element.id) { index, summary in
                    if index > 0 {
                        Rectangle()
                            .fill(AppColor.hair)
                            .frame(height: 0.5)
                    }
                    currencyRow(summary)
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func currencyRow(_ summary: SalesOrderCurrencySummary) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(spacing: AppSpacing.xs) {
                Text(summary.currency.rawValue)
                    .font(AppTypography.captionSmall.weight(.semibold))
                    .foregroundStyle(AppColor.titanium)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(AppColor.tile, in: Capsule())

                Text("\(summary.orderCount) 单")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium2Text)
                    .monospacedDigit()

                Spacer(minLength: 0)
            }

            HStack(alignment: .top, spacing: 0) {
                metric("约定合计", amount: summary.agreedTotalAmount, tone: AppColor.ink)
                metric("已收", amount: summary.receivedAmount, tone: AppColor.titanium)
                metric(
                    "未结",
                    amount: summary.outstandingAmount,
                    tone: isPositive(summary.outstandingAmount) ? AppColor.warning : AppColor.titanium
                )
            }
        }
    }

    private func metric(_ title: String, amount: String, tone: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
                .lineLimit(1)
            Text(SalesOrdersFormatting.formatAmount(amount))
                .font(AppTypography.data.weight(.semibold))
                .foregroundStyle(tone)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title) \(amount)")
    }

    private func isPositive(_ raw: String) -> Bool {
        guard let value = SalesOrdersFormatting.parseDecimal(raw) else {
            return false
        }
        return value > 0
    }
}

/// 销售订单单列卡片：编号复制、主要状态、客户、产品缩略图、三列金额、状态与挂起提示、审计栏。
///
/// 整体点击进入详情；电话可点击拨号；首期只读，不渲染未实现的快捷动作。
struct SalesOrderCard: View {
    let item: SalesOrderListItem
    let viewMode: SalesOrderViewMode
    let imageStore: SalesOrderImageStore
    let onOpen: () -> Void

    @State private var copiedNo = false
    @State private var copyTask: Task<Void, Never>?

    private var primaryStatus: (title: String, tone: SalesOrderTone) {
        SalesOrdersPresentation.primaryStatus(for: item, viewMode: viewMode)
    }

    private var normalizedPhone: String? {
        let trimmed = item.customerPhone.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private var remarkText: String? {
        let trimmed = item.remark.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    var body: some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                headerRow

                Button(action: onOpen) {
                    VStack(alignment: .leading, spacing: AppSpacing.sm) {
                        customerBlock
                        productRow
                        amountRow
                        statusRow
                        notices
                        if let remarkText {
                            remarkQuote(remarkText)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(accessibilitySummary)

                Rectangle()
                    .fill(AppColor.hair)
                    .frame(height: 0.5)

                footerRow
            }
        }
        .onDisappear {
            copyTask?.cancel()
        }
    }

    // MARK: - 顶部

    private var headerRow: some View {
        HStack(alignment: .center, spacing: AppSpacing.sm) {
            Button {
                copyOrderNo()
            } label: {
                HStack(spacing: AppSpacing.xs) {
                    Text(item.orderNo)
                        .font(AppTypography.captionData)
                        .foregroundStyle(AppColor.titanium)
                        .lineLimit(1)
                    Image(systemName: copiedNo ? "checkmark" : "square.on.square")
                        .font(.system(size: 12, weight: copiedNo ? .semibold : .medium))
                        .foregroundStyle(copiedNo ? AppColor.brand : AppColor.titanium)
                }
                .frame(minHeight: 32)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
                copiedNo ? "已复制订单编号 \(item.orderNo)" : "复制订单编号 \(item.orderNo)"
            )

            Text(item.currency.rawValue)
                .font(AppTypography.captionSmall.weight(.semibold))
                .foregroundStyle(AppColor.titanium)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(AppColor.tile, in: Capsule())

            if item.isReplacementParts {
                Text("补发配件")
                    .font(AppTypography.captionSmall.weight(.semibold))
                    .foregroundStyle(AppColor.accentViolet)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(AppColor.accentVioletWash, in: Capsule())
            }

            Spacer(minLength: 0)

            SalesOrderStatusBadge(title: primaryStatus.title, tone: primaryStatus.tone)
        }
    }

    // MARK: - 客户与产品

    private var customerBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: AppSpacing.xs) {
                Text(item.customerName)
                    .font(AppTypography.accountName)
                    .foregroundStyle(AppColor.ink)
                    .lineLimit(1)

                if let normalizedPhone {
                    if let url = telephoneURL(normalizedPhone) {
                        Link(destination: url) {
                            HStack(spacing: 3) {
                                Image(systemName: "phone.fill")
                                    .font(.system(size: 10, weight: .semibold))
                                Text(normalizedPhone)
                                    .font(AppTypography.caption.monospacedDigit())
                                    .lineLimit(1)
                            }
                            .foregroundStyle(AppColor.info)
                            .padding(.horizontal, 6)
                            .frame(minHeight: 26)
                            .background(AppColor.infoWash, in: Capsule())
                        }
                        .accessibilityLabel("拨打电话 \(normalizedPhone)")
                    }
                    else {
                        phoneText(normalizedPhone)
                    }
                }
                else {
                    Text("未填电话")
                        .font(AppTypography.captionSmall)
                        .foregroundStyle(AppColor.titanium2Text)
                }

                Spacer(minLength: 0)
            }

            HStack(alignment: .top, spacing: 4) {
                Image(systemName: "mappin.and.ellipse")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(AppColor.titanium2)
                    .padding(.top, 2)
                    .accessibilityHidden(true)

                Text(addressLine)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                    .lineLimit(1)
            }
        }
    }

    private func phoneText(_ phone: String) -> some View {
        HStack(spacing: 3) {
            Image(systemName: "phone.fill")
                .font(.system(size: 10, weight: .semibold))
            Text(phone)
                .font(AppTypography.caption.monospacedDigit())
                .lineLimit(1)
        }
        .foregroundStyle(AppColor.info)
    }

    private var addressLine: String {
        let region = item.regionText
        let address = item.customerFullAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        switch (region.isEmpty, address.isEmpty) {
        case (true, true): return "未填写地址"
        case (true, false): return address
        case (false, true): return region
        case (false, false): return "\(region) · \(address)"
        }
    }

    @ViewBuilder
    private var productRow: some View {
        let images = item.lineSummary.visibleImages
        HStack(spacing: AppSpacing.sm) {
            if !images.isEmpty {
                HStack(spacing: -8) {
                    ForEach(Array(images.enumerated()), id: \.element.id) { index, preview in
                        if let image = preview.mainImage {
                            SalesOrderLinePreviewImageView(
                                orderID: item.id,
                                lineID: preview.lineID,
                                mediaID: image.mediaID,
                                store: imageStore
                            )
                            .frame(width: 38, height: 38)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(AppColor.surface, lineWidth: 1.5)
                            }
                            .zIndex(Double(images.count - index))
                        }
                    }

                    if item.lineSummary.hiddenImageCount > 0 {
                        Text("+\(item.lineSummary.hiddenImageCount)")
                            .font(AppTypography.captionSmall.weight(.semibold))
                            .foregroundStyle(AppColor.titanium)
                            .frame(width: 38, height: 38)
                            .background(AppColor.tile, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
                .padding(.vertical, 2)
            }
            else {
                Image(systemName: "shippingbox")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(AppColor.titanium2)
                    .frame(width: 38, height: 38)
                    .background(AppColor.tile, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .accessibilityHidden(true)
            }

            Text(item.lineSummary.summaryText)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
                .lineLimit(1)

            Spacer(minLength: 0)
        }
    }

    // MARK: - 金额与状态

    private var amountRow: some View {
        HStack(alignment: .top, spacing: 0) {
            amountColumn("约定合计", raw: item.agreedTotalAmount, tone: AppColor.ink)
            amountColumn("已收", raw: item.receivedAmount, tone: AppColor.titanium)
            amountColumn(
                "未结",
                raw: item.outstandingAmount,
                tone: isPositive(item.outstandingAmount) ? AppColor.warning : AppColor.titanium
            )
        }
        .padding(.horizontal, AppSpacing.sm)
        .padding(.vertical, AppSpacing.sm)
        .background(
            AppColor.tile,
            in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        )
    }

    private func amountColumn(_ title: String, raw: String, tone: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
                .lineLimit(1)
            Text(SalesOrdersFormatting.formatAmount(raw))
                .font(AppTypography.secondary.weight(.semibold))
                .foregroundStyle(tone)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title) \(item.currency.rawValue) \(raw)")
    }

    private var statusRow: some View {
        let fulfillment = SalesOrdersPresentation.fulfillmentStatus(item.fulfillmentStatus)
        let payment = SalesOrdersPresentation.paymentStatus(item.paymentStatus)
        return QsFlowLayout(spacing: AppSpacing.xs) {
            QsStatusTag(fulfillment.title, tone: fulfillment.tone.tagTone)
            QsStatusTag(payment.title, tone: payment.tone.tagTone)
        }
    }

    @ViewBuilder
    private var notices: some View {
        let holdMessages = item.holdMessages
        if !holdMessages.isEmpty || item.pendingReceiptRequestCount > 0 {
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                ForEach(holdMessages, id: \.self) { message in
                    noticeRow(
                        systemImage: "exclamationmark.triangle.fill",
                        text: message,
                        color: AppColor.warning
                    )
                }
                if item.pendingReceiptRequestCount > 0 {
                    noticeRow(
                        systemImage: "clock",
                        text: item.pendingReceiptText,
                        color: AppColor.info
                    )
                }
            }
        }
    }

    private func noticeRow(systemImage: String, text: String, color: Color) -> some View {
        HStack(spacing: AppSpacing.xs) {
            Image(systemName: systemImage)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(color)
                .accessibilityHidden(true)
            Text(text)
                .font(AppTypography.caption)
                .foregroundStyle(color)
                .lineLimit(1)
        }
        .padding(.horizontal, AppSpacing.sm)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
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

    // MARK: - 审计栏

    private var footerRow: some View {
        HStack(spacing: AppSpacing.xs) {
            Text(initial(for: item.issuer.name))
                .font(AppTypography.captionSmall.weight(.semibold))
                .foregroundStyle(AppColor.titanium)
                .frame(width: 22, height: 22)
                .background(AppColor.tile, in: Circle())
                .accessibilityHidden(true)

            Text(SalesOrdersLogic.displayName(item.issuer))
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
                .lineLimit(1)

            Text("·")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .accessibilityHidden(true)

            Text("下单 \(SalesOrdersFormatting.formatShortOrderDate(item.orderDate))")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .lineLimit(1)

            Spacer(minLength: 0)

            Text(SalesOrdersFormatting.formatShortDateTime(item.updatedAt))
                .font(AppTypography.caption.monospacedDigit())
                .foregroundStyle(AppColor.titanium2Text)
                .lineLimit(1)
        }
        .frame(minHeight: 28)
    }

    // MARK: - 无数据辅助

    private func copyOrderNo() {
        UIPasteboard.general.string = item.orderNo
        copiedNo = true
        UIAccessibility.post(notification: .announcement, argument: "已复制订单编号")
        copyTask?.cancel()
        copyTask = Task {
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else { return }
            copiedNo = false
        }
    }

    private func initial(for name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "?" : String(trimmed.prefix(1))
    }

    private func isPositive(_ raw: String) -> Bool {
        guard let value = SalesOrdersFormatting.parseDecimal(raw) else {
            return false
        }
        return value > 0
    }

    private func telephoneURL(_ phone: String) -> URL? {
        let digits = phone.filter { $0.isNumber || $0 == "+" }
        guard !digits.isEmpty else { return nil }
        return URL(string: "tel:\(digits)")
    }

    private var accessibilitySummary: String {
        "\(item.orderNo)，\(primaryStatus.title)，\(item.customerName)，约定合计 \(item.currency.rawValue) \(item.agreedTotalAmount)，未结 \(item.outstandingAmount)"
    }
}

/// 订单列表行主图缩略图：会话缓存加载，失败展示占位。
struct SalesOrderLinePreviewImageView: View {
    let orderID: String
    let lineID: String
    let mediaID: String
    let store: SalesOrderImageStore

    var body: some View {
        ZStack {
            AppColor.tile

            if let image = store.image(orderID: orderID, lineID: lineID, mediaID: mediaID) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
            }
            else if store.didFail(orderID: orderID, lineID: lineID, mediaID: mediaID) {
                Image(systemName: "photo")
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(AppColor.titanium2)
                    .accessibilityLabel("产品图片加载失败")
            }
            else {
                ProgressView()
                    .controlSize(.mini)
                    .tint(AppColor.titanium)
                    .accessibilityLabel("正在加载产品图片")
            }
        }
        .task(id: "\(orderID)-\(lineID)-\(mediaID)") {
            _ = await store.loadImage(orderID: orderID, lineID: lineID, mediaID: mediaID)
        }
    }
}
