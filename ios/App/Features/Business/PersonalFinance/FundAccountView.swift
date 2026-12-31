import Auth
import DesignSystem
import PersonalFinance
import SwiftUI

/// 运营工作台「个人财务 > 资金账户」页：账户概览卡 + 本人资金流水搜索/分页 + 申请提款。
struct FundAccountView: View {
    let session: AppSession
    let context: AuthContext

    @Environment(\.dismiss) private var dismiss
    @State private var model: FundAccountModel
    @State private var applyTarget: FundApplyWithdrawalTarget?
    @State private var transactionDetailTarget: FundTransaction?
    @State private var showWithdrawals = false

    init(session: AppSession, context: AuthContext) {
        self.session = session
        self.context = context
        _model = State(initialValue: FundAccountModel(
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
                    FundAccountCard(
                        account: model.account,
                        isLoading: model.isLoadingAccount,
                        error: model.accountError,
                        canApplyWithdrawal: model.canApplyWithdrawal,
                        onRetry: {
                            Task { await model.retryAccount() }
                        },
                        onApplyWithdrawal: {
                            if let account = model.account {
                                applyTarget = FundApplyWithdrawalTarget(
                                    balance: account.balance,
                                    currency: account.currency
                                )
                            }
                        },
                        onViewWithdrawals: {
                            showWithdrawals = true
                        }
                    )
                    ledgerSection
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
        .sheet(item: $applyTarget) { target in
            ApplyWithdrawalSheet(
                service: session.personalFinance,
                balance: target.balance,
                currency: target.currency,
                onUnauthorized: { @MainActor in
                    session.handleSessionExpiry()
                },
                onSubmitted: { message in
                    model.showNotice(message)
                }
            )
        }
        .sheet(item: $transactionDetailTarget) { transaction in
            FundTransactionDetailSheet(transaction: transaction)
        }
        .navigationDestination(isPresented: $showWithdrawals) {
            FundWithdrawalsListView(session: session, context: context)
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
            QsGlassIconButton(
                systemImage: "arrow.clockwise",
                accessibilityLabel: "刷新资金账户",
                isDisabled: model.isRefreshing || model.isLoadingAccount || model.isLoadingTransactions
            ) {
                Task { await model.refresh() }
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.vertical, AppSpacing.sm)
    }

    private var titleSection: some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            Text("资金账户")
                .font(AppTypography.largeTitle)
                .foregroundStyle(AppColor.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
        }
    }

    // MARK: - 流水

    private var ledgerSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                Text("资金流水")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(AppColor.titanium)
                Spacer(minLength: 0)
                if model.transactionTotal > 0 {
                    Text("共 \(model.transactionTotal) 条")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .monospacedDigit()
                }
            }
            .padding(.horizontal, 12)

            QsSearchField(
                "搜索客户名、供应商名、摘要或单号",
                text: Binding(
                    get: { model.draftKeyword },
                    set: { model.updateKeyword($0) }
                ),
                onSubmit: {
                    Task { await model.submitKeyword() }
                }
            )

            ledgerContent
        }
    }

    @ViewBuilder
    private var ledgerContent: some View {
        if !model.hasLoaded || (model.isLoadingTransactions && model.transactions.isEmpty) {
            QsLoadingView("正在加载资金流水…")
                .frame(maxWidth: .infinity)
                .padding(.top, AppSpacing.xl)
        }
        else if model.transactions.isEmpty, let error = model.transactionError {
            QsEmptyState(
                title: "资金流水加载失败",
                message: error,
                systemImage: "exclamationmark.triangle",
                actionTitle: "重试",
                action: {
                    Task { await model.retryTransactions() }
                }
            )
            .padding(.top, AppSpacing.lg)
        }
        else if model.transactions.isEmpty {
            QsEmptyState(
                title: "暂无流水",
                message: PersonalFinanceLogic.transactionEmptyDescription,
                systemImage: "list.bullet.rectangle"
            )
            .padding(.top, AppSpacing.lg)
        }
        else {
            if let error = model.transactionError {
                QsErrorBanner(error, onRetry: {
                    Task { await model.retryTransactions() }
                })
            }
            LazyVStack(spacing: AppSpacing.sm) {
                ForEach(model.transactions) { transaction in
                    FundTransactionCard(transaction: transaction) {
                        transactionDetailTarget = transaction
                    }
                    .task {
                        await model.loadMoreIfNeeded(currentItem: transaction)
                    }
                }
                ledgerFooter
            }
        }
    }

    @ViewBuilder
    private var ledgerFooter: some View {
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
        else if !model.hasMoreTransactions, !model.transactions.isEmpty {
            Text("已经加载全部流水")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .frame(maxWidth: .infinity)
                .padding(.vertical, AppSpacing.md)
        }
    }
}

/// 申请提款目标：携带本次弹窗的余额与币种快照。
private struct FundApplyWithdrawalTarget: Identifiable {
    let id = UUID()
    let balance: String
    let currency: String
}
