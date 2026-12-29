import Auth
import DesignSystem
import PurchaseOrders
import SwiftUI

/// 采购订单列表页（待办采购与全部采购共用）：首期只读查询闭环。
///
/// 状态选择收进筛选 Sheet；顶部只保留返回与筛选按钮，不展示新增或行内写操作。
/// 两个入口各自持有独立模型，筛选/分页/滚动状态互不干扰；401 交由会话失效处理。
struct PurchaseOrderListView: View {
    let mode: PurchaseOrderViewMode
    let session: AppSession
    let context: AuthContext

    @Environment(\.dismiss) private var dismiss
    @State private var model: PurchaseOrderListModel
    @State private var isFilterPresented = false
    @State private var selectedOrderID: String?

    init(mode: PurchaseOrderViewMode, session: AppSession, context: AuthContext) {
        self.mode = mode
        self.session = session
        self.context = context
        let service = session.purchaseOrders
        _model = State(initialValue: PurchaseOrderListModel(
            viewMode: mode,
            service: service,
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
            PurchaseOrderFilterSheet(model: model)
        }
        .navigationDestination(item: $selectedOrderID) { orderID in
            PurchaseOrderDetailView(
                orderID: orderID,
                session: session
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

            filterButton
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.vertical, AppSpacing.sm)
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
            "搜索采购单号、销售单号、客户名或采购唛头",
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
                accessibilityLabel: "筛选采购单"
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

    private var filterChips: [PurchaseOrderFilterChip] {
        var chips: [PurchaseOrderFilterChip] = []
        let filters = model.filters
        if filters.statusSelection != .defaultSelection(for: mode) {
            chips.append(PurchaseOrderFilterChip(
                id: "status",
                title: "状态：\(filters.statusSelection.title(in: mode))"
            ) {
                Task { await model.removeStatusFilter() }
            })
        }
        if let supplier = filters.supplier {
            chips.append(PurchaseOrderFilterChip(id: "supplier", title: "供应商：\(supplier.label)") {
                Task { await model.removeSupplierFilter() }
            })
        }
        if let purchaseType = filters.purchaseType {
            chips.append(PurchaseOrderFilterChip(id: "purchaseType", title: "类型：\(purchaseType.title)") {
                Task { await model.removePurchaseTypeFilter() }
            })
        }
        if let fulfillmentStatus = filters.fulfillmentStatus {
            chips.append(PurchaseOrderFilterChip(id: "fulfillment", title: "履约：\(fulfillmentStatus.title)") {
                Task { await model.removeFulfillmentFilter() }
            })
        }
        if let paymentStatus = filters.paymentStatus {
            chips.append(PurchaseOrderFilterChip(id: "payment", title: "付款：\(paymentStatus.title)") {
                Task { await model.removePaymentStatusFilter() }
            })
        }
        if let dateTitle = dateRangeChipTitle(from: filters.orderDateFrom, to: filters.orderDateTo) {
            chips.append(PurchaseOrderFilterChip(id: "date", title: "日期：\(dateTitle)") {
                Task { await model.removeDateRangeFilter() }
            })
        }
        return chips
    }

    private func dateRangeChipTitle(from: String?, to: String?) -> String? {
        switch (from, to) {
        case let (from?, to?):
            return "\(PurchaseOrdersFormatting.formatShortOrderDate(from))–\(PurchaseOrdersFormatting.formatShortOrderDate(to))"
        case let (from?, nil):
            return "\(PurchaseOrdersFormatting.formatShortOrderDate(from)) 起"
        case let (nil, to?):
            return "至 \(PurchaseOrdersFormatting.formatShortOrderDate(to))"
        default:
            return nil
        }
    }

    // MARK: - 列表内容

    @ViewBuilder
    private var contentSection: some View {
        if !model.hasLoaded || (model.isInitialLoading && model.items.isEmpty) {
            QsLoadingView("正在加载采购订单…")
                .frame(maxWidth: .infinity)
                .padding(.top, AppSpacing.xxl)
        }
        else if model.items.isEmpty, let error = model.errorMessage {
            QsEmptyState(
                title: "采购订单列表加载失败",
                message: error,
                systemImage: "exclamationmark.triangle",
                actionTitle: "重试",
                action: {
                    Task { await model.retryInitial() }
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
                    Task { await model.retryInitial() }
                })
            }

            LazyVStack(spacing: AppSpacing.sm) {
                ForEach(model.items) { item in
                    PurchaseOrderCard(
                        item: item,
                        imageStore: session.purchaseOrderImages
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
                title: "没有找到采购订单",
                message: model.filters.hasAnyFilter(for: mode)
                    ? "试试调整关键词或筛选条件"
                    : mode.emptyDescription,
                systemImage: "cart"
            )

            if model.filters.hasAnyFilter(for: mode) {
                Button("重置筛选") {
                    Task { await model.resetAllFilters() }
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
                Task { await model.retryLoadMore() }
            })
        }
        else if !model.hasMore {
            Text("已经加载全部采购单")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .frame(maxWidth: .infinity)
                .padding(.vertical, AppSpacing.md)
        }
    }
}

private struct PurchaseOrderFilterChip: Identifiable {
    let id: String
    let title: String
    let action: () -> Void
}
