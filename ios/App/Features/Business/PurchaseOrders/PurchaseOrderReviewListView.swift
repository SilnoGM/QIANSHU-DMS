import Auth
import DesignSystem
import PurchaseOrders
import SwiftUI

/// 采购审核工作台：四个审核页签、搜索、自动托管横幅、批量审核与列表快捷动作。
///
/// 待审核卡片点击或「审核」均进入审核流程页；已通过卡片可取消采购单或查看详情；
/// 已驳回/已取消只读查看详情。审核成功返回时刷新当前列表与页签计数。
struct PurchaseOrderReviewListView: View {
    let session: AppSession
    let context: AuthContext

    @Environment(\.dismiss) private var dismiss
    @State private var model: PurchaseOrderReviewListModel
    @State private var route: PurchaseOrderReviewRoute?
    @State private var writeSheet: PurchaseOrderWriteSheet?
    @State private var actionNotice: String?
    @State private var noticeDismissTask: Task<Void, Never>?
    @State private var autoReviewSetting: PurchaseAutoReviewSetting?
    @State private var autoReviewErrorMessage: String?
    @State private var isAutoReviewSheetPresented = false
    @State private var isBatchSelecting = false
    @State private var selectedBatchOrders: [String: PurchaseOrderListItem] = [:]
    @State private var batchReviewOrders: [PurchaseOrderListItem] = []
    @State private var isBatchReviewPresented = false

    init(session: AppSession, context: AuthContext) {
        self.session = session
        self.context = context
        _model = State(initialValue: PurchaseOrderReviewListModel(
            service: session.purchaseOrderReviews,
            onUnauthorized: { @MainActor in
                session.handleSessionExpiry()
            }
        ))
    }

    private var canReview: Bool {
        PurchaseOrderReviewLogic.canReview(permissions: context.permissions)
    }

    private var canManageAutoReview: Bool {
        context.permissions.contains("purchase-orders:auto-review")
    }

    private var selectedBatchIDs: Set<String> {
        Set(selectedBatchOrders.keys)
    }

    private var pageSelectableIDs: [String] {
        PurchaseOrderBatchLogic.pageSelectableIDs(
            orders: model.items,
            selectedIDs: selectedBatchIDs
        )
    }

    private var pageSelectedIDs: [String] {
        model.items.compactMap { selectedBatchOrders[$0.id] != nil ? $0.id : nil }
    }

