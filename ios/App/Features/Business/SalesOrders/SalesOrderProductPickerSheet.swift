import DesignSystem
import Networking
import SalesOrders
import SwiftUI

/// 产品选择器所在业务场景：创建按表单币种查询；改单固定使用订单币种。
enum SalesOrderProductPickerContext: Equatable {
    case create(currency: SalesOrderCurrency)
    case edit(orderID: String, currency: SalesOrderCurrency)

    var currency: SalesOrderCurrency {
        switch self {
        case .create(let currency), .edit(_, let currency): currency
        }
    }
}

/// 产品选择器分类过滤项。
enum SalesOrderProductCategoryFilter: Equatable, Hashable {
    case all
    case unclassified
    case category(String)

    var title: String {
        switch self {
        case .all: "全部"
        case .unclassified: "未分类"
        case .category(let name): name
        }
    }
}

/// 开单/改单产品选择器模型：供应商前置、关键词防抖、分类过滤与翻页加载。
@MainActor
@Observable
final class SalesOrderProductPickerModel {
    let context: SalesOrderProductPickerContext
    private let service: (any SalesOrdersServing)?
    private let onUnauthorized: @MainActor () -> Void

    private(set) var suppliers: [SalesOrderSupplierOption] = []
    private(set) var isLoadingSuppliers = false
    private(set) var suppliersErrorMessage: String?
    private(set) var selectedSupplier: SalesOrderSupplierOption?

    var keyword = ""
    private(set) var categoryFilter: SalesOrderProductCategoryFilter = .all
    private(set) var selectedProductHeadName: String?
    private(set) var items: [SalesOrderProductOption] = []
    private(set) var categories: [SalesOrderProductOptionCategory] = []
    private(set) var unclassifiedCount = 0
    private(set) var total = 0
    private(set) var isLoading = false
    private(set) var isLoadingMore = false
    private(set) var errorMessage: String?

    private let pageSize = 12
    private var currentPage = 0
    private var generation = 0
    private var searchTask: Task<Void, Never>?
    private var hasLoadedSuppliers = false

    init(
        context: SalesOrderProductPickerContext,
        service: (any SalesOrdersServing)?,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.context = context
        self.service = service
        self.onUnauthorized = onUnauthorized
    }

    /// 是否还有下一页。
    var hasMore: Bool {
        items.count < total
    }

    /// 当前选中分类下的二级产品头选项（仅分类模式提供）。
    var availableProductHeads: [SalesOrderProductOptionHead] {
        guard case .category(let name) = categoryFilter,
              let category = categories.first(where: { $0.name == name })
        else {
            return []
        }
        return category.productHeads
    }

    /// 首次加载供应商与第一页。
    func loadIfNeeded() async {
        guard !hasLoadedSuppliers else { return }
        await loadSuppliers()
    }

    /// 加载供应商并自动选中首个启用项。
    func loadSuppliers() async {
        guard !isLoadingSuppliers else { return }
        guard let service else {
            suppliersErrorMessage = SalesOrderError.notConfigured.userMessage
            return
        }
        isLoadingSuppliers = true
        suppliersErrorMessage = nil
        defer { isLoadingSuppliers = false }
        do {
            let response = try await service.supplierOptions()
            suppliers = response.filter(\.isEnabled)
            hasLoadedSuppliers = true
            if let current = selectedSupplier,
               let refreshed = suppliers.first(where: { $0.value == current.value }) {
                selectedSupplier = refreshed
            }
            else {
                selectedSupplier = suppliers.first
            }
            if selectedSupplier == nil {
                errorMessage = "当前没有可用供应商，无法选择产品"
            }
            else {
                await loadFirstPage()
            }
        }
        catch is CancellationError {
            return
        }
        catch {
            if let salesOrderError = error as? SalesOrderError, salesOrderError.isUnauthorized {
                onUnauthorized()
                return
            }
            suppliersErrorMessage = (error as? SalesOrderError)?.userMessage ?? "供应商加载失败，请重试"
        }
    }

    /// 切换供应商并重置分类与分页。
    func selectSupplier(_ supplier: SalesOrderSupplierOption) async {
        guard supplier.value != selectedSupplier?.value else { return }
        selectedSupplier = supplier
        categoryFilter = .all
        selectedProductHeadName = nil
        await loadFirstPage()
    }

