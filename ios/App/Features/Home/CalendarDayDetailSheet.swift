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

    var body: some View {
        ZStack {
            AirBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    header
                    detailCard
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.md)
                .padding(.bottom, AppSpacing.xxl)
            }
            .scrollIndicators(.hidden)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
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
            QsStatTile(
                "有效订单",
                value: HomeFormatting.formatOrderCount(model.selectedDaySummary.orderCount)
            )
            QsStatTile(
                "销售额",
                value: HomeFormatting.formatCalendarAmount(model.selectedDaySummary.salesAmount, compact: true)
            )
        }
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
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(orders.enumerated()), id: \.element.id) { index, order in
                    orderRow(order)
                    if index < orders.count - 1 {
                        Rectangle()
                            .fill(AppColor.hair)
                            .frame(height: 0.5)
                            .accessibilityHidden(true)
                    }
                }
            }
        }
        else {
            emptyState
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
                .foregroundStyle(AppColor.ink)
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
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            if let previousMonthComparison {
                trendRow(
                    prefix: "同比",
                    comparison: previousMonthComparison,
                    hint: previousMonthHint
                )
            }
            if let previousDayComparison {
                trendRow(
                    prefix: "环比",
                    comparison: previousDayComparison,
                    hint: previousDayHint
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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

    private func trendRow(prefix: String, comparison: ComparisonPercent, hint: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: AppSpacing.xs) {
                Text(prefix)
                    .font(AppTypography.captionSmall)
                    .foregroundStyle(AppColor.titanium2Text)
                Text(comparison.text)
                    .font(AppTypography.captionSmall.weight(.semibold).monospacedDigit())
                    .foregroundStyle(comparisonColor(comparison.direction))
            }
            Text(hint)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
        }
        .accessibilityElement(children: .combine)
    }
}