    var body: some View {
        ZStack {
            AirBackground()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: AppSpacing.md) {
                    titleSection
                    searchRow
                    autoReviewBanner
                    tabsRow

                    if let countsErrorMessage = model.countsErrorMessage {
                        countsErrorRow(countsErrorMessage)
                    }

                    if let actionNotice {
                        SalesOrderFormNotice(style: .success, message: actionNotice)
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
                await loadAutoReviewSetting()
            }
        }
        .safeAreaBar(edge: .top, spacing: 0) {
            topBar
        }
        .safeAreaBar(edge: .bottom, spacing: 0) {
            batchBottomBar
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .qsEnablesInteractivePopGesture()
        .task {
            await model.loadInitialIfNeeded()
            await loadAutoReviewSetting()
        }
        .sheet(item: $writeSheet) { sheet in
            writeSheetView(sheet)
        }
        .sheet(isPresented: $isAutoReviewSheetPresented) {
            PurchaseOrderAutoReviewSettingSheet(
                service: session.purchaseOrderReviewExtras,
                canManage: canManageAutoReview,
                onUnauthorized: {
                    session.handleSessionExpiry()
                },
                onUpdated: { setting in
                    autoReviewSetting = setting
                    autoReviewErrorMessage = nil
                }
            )
        }
        .sheet(isPresented: $isBatchReviewPresented, onDismiss: {
            handleBatchClosed()
        }) {
            PurchaseOrderBatchReviewSheet(
                orders: batchReviewOrders,
                service: session.purchaseOrderReviews,
                onUnauthorized: {
                    session.handleSessionExpiry()
                }
            )
        }
        .navigationDestination(item: $route) { route in
            switch route {
            case .review(let orderID):
                PurchaseOrderReviewView(
                    orderID: orderID,
                    session: session,
                    context: context
                ) { message in
                    handleReviewCompleted(message)
                }
            case .detail(let orderID):
                PurchaseOrderDetailView(
                    orderID: orderID,
                    session: session,
                    context: context,
                    entryMode: .all,
                    onOrderChanged: {
                        Task { await model.refresh() }
                    }
                )
            }
        }
        .onChange(of: model.draftKeyword) { _, _ in
            if isBatchSelecting {
                exitBatchSelection()
            }
        }
        .onDisappear {
            noticeDismissTask?.cancel()
        }
    }

    // MARK: - 顶栏与标题

    private var topBar: some View {
        HStack(spacing: AppSpacing.sm) {
            if isBatchSelecting {
                compactGlassButton("取消") {
                    exitBatchSelection()
                }
                .accessibilityLabel("退出批量选择")
            }
            else {
                QsGlassIconButton(
                    systemImage: "chevron.left",
                    accessibilityLabel: "返回"
                ) {
                    dismiss()
                }
            }

            Spacer(minLength: 0)

            if isBatchSelecting {
                if let title = pageSelectionButtonTitle {
                    compactGlassButton(title) {
                        togglePageSelection()
                    }
                }
                else {
                    Text("已选满 \(PurchaseOrderBatchLogic.limit) 单")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                }
            }
            else if canReview, model.selectedView == .pendingReview, !model.items.isEmpty {
                QsGlassIconButton(
                    systemImage: "checkmark.circle",
                    accessibilityLabel: "批量审核"
                ) {
                    enterBatchSelection()
                }
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.vertical, AppSpacing.sm)
    }

    private var pageSelectionButtonTitle: String? {
        let selectable = pageSelectableIDs
        let selected = pageSelectedIDs
        if selected.isEmpty, selectable.isEmpty {
            return nil
        }
        if selected.isEmpty {
            return "全选本页（\(selectable.count)）"
        }
        if selectable.isEmpty {
            return "取消本页（\(selected.count)）"
        }
        return "全选本页（\(selectable.count)）"
    }

    private func compactGlassButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(AppTypography.caption.weight(.semibold))
                .foregroundStyle(AppColor.ink)
                .lineLimit(1)
                .padding(.horizontal, AppSpacing.md)
                .frame(minHeight: AppControlSize.minimumTouchTarget)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .qsGlassCapsule(interactive: true)
    }

    private var titleSection: some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            Text("采购审核")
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

    // MARK: - 自动托管横幅

    @ViewBuilder
    private var autoReviewBanner: some View {
        if canReview, autoReviewSetting != nil || autoReviewErrorMessage != nil {
            autoReviewBannerContent
        }
    }

    private var autoReviewBannerContent: some View {
        let setting = autoReviewSetting
        let enabled = setting?.enabled ?? false
        return QsContentCard(padding: 12, cornerRadius: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(enabled ? AppColor.brand : AppColor.titanium2)
                        .frame(width: 8, height: 8)
                        .accessibilityHidden(true)
                    Text("采购审核自动托管")
                        .font(AppTypography.caption.weight(.semibold))
                        .foregroundStyle(AppColor.ink)
                    if let setting {
                        PurchaseOrderMicroTag(
                            title: setting.enabled ? "已开启" : "未开启",
                            style: setting.enabled ? .brand : .neutral
                        )
                    }
                    Spacer(minLength: 0)
                    if canManageAutoReview {
                        Button("设置") {
                            isAutoReviewSheetPresented = true
                        }
                        .font(AppTypography.caption.weight(.semibold))
                        .foregroundStyle(AppColor.ink)
                        .padding(.horizontal, 12)
                        .frame(height: 30)
                        .background(AppColor.surface, in: Capsule())
                        .overlay {
                            Capsule()
                                .strokeBorder(AppColor.hair, lineWidth: 0.75)
                        }
                        .padding(.vertical, 7)
                        .contentShape(Rectangle())
                        .padding(.vertical, -7)
                        .buttonStyle(.plain)
                        .accessibilityLabel("采购审核自动托管设置")
                    }
                }

                if let setting {
                    Text(setting.enabled
                        ? "开启后新创建的采购单将自动派发唛头、生成图片并通过审核。"
                        : "开启后新创建的采购单将自动完成审核，失败时转人工。")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .fixedSize(horizontal: false, vertical: true)

                    if setting.enabled {
                        HStack(spacing: 4) {
                            if let lastScanAt = setting.lastScanAt {
                                Text("上次运行：\(PurchaseOrdersFormatting.formatDateTime(lastScanAt))")
                            }
                            else {
                                Text("尚未运行过扫描任务")
                            }
                            if setting.isScanStale() {
                                Text("· 扫描任务似乎未运行")
                                    .foregroundStyle(AppColor.warning)
                            }
                        }
                        .font(AppTypography.captionSmall.monospacedDigit())
                        .foregroundStyle(AppColor.titanium2Text)
                    }

                    if setting.pendingJobCount + setting.failedJobCount > 0 {
                        Text("待处理 \(setting.pendingJobCount) · 失败 \(setting.failedJobCount)")
                            .font(AppTypography.captionSmall.monospacedDigit())
                            .foregroundStyle(AppColor.titanium2Text)
                    }
                }

                if let autoReviewErrorMessage {
                    Text(autoReviewErrorMessage)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.destructive)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func loadAutoReviewSetting() async {
        guard canReview, let service = session.purchaseOrderReviewExtras else { return }
        do {
            let loaded = try await service.autoReviewSetting()
            autoReviewSetting = loaded
            autoReviewErrorMessage = nil
        }
        catch is CancellationError {
            return
        }
        catch {
            if (error as? PurchaseOrderError)?.isUnauthorized == true {
                session.handleSessionExpiry()
                return
            }
            autoReviewErrorMessage = "自动托管设置加载失败"
        }
    }

    // MARK: - 页签与计数

    private var tabsRow: some View {
        QsSegmentedTabs(
            options: PurchaseOrderReviewTab.allCases.map { view in
                QsSegmentedTabOption(
                    title: model.tabTitle(for: view),
                    value: view
                )
            },
            selection: Binding(
                get: { model.selectedView },
                set: { view in
                    guard model.selectedView != view else { return }
                    exitBatchSelection()
                    Task { await model.selectView(view) }
                }
            ),
            layout: .scrollable,
            style: .brand
        )
    }

    private func countsErrorRow(_ message: String) -> some View {
        HStack(spacing: AppSpacing.sm) {
            Image(systemName: "exclamationmark.circle")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(AppColor.warning)
                .accessibilityHidden(true)
            Text(message)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
                .lineLimit(1)
            Spacer(minLength: 0)
            Button("重试") {
                Task { await model.retryCounts() }
            }
            .font(AppTypography.caption.weight(.semibold))
            .foregroundStyle(AppColor.brand)
            .frame(minHeight: 32)
            .buttonStyle(.plain)
        }
    }

    // MARK: - 批量选择

    private func enterBatchSelection() {
        isBatchSelecting = true
        selectedBatchOrders = [:]
    }

    private func exitBatchSelection() {
        isBatchSelecting = false
        selectedBatchOrders = [:]
        batchReviewOrders = []
    }

    private func toggleSelection(_ item: PurchaseOrderListItem) {
        if selectedBatchOrders[item.id] != nil {
            selectedBatchOrders.removeValue(forKey: item.id)
            return
        }
        guard !PurchaseOrderBatchLogic.isSelectionDisabled(
            selectedIDs: selectedBatchIDs,
            orderID: item.id,
            orderStatus: item.orderStatus
        ) else {
            return
        }
        selectedBatchOrders[item.id] = item
    }

    private func togglePageSelection() {
        let selectedOnPage = pageSelectedIDs
        let selectable = pageSelectableIDs
        if !selectedOnPage.isEmpty, selectable.isEmpty {
            for id in selectedOnPage {
                selectedBatchOrders.removeValue(forKey: id)
            }
            return
        }
        for id in selectable {
            guard let item = model.items.first(where: { $0.id == id }) else { continue }
            selectedBatchOrders[id] = item
        }
    }

    private func batchSelectionState(for item: PurchaseOrderListItem) -> PurchaseOrderCardSelection? {
        guard isBatchSelecting else { return nil }
        let isSelected = selectedBatchOrders[item.id] != nil
        let isSelectable = !PurchaseOrderBatchLogic.isSelectionDisabled(
            selectedIDs: selectedBatchIDs,
            orderID: item.id,
            orderStatus: item.orderStatus
        )
        return PurchaseOrderCardSelection(
            isSelected: isSelected,
            isSelectable: isSelectable
        ) {
            toggleSelection(item)
        }
    }

    @ViewBuilder
    private var batchBottomBar: some View {
        if isBatchSelecting {
            QsSheetFooterBar {
                HStack(spacing: AppSpacing.sm) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("已选 \(selectedBatchOrders.count)/\(PurchaseOrderBatchLogic.limit) 单")
                            .font(AppTypography.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(AppColor.ink)
                        if selectedBatchOrders.count >= PurchaseOrderBatchLogic.limit {
                            Text("已达单次上限")
                                .font(AppTypography.captionSmall)
                                .foregroundStyle(AppColor.titanium)
                        }
                    }
                    Spacer(minLength: 0)
                    QsPrimaryButton(
                        "批量审核（\(selectedBatchOrders.count)/\(PurchaseOrderBatchLogic.limit)）",
                        systemImage: "list.bullet.rectangle",
                        isDisabled: selectedBatchOrders.isEmpty
                    ) {
                        batchReviewOrders = selectedBatchOrders.values.sorted {
                            $0.orderNo.localizedStandardCompare($1.orderNo) == .orderedAscending
                        }
                        isBatchReviewPresented = true
                    }
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.sm)
                .padding(.bottom, AppSpacing.sm)
            }
        }
    }

    private func handleBatchClosed() {
        exitBatchSelection()
        Task { await model.refresh() }
    }

    // MARK: - 行内动作

    private func rowActions(for item: PurchaseOrderListItem) -> [PurchaseOrderCardAction] {
        var actions: [PurchaseOrderCardAction] = []
        switch model.selectedView {
        case .pendingReview:
            if canReview {
                actions.append(PurchaseOrderCardAction(
                    id: "review-\(item.id)",
                    title: "审核",
                    systemImage: "checkmark.seal",
                    isDestructive: false
                ) {
                    route = .review(orderID: item.id)
                })
            }
        case .approved:
            if PurchaseOrdersLogic.canCancelOrder(
                item: item,
                permissions: context.permissions,
                entryMode: .all
            ) {
                actions.append(PurchaseOrderCardAction(
                    id: "cancel-\(item.id)",
                    title: "取消",
                    systemImage: "xmark.circle",
                    isDestructive: true
                ) {
                    writeSheet = .cancel(orderID: item.id, orderNo: item.orderNo)
                })
            }
        case .rejected, .cancelled:
            break
        }
        return actions
    }

    private func open(_ item: PurchaseOrderListItem) {
        if isBatchSelecting {
            toggleSelection(item)
            return
        }
        if model.selectedView == .pendingReview, canReview {
            route = .review(orderID: item.id)
        }
        else {
            route = .detail(orderID: item.id)
        }
    }

    @ViewBuilder
    private func writeSheetView(_ sheet: PurchaseOrderWriteSheet) -> some View {
        switch sheet {
        case .cancel(let orderID, let orderNo):
            PurchaseOrderCancelSheet(
                orderID: orderID,
                orderNo: orderNo,
                permissions: context.permissions,
                entryMode: .all,
                service: session.purchaseOrders,
                onUnauthorized: { @MainActor in
                    session.handleSessionExpiry()
                },
                onUpdated: { _, message in
                    handleReviewCompleted(message)
                },
                onRefreshRequested: {
                    await model.refresh()
                }
            )
        case .factoryShipment, .warehouseReceipt:
            EmptyView()
        }
    }

    private func handleReviewCompleted(_ message: String) {
        showActionNotice(message)
        Task { await model.refresh() }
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

    // MARK: - 列表内容

    @ViewBuilder
    private var contentSection: some View {
        if !model.hasLoaded || (model.isInitialLoading && model.items.isEmpty) {
            QsLoadingView("正在加载采购审核…")
                .frame(maxWidth: .infinity)
                .padding(.top, AppSpacing.xxl)
        }
        else if model.items.isEmpty, let error = model.errorMessage {
            QsEmptyState(
                title: "采购审核列表加载失败",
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
                        imageStore: session.purchaseOrderImages,
                        actions: isBatchSelecting ? [] : rowActions(for: item),
                        showsReviewSummary: true,
                        selection: batchSelectionState(for: item)
                    ) {
                        open(item)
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
                title: "没有找到采购单",
                message: model.hasKeyword
                    ? "试试调整搜索关键词"
                    : model.selectedView.emptyDescription,
                systemImage: "checkmark.seal"
            )

            if model.hasKeyword {
                Button("清除搜索") {
                    Task { await model.clearKeyword() }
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

/// 采购审核列表压栈路由：审核流程页或只读详情页。
private enum PurchaseOrderReviewRoute: Hashable {
    case review(orderID: String)
    case detail(orderID: String)
}