    /// 关键词输入（300ms 防抖）。
    func updateKeyword(_ value: String) {
        keyword = value
        searchTask?.cancel()
        searchTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            await self?.loadFirstPage()
        }
    }

    /// 立即提交关键词搜索。
    func submitKeyword() async {
        searchTask?.cancel()
        await loadFirstPage()
    }

    /// 切换分类过滤并重置二级产品头。
    func selectCategory(_ filter: SalesOrderProductCategoryFilter) async {
        guard filter != categoryFilter else { return }
        categoryFilter = filter
        selectedProductHeadName = nil
        await loadFirstPage()
    }

    /// 选择或清除二级产品头筛选。
    func selectProductHead(_ name: String?) async {
        guard name != selectedProductHeadName else { return }
        selectedProductHeadName = name
        await loadFirstPage()
    }

    /// 加载第一页（覆盖当前列表）。
    func loadFirstPage() async {
        guard let supplier = selectedSupplier else { return }
        let keywordValue = SalesOrderEditingSupport.normalizeOptionalText(keyword)
        let query = makeQuery(supplierValue: supplier.value, keyword: keywordValue, page: 1)
        generation += 1
        let currentGeneration = generation
        isLoading = true
        isLoadingMore = false
        errorMessage = nil
        do {
            let response = try await fetch(query)
            guard currentGeneration == generation else { return }
            items = response.items
            categories = response.categories
            unclassifiedCount = response.unclassifiedCount
            total = response.total
            currentPage = response.page
            isLoading = false
        }
        catch is CancellationError {
            return
        }
        catch {
            guard currentGeneration == generation else { return }
            isLoading = false
            handle(error, fallback: "产品加载失败，请重试")
        }
    }

    /// 加载下一页并追加。
    func loadMoreIfNeeded() async {
        guard hasMore, !isLoading, !isLoadingMore, let supplier = selectedSupplier else { return }
        let keywordValue = SalesOrderEditingSupport.normalizeOptionalText(keyword)
        let nextPage = currentPage + 1
        let query = makeQuery(supplierValue: supplier.value, keyword: keywordValue, page: nextPage)
        generation += 1
        let currentGeneration = generation
        isLoadingMore = true
        do {
            let response = try await fetch(query)
            guard currentGeneration == generation else { return }
            let existingIDs = Set(items.map(\.id))
            items.append(contentsOf: response.items.filter { !existingIDs.contains($0.id) })
            total = response.total
            currentPage = response.page
            isLoadingMore = false
        }
        catch is CancellationError {
            return
        }
        catch {
            guard currentGeneration == generation else { return }
            isLoadingMore = false
            handle(error, fallback: "加载更多失败，请重试")
        }
    }

    /// 清空进行中的搜索任务。
    func cancelPendingSearch() {
        searchTask?.cancel()
        searchTask = nil
    }

    private func makeQuery(
        supplierValue: String,
        keyword: String?,
        page: Int
    ) -> SalesOrderProductOptionsQuery {
        let categoryName: String?
        let productHeadName: String?
        let unclassified: Bool?
        switch categoryFilter {
        case .all:
            categoryName = nil
            productHeadName = nil
            unclassified = nil
        case .unclassified:
            categoryName = nil
            productHeadName = nil
            unclassified = true
        case .category(let name):
            categoryName = name
            productHeadName = selectedProductHeadName
            unclassified = nil
        }
        return SalesOrderProductOptionsQuery(
            currency: SalesOrderCurrencyValue(rawValue: context.currency.rawValue) ?? .twd,
            keyword: keyword,
            supplierValue: supplierValue,
            categoryName: categoryName,
            productHeadName: productHeadName,
            unclassified: unclassified,
            page: page,
            pageSize: pageSize
        )
    }

    private func fetch(
        _ query: SalesOrderProductOptionsQuery
    ) async throws -> SalesOrderProductOptionPage {
        guard let service else {
            throw SalesOrderError.notConfigured
        }
        switch context {
        case .create:
            return try await service.productOptions(query: query)
        case .edit(let orderID, _):
            return try await service.productEditOptions(orderID: orderID, query: query)
        }
    }

    private func handle(_ error: Error, fallback: String) {
        if let salesOrderError = error as? SalesOrderError {
            if salesOrderError.isUnauthorized {
                onUnauthorized()
                return
            }
            errorMessage = salesOrderError.userMessage
        }
        else {
            errorMessage = fallback
        }
    }
}

