import DesignSystem
import InvoiceRequests
import Observation
import SalesOrders
import SwiftUI

/// 关联销售单选择器模型：按开票申请人过滤候选销售单，支持关键词搜索与分页。
@MainActor
@Observable
final class InvoiceSalesOrderPickerModel {
    let service: (any SalesOrdersServing)?
    let ownerUserID: String
    private let onUnauthorized: @MainActor () -> Void

    private static let pageSize = 10

    var draftKeyword: String = ""
    private(set) var keyword: String = ""
    private(set) var items: [SalesOrderListItem] = []
    private(set) var total = 0
    private(set) var page = 1
    private(set) var isLoading = false
    private(set) var isLoadingMore = false
    private(set) var errorMessage: String?
    private(set) var loadMoreErrorMessage: String?

    private var generation = 0
    @ObservationIgnored private var searchTask: Task<Void, Never>?

    init(
        service: (any SalesOrdersServing)?,
        ownerUserID: String,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.service = service
        self.ownerUserID = ownerUserID
        self.onUnauthorized = onUnauthorized
    }

    /// 是否还有下一页。
    var hasMore: Bool {
        page * Self.pageSize < total
    }

    /// 首次加载第 1 页。
    func loadInitialIfNeeded() async {
        guard items.isEmpty, errorMessage == nil, !isLoading else { return }
        await loadFirstPage()
    }

    /// 输入关键词：300ms 防抖后搜索。
    func updateKeyword(_ value: String) {
        draftKeyword = value
        searchTask?.cancel()
        searchTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled, let self else { return }
            await self.applyKeyword()
        }
    }

    /// 回车立即搜索。
    func submitKeyword() async {
        searchTask?.cancel()
        await applyKeyword()
    }

    /// 重试首屏加载。
    func retry() async {
        await loadFirstPage()
    }

    /// 重试加载更多。
    func retryLoadMore() async {
        await loadNextPage()
    }

    /// 列表滚动到末尾时加载下一页。
    func loadMoreIfNeeded(currentItem: SalesOrderListItem) async {
        guard items.last?.id == currentItem.id else { return }
        guard hasMore, !isLoadingMore, loadMoreErrorMessage == nil else { return }
        await loadNextPage()
    }

    private func applyKeyword() async {
        let trimmed = draftKeyword.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = String(trimmed.unicodeScalars.prefix(128))
        guard normalized != keyword else { return }
        keyword = normalized
        items = []
        total = 0
        errorMessage = nil
        loadMoreErrorMessage = nil
        await loadFirstPage()
    }

    private func makeQuery(page: Int) -> SalesOrderListQuery {
        let issuer = ownerUserID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? nil
            : SalesOrderIssuerOption(id: ownerUserID, displayName: "", isDisabled: false)
        let filter = SalesOrderFilter(
            viewMode: .all,
            keyword: keyword,
            issuer: issuer
        )
        return SalesOrderListQuery(
            viewMode: .all,
            filter: filter,
            page: page,
            pageSize: Self.pageSize
        )
    }

    private func loadFirstPage() async {
        generation += 1
        let current = generation
        guard let service else {
            errorMessage = "销售单服务暂不可用，请稍后重试"
            return
        }
        isLoading = true
        errorMessage = nil
        do {
            let result = try await service.list(query: makeQuery(page: 1))
            guard current == generation else { return }
            items = result.items
            total = result.total
            page = max(result.page, 1)
            isLoading = false
        }
        catch is CancellationError {
            if current == generation { isLoading = false }
        }
        catch {
            guard current == generation else { return }
            isLoading = false
            if let salesError = error as? SalesOrderError, salesError.isUnauthorized {
                onUnauthorized()
                return
            }
            errorMessage = Self.failureMessage(error, fallback: "销售单加载失败，请重试")
        }
    }

    private func loadNextPage() async {
        guard !isLoadingMore, hasMore else { return }
        guard let service else {
            loadMoreErrorMessage = "销售单服务暂不可用，请稍后重试"
            return
        }
        let current = generation
        isLoadingMore = true
        loadMoreErrorMessage = nil
        let nextPage = page + 1
        do {
            let result = try await service.list(query: makeQuery(page: nextPage))
            guard current == generation else { return }
            if result.items.isEmpty {
                total = items.count
            }
            else {
                let existingIDs = Set(items.map(\.id))
                items.append(contentsOf: result.items.filter { !existingIDs.contains($0.id) })
                total = result.total
                page = max(result.page, nextPage)
            }
            isLoadingMore = false
        }
        catch is CancellationError {
            if current == generation { isLoadingMore = false }
        }
        catch {
            guard current == generation else { return }
            isLoadingMore = false
            if let salesError = error as? SalesOrderError, salesError.isUnauthorized {
                onUnauthorized()
                return
            }
            loadMoreErrorMessage = Self.failureMessage(error, fallback: "加载更多失败，请重试")
        }
    }

    private static func failureMessage(_ error: Error, fallback: String) -> String {
        if let salesError = error as? SalesOrderError {
            let message = salesError.userMessage.trimmingCharacters(in: .whitespacesAndNewlines)
            if !message.isEmpty {
                return message
            }
        }
        return fallback
    }
}

