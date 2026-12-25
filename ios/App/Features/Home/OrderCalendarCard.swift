import DesignSystem
import Home
import SwiftUI

/// 首页出单日历卡：月份切换、三指标与月级涨跌、7 列热力月历、图例与选中日详情 Sheet。
///
/// 移动端把 Web 的双栏改为单卡 + 底部 Sheet；格子只展示日号、单量与热力档位，
/// 完整金额在选中日 Sheet 与 VoiceOver 读法中呈现，避免 12pt 字号与 44pt 触控约束下的截断。
struct OrderCalendarCard: View {
    @Bindable var model: OrderCalendarModel
    let imageStore: CommunityImageStore

    private let gridColumns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    var body: some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                header
                content
            }
        }
        .sheet(isPresented: $model.isShowingDetailSheet) {
            CalendarDayDetailSheet(model: model, imageStore: imageStore)
        }
        .task {
            await model.loadInitialIfNeeded()
        }
    }

    /// 紧凑顶部操作栏：标题、月份切换与「今天」合并为一行，释放一整行垂直空间。
    private var header: some View {
        HStack(spacing: 0) {
            Image(systemName: "calendar")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(AppColor.brand)
                .frame(width: 28, height: 28)
                .background(
                    AppColor.brandWash,
                    in: RoundedRectangle(cornerRadius: AppRadius.iconWell, style: .continuous)
                )
                .accessibilityHidden(true)

            Text("出单日历")
                .font(AppTypography.sectionTitle)
                .foregroundStyle(AppColor.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.leading, AppSpacing.sm)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: AppSpacing.xs)

            monthSwitcher
            todayButton
        }
        .frame(minHeight: AppControlSize.minimumTouchTarget)
    }

    /// 轻量月份切换：仅保留透明点击区内的细箭头，不再使用带底色的方形按钮。
    private var monthSwitcher: some View {
        HStack(spacing: 0) {
            monthChevron(
                systemImage: "chevron.left",
                accessibilityLabel: "上个月",
                isDisabled: !model.canShiftToPreviousMonth
            ) {
                model.shiftMonth(by: -1)
            }

            Text(HomeCalendarLogic.monthLabel(for: model.month))
                .font(AppTypography.secondary.weight(.semibold))
                .foregroundStyle(AppColor.ink)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityLabel("当前月份 \(model.month)")

            monthChevron(
                systemImage: "chevron.right",
                accessibilityLabel: "下个月",
                isDisabled: !model.canShiftToNextMonth
            ) {
                model.shiftMonth(by: 1)
            }
        }
    }

    private func monthChevron(
        systemImage: String,
        accessibilityLabel: String,
        isDisabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(isDisabled ? AppColor.titanium2.opacity(0.45) : AppColor.titanium)
                .frame(
                    width: AppControlSize.minimumTouchTarget,
                    height: AppControlSize.minimumTouchTarget
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .accessibilityLabel(accessibilityLabel)
    }

    /// 轻量浅绿「今天」胶囊：视觉高度 28pt、无描边，外层保留 44pt 命中区。
    private var todayButton: some View {
        Button {
            model.goToday()
        } label: {
            Text("今天")
                .font(AppTypography.caption.weight(.semibold))
                .foregroundStyle(AppColor.brand)
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(AppColor.brandWash, in: Capsule())
                .frame(
                    minWidth: AppControlSize.minimumTouchTarget,
                    minHeight: AppControlSize.minimumTouchTarget
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("回到今天")
    }

    @ViewBuilder
    private var content: some View {
        if let calendar = model.calendar {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                if let error = model.loadError {
                    QsErrorBanner(error, onRetry: {
                        Task {
                            await model.retry()
                        }
                    })
                }
                summaryTile(calendar.summary)
                weekdayHeader
                calendarGrid(calendar)
                legend
            }
        }
        else if let error = model.loadError, !model.isLoading {
            HomeCardStateView(
                systemImage: "exclamationmark.triangle",
                title: error,
                tone: .destructive,
                retryTitle: "重试"
            ) {
                Task {
                    await model.retry()
                }
            }
        }
        else {
            loadingState
        }
    }

    private func summaryTile(_ summary: OrderCalendarSummary) -> some View {
        QsInnerTile(padding: AppSpacing.md, cornerRadius: AppRadius.innerTile) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                HStack(alignment: .top, spacing: AppSpacing.sm) {
                    metricColumn(
                        title: "本月有效单量",
                        value: HomeFormatting.formatOrderCount(summary.orderCount),
                        color: AppColor.ink
                    )
                    metricDivider
                    metricColumn(
                        title: "本月销售额",
                        value: HomeFormatting.formatCalendarAmount(summary.salesAmount, compact: true),
                        color: AppColor.brand
                    )
                    metricDivider
                    metricColumn(
                        title: "平均客单价",
                        value: HomeFormatting.formatCalendarAmount(summary.averageOrderValue, compact: true),
                        color: AppColor.ink
                    )
                }

                // 月级涨跌统一收进浅灰汇总卡底部子栏，用细线与指标分隔，避免与星期表头抢同一行。
                Rectangle()
                    .fill(AppColor.hair)
                    .frame(height: 0.5)
                    .accessibilityHidden(true)

                trendChips(summary)
            }
        }
    }

    private func metricColumn(title: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text(title)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(value)
                .font(AppTypography.secondary.weight(.semibold).monospacedDigit())
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var metricDivider: some View {
        Rectangle()
            .fill(AppColor.hair)
            .frame(width: 0.5, height: 32)
            .accessibilityHidden(true)
    }

    private func trendChips(_ summary: OrderCalendarSummary) -> some View {
        let monthNumber = Int(model.month.split(separator: "-").last ?? "") ?? 0
        return HomeFlowLayout(horizontalSpacing: AppSpacing.md, verticalSpacing: AppSpacing.xs) {
            monthTrendChip(
                prefix: "同比",
                percent: summary.salesAmountYearOverYearPercent,
                hint: "较去年\(monthNumber)月"
            )
            monthTrendChip(
                prefix: "环比",
                percent: summary.salesAmountMonthOverMonthPercent,
                hint: "较上个月"
            )
            monthTrendChip(
                prefix: "同期环比",
                percent: summary.salesAmountPreviousMonthSamePeriodPercent,
                hint: "较上月同期"
            )
        }
    }

    private func monthTrendChip(prefix: String, percent: String?, hint: String) -> some View {
        let comparison = HomeFormatting.formatComparisonPercent(percent)
        return HStack(spacing: 4) {
            Text(prefix)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
            Text(comparison?.text ?? "—")
                .font(AppTypography.captionSmall.weight(.semibold).monospacedDigit())
                .foregroundStyle(comparisonColor(comparison?.direction))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(prefix) \(comparison?.text ?? "暂无可比基数")，\(hint)")
    }

    private var weekdayHeader: some View {
        HStack(spacing: 4) {
            ForEach(Array(HomeCalendarLogic.weekdayHeaders.enumerated()), id: \.offset) { index, label in
                Text(label)
                    .font(AppTypography.captionSmall.weight(.medium))
                    .foregroundStyle(
                        HomeCalendarLogic.isWeekendColumn(index) ? AppColor.warning : AppColor.titanium2Text
                    )
                    .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    private func calendarGrid(_ calendar: OrderCalendarSnapshot) -> some View {
        let cells = HomeCalendarLogic.calendarCells(
            month: model.month,
            daysByDate: calendar.daysByDate,
            selectedDate: model.selectedDate,
            todayKey: model.todayKey,
            viewerKind: model.viewerKind
        )
        return LazyVGrid(columns: gridColumns, spacing: 4) {
            ForEach(Array(cells.enumerated()), id: \.offset) { _, cell in
                if let cell {
                    CalendarDayCell(cell: cell) {
                        model.selectDate(cell.date)
                    }
                }
                else {
                    RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                        .strokeBorder(
                            AppColor.hair,
                            style: StrokeStyle(lineWidth: 1, dash: [3, 3])
                        )
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .accessibilityHidden(true)
                }
            }
        }
    }

    private var legend: some View {
        HomeFlowLayout(horizontalSpacing: AppSpacing.md, verticalSpacing: AppSpacing.xs) {
            ForEach(legendItems, id: \.title) { item in
                let style = AppHeatPalette.style(for: AppHeatLevel(item.level))
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(style.background)
                        .frame(width: 10, height: 10)
                        .overlay {
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .strokeBorder(style.border, lineWidth: 1)
                        }
                Text(item.title)
                    .font(AppTypography.captionSmall)
                    .foregroundStyle(AppColor.titanium)
                    .lineLimit(1)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(item.title)档")
            }
        }
    }

    private var legendItems: [(level: CalendarHeatLevel, title: String)] {
        switch model.viewerKind {
        case .operations:
            return [
                (.none, "无"),
                (.low, "<4万"),
                (.mid, "4万-10万"),
                (.high, ">10万"),
                (.gold, ">20万"),
            ]
        case .management:
            return [
                (.none, "无"),
                (.low, "<20万"),
                (.mid, "20万-45万"),
                (.high, ">45万"),
                (.gold, ">80万"),
            ]
        }
    }

    private var loadingState: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            HomeSkeletonBlock(height: 96, cornerRadius: AppRadius.innerTile)
            HomeSkeletonBlock(width: 140, height: 14)
            LazyVGrid(columns: gridColumns, spacing: 4) {
                ForEach(0..<35, id: \.self) { _ in
                    HomeSkeletonBlock(height: 52, cornerRadius: AppRadius.innerTile)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// 单个日历格子：日号 + 单量 + 热力背景；今天用品牌绿圆点标记，选中态使用 2pt 品牌绿描边。
struct CalendarDayCell: View {
    let cell: HomeCalendarLogic.CalendarCell
    let onTap: () -> Void

    var body: some View {
        let heat = AppHeatPalette.style(for: AppHeatLevel(cell.heatLevel))
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .top, spacing: 2) {
                    Text("\(cell.day)")
                        .font(AppTypography.body.weight(.semibold).monospacedDigit())
                        .foregroundStyle(AppColor.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    if cell.isToday {
                        Circle()
                            .fill(AppColor.brand)
                            .frame(width: 6, height: 6)
                            .padding(.top, 5)
                            .accessibilityHidden(true)
                    }
                }
                Spacer(minLength: 0)
                if cell.orderCount > 0 {
                    Text(HomeFormatting.formatOrderCount(cell.orderCount))
                        .font(AppTypography.captionSmall.weight(.semibold))
                        .foregroundStyle(heat.amountForeground)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                else {
                    Text("-")
                        .font(AppTypography.captionSmall)
                        .foregroundStyle(AppColor.titanium2)
                }
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .topLeading)
            .background(
                heat.background,
                in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                    .strokeBorder(
                        cell.isSelected ? AppColor.brand : heat.border,
                        lineWidth: cell.isSelected ? 2 : 1
                    )
            }
            .contentShape(RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(cell.isSelected ? [.isSelected] : [])
    }

    private var accessibilityLabel: String {
        let parts = cell.date.split(separator: "-")
        let month = parts.count > 1 ? String(parts[1]) : ""
        let dateText = month.isEmpty ? "\(cell.day)日" : "\(Int(month) ?? 0)月\(cell.day)日"
        var values = [dateText]
        if cell.isToday {
            values.append("今天")
        }
        values.append(HomeFormatting.formatOrderCount(cell.orderCount))
        values.append(HomeFormatting.formatCalendarAmount(cell.salesAmount, compact: false))
        return values.joined(separator: "，")
    }
}

private extension AppHeatLevel {
    init(_ level: CalendarHeatLevel) {
        switch level {
        case .none: self = .none
        case .low: self = .low
        case .mid: self = .mid
        case .high: self = .high
        case .gold: self = .gold
        }
    }
}

/// 涨跌方向配色：涨品牌绿、跌 Web 红、持平弱灰。
func comparisonColor(_ direction: ComparisonPercent.Direction?) -> Color {
    switch direction {
    case .up: AppColor.brand
    case .down: AppColor.destructive
    case .flat, .none: AppColor.titanium2Text
    }
}
