import Auth
import DesignSystem
import PurchaseOrders
import PurchaseShipments
import SwiftUI

/// 到仓货件列表页：待到仓 / 已到仓双视图、仓库筛选与计数、搜索、分页与货件详情入口。
///
/// 已到仓行按仓库白名单与权限提供「复制出货信息」「木架提报」「发海快」动作；
/// 写操作完成后刷新当前列表与计数，并展示短暂成功提示。
struct WarehouseArrivalsListView: View {
    let session: AppSession
    let context: AuthContext

    @Environment(\.dismiss) private var dismiss
    @State private var model: WarehouseArrivalsListModel
    @State private var selectedShipmentID: String?
    @State private var shippingInfoTarget: ShipmentListItem?
    @State private var packagingTarget: ShipmentListItem?
    @State private var seaExpressTarget: ShipmentListItem?
    @State private var actionNotice: String?
    @State private var noticeDismissTask: Task<Void, Never>?
    @State private var isFilterPresented = false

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
                    if let actionNotice {
                        SalesOrderFormNotice(style: .success, message: actionNotice)
                    }
                    statusTabsRow
                    if model.selectedWarehouseValue != nil {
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
            WarehouseArrivalFilterSheet(model: model)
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
        .sheet(item: $packagingTarget) { shipment in
            PackagingCostSheet(
                target: PackagingCostTarget(shipment: shipment),
                service: session.packagingCosts,
                webBaseURL: session.configuration.webBaseURL,
                avatarImageStore: session.communityImages,
                onUnauthorized: {
                    session.handleSessionExpiry()
                },
                onSubmitted: { message in
                    showActionNotice(message)
                    Task { await model.refresh() }
                }
            )
        }
        .sheet(item: $seaExpressTarget) { shipment in
            SeaExpressDispatchSheet(
                shipment: shipment,
                service: session.seaExpressDispatch,
                onUnauthorized: {
                    session.handleSessionExpiry()
                },
                onSubmitted: { message in
                    showActionNotice(message)
                    Task { await model.refresh() }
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
        .onDisappear {
            noticeDismissTask?.cancel()
        }
    }

    private func showActionNotice(_ message: String) {
        noticeDismissTask?.cancel()
        actionNotice = message
        noticeDismissTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            if actionNotice == message {
                actionNotice = nil
            }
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

    private var filterButton: some View {
        let count = model.selectedWarehouseValue == nil ? 0 : 1
        return ZStack(alignment: .topTrailing) {
            QsGlassIconButton(
                systemImage: "slider.horizontal.3",
                accessibilityLabel: "筛选仓库"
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
        .accessibilityValue(count > 0 ? "已选 \(count) 个仓库筛选" : "")
    }

    private var activeFilterRow: some View {
        ScrollView(.horizontal) {
            HStack(spacing: AppSpacing.sm) {
                Button {
                    Task { await model.selectWarehouse(nil) }
                } label: {
                    HStack(spacing: AppSpacing.xs) {
                        Text("仓库：\(model.selectedWarehouseTitle)")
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
                .accessibilityLabel("移除筛选 仓库：\(model.selectedWarehouseTitle)")
            }
            .padding(.vertical, AppSpacing.xs)
        }
        .scrollIndicators(.hidden)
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

    // MARK: - 列表内容

    private func rowActions(for item: ShipmentListItem) -> [PurchaseOrderCardAction] {
        guard model.selectedView == .warehouseReceived,
              item.viewStatus == .warehouseReceived
        else {
            return []
        }
        var actions: [PurchaseOrderCardAction] = []
        if ShipmentLogic.canShowShippingInfo(row: item, permissions: context.permissions) {
            actions.append(PurchaseOrderCardAction(
                id: "shipping-info-\(item.id)",
                title: "复制出货信息",
                systemImage: "doc.on.doc",
                isDestructive: false
            ) {
                shippingInfoTarget = item
            })
        }
        if PackagingCostLogic.canShowPackagingAction(
            row: item,
            view: model.selectedView,
            permissions: context.permissions
        ) {
            actions.append(PurchaseOrderCardAction(
                id: "packaging-cost-\(item.id)",
                title: "木架提报",
                systemImage: "hammer",
                isDestructive: false
            ) {
                packagingTarget = item
            })
        }
        if SeaExpressDispatchLogic.canShowDispatchAction(
            row: item,
            view: model.selectedView,
            permissions: context.permissions
        ) {
            actions.append(PurchaseOrderCardAction(
                id: "sea-express-\(item.id)",
                title: "发海快",
                systemImage: "paperplane",
                isDestructive: false
            ) {
                seaExpressTarget = item
            })
        }
        return actions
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
