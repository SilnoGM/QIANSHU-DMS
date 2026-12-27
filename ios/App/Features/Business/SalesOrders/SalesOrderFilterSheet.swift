import DesignSystem
import SalesOrders
import SwiftUI

/// 销售订单筛选抽屉：状态分桶（带计数）、币种、出单人、下单日期；全部订单额外提供付款状态。
///
/// 沿用业务筛选抽屉规范：固定 `QsSheetGrabber + QsSheetHeader`、内容滚动、自适应高度、
/// 底部 35% 重置 + 65% 应用；重置仅作用于草稿，应用后回到列表第 1 页并刷新计数。
struct SalesOrderFilterSheet: View {
    let model: SalesOrderListModel

    @Environment(\.dismiss) private var dismiss
    @State private var statusSelection: SalesOrderStatusSelection
    @State private var currency: SalesOrderCurrency?
    @State private var issuer: SalesOrderIssuerOption?
    @State private var paymentStatus: SalesOrderPaymentStatus?
    @State private var dateFrom: Date?
    @State private var dateTo: Date?
    @State private var headerHeight: CGFloat = 110
    @State private var contentHeight: CGFloat = 420
    @State private var footerHeight: CGFloat = 80

    private static let maxContentHeight: CGFloat = 520
    private static let maxSheetHeight: CGFloat = 800

    init(model: SalesOrderListModel) {
        self.model = model
        let filters = SalesOrdersLogic.filterDraft(from: model.filters)
        _statusSelection = State(initialValue: filters.statusSelection)
        _currency = State(initialValue: filters.currency)
        _issuer = State(initialValue: filters.issuer)
        _paymentStatus = State(initialValue: filters.paymentStatus)
        _dateFrom = State(initialValue: filters.dateFrom.flatMap(SalesOrdersFormatting.date(fromDateString:)))
        _dateTo = State(initialValue: filters.dateTo.flatMap(SalesOrdersFormatting.date(fromDateString:)))
    }

    private var visibleContentHeight: CGFloat {
        min(max(contentHeight, 1), Self.maxContentHeight)
    }

    private var sheetHeight: CGFloat {
        min(headerHeight + visibleContentHeight + footerHeight, Self.maxSheetHeight)
    }

    private var isDateRangeInvalid: Bool {
        guard let dateFrom, let dateTo else {
            return false
        }
        return SalesOrdersFormatting.dateString(from: dateFrom) > SalesOrdersFormatting.dateString(from: dateTo)
    }

    private var conditionSummary: String {
        let base = statusSelection.title(in: model.viewMode)
        var extra = 0
        if currency != nil { extra += 1 }
        if issuer != nil { extra += 1 }
        if model.viewMode == .all, paymentStatus != nil { extra += 1 }
        if dateFrom != nil || dateTo != nil { extra += 1 }
        return extra == 0 ? "当前条件：\(base)" : "当前条件：\(base) · 另 \(extra) 项"
    }

    var body: some View {
        ZStack {
            AirBackground()

            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    QsSheetGrabber()
                    QsSheetHeader(
                        title: "筛选订单",
                        subtitle: conditionSummary
                    ) {
                        dismiss()
                    }
                }
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.height
                } action: { newValue in
                    if abs(newValue - headerHeight) > 0.5 {
                        headerHeight = newValue
                    }
                }

                ScrollView {
                    sectionsContent
                }
                .scrollIndicators(.hidden)
                .frame(height: visibleContentHeight)

