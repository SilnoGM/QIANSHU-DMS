import DesignSystem
import PurchaseOrders
import SwiftUI

/// 采购订单筛选抽屉：状态（带计数）、供应商、采购类型、履约状态、付款状态与采购日期。
///
/// 沿用业务筛选抽屉规范：固定 `QsSheetGrabber + QsSheetHeader`、内容滚动、自适应高度、
/// 底部 35% 重置 + 65% 应用；重置仅作用于草稿，应用后回到列表第 1 页并刷新计数。
struct PurchaseOrderFilterSheet: View {
    let model: PurchaseOrderListModel

    @Environment(\.dismiss) private var dismiss
    @State private var statusSelection: PurchaseOrderStatusSelection
    @State private var supplier: PurchaseOrderSupplierOption?
    @State private var purchaseType: PurchaseOrderType?
    @State private var fulfillmentStatus: PurchaseOrderFulfillmentStatus?
    @State private var paymentStatus: PurchaseOrderPaymentStatus?
    @State private var dateFrom: Date?
    @State private var dateTo: Date?
    @State private var headerHeight: CGFloat = 110
    @State private var contentHeight: CGFloat = 420
    @State private var footerHeight: CGFloat = 80

    private static let maxContentHeight: CGFloat = 520
    private static let maxSheetHeight: CGFloat = 800

    init(model: PurchaseOrderListModel) {
        self.model = model
        let filters = PurchaseOrdersLogic.filterDraft(from: model.filters)
        _statusSelection = State(initialValue: filters.statusSelection)
        _supplier = State(initialValue: filters.supplier)
        _purchaseType = State(initialValue: filters.purchaseType)
        _fulfillmentStatus = State(initialValue: filters.fulfillmentStatus)
        _paymentStatus = State(initialValue: filters.paymentStatus)
        _dateFrom = State(initialValue: filters.orderDateFrom.flatMap(PurchaseOrdersFormatting.date(fromDateString:)))
        _dateTo = State(initialValue: filters.orderDateTo.flatMap(PurchaseOrdersFormatting.date(fromDateString:)))
    }

    private var visibleContentHeight: CGFloat {
        min(max(contentHeight, 1), Self.maxContentHeight)
    }

    private var sheetHeight: CGFloat {
        min(headerHeight + visibleContentHeight + footerHeight, Self.maxSheetHeight)
    }

    private var isDateRangeInvalid: Bool {
        guard let dateFrom, let dateTo else { return false }
        return PurchaseOrdersFormatting.dateString(from: dateFrom) > PurchaseOrdersFormatting.dateString(from: dateTo)
    }

    private var conditionSummary: String {
        let base = statusSelection.title(in: model.viewMode)
        var extra = 0
        if supplier != nil { extra += 1 }
        if purchaseType != nil { extra += 1 }
        if fulfillmentStatus != nil { extra += 1 }
        if paymentStatus != nil { extra += 1 }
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
                        title: "筛选采购单",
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
            await model.loadSupplierOptionsIfNeeded()
        }
    }

    // MARK: - 内容

    private var sectionsContent: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xl) {
            statusSection
            supplierSection
            purchaseTypeSection
            fulfillmentSection
            paymentSection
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
        section(model.viewMode == .pending ? "待办任务" : "订单状态") {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                QsFlowLayout(spacing: AppSpacing.sm) {
                    ForEach(model.statusOptions) { option in
                        ProductSelectableChip(
                            title: PurchaseOrdersLogic.statusOptionTitle(
                                option,
                                viewMode: model.viewMode,
                                counts: model.statusCounts
                            ),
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

    private var supplierSection: some View {
        section("供应商") {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                if model.isSupplierOptionsLoading, model.supplierOptions.isEmpty {
                    HStack(spacing: AppSpacing.xs) {
                        ProgressView()
                            .controlSize(.small)
                            .tint(AppColor.titanium)
                        Text("正在加载供应商…")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                    }
                }
                else if let error = model.supplierOptionsErrorMessage, model.supplierOptions.isEmpty {
                    retryRow(message: error) {
                        Task {
                            await model.retrySupplierOptions()
                        }
                    }
                }
                else if model.supplierOptions.isEmpty {
                    hint("暂无可选供应商")
                }
                else {
                    QsFlowLayout(spacing: AppSpacing.sm) {
                        ProductSelectableChip(title: "全部", isSelected: supplier == nil) {
                            supplier = nil
                        }
                        ForEach(model.supplierOptions) { option in
                            ProductSelectableChip(
                                title: option.title,
                                isSelected: supplier?.value == option.value
                            ) {
                                supplier = option
                            }
                        }
                    }
                }
            }
        }
    }

    private var purchaseTypeSection: some View {
        section("采购类型") {
            QsFlowLayout(spacing: AppSpacing.sm) {
                ProductSelectableChip(title: "全部", isSelected: purchaseType == nil) {
                    purchaseType = nil
                }
                ForEach(PurchaseOrderType.allCases, id: \.self) { option in
                    ProductSelectableChip(
                        title: option.title,
                        isSelected: purchaseType == option
                    ) {
                        purchaseType = option
                    }
                }
            }
        }
    }

    private var fulfillmentSection: some View {
        section("履约状态") {
            QsFlowLayout(spacing: AppSpacing.sm) {
                ProductSelectableChip(title: "全部", isSelected: fulfillmentStatus == nil) {
                    fulfillmentStatus = nil
                }
                ForEach(PurchaseOrderFulfillmentStatus.allCases, id: \.self) { option in
                    ProductSelectableChip(
                        title: option.title,
                        isSelected: fulfillmentStatus == option
                    ) {
                        fulfillmentStatus = option
                    }
                }
            }
        }
    }

    private var paymentSection: some View {
        section("付款状态") {
            QsFlowLayout(spacing: AppSpacing.sm) {
                ProductSelectableChip(title: "全部", isSelected: paymentStatus == nil) {
                    paymentStatus = nil
                }
                ForEach(PurchaseOrderPaymentStatus.allCases, id: \.self) { option in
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
        section("采购日期") {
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
                    in: ...Date(),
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
        let today = PurchaseOrdersFormatting.dateString(from: Date())
        return PurchaseOrdersFormatting.date(fromDateString: today) ?? Date()
    }

    private func resetDraft() {
        statusSelection = .defaultSelection(for: model.viewMode)
        supplier = nil
        purchaseType = nil
        fulfillmentStatus = nil
        paymentStatus = nil
        dateFrom = nil
        dateTo = nil
    }

    private func apply() {
        guard !isDateRangeInvalid else { return }
        let next = PurchaseOrdersLogic.normalizedFilter(
            PurchaseOrderFilter(
                viewMode: model.viewMode,
                keyword: model.filters.keyword,
                statusSelection: statusSelection,
                supplier: supplier,
                purchaseType: purchaseType,
                fulfillmentStatus: fulfillmentStatus,
                paymentStatus: paymentStatus,
                orderDateFrom: dateFrom.map(PurchaseOrdersFormatting.dateString(from:)),
                orderDateTo: dateTo.map(PurchaseOrdersFormatting.dateString(from:))
            ),
            for: model.viewMode
        )
        Task {
            await model.applyFilters(next)
            dismiss()
        }
    }
}