/// 关联销售单选择抽屉：展示订单号/状态/客户/日期/金额，确认后回传选中的销售单。
struct InvoiceSalesOrderPickerSheet: View {
    let service: (any SalesOrdersServing)?
    let ownerUserID: String
    let selectedOrderID: String?
    let onUnauthorized: @MainActor () -> Void
    let onConfirm: @MainActor (SalesOrderListItem) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var model: InvoiceSalesOrderPickerModel
    @State private var selection: SalesOrderListItem?

    init(
        service: (any SalesOrdersServing)?,
        ownerUserID: String,
        selectedOrderID: String?,
        onUnauthorized: @escaping @MainActor () -> Void,
        onConfirm: @escaping @MainActor (SalesOrderListItem) -> Void
    ) {
        self.service = service
        self.ownerUserID = ownerUserID
        self.selectedOrderID = selectedOrderID
        self.onUnauthorized = onUnauthorized
        self.onConfirm = onConfirm
        _model = State(initialValue: InvoiceSalesOrderPickerModel(
            service: service,
            ownerUserID: ownerUserID,
            onUnauthorized: onUnauthorized
        ))
    }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "关联销售单",
            subtitle: "选择开票申请人本人出单的销售单；只建立关联，不校验金额。",
            maxContentHeight: 600,
            maxSheetHeight: 800
        ) {
            dismiss()
        } content: {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                QsSearchField(
                    "搜索销售单号或客户名称",
                    text: Binding(
                        get: { model.draftKeyword },
                        set: { model.updateKeyword($0) }
                    ),
                    onSubmit: {
                        Task { await model.submitKeyword() }
                    }
                )
                contentSection
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.sm)
            .padding(.bottom, AppSpacing.xl)
        } footer: {
            QsSheetFooter {
                QsSecondaryButton("取消") {
                    dismiss()
                }
            } trailing: {
                QsPrimaryButton(
                    "确认关联",
                    isDisabled: selection == nil || model.isLoading
                ) {
                    guard let selection else { return }
                    dismiss()
                    onConfirm(selection)
                }
            }
        }
        .task {
            await model.loadInitialIfNeeded()
        }
    }

    @ViewBuilder
    private var contentSection: some View {
        if model.isLoading && model.items.isEmpty {
            QsLoadingView("正在加载销售单…")
                .frame(maxWidth: .infinity)
                .padding(.vertical, AppSpacing.xl)
        }
        else if model.items.isEmpty, let error = model.errorMessage {
            QsErrorBanner(error, retryTitle: "重试", onRetry: {
                Task { await model.retry() }
            })
        }
        else if model.items.isEmpty {
            QsEmptyState(
                title: "暂无可关联的销售单",
                message: "只能关联申请人本人出单的销售单。",
                systemImage: "doc.text.magnifyingglass"
            )
            .padding(.vertical, AppSpacing.xl)
        }
        else {
            if let error = model.errorMessage {
                QsErrorBanner(error, onRetry: {
                    Task { await model.retry() }
                })
            }
            LazyVStack(spacing: AppSpacing.sm) {
                ForEach(model.items) { item in
                    orderRow(item)
                        .task {
                            await model.loadMoreIfNeeded(currentItem: item)
                        }
                }
                if model.isLoadingMore {
                    HStack(spacing: AppSpacing.xs) {
                        ProgressView().controlSize(.small)
                        Text("加载更多…")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                    }
                    .frame(maxWidth: .infinity)
                }
                else if let error = model.loadMoreErrorMessage {
                    QsErrorBanner(error, onRetry: {
                        Task { await model.retryLoadMore() }
                    })
                }
            }
        }
    }

    private func orderRow(_ item: SalesOrderListItem) -> some View {
        let isSelected = selection?.id == item.id
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        return Button {
            guard !model.isLoading else { return }
            selection = item
        } label: {
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: AppSpacing.xs) {
                        Text(item.orderNo)
                            .font(AppTypography.captionData.weight(.semibold))
                            .foregroundStyle(AppColor.ink)
                            .lineLimit(1)
                        SalesOrderFormBadge(
                            title: item.orderStatus.title,
                            style: SalesOrderTagStyle(
                                foreground: AppColor.titanium,
                                background: AppColor.tile,
                                border: AppColor.hair
                            )
                        )
                        if item.id == selectedOrderID {
                            SalesOrderFormBadge(title: "当前关联", style: .info)
                        }
                    }
                    Text(item.customerName)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .lineLimit(1)
                    Text("\(item.orderDate) · \(item.currency.rawValue) \(SalesOrdersFormatting.formatAmount(item.agreedTotalAmount))")
                        .font(AppTypography.captionSmall.monospacedDigit())
                        .foregroundStyle(AppColor.titanium2Text)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(isSelected ? AppColor.brand : AppColor.titanium2)
                    .accessibilityHidden(true)
            }
            .padding(AppSpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected ? AppColor.brandWash : AppColor.tile, in: shape)
            .overlay {
                shape.strokeBorder(isSelected ? AppColor.brandBorder : AppColor.hair, lineWidth: isSelected ? 1.25 : 0.75)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(model.isLoading)
        .accessibilityLabel("\(item.orderNo)，\(item.customerName)，\(item.orderStatus.title)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
