import Auth
import DesignSystem
import OceanContainers
import SwiftUI

/// 运营工作台「仓储运输 > 海运柜次」列表页（个人页与全部柜次页共用）。
///
/// 个人页按服务端 dataScope 决定明细范围并提供「查看全部柜次」入口；
/// 全部柜次页固定 ALL、隐藏来源订单入口，仅保留柜次展开、明细详情与收件信息复制。
struct OceanContainersListView: View {
    let mode: OceanContainerListMode
    let session: AppSession
    let context: AuthContext

    @Environment(\.dismiss) private var dismiss
    @State private var model: OceanContainersListModel
    @State private var showAllContainers = false
    @State private var navigationTarget: OceanContainerNavigationTarget?
    @State private var changeTarget: OceanContainerChangeTarget?
    @State private var packagingTarget: OceanContainerPackagingTarget?
    @State private var actionNotice: String?
    @State private var noticeDismissTask: Task<Void, Never>?

    init(mode: OceanContainerListMode, session: AppSession, context: AuthContext) {
        self.mode = mode
        self.session = session
        self.context = context
        _model = State(initialValue: OceanContainersListModel(
            mode: mode,
            service: session.oceanContainers,
            permissions: context.permissions,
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
                    if let error = model.actionErrorMessage {
                        SalesOrderFormNotice(style: .danger, message: error)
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
        .sheet(isPresented: drawerPresented) {
            OceanContainerLineDetailSheet(model: model)
        }
        .sheet(item: $changeTarget) { target in
            OceanContainerChangeSheet(
                target: target,
                service: session.oceanContainers,
                onUnauthorized: {
                    session.handleSessionExpiry()
                },
                onClosed: { latestLine, toast in
                    changeTarget = nil
                    if let toast {
                        showActionNotice(toast)
                    }
                    guard latestLine != nil else { return }
                    Task {
                        await model.refreshContainerDetails(containerID: target.containerID)
                    }
                }
            )
        }
        .sheet(item: $packagingTarget) { wrapper in
            PackagingCostSheet(
                target: wrapper.target,
                service: session.packagingCosts,
                webBaseURL: session.configuration.webBaseURL,
                avatarImageStore: session.communityImages,
                onUnauthorized: {
                    session.handleSessionExpiry()
                },
                onSubmitted: { message in
                    showActionNotice(message)
                }
            )
        }
        .navigationDestination(isPresented: $showAllContainers) {
            OceanContainersListView(mode: .all, session: session, context: context)
        }
        .navigationDestination(item: $navigationTarget) { target in
            switch target {
            case .sales(let orderID):
                SalesOrderDetailView(
                    orderID: orderID,
                    session: session,
                    context: context,
                    entryMode: .all
                )
            case .purchase(let orderID):
                PurchaseOrderDetailView(
                    orderID: orderID,
                    session: session,
                    context: context,
                    entryMode: .all
                )
            }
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

    private var drawerPresented: Binding<Bool> {
        Binding(
            get: { model.drawerTarget != nil },
            set: { presented in
                if !presented, model.drawerTarget != nil {
                    model.closeLineDetail()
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
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.vertical, AppSpacing.sm)
    }

    private var titleSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                Text(mode == .all ? "全部海运柜次" : "海运柜次")
                    .font(AppTypography.largeTitle)
                    .foregroundStyle(AppColor.ink)
                    .accessibilityAddTraits(.isHeader)

                Spacer(minLength: 0)

                if model.hasLoaded {
                    Text("共 \(model.total) 个柜次")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .monospacedDigit()
                }
            }
            Text(mode == .all
                ? "查看所有柜次与柜内全部装柜明细；柜次以标签标识本人/他人，本人明细行以浅绿底色标识，非本人明细也可查看装柜资料。"
                : "按数据范围查看海运柜次，展开查看装柜明细。")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
                .fixedSize(horizontal: false, vertical: true)
            if mode == .personal {
                HStack {
                    Spacer(minLength: 0)
                    Button {
                        showAllContainers = true
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "list.bullet")
                                .font(.system(size: 12, weight: .medium))
                            Text("查看全部柜次")
                                .font(AppTypography.caption.weight(.semibold))
                        }
                        .foregroundStyle(AppColor.brand)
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
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("查看全部柜次")
                }
            }
        }
    }

    private var searchRow: some View {
        QsSearchField(
            "搜索柜次名称、编号或收件人姓名",
            text: Binding(
                get: { model.draftKeyword },
                set: { model.updateKeyword($0) }
            ),
            onSubmit: {
                Task { await model.submitKeyword() }
            }
        )
    }

    // MARK: - 列表内容

    @ViewBuilder
    private var contentSection: some View {
        if !model.hasLoaded || (model.isInitialLoading && model.rows.isEmpty) {
            QsLoadingView("正在加载柜次…")
                .frame(maxWidth: .infinity)
                .padding(.top, AppSpacing.xxl)
        }
        else if model.rows.isEmpty, let error = model.errorMessage {
            QsEmptyState(
                title: "柜次加载失败",
                message: error,
                systemImage: "exclamationmark.triangle",
                actionTitle: "重试",
                action: {
                    Task { await model.retryInitial() }
                }
            )
            .padding(.top, AppSpacing.xl)
        }
        else if model.rows.isEmpty {
            emptyState
        }
        else {
            if let error = model.errorMessage {
                QsErrorBanner(error, onRetry: {
                    Task { await model.retryInitial() }
                })
            }

            LazyVStack(spacing: AppSpacing.sm) {
                ForEach(model.rows) { container in
                    OceanContainerCard(
                        container: container,
                        model: model,
                        isExpanded: model.isExpanded(container.id),
                        detail: model.detailState(for: container.id),
                        onToggle: {
                            Task { await model.toggleExpanded(container) }
                        },
                        onRetryDetails: {
                            Task { await model.retryDetails(container) }
                        },
                        onLoadMoreDetails: {
                            Task { await model.loadMoreDetails(container) }
                        },
                        onOpenDetail: { line in
                            Task { await model.openLineDetail(container: container, line: line) }
                        },
                        onOpenSource: { line, kind in
                            openSource(container: container, line: line, kind: kind)
                        },
                        onChangeLine: { line, kind in
                            openChange(container: container, line: line, kind: kind)
                        },
                        onOpenPackaging: { line in
                            openPackaging(container: container, line: line)
                        }
                    )
                    .task {
                        await model.loadMoreIfNeeded(currentItem: container)
                    }
                }

                listFooter
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: AppSpacing.md) {
            QsEmptyState(
                title: "暂无海运柜次",
                message: model.emptyDescription,
                systemImage: "shippingbox"
            )

            if mode == .personal {
                Button("查看全部柜次") {
                    showAllContainers = true
                }
                .font(AppTypography.secondary.weight(.semibold))
                .foregroundStyle(AppColor.brand)
                .frame(minWidth: 140, minHeight: AppControlSize.minimumTouchTarget)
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
        else if !model.hasMore, !model.rows.isEmpty {
            Text("已经加载全部柜次")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .frame(maxWidth: .infinity)
                .padding(.vertical, AppSpacing.md)
        }
    }

    private func openSource(
        container: OceanContainerOverview,
        line: OceanContainerLine,
        kind: OceanContainerSourceKind
    ) {
        guard model.canOpenSource(kind: kind, line: line) else { return }
        Task {
            if let target = await model.resolveSource(
                containerID: container.id,
                line: line,
                kind: kind
            ) {
                navigationTarget = target
            }
        }
    }

    private func openChange(
        container: OceanContainerOverview,
        line: OceanContainerLine,
        kind: OceanContainerChangeKind
    ) {
        // 写接口只接受本人明细：个人页 ALL 范围下的他人行即使传入点击也必须拦住。
        guard model.canModifyLines, container.myItemCount > 0, model.isLineMine(line) else {
            return
        }
        model.closeLineDetail()
        changeTarget = OceanContainerChangeTarget(
            containerID: container.id,
            containerName: container.containerBatchName,
            lineID: line.id,
            kind: kind
        )
    }

    private func openPackaging(
        container: OceanContainerOverview,
        line: OceanContainerLine
    ) {
        guard model.canOpenPackagingReport(container: container, line: line),
              let shipmentID = OceanContainerLogic.nonEmpty(line.shipmentID)
        else {
            return
        }
        packagingTarget = OceanContainerPackagingTarget(
            containerID: container.id,
            lineID: line.id,
            target: PackagingCostTarget(
                shipmentID: shipmentID,
                shipmentNo: line.shipmentNo,
                purchaseOrderNo: line.purchaseOrderNo
            )
        )
    }
}
