import DesignSystem
import OceanContainers
import SwiftUI

/// 海运柜次卡片：柜次信息、汇总指标、展开后的装柜明细列表与每柜独立分页状态。
struct OceanContainerCard: View {
    let container: OceanContainerOverview
    let model: OceanContainersListModel
    let isExpanded: Bool
    let detail: OceanContainerDetailState?
    let onToggle: () -> Void
    let onRetryDetails: () -> Void
    let onLoadMoreDetails: () -> Void
    let onOpenDetail: (OceanContainerLine) -> Void
    let onOpenSource: (OceanContainerLine, OceanContainerSourceKind) -> Void
    let onChangeLine: (OceanContainerLine, OceanContainerChangeKind) -> Void
    let onOpenPackaging: (OceanContainerLine) -> Void

    var body: some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                headerRow
                infoRows
                summaryPanel
                if isExpanded {
                    Rectangle()
                        .fill(AppColor.hair)
                        .frame(height: 0.5)
                    detailsSection
                }
            }
        }
    }

    private var headerRow: some View {
        HStack(alignment: .top, spacing: AppSpacing.sm) {
            VStack(alignment: .leading, spacing: 4) {
                Text(container.containerBatchName)
                    .font(AppTypography.secondary.weight(.semibold))
                    .foregroundStyle(AppColor.ink)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: AppSpacing.xs) {
                    Text(OceanContainerLogic.displayText(container.containerBatchNo))
                        .font(AppTypography.caption.monospacedDigit())
                        .foregroundStyle(AppColor.titanium)
                        .lineLimit(1)
                    if model.detailScope == .all {
                        SalesOrderFormBadge(
                            title: container.isOwnContainer ? "本人柜次" : "他人柜次",
                            style: container.isOwnContainer ? .brand : neutralTagStyle
                        )
                    }
                }
            }
            Spacer(minLength: 0)
            Button(action: onToggle) {
                HStack(spacing: 4) {
                    Text(isExpanded ? "收起明细" : "展开明细")
                        .font(AppTypography.caption.weight(.semibold))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .rotationEffect(isExpanded ? .degrees(180) : .zero)
                }
                .foregroundStyle(AppColor.brand)
                .padding(.horizontal, 6)
                .frame(minHeight: AppControlSize.minimumTouchTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(isExpanded ? "收起明细" : "展开明细")：\(container.containerBatchName)")
            .accessibilityValue(isExpanded ? "已展开" : "已收起")
        }
    }

    private var neutralTagStyle: SalesOrderTagStyle {
        SalesOrderTagStyle(
            foreground: AppColor.titanium,
            background: AppColor.titanium2.opacity(0.16),
            border: AppColor.hair
        )
    }

    private var infoRows: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            filledInfoRow(
                label: "装柜日期",
                value: OceanContainerLogic.displayText(container.loadingDate),
                monospaced: true
            )
            filledInfoRow(
                label: "装柜仓库",
                value: OceanContainerLogic.displayText(
                    OceanContainerLogic.nonEmpty(container.warehouseName) ?? container.warehouseValue
                ),
                monospaced: false
            )
        }
    }

    private var summaryPanel: some View {
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        let labels = model.summaryLabels
        let weightValue: String = {
            guard let weight = OceanContainerLogic.formatWeight(container.grossWeightKgTotal) else {
                return "—"
            }
            return "\(weight) kg"
        }()
        let volumeValue: String = {
            guard let volume = OceanContainerLogic.formatVolume(container.volumeCaiTotal) else {
                return "—"
            }
            return "\(volume) 材"
        }()
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: AppSpacing.md) {
                summaryItem(
                    label: "整柜明细",
                    value: "\(container.itemCount) 条",
                    highlighted: false
                )
                summaryItem(
                    label: "我的明细",
                    value: "\(container.myItemCount) 条",
                    highlighted: container.isOwnContainer
                )
                Spacer(minLength: 0)
            }
            HStack(spacing: AppSpacing.md) {
                summaryItem(label: labels.weight, value: weightValue, highlighted: false)
                summaryItem(label: labels.volume, value: volumeValue, highlighted: false)
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, AppSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.tile, in: shape)
        .overlay {
            shape.strokeBorder(AppColor.hair, lineWidth: 0.75)
        }
    }

    private func summaryItem(label: String, value: String, highlighted: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(label)
                .font(AppTypography.captionSmall)
                .foregroundStyle(highlighted ? AppColor.brand : AppColor.titanium2Text)
            Text(value)
                .font(AppTypography.caption.weight(highlighted ? .semibold : .medium).monospacedDigit())
                .foregroundStyle(highlighted ? AppColor.brand : AppColor.ink)
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private var detailsSection: some View {
        if !model.hasDetails(container) {
            QsEmptyState(
                title: model.emptyDetailsTitle(for: container),
                message: model.emptyDetailsHint(for: container),
                systemImage: "shippingbox"
            )
            .padding(.vertical, AppSpacing.md)
        }
        else if let detail {
            switch detail.status {
            case .loading:
                detailsLoadingRow
            case .failed:
                QsErrorBanner(
                    detail.errorMessage ?? "装柜明细加载失败，请重试。",
                    retryTitle: "重新加载明细",
                    onRetry: onRetryDetails
                )
            case .ready:
                if detail.items.isEmpty {
                    QsEmptyState(
                        title: model.emptyDetailsTitle(for: container),
                        message: model.emptyDetailsHint(for: container),
                        systemImage: "shippingbox"
                    )
                    .padding(.vertical, AppSpacing.md)
                }
                else {
                    VStack(spacing: AppSpacing.sm) {
                        ForEach(detail.items) { line in
                            OceanContainerLineCard(
                                line: line,
                                scope: model.detailScope,
                                showsSource: model.showsSourceColumn,
                                canOpenSales: model.canOpenSource(kind: .sales, line: line),
                                canOpenPurchase: model.canOpenSource(kind: .purchase, line: line),
                                isResolvingSales: model.resolvingSourceKey == "\(line.id)|sales",
                                isResolvingPurchase: model.resolvingSourceKey == "\(line.id)|purchase",
                                showsModifyActions: model.canModifyLines,
                                canModifyLine: model.canModifyLines && model.isLineMine(line),
                                showsPackagingAction: model.showsPackagingReportAction(container: container),
                                canOpenPackaging: model.canOpenPackagingReport(container: container, line: line),
                                onOpenDetail: {
                                    onOpenDetail(line)
                                },
                                onOpenSource: { kind in
                                    onOpenSource(line, kind)
                                },
                                onChangeKind: { kind in
                                    onChangeLine(line, kind)
                                },
                                onOpenPackaging: {
                                    onOpenPackaging(line)
                                }
                            )
                        }
                        detailFooter(detail)
                    }
                }
            }
        }
        else {
            detailsLoadingRow
        }
    }

    private var detailsLoadingRow: some View {
        HStack(spacing: AppSpacing.sm) {
            ProgressView()
                .controlSize(.small)
                .tint(AppColor.titanium)
            Text(model.detailScope == .all ? "正在加载装柜明细…" : "正在加载我的装柜明细…")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, AppSpacing.lg)
    }

    @ViewBuilder
    private func detailFooter(_ detail: OceanContainerDetailState) -> some View {
        if detail.isLoadingMore {
            HStack(spacing: AppSpacing.sm) {
                ProgressView()
                    .controlSize(.small)
                    .tint(AppColor.titanium)
                Text("加载更多明细…")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, AppSpacing.sm)
        }
        else if let error = detail.loadMoreErrorMessage {
            QsErrorBanner(error, onRetry: onLoadMoreDetails)
        }
        else if detail.hasMore {
            Button(action: onLoadMoreDetails) {
                HStack(spacing: 4) {
                    Text("加载更多明细")
                        .font(AppTypography.caption.weight(.semibold))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(AppColor.brand)
                .frame(maxWidth: .infinity, minHeight: AppControlSize.minimumTouchTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        else {
            Text("已经加载全部明细")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .frame(maxWidth: .infinity)
                .padding(.vertical, AppSpacing.sm)
        }
    }

    private func filledInfoRow(label: String, value: String, monospaced: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            Text(label)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .frame(width: 64, alignment: .leading)
            Text(value)
                .font(monospaced ? AppTypography.caption.monospacedDigit() : AppTypography.caption)
                .foregroundStyle(value == "—" ? AppColor.titanium2Text : AppColor.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

/// 折叠区域内的单条装柜明细卡片：唛头、品名、货件与来源订单、收件人与代收，
/// 以及修改代收/修改信息/取消代收、木架补报与查看详情操作（按确认条件显示或禁用）。
private struct OceanContainerLineCard: View {
    let line: OceanContainerLine
    let scope: OceanContainerDataScope
    let showsSource: Bool
    let canOpenSales: Bool
    let canOpenPurchase: Bool
    let isResolvingSales: Bool
    let isResolvingPurchase: Bool
    let showsModifyActions: Bool
    let canModifyLine: Bool
    let showsPackagingAction: Bool
    let canOpenPackaging: Bool
    let onOpenDetail: () -> Void
    let onOpenSource: (OceanContainerSourceKind) -> Void
    let onChangeKind: (OceanContainerChangeKind) -> Void
    let onOpenPackaging: () -> Void

    private var isHighlighted: Bool {
        scope == .all && line.isMine
    }

    private var markText: String {
        OceanContainerLogic.displayText(line.oceanShippingMarkText)
    }

    private var hasMark: Bool {
        OceanContainerLogic.nonEmpty(line.oceanShippingMarkText) != nil
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            topRow
            Text(line.goodsName)
                .font(AppTypography.secondary.weight(.medium))
                .foregroundStyle(AppColor.ink)
                .fixedSize(horizontal: false, vertical: true)
            shipmentBlock
            if showsSource {
                sourceBlock
            }
            bottomRow
        }
        .padding(AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(isHighlighted ? AppColor.brandWash : AppColor.tile, in: shape)
        .overlay {
            shape.strokeBorder(isHighlighted ? AppColor.brandBorder : AppColor.hair, lineWidth: isHighlighted ? 1 : 0.75)
        }
    }

    private var topRow: some View {
        HStack(alignment: .top, spacing: AppSpacing.xs) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(markText)
                    .font(AppTypography.captionData.weight(.semibold))
                    .foregroundStyle(hasMark ? AppColor.brand : AppColor.titanium2Text)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if hasMark {
                    WarehouseArrivalCopyButton(text: markText, accessibilityLabel: "海运唛头")
                }
            }
            Spacer(minLength: AppSpacing.sm)
            Text(OceanContainerLogic.displayAmount(line.codAmountTwd, currencyCode: "TWD"))
                .font(AppTypography.secondary.weight(.semibold).monospacedDigit())
                .foregroundStyle(OceanContainerLogic.nonEmpty(line.codAmountTwd) == nil ? AppColor.titanium2Text : AppColor.ink)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
    }

    private var shipmentBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                Text("货件唛头")
                    .font(AppTypography.captionSmall)
                    .foregroundStyle(AppColor.titanium2Text)
                Text(OceanContainerLogic.displayText(line.shippingMark))
                    .font(AppTypography.caption)
                    .foregroundStyle(OceanContainerLogic.nonEmpty(line.shippingMark) == nil ? AppColor.titanium2Text : AppColor.ink)
                    .lineLimit(2)
                Spacer(minLength: 0)
            }
            if let shipmentNo = OceanContainerLogic.nonEmpty(line.shipmentNo) {
                Text(shipmentNo)
                    .font(AppTypography.caption.monospacedDigit())
                    .foregroundStyle(AppColor.titanium)
                    .lineLimit(1)
            }
        }
    }

    private var sourceBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            sourceRow(
                label: "销售订单",
                number: line.salesOrderNo,
                canOpen: canOpenSales,
                isLoading: isResolvingSales
            ) {
                onOpenSource(.sales)
            }
            sourceRow(
                label: "采购订单",
                number: line.purchaseOrderNo,
                canOpen: canOpenPurchase,
                isLoading: isResolvingPurchase
            ) {
                onOpenSource(.purchase)
            }
        }
    }

    private func sourceRow(
        label: String,
        number: String?,
        canOpen: Bool,
        isLoading: Bool,
        action: @escaping () -> Void
    ) -> some View {
        HStack(alignment: .center, spacing: AppSpacing.xs) {
            Text(label)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
                .frame(width: 56, alignment: .leading)
            if isLoading {
                ProgressView()
                    .controlSize(.mini)
                    .tint(AppColor.titanium)
            }
            else if canOpen, let text = OceanContainerLogic.nonEmpty(number) {
                Button(action: action) {
                    HStack(spacing: 2) {
                        Text(text)
                            .font(AppTypography.caption.weight(.medium).monospacedDigit())
                            .foregroundStyle(AppColor.brand)
                            .lineLimit(1)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(AppColor.brand)
                    }
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("查看\(label) \(text)")
            }
            else {
                Text(OceanContainerLogic.displayText(number))
                    .font(AppTypography.caption.monospacedDigit())
                    .foregroundStyle(AppColor.titanium)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }

    private var showsActionGrid: Bool {
        showsModifyActions || showsPackagingAction
    }

    private var bottomRow: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("收件人")
                        .font(AppTypography.captionSmall)
                        .foregroundStyle(AppColor.titanium2Text)
                    Text(OceanContainerLogic.displayText(line.recipientName))
                        .font(AppTypography.caption)
                        .foregroundStyle(OceanContainerLogic.nonEmpty(line.recipientName) == nil ? AppColor.titanium2Text : AppColor.ink)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if !showsActionGrid {
                    viewDetailButton
                }
            }
            if showsActionGrid {
                actionGrid
            }
        }
    }

    private var viewDetailButton: some View {
        actionPill("查看详情", isDisabled: false, accessibilityLabel: "查看详情：\(line.goodsName)") {
            onOpenDetail()
        }
    }

    private var actionGrid: some View {
        let columns = actionColumnCount
        return LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: AppSpacing.sm), count: columns),
            spacing: AppSpacing.sm
        ) {
            if showsModifyActions {
                actionPill(
                    "修改代收",
                    isDisabled: !canModifyLine,
                    accessibilityLabel: "修改代收：\(line.goodsName)"
                ) {
                    onChangeKind(.cod)
                }
                actionPill(
                    "修改信息",
                    isDisabled: !canModifyLine,
                    accessibilityLabel: "修改信息：\(line.goodsName)"
                ) {
                    onChangeKind(.recipient)
                }
                actionPill(
                    "取消代收",
                    isDisabled: !canModifyLine,
                    accessibilityLabel: "取消代收：\(line.goodsName)"
                ) {
                    onChangeKind(.cancelCOD)
                }
            }
            if showsPackagingAction {
                actionPill(
                    "木架补报",
                    isDisabled: !canOpenPackaging,
                    accessibilityLabel: "木架补报：\(line.goodsName)"
                ) {
                    onOpenPackaging()
                }
            }
            viewDetailButton
        }
    }

    private var actionColumnCount: Int {
        if showsModifyActions, showsPackagingAction {
            return 3
        }
        if showsModifyActions || showsPackagingAction {
            return 2
        }
        return 1
    }

    private func actionPill(
        _ title: String,
        isDisabled: Bool,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(AppTypography.caption.weight(.semibold))
                .foregroundStyle(isDisabled ? AppColor.titanium2Text : AppColor.brand)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity)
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
        .disabled(isDisabled)
        .accessibilityLabel(accessibilityLabel)
    }
}
