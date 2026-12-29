import Auth
import DesignSystem
import PurchaseOrders
import PurchaseShipments
import SwiftUI

/// 到仓货件列表页：待到仓 / 已到仓双视图、仓库筛选与计数、搜索、分页与货件详情入口。
///
/// 仅提供只读能力与「复制出货信息」；木架提报、海快出货等写动作不在本期范围。
struct WarehouseArrivalsListView: View {
    let session: AppSession
    let context: AuthContext

    @Environment(\.dismiss) private var dismiss
    @State private var model: WarehouseArrivalsListModel
    @State private var selectedShipmentID: String?
    @State private var shippingInfoTarget: ShipmentListItem?

    init(session: AppSession, context: AuthContext) {
        self.session = session
        self.context = context
        _model = State(initialValue: WarehouseArrivalsListModel(
            service: session.purchaseShipments,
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
                    noticeSection
                    statusTabsRow
                    warehouseTabsRow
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
        .sheet(item: $shippingInfoTarget) { shipment in
            ShipmentShippingInfoSheet(
                shipment: shipment,
                salesOrderService: session.salesOrders,
                onUnauthorized: {
                    session.handleSessionExpiry()
                }
            )
        }
        .navigationDestination(item: $selectedShipmentID) { shipmentID in
            WarehouseArrivalDetailView(
                shipmentID: shipmentID,
                session: session,
                context: context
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

            QsGlassIconButton(
                systemImage: "arrow.clockwise",
                accessibilityLabel: "刷新到仓货件",
                isDisabled: model.isInitialLoading
            ) {
                Task { await model.refresh() }
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.vertical, AppSpacing.sm)
    }

    private var titleSection: some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            Text("到仓货件")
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
            "搜索货件编号、唛头、物流单号、客户、销售单号或产品名称",
            text: Binding(
                get: { model.draftKeyword },
                set: { model.updateKeyword($0) }
            ),
            onSubmit: {
                Task { await model.submitKeyword() }
            }
        )
    }

    // MARK: - 提示区

    @ViewBuilder
    private var noticeSection: some View {
        if model.countsErrorMessage != nil {
            QsErrorBanner(
                "视图数量加载失败：列表仍可查看，可重试恢复待到仓和已到仓数量。",
                onRetry: {
                    Task { await model.retryCounts() }
                }
            )
        }
        if model.warehouseDictionaryErrorMessage != nil {
            QsErrorBanner(
                "仓库筛选加载失败：货件列表仍可查看，可重试恢复仓库选项。",
                onRetry: {
                    Task { await model.retryWarehouseDictionary() }
                }
            )
        }
        else if model.isWarehouseDictionaryMissing {
            SalesOrderFormNotice(
                style: .info,
                message: "尚未配置目的地仓库字典，仍可查看全部仓库的货件，或按关键词筛选。"
            )
        }
    }

    // MARK: - 页签

    private var statusTabsRow: some View {
        QsSegmentedTabs(
            options: ShipmentView.allCases.map { view in
                QsSegmentedTabOption(
                    title: model.tabTitle(for: view),
                    value: view
                )
            },
            selection: Binding(
                get: { model.selectedView },
                set: { view in
                    guard model.selectedView != view else { return }
                    Task { await model.selectView(view) }
                }
            ),
            layout: .equalWidth,
            style: .brand
        )
    }

    private var warehouseTabsRow: some View {
        let options = model.warehouseOptions
        return QsSegmentedTabs(
            options: options.map { option in
                QsSegmentedTabOption(
                    title: model.warehouseTabTitle(for: option),
                    value: option.id
                )
            },
            selection: Binding(
                get: { model.selectedWarehouseValue ?? "__all__" },
                set: { selectedID in
                    guard let option = options.first(where: { $0.id == selectedID }) else { return }
                    Task { await model.selectWarehouse(option.value) }
                }
            ),
            layout: .scrollable,
            style: .light
        )
        .accessibilityLabel("目的地仓库")
    }

    // MARK: - 列表内容

    private func rowActions(for item: ShipmentListItem) -> [PurchaseOrderCardAction] {
        guard model.selectedView == .warehouseReceived,
              ShipmentLogic.canShowShippingInfo(row: item, permissions: context.permissions)
        else {
            return []
        }
        return [
            PurchaseOrderCardAction(
                id: "shipping-info-\(item.id)",
                title: "复制出货信息",
                systemImage: "doc.on.doc",
                isDestructive: false
            ) {
                shippingInfoTarget = item
            },
        ]
    }

    @ViewBuilder
    private var contentSection: some View {
        if !model.hasLoaded || (model.isInitialLoading && model.items.isEmpty) {
            QsLoadingView("正在加载到仓货件…")
                .frame(maxWidth: .infinity)
                .padding(.top, AppSpacing.xxl)
        }
        else if model.items.isEmpty, let error = model.errorMessage {
            QsEmptyState(
                title: "到仓货件列表加载失败",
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
                    WarehouseArrivalCard(
                        item: item,
                        view: model.selectedView,
                        imageStore: session.purchaseOrderImages,
                        actions: rowActions(for: item)
                    ) {
                        selectedShipmentID = item.id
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
                title: "暂无到仓货件",
                message: model.hasAnyFilter
                    ? "可调整仓库或关键词筛选"
                    : model.selectedView.emptyDescription,
                systemImage: "tray.and.arrow.down"
            )

            if model.hasAnyFilter {
                Button("清除筛选") {
                    Task { await model.clearFilters() }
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
            Text("已经加载全部货件")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .frame(maxWidth: .infinity)
                .padding(.vertical, AppSpacing.md)
        }
    }
}
