import DesignSystem
import SalesOrders
import SwiftUI
import UIKit

/// 销售订单单列卡片：编号复制、订单进度、客户与电话、聚合看板（货品/履约/付款/金额/在途收款）、挂起提示与审计栏。
///
/// 整体点击进入详情；电话可点击拨号；首期只读，不渲染未实现的快捷动作。
/// 顶栏仅保留订单编号与主要进度胶囊，币种移入金额列；内嵌看板将货品、持久化状态、金额与
/// 在途收款合并为同一浅灰卡片并以内部分隔线区隔，降低卡片高度与视觉噪声。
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

    private var addressLine: String {
        SalesOrdersFormatting.formatAddressLine(
            province: item.customerProvinceStateName,
            city: item.customerCityName,
            fullAddress: item.customerFullAddress
        )
    }

    private var isReceivedZero: Bool {
        guard let value = SalesOrdersFormatting.parseDecimal(item.receivedAmount) else {
            return false
        }
        return value == 0
    }

    var body: some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                headerRow

                Button(action: onOpen) {
                    VStack(alignment: .leading, spacing: AppSpacing.sm) {
                        customerBlock
                        insightPanel
                        holdNotices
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
            if item.isReplacementParts {
                replacementPartsTag
            }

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

            Spacer(minLength: 0)

            SalesOrderStatusBadge(title: primaryStatus.title, tone: primaryStatus.tone)
        }
    }

    /// 补发配件标签：淡紫胶囊，放在订单编号之前。
    private var replacementPartsTag: some View {
        Text("补发配件")
            .font(AppTypography.captionSmall.weight(.semibold))
            .foregroundStyle(AppColor.accentViolet)
            .lineLimit(1)
            .padding(.horizontal, 7)
            .frame(height: 24)
            .background(AppColor.accentVioletWash, in: Capsule())
            .overlay {
                Capsule()
                    .strokeBorder(AppColor.accentVioletBorder, lineWidth: 0.75)
            }
            .fixedSize()
            .accessibilityLabel("补发配件订单")
    }

    // MARK: - 客户与地址

    private var customerBlock: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                Text(item.customerName)
                    .font(AppTypography.accountName)
                    .foregroundStyle(AppColor.ink)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)

                phoneAccessory
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(1)
            }

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Image(systemName: "mappin.and.ellipse")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(AppColor.titanium2)
                    .accessibilityHidden(true)

                Text(addressLine)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
    }

    @ViewBuilder
    private var phoneAccessory: some View {
        if let normalizedPhone {
            let display = SalesOrdersFormatting.formatPhone(normalizedPhone)
            if let url = telephoneURL(normalizedPhone) {
                Link(destination: url) {
                    phoneCapsule(display: display)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("拨打电话 \(display)")
            }
            else {
                phoneCapsule(display: display)
                    .accessibilityLabel("联系电话 \(display)")
            }
        }
        else {
            Text("未填电话")
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
        }
    }

    /// 弱化电话胶囊：浅灰底 + 深色字 + 蓝色电话小图标，命中区通过上下留白扩到 44pt。
    private func phoneCapsule(display: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "phone.fill")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(AppColor.info)
                .accessibilityHidden(true)

            Text(display)
                .font(AppTypography.caption.weight(.medium).monospacedDigit())
                .foregroundStyle(AppColor.ink)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background(AppColor.tile, in: Capsule())
        .contentShape(Capsule())
        .padding(.vertical, 6)
    }

    // MARK: - 聚合看板（货品 / 持久化状态 / 金额 / 在途收款）

    private var insightPanel: some View {
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        return VStack(spacing: 0) {
            insightTopRow

            Rectangle()
                .fill(AppColor.hair)
                .frame(height: 0.5)

            amountRow

            if item.pendingReceiptRequestCount > 0 {
                pendingReceiptBar
            }
        }
        .background(AppColor.tile)
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(AppColor.hair, lineWidth: 0.75)
        }
    }

    private var insightTopRow: some View {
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
                SalesOrderMicroTag(
                    title: item.fulfillmentStatus.title,
                    style: item.fulfillmentStatus.microTagStyle
                )
                SalesOrderMicroTag(
                    title: item.paymentStatus.title,
                    style: item.paymentStatus.microTagStyle
                )
            }
            .fixedSize(horizontal: true, vertical: false)
            .layoutPriority(1)
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, AppSpacing.sm)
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
                // 后一张卡片覆盖前一张右半部（步长 = 1/2 缩略图），最右 +N 完整露出。
                ZStack(alignment: .leading) {
                    ForEach(Array(images.enumerated()), id: \.element.id) { index, preview in
                        if let image = preview.mainImage {
                            SalesOrderLinePreviewImageView(
                                orderID: item.id,
                                lineID: preview.lineID,
                                mediaID: image.mediaID,
                                store: imageStore
                            )
                            .frame(width: thumbSize, height: thumbSize)
                            .clipShape(shape)
                            .overlay {
                                // 白色细描边在相邻缩略图之间形成清晰分层，避免半叠时色块互相粘连。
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
        HStack(alignment: .top, spacing: 0) {
            amountColumn(
                title: "约定合计",
                currency: item.currency.rawValue,
                raw: item.agreedTotalAmount,
                tone: AppColor.ink,
                isEmphasized: true
            )

            amountDivider

            amountColumn(
                title: "已收",
                raw: item.receivedAmount,
                tone: isReceivedZero ? AppColor.titanium2Text : AppColor.ink,
                isEmphasized: false
            )

            amountDivider

            amountColumn(
                title: "未结",
                raw: item.outstandingAmount,
                tone: isPositive(item.outstandingAmount) ? AppColor.warning : AppColor.titanium,
                isEmphasized: true
            )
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

            Text(SalesOrdersFormatting.formatAmount(raw))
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
        .accessibilityLabel("\(title) \(item.currency.rawValue) \(raw)")
    }

    private var pendingReceiptBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(AppColor.infoBorder.opacity(0.45))
                .frame(height: 0.5)

            HStack(spacing: AppSpacing.xs) {
                Image(systemName: "clock")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(AppColor.info)
                    .accessibilityHidden(true)

                Text(item.pendingReceiptText)
                    .font(AppTypography.caption.weight(.medium))
                    .foregroundStyle(AppColor.info)
                    .lineLimit(1)

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(AppColor.info.opacity(0.75))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, AppSpacing.md)
            .padding(.vertical, AppSpacing.sm)
        }
        .background(AppColor.infoWash)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(item.pendingReceiptText)
    }

    // MARK: - 挂起与备注

    @ViewBuilder
    private var holdNotices: some View {
        let holdMessages = item.holdMessages
        if !holdMessages.isEmpty {
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                ForEach(holdMessages, id: \.self) { message in
                    noticeRow(
                        systemImage: "exclamationmark.triangle.fill",
                        text: message,
                        color: AppColor.warning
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
                .font(AppTypography.caption.monospacedDigit())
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
        "\(item.orderNo)，\(primaryStatus.title)，\(item.customerName)，履约 \(item.fulfillmentStatus.title)，付款 \(item.paymentStatus.title)，约定合计 \(item.currency.rawValue) \(item.agreedTotalAmount)，未结 \(item.outstandingAmount)"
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
            AppColor.surface

            if let image = store.image(orderID: orderID, lineID: lineID, mediaID: mediaID) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
            }
            else if store.didFail(orderID: orderID, lineID: lineID, mediaID: mediaID) {
                Image(systemName: "photo")
                    .font(.system(size: 12, weight: .regular))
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
