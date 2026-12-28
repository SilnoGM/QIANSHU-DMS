import Auth
import DesignSystem
import SalesOrders
import SwiftUI

/// 销售订单列表页（待办订单与全部订单共用）：按视图模式切换状态分桶、筛选与卡片主状态。
///
/// 首期只读查询闭环：右上角筛选（角标统计已选条件），无写操作按钮；卡片整体进入压栈详情页。
/// 两个入口各自持有独立列表模型，筛选/分页/滚动状态互不干扰；401 统一交给会话失效处理。
struct SalesOrderListView: View {
    let mode: SalesOrderViewMode
    let session: AppSession
    let context: AuthContext

    @Environment(\.dismiss) private var dismiss
    @State private var model: SalesOrderListModel
    @State private var isFilterPresented = false
    @State private var selectedOrderID: String?
    @State private var createCurrency: SalesOrderCurrency?

    init(mode: SalesOrderViewMode, session: AppSession, context: AuthContext) {
        self.mode = mode
        self.session = session
        self.context = context
        _model = State(initialValue: SalesOrderListModel(
            viewMode: mode,
            service: session.salesOrders,
            onUnauthorized: { @MainActor in
                session.handleSessionExpiry()
            }
        ))
    }

    var body: some View {
        ZStack {
            AirBackground()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: AppSpacing.md) {
                    titleSection
                    searchRow

                    if !filterChips.isEmpty {
                        activeFilterRow
                    }

                    contentSection
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.sm)
                .padding(.bottom, AppSpacing.xxl)
            }
            .scrollIndicators(.hidden)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .refreshable {
                await model.refresh()
            }
        }
        .safeAreaBar(edge: .top, spacing: 0) {
            topBar
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .qsEnablesInteractivePopGesture()
        .task {
            await model.loadInitialIfNeeded()
        }
        .sheet(isPresented: $isFilterPresented) {
            SalesOrderFilterSheet(model: model)
        }
        .navigationDestination(item: $selectedOrderID) { orderID in
            SalesOrderDetailView(
                orderID: orderID,
                session: session,
                context: context,
                entryMode: mode,
                onOrderChanged: {
                    Task {
                        await model.refresh()
                    }
                }
            )
        }
        .navigationDestination(item: $createCurrency) { currency in
            SalesOrderCreateView(
                currency: currency,
                session: session,
                context: context,
                onCreated: { _ in
                    Task {
                        await model.refresh()
                    }
                }
            )
        }
    }

    // MARK: - 顶栏与标题

    private var topBar: some View {
        HStack(spacing: AppSpacing.sm) {
            QsGlassIconButton(
                systemImage: "chevron.left",
                accessibilityLabel: "返回"
            ) {
                dismiss()
            }

            Spacer(minLength: 0)

            if canCreateOrder {
                createOrderMenu
            }

            filterButton
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.vertical, AppSpacing.sm)
    }

    /// 仅全部订单入口且同时具备创建与单据权限时展示开单菜单。
    private var canCreateOrder: Bool {
        mode == .all && SalesOrderEditingSupport.canCreateOrder(permissions: context.permissions)
    }

    private var createOrderMenu: some View {
        Menu {
            Button {
                createCurrency = .twd
            } label: {
                Text("新增销售订单 · TWD")
            }
            Button {
                createCurrency = .myr
            } label: {
                Text("新增销售订单 · MYR")
            }
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(AppColor.ink)
                .frame(
                    width: AppControlSize.glassCircle,
                    height: AppControlSize.glassCircle
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .qsGlassCircle(interactive: true)
        .accessibilityLabel("新增销售订单")
    }

    private var titleSection: some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            Text(mode.title)
                .font(AppTypography.largeTitle)
                .foregroundStyle(AppColor.ink)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 0)

            if model.hasLoaded {
                Text("共 \(model.total) 条")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                    .monospacedDigit()
            }
        }
    }

    private var searchRow: some View {
        QsSearchField(
            "搜索订单编号、客户姓名或电话",
            text: Binding(
                get: { model.draftKeyword },
                set: { model.updateKeyword($0) }
            ),
            onSubmit: {
                Task {
                    await model.submitKeyword()
                }
            }
        )
    }

    private var filterButton: some View {
        let count = model.filters.activeFilterCount(for: mode)
        return ZStack(alignment: .topTrailing) {
            QsGlassIconButton(
                systemImage: "slider.horizontal.3",
                accessibilityLabel: "筛选订单"
            ) {
                isFilterPresented = true
            }

            if count > 0 {
                Text("\(count)")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(AppColor.onDestructive)
                    .frame(minWidth: 16, minHeight: 16)
                    .background(AppColor.destructive, in: Capsule())
                    .offset(x: 4, y: -4)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityValue(count > 0 ? "已选 \(count) 个筛选" : "")
    }

    // MARK: - 已选条件

    private var activeFilterRow: some View {
        ScrollView(.horizontal) {
            HStack(spacing: AppSpacing.sm) {
                ForEach(filterChips) { chip in
                    Button(action: chip.action) {
                        HStack(spacing: AppSpacing.xs) {
                            Text(chip.title)
                                .font(AppTypography.caption.weight(.medium))
                                .foregroundStyle(AppColor.ink)
                                .lineLimit(1)
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(AppColor.titanium)
                                .accessibilityHidden(true)
                        }
                        .padding(.horizontal, AppSpacing.md)
                        .frame(minHeight: AppControlSize.minimumTouchTarget)
                        .background(AppColor.surface, in: Capsule())
                        .overlay {
                            Capsule()
                                .strokeBorder(AppColor.hair, lineWidth: 0.75)
                        }
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("移除筛选 \(chip.title)")
                }
            }
            .padding(.vertical, AppSpacing.xs)
        }
        .scrollIndicators(.hidden)
    }

    private var filterChips: [SalesOrderFilterChip] {
        var chips: [SalesOrderFilterChip] = []
        let filters = model.filters
        if filters.statusSelection != .defaultSelection(for: mode) {
            chips.append(SalesOrderFilterChip(
                id: "status",
                title: "状态：\(filters.statusSelection.title(in: mode))"
            ) {
                Task {
                    await model.removeStatusFilter()
                }
            })
        }
        if let currency = filters.currency {
            chips.append(SalesOrderFilterChip(id: "currency", title: "币种：\(currency.rawValue)") {
                Task {
                    await model.removeCurrencyFilter()
                }
            })
        }
        if let issuer = filters.issuer {
            chips.append(SalesOrderFilterChip(id: "issuer", title: "出单人：\(issuer.title)") {
                Task {
                    await model.removeIssuerFilter()
                }
            })
        }
        if mode == .all, let paymentStatus = filters.paymentStatus {
            chips.append(SalesOrderFilterChip(id: "payment", title: "付款：\(paymentStatus.title)") {
                Task {
                    await model.removePaymentStatusFilter()
                }
            })
        }
        if let dateTitle = dateRangeChipTitle(from: filters.dateFrom, to: filters.dateTo) {
            chips.append(SalesOrderFilterChip(id: "date", title: "日期：\(dateTitle)") {
                Task {
                    await model.removeDateRangeFilter()
                }
            })
        }
        return chips
    }

    private func dateRangeChipTitle(from: String?, to: String?) -> String? {
        switch (from, to) {
        case let (from?, to?):
            return "\(SalesOrdersFormatting.formatShortOrderDate(from))–\(SalesOrdersFormatting.formatShortOrderDate(to))"
        case let (from?, nil):
            return "\(SalesOrdersFormatting.formatShortOrderDate(from)) 起"
        case let (nil, to?):
            return "至 \(SalesOrdersFormatting.formatShortOrderDate(to))"
        default:
            return nil
        }
    }

    // MARK: - 列表内容

    @ViewBuilder
    private var contentSection: some View {
        if !model.hasLoaded || (model.isInitialLoading && model.items.isEmpty) {
            QsLoadingView("正在加载销售订单…")
                .frame(maxWidth: .infinity)
                .padding(.top, AppSpacing.xxl)
        }
        else if model.items.isEmpty, let error = model.errorMessage {
            QsEmptyState(
                title: "订单列表加载失败",
                message: error,
                systemImage: "exclamationmark.triangle",
                actionTitle: "重试",
                action: {
                    Task {
                        await model.retryInitial()
                    }
                }
            )
            .padding(.top, AppSpacing.xl)
        }
        else if model.items.isEmpty {
            emptyState
        }
        else {
            if let error = model.errorMessage {
                QsErrorBanner(error, onRetry: {
                    Task {
                        await model.retryInitial()
                    }
                })
            }

            LazyVStack(spacing: AppSpacing.sm) {
                ForEach(model.items) { item in
                    SalesOrderCard(
                        item: item,
                        viewMode: mode,
                        imageStore: session.salesOrderImages
                    ) {
                        selectedOrderID = item.id
                    }
                    .task {
                        await model.loadMoreIfNeeded(currentItem: item)
                    }
                }

                listFooter
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: AppSpacing.md) {
            QsEmptyState(
                title: "没有找到销售订单",
                message: model.filters.hasAnyFilter(for: mode)
                    ? "试试调整关键词或筛选条件"
                    : mode.emptyDescription,
                systemImage: "doc.text"
            )

            if model.filters.hasAnyFilter(for: mode) {
                Button("重置筛选") {
                    Task {
                        await model.resetAllFilters()
                    }
                }
                .font(AppTypography.secondary.weight(.semibold))
                .foregroundStyle(AppColor.brand)
                .frame(minWidth: 120, minHeight: AppControlSize.minimumTouchTarget)
                .contentShape(Rectangle())
                .buttonStyle(.plain)
            }
        }
        .padding(.top, AppSpacing.xl)
    }

    @ViewBuilder
    private var listFooter: some View {
        if model.isLoadingMore {
            HStack(spacing: AppSpacing.sm) {
                ProgressView()
                    .controlSize(.small)
                    .tint(AppColor.titanium)
                Text("加载更多…")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, AppSpacing.md)
        }
        else if let message = model.loadMoreErrorMessage {
            QsErrorBanner(message, onRetry: {
                Task {
                    await model.retryLoadMore()
                }
            })
        }
        else if !model.hasMore {
            Text("已经加载全部订单")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .frame(maxWidth: .infinity)
                .padding(.vertical, AppSpacing.md)
        }
    }
}

private struct SalesOrderFilterChip: Identifiable {
    let id: String
    let title: String
    let action: () -> Void
}
