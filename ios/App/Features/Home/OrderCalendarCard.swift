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

    @State private var isShowingLegendSheet = false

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
                selectedDaySummaryBar
                footer(calendar.summary)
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
        return HStack(spacing: AppSpacing.md) {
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

    /// 选中日出单概况：位于日期方格下方，随点选日期实时切换单量与销售额。
    private var selectedDaySummaryBar: some View {
        let day = model.selectedDaySummary
        let dateText = HomeCalendarLogic.monthDayLabel(forDayKey: model.selectedDate) ?? model.selectedDate
        let salesText = HomeFormatting.formatTwdAmount(day.salesAmount)
        return HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text("\(dateText) 出单概况")
                .font(AppTypography.accountName)
                .foregroundStyle(AppColor.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Spacer(minLength: AppSpacing.sm)

            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                Text(HomeFormatting.formatOrderCount(day.orderCount))
                    .font(AppTypography.secondary)
                    .foregroundStyle(AppColor.titanium)
                Text(salesText)
                    .font(AppTypography.accountName.monospacedDigit())
                    .foregroundStyle(day.salesAmount > 0 ? AppColor.brand : AppColor.titanium2Text)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .layoutPriority(1)
        }
        .padding(.horizontal, AppSpacing.md)
        .frame(maxWidth: .infinity, minHeight: AppControlSize.minimumTouchTarget)
        .background(
            AppColor.tile,
            in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(dateText) 出单概况，\(HomeFormatting.formatOrderCount(day.orderCount))，\(salesText)"
        )
    }

    /// 卡片底部信息栏：左侧折叠为可点击「图例说明」，右侧右对齐展示同比 / 环比 / 同期环比。
    private func footer(_ summary: OrderCalendarSummary) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                legendButton
                Spacer(minLength: AppSpacing.xs)
                trendChips(summary)
            }
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                legendButton
                trendChips(summary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .sheet(isPresented: $isShowingLegendSheet) {
            CalendarLegendSheet(viewerKind: model.viewerKind)
        }
    }

    private var legendButton: some View {
        Button {
            isShowingLegendSheet = true
        } label: {
            HStack(spacing: AppSpacing.xs) {
                Image(systemName: "info.circle")
                    .font(.system(size: 12, weight: .semibold))
                Text("图例说明")
                    .font(AppTypography.caption.weight(.medium))
            }
            .foregroundStyle(AppColor.brand)
            .frame(minHeight: AppControlSize.minimumTouchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("图例说明")
        .accessibilityHint("查看热力颜色档位说明")
    }

    private var loadingState: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            HomeSkeletonBlock(height: 64, cornerRadius: AppRadius.innerTile)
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

/// 热力图例档位条目：主界面折叠在「图例说明」按钮后，点击后在 Sheet 中展示。
private struct CalendarLegendItem: Identifiable {
    let level: CalendarHeatLevel
    let title: String
    let detail: String

    var id: String { title }
}

/// 按热力视角返回 5 档图例；运营与管理视角金额区间不同。
private func calendarLegendItems(for viewerKind: OrderCalendarViewerKind) -> [CalendarLegendItem] {
    switch viewerKind {
    case .operations:
        return [
            CalendarLegendItem(level: .none, title: "无", detail: "当日无出单"),
            CalendarLegendItem(level: .low, title: "<4万", detail: "低档"),
            CalendarLegendItem(level: .mid, title: "4万-10万", detail: "中档"),
            CalendarLegendItem(level: .high, title: ">10万", detail: "高档"),
            CalendarLegendItem(level: .gold, title: ">20万", detail: "金色档"),
        ]
    case .management:
        return [
            CalendarLegendItem(level: .none, title: "无", detail: "当日无出单"),
            CalendarLegendItem(level: .low, title: "<20万", detail: "低档"),
            CalendarLegendItem(level: .mid, title: "20万-45万", detail: "中档"),
            CalendarLegendItem(level: .high, title: ">45万", detail: "高档"),
            CalendarLegendItem(level: .gold, title: ">80万", detail: "金色档"),
        ]
    }
}

/// 热力图例说明 Sheet：展示当前视角 5 档颜色与金额区间。
private struct CalendarLegendSheet: View {
    let viewerKind: OrderCalendarViewerKind
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            AirBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    QsSheetGrabber()

                    VStack(alignment: .leading, spacing: AppSpacing.lg) {
                        HStack(alignment: .center, spacing: AppSpacing.md) {
                            Text("图例说明")
                                .font(AppTypography.pageTitle)
                                .foregroundStyle(AppColor.ink)
                                .accessibilityAddTraits(.isHeader)
                            Spacer(minLength: 0)
                            QsGlassIconButton(
                                systemImage: "xmark",
                                accessibilityLabel: "关闭"
                            ) {
                                dismiss()
                            }
                        }

                        QsContentCard(padding: AppSpacing.cardPaddingCompact) {
                            VStack(alignment: .leading, spacing: AppSpacing.md) {
                                ForEach(calendarLegendItems(for: viewerKind)) { item in
                                    legendRow(item)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(.top, AppSpacing.md)
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.bottom, AppSpacing.xl)
            }
            .scrollIndicators(.hidden)
        }
        .presentationDetents([.height(360)])
        .presentationDragIndicator(.hidden)
    }

    private func legendRow(_ item: CalendarLegendItem) -> some View {
        let style = AppHeatPalette.style(for: AppHeatLevel(item.level))
        return HStack(spacing: AppSpacing.sm) {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(style.background)
                .frame(width: 16, height: 16)
                .overlay {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(style.border, lineWidth: 1)
                }
                .accessibilityHidden(true)
            Text(item.title)
                .font(AppTypography.body)
                .foregroundStyle(AppColor.ink)
            Spacer(minLength: AppSpacing.xs)
            Text(item.detail)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
        }
        .frame(minHeight: 28)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(item.detail)，\(item.title)")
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
