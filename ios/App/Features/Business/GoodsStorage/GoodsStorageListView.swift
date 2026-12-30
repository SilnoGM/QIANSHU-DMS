import Auth
import DesignSystem
import ShipmentStorage
import SwiftUI

/// 运营工作台「仓储运输 > 货物寄仓」只读列表页：状态页签计数、搜索、位置/仓库筛选、
/// 卡片列表、下拉刷新与分页，以及寄仓详情抽屉与产品主图会话缓存。
struct GoodsStorageListView: View {
    let session: AppSession
    let context: AuthContext

    @Environment(\.dismiss) private var dismiss
    @State private var model: GoodsStorageListModel
    @State private var isFilterPresented = false
    @State private var detailTarget: ShipmentStorageRecord?
    @State private var claimTarget: GoodsStorageClaimTarget?
    @State private var withdrawTarget: GoodsStorageWithdrawTarget?

    init(session: AppSession, context: AuthContext) {
        self.session = session
        self.context = context
        _model = State(initialValue: GoodsStorageListModel(
            service: session.shipmentStorage,
            permissions: context.permissions,
            currentUserID: context.user.id,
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
                    if let actionError = model.actionErrorMessage {
                        SalesOrderFormNotice(style: .danger, message: actionError)
                    }
                    if let actionNotice = model.actionNotice {
                        SalesOrderFormNotice(style: .success, message: actionNotice)
                    }
                    if model.countsErrorMessage != nil {
                        QsErrorBanner(
                            "状态数量加载失败：列表仍可查看，可重试恢复计数。",
                            retryTitle: "重试",
                            onRetry: {
                                Task { await model.retryCounts() }
                            }
                        )
                    }
                    statusTabsRow
                    if model.activeFilterCount > 0 {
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
            GoodsStorageFilterSheet(model: model)
        }
        .sheet(item: $detailTarget) { record in
            GoodsStorageDetailSheet(
                record: record,
                service: session.shipmentStorage,
                avatarImageStore: session.communityImages,
                imageStore: session.shipmentStorageImages,
                onUnauthorized: {
                    session.handleSessionExpiry()
                }
            )
        }
        .sheet(item: $claimTarget) { target in
            GoodsStorageClaimSheet(
                detail: target.detail,
                storageService: session.shipmentStorage,
                salesOrderService: session.salesOrders,
                currentUserID: context.user.id,
                onUnauthorized: {
                    session.handleSessionExpiry()
                },
                onSubmitted: { message in
                    claimTarget = nil
                    model.showActionNotice(message)
                    Task { await model.refresh() }
                }
            )
        }
        .confirmationDialog(
            "确认撤回调货申请？",
            isPresented: withdrawDialogPresented,
            titleVisibility: .visible,
            presenting: withdrawTarget
        ) { target in
            Button("确认撤回", role: .destructive) {
                let record = target.record
                let requestID = target.requestID
                withdrawTarget = nil
                Task {
                    await model.withdrawClaim(record: record, requestID: requestID)
                }
            }
            Button("保留申请", role: .cancel) {
                withdrawTarget = nil
            }
        } message: { target in
            Text(
                "撤回后货件解除锁定，其他运营人员可以重新提交调货申请。\n货件编号：\(ShipmentStorageLogic.displayText(target.record.shipmentNo))\n目标销售单：\(target.record.claimRequest?.targetSalesOrderNo ?? "—")"
            )
        }
    }

    private var withdrawDialogPresented: Binding<Bool> {
        Binding(
            get: { withdrawTarget != nil },
            set: { presented in
                if !presented {
                    withdrawTarget = nil
                }
            }
        )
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
        let count = model.activeFilterCount
        return ZStack(alignment: .topTrailing) {
            QsGlassIconButton(
                systemImage: "slider.horizontal.3",
                accessibilityLabel: "筛选寄仓记录"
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
        .accessibilityValue(count > 0 ? "已选 \(count) 个寄仓筛选条件" : "")
    }

    private var titleSection: some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            Text("货物寄仓")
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
            "搜索货件编号、唛头、单号或客户",
            text: Binding(
                get: { model.draftKeyword },
                set: { model.updateKeyword($0) }
            ),
            onSubmit: {
                Task { await model.submitKeyword() }
            }
        )
    }

    private var statusTabsRow: some View {
        QsSegmentedTabs(
            options: ShipmentStorageLogic.statusTabs.map { tab in
                QsSegmentedTabOption(
                    title: model.tabTitle(for: tab),
                    value: tab
                )
            },
            selection: Binding(
                get: { model.selectedStatus },
                set: { tab in
                    guard model.selectedStatus != tab else { return }
                    Task { await model.selectStatus(tab) }
                }
            ),
            layout: .scrollable,
            style: .brand
        )
    }

    private var activeFilterRow: some View {
        ScrollView(.horizontal) {
            HStack(spacing: AppSpacing.sm) {
                if model.selectedScope != .all {
                    filterChip("位置：\(model.selectedScopeTitle)") {
                        Task { await model.clearScopeFilter() }
                    }
                }
                if model.selectedWarehouseValue != nil {
                    filterChip("仓库：\(model.selectedWarehouseTitle)") {
                        Task { await model.clearWarehouseFilter() }
                    }
                }
            }
            .padding(.vertical, AppSpacing.xs)
        }
        .scrollIndicators(.hidden)
    }

    private func filterChip(_ title: String, onRemove: @escaping () -> Void) -> some View {
        Button(action: onRemove) {
            HStack(spacing: AppSpacing.xs) {
                Text(title)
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
        .accessibilityLabel("移除筛选 \(title)")
    }

    // MARK: - 列表内容

    @ViewBuilder
    private var contentSection: some View {
        if !model.hasLoaded || (model.isInitialLoading && model.items.isEmpty) {
            QsLoadingView("正在加载寄仓记录…")
                .frame(maxWidth: .infinity)
                .padding(.top, AppSpacing.xxl)
        }
        else if model.items.isEmpty, let error = model.errorMessage {
            QsEmptyState(
                title: "寄仓记录加载失败",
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
            QsEmptyState(
                title: "暂无寄仓记录",
                message: ShipmentStorageLogic.emptyDescription,
                systemImage: "archivebox"
            )
            .padding(.top, AppSpacing.xl)
        }
        else {
            if let error = model.errorMessage {
                QsErrorBanner(error, onRetry: {
                    Task { await model.retryInitial() }
                })
            }

            LazyVStack(spacing: AppSpacing.sm) {
                ForEach(model.items) { record in
                    GoodsStorageCard(
                        record: record,
                        imageStore: session.shipmentStorageImages,
                        avatarImageStore: session.communityImages,
                        canRequestClaim: model.canRequestClaim,
                        canWithdrawClaim: model.canWithdrawClaim(for: record),
                        applyDisabledReason: model.claimApplyDisabledReason(for: record),
                        isClaimActionLocked: model.isClaimActionBusy,
                        busyAction: model.busyClaimAction(for: record.id),
                        onOpenDetail: {
                            detailTarget = record
                        },
                        onApply: {
                            Task {
                                if let detail = await model.prepareClaim(record: record) {
                                    claimTarget = GoodsStorageClaimTarget(detail: detail)
                                }
                            }
                        },
                        onWithdraw: { requestID in
                            withdrawTarget = GoodsStorageWithdrawTarget(
                                record: record,
                                requestID: requestID
                            )
                        }
                    )
                    .task {
                        await model.loadMoreIfNeeded(currentItem: record)
                    }
                }

                listFooter
            }
        }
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
        else if !model.hasMore, !model.items.isEmpty {
            Text("已经加载全部寄仓记录")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .frame(maxWidth: .infinity)
                .padding(.vertical, AppSpacing.md)
        }
    }
}


/// 撤回调货申请确认目标。
private struct GoodsStorageWithdrawTarget: Identifiable {
    let record: ShipmentStorageRecord
    let requestID: String

    var id: String {
        "\(record.id)|\(requestID)"
    }
}