/// 开单/改单产品选择器抽屉。
struct SalesOrderProductPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model: SalesOrderProductPickerModel
    private let imageStore: SalesOrderImageStore
    private let onSelect: (SalesOrderProductOption) -> Void

    init(
        context: SalesOrderProductPickerContext,
        service: (any SalesOrdersServing)?,
        imageStore: SalesOrderImageStore,
        onUnauthorized: @escaping @MainActor () -> Void,
        onSelect: @escaping (SalesOrderProductOption) -> Void
    ) {
        _model = State(initialValue: SalesOrderProductPickerModel(
            context: context,
            service: service,
            onUnauthorized: onUnauthorized
        ))
        self.imageStore = imageStore
        self.onSelect = onSelect
    }

    private var imageScope: SalesOrderOptionImageScope {
        switch model.context {
        case .create(let currency):
            .create(currency: currency)
        case .edit(let orderID, _):
            .edit(orderID: orderID)
        }
    }

    var body: some View {
        ZStack {
            AirBackground()

            VStack(spacing: 0) {
                QsSheetGrabber()

                QsSheetHeader(
                    title: "选择产品",
                    subtitle: "\(model.context.currency.rawValue) · 先选择供应商，再按分类或关键词查找"
                ) {
                    dismiss()
                }

                controls
                    .padding(.horizontal, AppSpacing.pageHorizontal)
                    .padding(.bottom, AppSpacing.sm)

                content
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .task {
            await model.loadIfNeeded()
        }
        .onDisappear {
            model.cancelPendingSearch()
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            QsSearchField(
                "搜索产品编号或名称",
                text: Binding(
                    get: { model.keyword },
                    set: { model.updateKeyword($0) }
                ),
                onSubmit: {
                    Task { await model.submitKeyword() }
                }
            )

            supplierRow
            categoryRow
        }
    }

    private var supplierRow: some View {
        Group {
            if model.isLoadingSuppliers {
                HStack(spacing: AppSpacing.sm) {
                    ProgressView()
                        .controlSize(.small)
                    Text("正在加载供应商…")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                }
                .frame(maxWidth: .infinity, minHeight: AppControlSize.inputHeight, alignment: .leading)
                .padding(.horizontal, AppSpacing.md)
                .background(
                    AppColor.tile,
                    in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                )
            }
            else if let error = model.suppliersErrorMessage {
                QsErrorBanner(error, onRetry: {
                    Task { await model.loadSuppliers() }
                })
            }
            else if model.suppliers.isEmpty {
                SalesOrderFormNotice(style: .warning, message: "当前没有可用供应商，无法选择目录产品")
            }
            else {
                Menu {
                    ForEach(model.suppliers) { supplier in
                        Button {
                            Task { await model.selectSupplier(supplier) }
                        } label: {
                            if supplier.value == model.selectedSupplier?.value {
                                Label(supplier.label, systemImage: "checkmark")
                            }
                            else {
                                Text(supplier.label)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: AppSpacing.sm) {
                        Text("供应商")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                        Text(model.selectedSupplier?.label ?? "请选择供应商")
                            .font(AppTypography.secondary.weight(.medium))
                            .foregroundStyle(AppColor.ink)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(AppColor.titanium)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, AppSpacing.md)
                    .frame(maxWidth: .infinity, minHeight: AppControlSize.inputHeight, alignment: .leading)
                    .background(
                        AppColor.tile,
                        in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                            .strokeBorder(AppColor.hair, lineWidth: 1)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("选择供应商")
                .accessibilityValue(model.selectedSupplier?.label ?? "未选择")
            }
        }
    }

    private var categoryRow: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            ScrollView(.horizontal) {
                HStack(spacing: AppSpacing.sm) {
                    categoryChip(.all)
                    if model.unclassifiedCount > 0 {
                        categoryChip(.unclassified)
                    }
                    ForEach(model.categories, id: \.name) { category in
                        categoryChip(.category(category.name))
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)

            if !model.availableProductHeads.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: AppSpacing.sm) {
                        filterChip(
                            title: "全部产品头",
                            isSelected: model.selectedProductHeadName == nil
                        ) {
                            Task { await model.selectProductHead(nil) }
                        }
                        ForEach(model.availableProductHeads, id: \.name) { head in
                            filterChip(
                                title: head.name,
                                isSelected: model.selectedProductHeadName == head.name
                            ) {
                                Task { await model.selectProductHead(head.name) }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    private func categoryChip(_ filter: SalesOrderProductCategoryFilter) -> some View {
        filterChip(
            title: filter.title,
            isSelected: model.categoryFilter == filter
        ) {
            Task { await model.selectCategory(filter) }
        }
    }

    private func filterChip(
        title: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(AppTypography.caption.weight(.medium))
                .foregroundStyle(isSelected ? AppColor.onBrand : AppColor.ink)
                .padding(.horizontal, AppSpacing.md)
                .frame(minHeight: 36)
                .background(
                    isSelected ? AppColor.brand : AppColor.surface,
                    in: Capsule()
                )
                .overlay {
                    Capsule()
                        .strokeBorder(isSelected ? AppColor.brand : AppColor.hair, lineWidth: 0.75)
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private var content: some View {
        if model.isLoading, model.items.isEmpty {
            QsLoadingView("正在加载产品…")
                .frame(maxWidth: .infinity)
                .padding(.top, AppSpacing.xl)
        }
        else if let errorMessage = model.errorMessage, model.items.isEmpty {
            QsErrorBanner(errorMessage, onRetry: {
                Task { await model.loadFirstPage() }
            })
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
        }
        else if model.items.isEmpty, model.selectedSupplier != nil, !model.isLoading {
            QsEmptyState(
                title: "未找到产品",
                message: "可以更换供应商、分类或关键词再试",
                systemImage: "shippingbox"
            )
            .padding(.top, AppSpacing.xl)
        }
        else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: AppSpacing.md) {
                    if let errorMessage = model.errorMessage {
                        QsErrorBanner(errorMessage, onRetry: {
                            Task { await model.loadFirstPage() }
                        })
                    }
                    ForEach(model.items) { option in
                        productCard(option)
                            .onAppear {
                                if option.id == model.items.last?.id {
                                    Task { await model.loadMoreIfNeeded() }
                                }
                            }
                    }
                    if model.isLoadingMore {
                        HStack {
                            Spacer()
                            ProgressView()
                                .controlSize(.small)
                            Spacer()
                        }
                        .padding(.vertical, AppSpacing.md)
                    }
                    else if model.hasMore {
                        Button("加载更多") {
                            Task { await model.loadMoreIfNeeded() }
                        }
                        .font(AppTypography.caption.weight(.medium))
                        .foregroundStyle(AppColor.brand)
                        .frame(maxWidth: .infinity, minHeight: AppControlSize.minimumTouchTarget)
                        .buttonStyle(.plain)
                    }
                    else if !model.items.isEmpty {
                        Text("已加载全部 \(model.total) 个产品")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, AppSpacing.sm)
                    }
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.bottom, AppSpacing.xl)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func productCard(_ option: SalesOrderProductOption) -> some View {
        Button {
            onSelect(option)
            dismiss()
        } label: {
            HStack(alignment: .top, spacing: AppSpacing.md) {
                SalesOrderProductOptionThumbnail(
                    option: option,
                    scope: imageScope,
                    store: imageStore
                )

                VStack(alignment: .leading, spacing: 4) {
                    Text(option.name)
                        .font(AppTypography.secondary.weight(.semibold))
                        .foregroundStyle(AppColor.ink)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                    Text(option.productNo)
                        .font(AppTypography.caption.monospaced())
                        .foregroundStyle(AppColor.titanium)
                    if let category = categoryLine(option) {
                        Text(category)
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 0)

                VStack(alignment: .trailing, spacing: 6) {
                    Text(standardPriceText(option))
                        .font(AppTypography.secondary.weight(.semibold).monospacedDigit())
                        .foregroundStyle(option.standardUnitPriceAmount == nil ? AppColor.titanium : AppColor.ink)
                        .lineLimit(1)
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 20, weight: .regular))
                        .foregroundStyle(AppColor.brand)
                        .accessibilityHidden(true)
                }
            }
            .padding(AppSpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .qsContentCard(cornerRadius: 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("选择产品 \(option.name)")
        .accessibilityValue(standardPriceText(option))
    }

    private func categoryLine(_ option: SalesOrderProductOption) -> String? {
        let parts = [option.categoryName, option.productHeadName]
            .compactMap { value -> String? in
                guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    return nil
                }
                return value
            }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func standardPriceText(_ option: SalesOrderProductOption) -> String {
        guard let amount = option.standardUnitPriceAmount,
              SalesOrderEditingSupport.canonicalAmount(amount) != nil
        else {
            return "暂无标准价"
        }
        return SalesOrderFormFormatting.amount(amount, currency: option.currency)
    }
}

/// 产品选择器主图缩略图：会话缓存加载，无图/失败回退中性占位。
struct SalesOrderProductOptionThumbnail: View {
    let option: SalesOrderProductOption
    let scope: SalesOrderOptionImageScope
    let store: SalesOrderImageStore

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(AppColor.tile)

            if let mainImage = option.mainImage {
                if let image = store.optionImage(
                    scope: scope,
                    productID: option.id,
                    mediaID: mainImage.mediaID
                ) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 48, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                else if store.didFailOptionImage(
                    scope: scope,
                    productID: option.id,
                    mediaID: mainImage.mediaID
                ) {
                    Image(systemName: "shippingbox")
                        .font(.system(size: 18, weight: .regular))
                        .foregroundStyle(AppColor.titanium2Text)
                }
                else {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(AppColor.titanium)
                        .accessibilityLabel("正在加载产品图片")
                }
            }
            else {
                Image(systemName: "shippingbox")
                    .font(.system(size: 18, weight: .regular))
                    .foregroundStyle(AppColor.titanium2Text)
            }
        }
        .frame(width: 48, height: 48)
        .clipped()
        .accessibilityHidden(true)
        .task(id: "\(option.id)-\(option.mainImage?.mediaID ?? "")") {
            guard let mainImage = option.mainImage else { return }
            _ = await store.loadOptionImage(
                scope: scope,
                productID: option.id,
                mediaID: mainImage.mediaID
            )
        }
    }
}