                footerSection
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.height
                    } action: { newValue in
                        if abs(newValue - footerHeight) > 0.5 {
                            footerHeight = newValue
                        }
                    }
            }
        }
        .presentationDetents([.height(sheetHeight)])
        .presentationDragIndicator(.hidden)
        .task {
            await model.loadIssuerOptionsIfNeeded()
        }
    }

    // MARK: - 内容

    private var sectionsContent: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xl) {
            statusSection
            currencySection
            issuerSection
            if model.viewMode == .all {
                paymentStatusSection
            }
            dateSection
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.md)
        .padding(.bottom, AppSpacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { newValue in
            if abs(newValue - contentHeight) > 0.5 {
                contentHeight = newValue
            }
        }
    }

    private var statusSection: some View {
        section("订单状态") {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                QsFlowLayout(spacing: AppSpacing.sm) {
                    ForEach(model.statusOptions) { option in
                        ProductSelectableChip(
                            title: statusOptionTitle(option),
                            isSelected: statusSelection == option
                        ) {
                            statusSelection = option
                        }
                    }
                }

                if let error = model.statusCountsErrorMessage {
                    retryRow(message: error) {
                        Task {
                            await model.retryStatusCounts()
                        }
                    }
                }
            }
        }
    }

    private var currencySection: some View {
        section("订单币种") {
            QsFlowLayout(spacing: AppSpacing.sm) {
                ProductSelectableChip(title: "全部", isSelected: currency == nil) {
                    currency = nil
                }
                ForEach(SalesOrderCurrency.allCases) { option in
                    ProductSelectableChip(
                        title: option.title,
                        isSelected: currency == option
                    ) {
                        currency = option
                    }
                }
            }
        }
    }

    private var issuerSection: some View {
        section("出单人") {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                if model.isIssuerOptionsLoading, model.issuerOptions.isEmpty {
                    HStack(spacing: AppSpacing.xs) {
                        ProgressView()
                            .controlSize(.small)
                            .tint(AppColor.titanium)
                        Text("正在加载出单人…")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                    }
                }
                else if let error = model.issuerOptionsErrorMessage, model.issuerOptions.isEmpty {
                    retryRow(message: error) {
                        Task {
                            await model.retryIssuerOptions()
                        }
                    }
                }
                else if model.issuerOptions.isEmpty {
                    hint("暂无可选出单人")
                }
                else {
                    QsFlowLayout(spacing: AppSpacing.sm) {
                        ProductSelectableChip(title: "全部", isSelected: issuer == nil) {
                            issuer = nil
                        }
                        ForEach(model.issuerOptions) { option in
                            ProductSelectableChip(
                                title: option.title,
                                isSelected: issuer?.id == option.id
                            ) {
                                issuer = option
                            }
                        }
                    }
                }
            }
        }
    }

    private var paymentStatusSection: some View {
        section("付款状态") {
            QsFlowLayout(spacing: AppSpacing.sm) {
                ProductSelectableChip(title: "全部", isSelected: paymentStatus == nil) {
                    paymentStatus = nil
                }
                ForEach(SalesOrderPaymentStatus.allCases, id: \.self) { option in
                    ProductSelectableChip(
                        title: option.title,
                        isSelected: paymentStatus == option
                    ) {
                        paymentStatus = option
                    }
                }
            }
        }
    }

    private var dateSection: some View {
        section("下单日期") {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                VStack(spacing: 0) {
                    dateRow("开始日期", date: $dateFrom)
                    hairline
                    dateRow("结束日期", date: $dateTo)
                }
                .padding(.horizontal, AppSpacing.md)
                .background(
                    AppColor.surface,
                    in: RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous)
                        .strokeBorder(AppColor.hair, lineWidth: 0.75)
                }

                if isDateRangeInvalid {
                    QsInlineError("开始日期不能晚于结束日期")
                }
            }
        }
    }

    private var footerSection: some View {
        QsSheetFooter {
            QsSecondaryButton("重置", systemImage: "arrow.counterclockwise") {
                resetDraft()
            }
        } trailing: {
            QsPrimaryButton("应用筛选", isDisabled: isDateRangeInvalid) {
                apply()
            }
        }
    }

    // MARK: - 组件

    private func section<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text(title)
                .font(AppTypography.secondary.weight(.semibold))
                .foregroundStyle(AppColor.ink)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func dateRow(_ title: String, date: Binding<Date?>) -> some View {
        HStack(spacing: AppSpacing.sm) {
            Text(title)
                .font(AppTypography.secondary)
                .foregroundStyle(AppColor.ink)

            Spacer(minLength: 0)

            if let value = date.wrappedValue {
                DatePicker(
                    "",
                    selection: Binding(
                        get: { value },
                        set: { newValue in
                            date.wrappedValue = newValue
                        }
                    ),
                    displayedComponents: .date
                )
                .labelsHidden()
                .datePickerStyle(.compact)
                .environment(\.locale, Locale(identifier: "zh_CN"))

                Button {
                    date.wrappedValue = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 17))
                        .foregroundStyle(AppColor.titanium2)
                        .frame(
                            width: AppControlSize.minimumTouchTarget,
                            height: AppControlSize.minimumTouchTarget
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("清除\(title)")
            }
            else {
                Button {
                    date.wrappedValue = defaultDate()
                } label: {
                    Text("不限")
                        .font(AppTypography.secondary.weight(.medium))
                        .foregroundStyle(AppColor.brand)
                        .padding(.horizontal, AppSpacing.sm)
                        .frame(minHeight: AppControlSize.minimumTouchTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("选择\(title)")
            }
        }
        .frame(minHeight: 48)
    }

    private var hairline: some View {
        Rectangle()
            .fill(AppColor.hair)
            .frame(height: 0.5)
    }

    private func statusOptionTitle(_ option: SalesOrderStatusSelection) -> String {
        guard let counts = model.statusCounts else {
            return option.title(in: model.viewMode)
        }
        return "\(option.title(in: model.viewMode)) \(counts.count(for: option))"
    }

    private func retryRow(message: String, onRetry: @escaping () -> Void) -> some View {
        HStack(spacing: AppSpacing.xs) {
            Text(message)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.destructive)
                .lineLimit(2)
            Spacer(minLength: 0)
            Button("重试", action: onRetry)
                .font(AppTypography.caption.weight(.semibold))
                .foregroundStyle(AppColor.brand)
                .frame(minHeight: AppControlSize.minimumTouchTarget)
                .buttonStyle(.plain)
        }
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(AppTypography.caption)
            .foregroundStyle(AppColor.titanium2Text)
            .padding(.horizontal, AppSpacing.md)
            .padding(.vertical, AppSpacing.sm)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                AppColor.tile,
                in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
            )
    }

    // MARK: - 操作

    private func defaultDate() -> Date {
        let today = SalesOrdersFormatting.dateString(from: Date())
        return SalesOrdersFormatting.date(fromDateString: today) ?? Date()
    }

    private func resetDraft() {
        statusSelection = .defaultSelection(for: model.viewMode)
        currency = nil
        issuer = nil
        paymentStatus = nil
        dateFrom = nil
        dateTo = nil
    }

    private func apply() {
        guard !isDateRangeInvalid else {
            return
        }
        let next = SalesOrdersLogic.normalizedFilter(
            SalesOrderFilter(
                viewMode: model.viewMode,
                keyword: model.filters.keyword,
                statusSelection: statusSelection,
                currency: currency,
                issuer: issuer,
                paymentStatus: model.viewMode == .all ? paymentStatus : nil,
                dateFrom: dateFrom.map(SalesOrdersFormatting.dateString(from:)),
                dateTo: dateTo.map(SalesOrdersFormatting.dateString(from:))
            ),
            for: model.viewMode
        )
        Task {
            await model.applyFilters(next)
            dismiss()
        }
    }
}
