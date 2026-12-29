import Auth
import DesignSystem
import PurchaseOrders
import SwiftUI

/// 采购审核工作台：四个审核页签、搜索、列表快捷动作与审核/详情压栈入口。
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

    var body: some View {
        ZStack {
            AirBackground()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: AppSpacing.md) {
                    titleSection
                    searchRow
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
        .sheet(item: $writeSheet) { sheet in
            writeSheetView(sheet)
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
        .onDisappear {
            noticeDismissTask?.cancel()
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
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.vertical, AppSpacing.sm)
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

    // MARK: - 行内动作

    private func rowActions(for item: PurchaseOrderListItem) -> [PurchaseOrderCardAction] {
        var actions: [PurchaseOrderCardAction] = []
        switch model.selectedView {
        case .pendingReview:
            if PurchaseOrderReviewLogic.canReview(permissions: context.permissions) {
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
        if model.selectedView == .pendingReview,
           PurchaseOrderReviewLogic.canReview(permissions: context.permissions)
        {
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
                        actions: rowActions(for: item),
                        showsReviewSummary: true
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
