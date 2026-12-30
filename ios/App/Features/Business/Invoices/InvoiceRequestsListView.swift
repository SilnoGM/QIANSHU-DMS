import Auth
import DesignSystem
import InvoiceRequests
import SwiftUI

/// 开票记录列表页（运营工作台 · 发票管理）：状态页签计数、搜索、分页、详情与新建/补开入口。
struct InvoiceRequestsListView: View {
    let session: AppSession
    let context: AuthContext
    let initialNotice: String?
    let onInitialNoticeShown: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var model: InvoiceRequestListModel
    @State private var detailTarget: InvoiceRequestRecord?
    @State private var documentTarget: InvoiceRequestDocumentTarget?
    @State private var formTarget: InvoiceRequestFormTarget?

    init(
        session: AppSession,
        context: AuthContext,
        initialNotice: String? = nil,
        onInitialNoticeShown: (() -> Void)? = nil
    ) {
        self.session = session
        self.context = context
        self.initialNotice = initialNotice
        self.onInitialNoticeShown = onInitialNoticeShown
        _model = State(initialValue: InvoiceRequestListModel(
            service: session.invoiceRequests,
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
                    if let notice = model.noticeMessage {
                        SalesOrderFormNotice(style: .success, message: notice)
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
            if let initialNotice {
                model.showNotice(initialNotice)
                onInitialNoticeShown?()
            }
        }
        .sheet(item: $detailTarget) { record in
            InvoiceRequestDetailSheet(
                record: record,
                service: session.invoiceRequests,
                salesOrderService: session.salesOrders,
                permissions: context.permissions,
                imageStore: session.invoiceDocumentImages,
                avatarImageStore: session.communityImages,
                onUnauthorized: { @MainActor in
                    session.handleSessionExpiry()
                },
                onUpdated: {
                    Task { await model.refresh() }
                }
            )
        }
        .sheet(item: $documentTarget) { target in
            InvoiceDocumentPreviewSheet(
                requestID: target.id,
                subtitle: target.subtitle,
                imageStore: session.invoiceDocumentImages
            )
        }
        .navigationDestination(item: $formTarget) { target in
            InvoiceRequestFormView(
                editingID: target.editingID,
                session: session,
                context: context,
                onCompleted: { message in
                    model.showNotice(message)
                    Task { await model.refresh() }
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

            if model.canCreate {
                QsGlassIconButton(
                    systemImage: "doc.badge.plus",
                    accessibilityLabel: "开票申请"
                ) {
                    formTarget = InvoiceRequestFormTarget(editingID: nil)
                }
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.vertical, AppSpacing.sm)
    }

    private var titleSection: some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            Text("开票记录")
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
            "搜索申请单号、抬头、统编或寄送姓名",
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
            options: InvoiceRequestLogic.statusTabs.map { tab in
                QsSegmentedTabOption(title: model.tabTitle(for: tab), value: tab)
            },
            selection: Binding(
                get: { model.selectedTab },
                set: { tab in
                    guard model.selectedTab != tab else { return }
                    Task { await model.selectTab(tab) }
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
            QsLoadingView("正在加载开票记录…")
                .frame(maxWidth: .infinity)
                .padding(.top, AppSpacing.xxl)
        }
        else if model.items.isEmpty, let error = model.errorMessage {
            QsEmptyState(
                title: "开票记录加载失败",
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
                title: "暂无开票申请",
                message: InvoiceRequestLogic.emptyDescription,
                systemImage: "doc.text"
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
                    InvoiceRequestCard(
                        record: record,
                        imageStore: session.invoiceDocumentImages,
                        avatarImageStore: session.communityImages,
                        canCreate: model.canCreate,
                        onOpenDetail: {
                            detailTarget = record
                        },
                        onPreviewDocument: {
                            documentTarget = InvoiceRequestDocumentTarget(
                                id: record.id,
                                subtitle: record.invoiceNo
                            )
                        },
                        onRefill: {
                            formTarget = InvoiceRequestFormTarget(editingID: record.id)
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
            Text("已经加载全部开票记录")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .frame(maxWidth: .infinity)
                .padding(.vertical, AppSpacing.md)
        }
    }
}

/// 开票记录表单入口目标（新建或退回补开）。
private struct InvoiceRequestFormTarget: Identifiable, Hashable {
    let id = UUID()
    let editingID: String?
}

/// 发票照片预览目标。
private struct InvoiceRequestDocumentTarget: Identifiable {
    let id: String
    let subtitle: String
}
