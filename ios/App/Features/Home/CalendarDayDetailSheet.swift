import DesignSystem
import Home
import SwiftUI

/// 出单日历选中日明细 Sheet：日期/星期/今天、有效订单与销售额、订单列表与日级涨跌。
///
/// 无 hover 环境，日级涨跌把「较上月同日」「较前一日」直接作为可见提示展示；
/// 明细加载或失败只影响 Sheet 内容，月历卡片保持原样。
struct CalendarDayDetailSheet: View {
    let model: OrderCalendarModel
    let imageStore: CommunityImageStore

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var contentHeight: CGFloat = 430

    /// 订单超过该行数时列表内部滚动，保持 Sheet 高度可控且底部涨跌始终可见。
    private static let maxVisibleOrderRows = 8

    /// Sheet 高度贴合实际内容，避免订单少时出现大面积空白。
    private var detentHeight: CGFloat {
        min(contentHeight, 780)
    }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                ZStack {
                    AirBackground()
                    ScrollView {
                        sheetContent
                    }
                    .scrollIndicators(.hidden)
                }
            }
            else {
                ZStack(alignment: .top) {
                    AirBackground()
                    sheetContent
                        .onGeometryChange(for: CGFloat.self) { proxy in
                            proxy.size.height
                        } action: { newValue in
                            if abs(newValue - contentHeight) > 0.5 {
                                contentHeight = newValue
                            }
                        }
                }
            }
        }
        .presentationDetents(
            dynamicTypeSize.isAccessibilitySize
                ? Set([.large])
                : Set([.height(detentHeight)])
        )
        .presentationDragIndicator(.hidden)
    }

    private var sheetContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            QsSheetGrabber()

            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                header
                detailCard
            }
            .padding(.top, AppSpacing.md)
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        // 底部留少量呼吸感即可，其余高度由底部安全区垫开，避免内容下方出现大段空白。
        .padding(.bottom, AppSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            Text(model.selectedDate)
                .font(AppTypography.sectionTitle)
                .foregroundStyle(AppColor.ink)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            if let weekday = HomeCalendarLogic.weekdayLabel(forDayKey: model.selectedDate) {
                Text("周\(weekday)")
                    .font(AppTypography.secondary)
                    .foregroundStyle(AppColor.titanium)
            }

            if model.isSelectedToday {
                QsStatusTag("今天", tone: .success)
            }

            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private var detailCard: some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                metrics
                Rectangle()
                    .fill(AppColor.hair)
                    .frame(height: 0.5)
                ordersSection
                if hasTrends {
                    Rectangle()
                        .fill(AppColor.hair)
                        .frame(height: 0.5)
                    trendsFooter
                }
            }
        }
    }

    private var metrics: some View {
        HStack(spacing: AppSpacing.sm) {
            metricTile(
                "有效订单",
                value: HomeFormatting.formatOrderCount(model.selectedDaySummary.orderCount)
            )
            metricTile(
                "销售额",
                value: HomeFormatting.formatCalendarAmount(model.selectedDaySummary.salesAmount, compact: true)
            )
        }
    }

    /// 明细指标块：数值字号放大到 22pt 等宽半粗，作为弹窗内的核心数字突出显示。
    private func metricTile(_ title: String, value: String) -> some View {
        QsInnerTile(padding: AppSpacing.md, cornerRadius: AppRadius.innerTile) {
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text(title)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                    .lineLimit(1)
                Text(value)
                    .font(AppTypography.pageTitle.monospacedDigit())
                    .foregroundStyle(AppColor.ink)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title) \(value)")
    }

    @ViewBuilder
    private var ordersSection: some View {
        if model.isDetailLoading {
            HStack(spacing: AppSpacing.sm) {
                ProgressView()
                    .controlSize(.small)
                    .tint(AppColor.brand)
                Text("加载中…")
                    .font(AppTypography.secondary)
                    .foregroundStyle(AppColor.titanium)
            }
            .frame(maxWidth: .infinity, minHeight: 80)
            .accessibilityElement(children: .combine)
        }
        else if let error = model.detailError {
            QsErrorBanner(error, onRetry: {
                model.retryDetail()
            })
        }
        else if let orders = model.calendar?.orders, !orders.isEmpty {
            if orders.count > Self.maxVisibleOrderRows {
                ScrollView {
                    orderRows(orders)
                }
                .scrollIndicators(.hidden)
                .frame(height: CGFloat(Self.maxVisibleOrderRows) * 52)
            }
            else {
                orderRows(orders)
            }
        }
        else {
            emptyState
        }
    }

    private func orderRows(_ orders: [OrderCalendarOrder]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(orders.enumerated()), id: \.element.id) { index, order in
                orderRow(order)
                if index < orders.count - 1 {
                    Rectangle()
                        .fill(AppColor.hair)
                        .frame(height: 0.5)
                        .padding(.leading, 44)
                        .accessibilityHidden(true)
                }
            }
        }
    }

    private func orderRow(_ order: OrderCalendarOrder) -> some View {
        HStack(alignment: .center, spacing: AppSpacing.sm) {
            HomeRemoteAvatarView(
                displayName: order.issuerName,
                avatarUrl: order.issuerAvatarUrl,
                imageStore: imageStore,
                size: 36
            )

            VStack(alignment: .leading, spacing: 2) {
                Text(order.issuerName)
                    .font(AppTypography.secondary.weight(.semibold))
                    .foregroundStyle(AppColor.ink)
                    .lineLimit(1)
                Text("\(HomeFormatting.formatShanghaiTime(order.occurredAt)) · \(HomeFormatting.truncateCustomerName(order.customerName))")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                    .lineLimit(1)
            }

            Spacer(minLength: AppSpacing.xs)

            Text(HomeFormatting.formatCalendarAmount(order.amount, compact: false))
                .font(AppTypography.data.weight(.semibold))
                .foregroundStyle(order.amount > 0 ? AppColor.ink : AppColor.titanium2Text)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .layoutPriority(1)
        }
        .padding(.vertical, AppSpacing.sm)
        .accessibilityElement(children: .combine)
    }

    private var emptyState: some View {
        VStack(spacing: AppSpacing.xs) {
            Image(systemName: "doc.text")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(AppColor.titanium2)
                .frame(width: 44, height: 44)
                .background(AppColor.tile, in: Circle())
                .accessibilityHidden(true)
            Text("当日暂无出单记录")
                .font(AppTypography.secondary)
                .foregroundStyle(AppColor.titanium)
            Text("切换日期查看其他出单记录")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, AppSpacing.md)
        .accessibilityElement(children: .combine)
    }

    private var previousMonthComparison: ComparisonPercent? {
        HomeFormatting.formatComparisonPercent(
            model.selectedDayComparison?.salesAmountPreviousMonthSameDayPercent
        )
    }

    private var previousDayComparison: ComparisonPercent? {
        HomeFormatting.formatComparisonPercent(
            model.selectedDayComparison?.salesAmountDayOverDayPercent
        )
    }

    private var hasTrends: Bool {
        previousMonthComparison != nil || previousDayComparison != nil
    }

    private var trendsFooter: some View {
        HStack(alignment: .top, spacing: AppSpacing.sm) {
            if let previousMonthComparison {
                trendTile(
                    prefix: "同比",
                    comparison: previousMonthComparison,
                    hint: previousMonthHint
                )
            }
            if let previousDayComparison {
                trendTile(
                    prefix: "环比",
                    comparison: previousDayComparison,
                    hint: previousDayHint
                )
            }
        }
    }

    private var previousMonthHint: String {
        if let date = model.selectedDayComparison?.previousMonthSameDayDate, !date.isEmpty {
            return "较上月同日（\(date)）"
        }
        return "较上月同日"
    }

    private var previousDayHint: String {
        if let date = model.selectedDayComparison?.previousDayDate, !date.isEmpty {
            return "较前一日（\(date)）"
        }
        return "较前一日"
    }

    /// 单日对比块：与上方指标 tile 同一套两列网格，主行展示涨跌方向与幅度，下行展示对比对象日期。
    private func trendTile(prefix: String, comparison: ComparisonPercent, hint: String) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                Text(prefix)
                    .font(AppTypography.captionSmall)
                    .foregroundStyle(AppColor.titanium)
                Text(comparison.text)
                    .font(AppTypography.secondary.weight(.semibold).monospacedDigit())
                    .foregroundStyle(comparisonColor(comparison.direction))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Text(hint)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
                .lineLimit(2)
                .minimumScaleFactor(0.9)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, AppSpacing.sm)
        .padding(.vertical, AppSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            AppColor.tile,
            in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(prefix) \(comparison.text)，\(hint)")
    }
}
