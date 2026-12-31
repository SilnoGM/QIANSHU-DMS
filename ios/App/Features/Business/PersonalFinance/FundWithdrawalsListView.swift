import Auth
import DesignSystem
import PersonalFinance
import SwiftUI

/// 运营工作台「个人财务 > 提款申请」页：状态页签计数、分页、详情与新增提款申请。
struct FundWithdrawalsListView: View {
    let session: AppSession
    let context: AuthContext

    @Environment(\.dismiss) private var dismiss
    @State private var model: FundWithdrawalListModel
    @State private var detailTarget: FundWithdrawal?
    @State private var proofPreviewTarget: FundWithdrawalProofTarget?
    @State private var applyTarget: FundApplyWithdrawalTarget?

    init(session: AppSession, context: AuthContext) {
        self.session = session
        self.context = context
        _model = State(initialValue: FundWithdrawalListModel(
            service: session.personalFinance,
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
                    if let notice = model.noticeMessage {
                        SalesOrderFormNotice(style: .success, message: notice)
                    }
                    if let actionError = model.actionErrorMessage {
                        SalesOrderFormNotice(style: .danger, message: actionError)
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
        }
        .sheet(item: $detailTarget) { record in
            FundWithdrawalDetailSheet(
                record: record,
                service: session.personalFinance,
                imageStore: session.fundWithdrawalProofImages,
                avatarImageStore: session.communityImages,
                onUnauthorized: { @MainActor in
                    session.handleSessionExpiry()
                }
            )
        }
        .sheet(item: $proofPreviewTarget) { target in
            FundWithdrawalProofPreviewSheet(
                withdrawalID: target.id,
                subtitle: target.subtitle,
                imageStore: session.fundWithdrawalProofImages
            )
        }
        .sheet(item: $applyTarget) { target in
            ApplyWithdrawalSheet(
                service: session.personalFinance,
                balance: target.balance,
                currency: target.currency,
                onUnauthorized: { @MainActor in
                    session.handleSessionExpiry()
                },
                onSubmitted: { message in
                    Task { await model.handleWithdrawalSubmitted(message: message) }
                }
            )
        }
    }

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
                    systemImage: "plus",
                    accessibilityLabel: "新增提款申请",
                    isDisabled: model.isLoadingAccount
                ) {
                    openApply()
                }
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.vertical, AppSpacing.sm)
    }

    private func openApply() {
        if let account = model.account {
            applyTarget = FundApplyWithdrawalTarget(
                balance: account.balance,
                currency: account.currency
            )
        }
        else if let message = model.applyUnavailableMessage {
            model.showActionError(message)
        }
    }

    private var titleSection: some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            Text("提款申请")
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

    private var statusTabsRow: some View {
        QsSegmentedTabs(
            options: PersonalFinanceLogic.withdrawalStatusFilters.map { filter in
                QsSegmentedTabOption(title: model.tabTitle(for: filter), value: filter)
            },
            selection: Binding(
                get: { model.selectedFilter },
                set: { filter in
                    guard model.selectedFilter != filter else { return }
                    Task { await model.selectFilter(filter) }
                }
            ),
            layout: .scrollable,
            style: .brand
        )
    }

    @ViewBuilder
    private var contentSection: some View {
        if !model.hasLoaded || (model.isLoading && model.items.isEmpty) {
            QsLoadingView("正在加载提款记录…")
                .frame(maxWidth: .infinity)
                .padding(.top, AppSpacing.xxl)
        }
        else if model.items.isEmpty, let error = model.errorMessage {
            QsEmptyState(
                title: "提款记录加载失败",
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
                title: "暂无提款记录",
                message: PersonalFinanceLogic.withdrawalEmptyDescription,
                systemImage: "banknote"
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
                    FundWithdrawalCard(
                        record: record,
                        imageStore: session.fundWithdrawalProofImages,
                        avatarImageStore: session.communityImages,
                        onOpenDetail: {
                            detailTarget = record
                        },
                        onPreviewProof: {
                            proofPreviewTarget = FundWithdrawalProofTarget(
                                id: record.id,
                                subtitle: record.withdrawalNo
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
            Text("已经加载全部提款记录")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .frame(maxWidth: .infinity)
                .padding(.vertical, AppSpacing.md)
        }
    }
}

/// 申请提款目标：弹窗余额/币种快照。
private struct FundApplyWithdrawalTarget: Identifiable {
    let id = UUID()
    let balance: String
    let currency: String
}

/// 付款截图预览目标。
private struct FundWithdrawalProofTarget: Identifiable {
    let id: String
    let subtitle: String
}
