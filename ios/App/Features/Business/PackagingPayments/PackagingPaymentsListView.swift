import Auth
import DesignSystem
import PurchaseOrders
import PurchaseShipments
import SwiftUI

/// 运营工作台「仓储运输 > 木架付款」列表页：状态页签、搜索、分页、凭证预览、
/// 复制付款申请与待付款金额修改。
///
/// 数据范围由服务端按会话判定；不具备 `packaging-costs:create` 时仅隐藏「改金额」，
/// 列表与复制申请仍可用。
struct PackagingPaymentsListView: View {
    let session: AppSession
    let context: AuthContext

    @Environment(\.dismiss) private var dismiss
    @State private var model: PackagingPaymentsListModel
    @State private var proofPreview: PackagingProofPreviewItem?

    init(session: AppSession, context: AuthContext) {
        self.session = session
        self.context = context
        _model = State(initialValue: PackagingPaymentsListModel(
            service: session.packagingPayments,
            costsService: session.packagingCosts,
            permissions: context.permissions,
            webBaseURL: session.configuration.webBaseURL,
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
        .sheet(isPresented: amountSheetPresented) {
            PackagingAmountEditSheet(model: model)
        }
        .sheet(item: $proofPreview) { item in
            PackagingProofPreviewSheet(
                item: item,
                imageStore: session.packagingCostImages
            )
        }
        .onDisappear {
            model.cancelNoticeTimer()
        }
    }

    private var amountSheetPresented: Binding<Bool> {
        Binding(
            get: { model.amountEditTarget != nil },
            set: { presented in
                if !presented, model.amountEditTarget != nil {
                    model.closeAmountEdit()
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
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                Text("木架付款")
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
            Text(PackagingPaymentLogic.listDescription)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var searchRow: some View {
        QsSearchField(
            "搜索货件编号、唛头、采购或销售订单编号",
            text: Binding(
                get: { model.draftKeyword },
                set: { model.updateKeyword($0) }
            ),
            onSubmit: {
                Task { await model.submitKeyword() }
            }
        )
    }

    @ViewBuilder
    private var noticeSection: some View {
        if let actionNotice = model.actionNotice {
            SalesOrderFormNotice(style: .success, message: actionNotice)
        }
    }

    private var statusTabsRow: some View {
        QsSegmentedTabs(
            options: PackagingPaymentStatusFilter.allCases.map { filter in
                QsSegmentedTabOption(
                    title: model.tabTitle(for: filter),
                    value: filter
                )
            },
            selection: Binding(
                get: { model.selectedStatus },
                set: { filter in
                    guard model.selectedStatus != filter else { return }
                    Task { await model.selectStatus(filter) }
                }
            ),
            layout: .scrollable,
            style: .brand
        )
    }

    // MARK: - 列表内容

    @ViewBuilder
    private var contentSection: some View {
        if !model.hasLoaded || (model.isInitialLoading && model.items.isEmpty) {
            QsLoadingView("正在加载木架付款记录…")
                .frame(maxWidth: .infinity)
                .padding(.top, AppSpacing.xxl)
        }
        else if model.items.isEmpty, let error = model.errorMessage {
            QsEmptyState(
                title: "木架付款列表加载失败",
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
                title: "暂无打木架费用提报",
                message: model.selectedStatus.emptyDescription,
                systemImage: "shippingbox"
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
                    PackagingPaymentCard(
                        record: record,
                        imageStore: session.packagingCostImages,
                        avatarImageStore: session.communityImages,
                        proofKinds: model.proofKinds(for: record),
                        actions: rowActions(for: record),
                        onPreview: { kind in
                            proofPreview = PackagingProofPreviewItem(
                                recordID: record.id,
                                shipmentNo: valueText(record.shipmentNo),
                                kind: kind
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

    private func rowActions(for record: PackagingPaymentRecord) -> [PurchaseOrderCardAction] {
        var actions: [PurchaseOrderCardAction] = []
        if model.canChangeAmount(record) {
            actions.append(PurchaseOrderCardAction(
                id: "amount-\(record.id)",
                title: "改金额",
                systemImage: "pencil",
                isDestructive: false
            ) {
                model.openAmountEdit(record)
            })
        }
        actions.append(PurchaseOrderCardAction(
            id: "copy-\(record.id)",
            title: "复制申请",
            systemImage: "doc.on.doc",
            isDestructive: false
        ) {
            model.copyRequest(record)
        })
        return actions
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
            Text("已经加载全部记录")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .frame(maxWidth: .infinity)
                .padding(.vertical, AppSpacing.md)
        }
    }

    private func valueText(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "—" : trimmed
    }
}
