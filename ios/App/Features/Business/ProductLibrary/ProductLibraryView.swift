import Auth
import DesignSystem
import ProductCatalog
import SwiftUI

/// 产品库列表页：搜索、状态/供应商/分类/产品头筛选、分页列表与个人别名入口。
///
/// 从业务页「产品库」压栈进入；使用业务 Tab 的 NavigationStack，点击卡片通过回调
/// 压栈到产品详情；列表单列卡片上部分缩略图（右下角启停指示灯）+ 名称/编号/别名，下部分三项价格。
struct ProductLibraryView: View {
    let session: AppSession
    let context: AuthContext
    let aliasStore: ProductAliasStore
    let onOpenProduct: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var model: ProductLibraryModel
    @State private var isFilterPresented = false
    @State private var aliasTarget: Product?

    init(
        session: AppSession,
        context: AuthContext,
        aliasStore: ProductAliasStore,
        onOpenProduct: @escaping (String) -> Void
    ) {
        self.session = session
        self.context = context
        self.aliasStore = aliasStore
        self.onOpenProduct = onOpenProduct
        _model = State(initialValue: ProductLibraryModel(
            service: session.productCatalog,
            aliasStore: aliasStore,
            onUnauthorized: { @MainActor in
                session.handleSessionExpiry()
            }
        ))
    }

    private var canReadMedia: Bool {
        context.permissions.contains("product-media:read")
    }

    private var canManageAlias: Bool {
        context.permissions.contains("product-aliases:manage")
    }

    var body: some View {
        ZStack {
            AirBackground()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: AppSpacing.md) {
                    titleSection
                    searchField

                    if model.filters.hasNonKeywordFilters {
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
            GlassBackBar(backLabel: "返回", onBack: {
                dismiss()
            }) {
                filterButton
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .qsEnablesInteractivePopGesture()
        .task {
            await model.loadInitialIfNeeded()
        }
        .sheet(isPresented: $isFilterPresented) {
            ProductFilterSheet(model: model)
        }
        .sheet(item: $aliasTarget) { product in
            ProductAliasEditorView(product: product, aliasStore: aliasStore)
        }
    }

    private var titleSection: some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            Text("产品库")
                .font(AppTypography.largeTitle)
                .foregroundStyle(AppColor.ink)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 0)

            if model.hasLoaded {
                Text("共 \(model.total) 个产品")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                    .monospacedDigit()
            }
        }
    }

    private var searchField: some View {
        QsSearchField(
            "搜索产品名称或编号",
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

    private var activeFilterRow: some View {
        ScrollView(.horizontal) {
            HStack(spacing: AppSpacing.sm) {
                ForEach(activeFilterChips) { chip in
                    Button {
                        chip.action()
                    } label: {
                        HStack(spacing: AppSpacing.xs) {
                            Text(chip.title)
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
                        .background(AppColor.tile, in: Capsule())
                        .overlay {
                            Capsule()
                                .strokeBorder(AppColor.hair, lineWidth: 0.5)
                        }
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("移除筛选 \(chip.title)")
                }

                Button("清除全部") {
                    Task {
                        await model.resetAllFilters()
                    }
                }
                .font(AppTypography.caption.weight(.medium))
                .foregroundStyle(AppColor.brand)
                .frame(minHeight: AppControlSize.minimumTouchTarget)
            }
            .padding(.vertical, AppSpacing.xs)
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder
    private var contentSection: some View {
        if !model.hasLoaded || (model.isInitialLoading && model.products.isEmpty) {
            QsLoadingView("正在加载产品…")
                .frame(maxWidth: .infinity)
                .padding(.top, AppSpacing.xxl)
        }
        else if model.products.isEmpty, let error = model.errorMessage {
            QsEmptyState(
                title: "产品加载失败",
                message: error,
                systemImage: "exclamationmark.triangle",
                actionTitle: "重试",
                action: {
                    Task {
                        await model.retryInitial()
                    }
                }
            )
            .padding(.top, AppSpacing.xl)
        }
        else if model.products.isEmpty {
            QsEmptyState(
                title: "没有匹配的产品",
                message: "试试调整搜索词或筛选条件。",
                systemImage: "shippingbox",
                actionTitle: "重置筛选",
                action: {
                    Task {
                        await model.resetAllFilters()
                    }
                }
            )
            .padding(.top, AppSpacing.xl)
        }
        else {
            if let error = model.errorMessage {
                QsErrorBanner(error, onRetry: {
                    Task {
                        await model.retryInitial()
                    }
                })
            }

            LazyVStack(spacing: AppSpacing.sm) {
                ForEach(model.products) { product in
                    ProductLibraryCard(
                        product: product,
                        aliasDisplay: ProductAliasLogic.display(
                            personalAlias: aliasStore.alias(for: product.id),
                            defaultAlias: product.defaultAlias
                        ),
                        canReadMedia: canReadMedia,
                        canManageAlias: canManageAlias,
                        imageStore: session.productImages,
                        onOpen: {
                            onOpenProduct(product.id)
                        },
                        onEditAlias: {
                            aliasTarget = product
                        }
                    )
                }
            }

            listFooter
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
                    .foregroundStyle(AppColor.titanium2Text)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, AppSpacing.md)
        }
        else if let loadMoreError = model.loadMoreErrorMessage {
            QsErrorBanner(loadMoreError, onRetry: {
                Task {
                    await model.retryLoadMore()
                }
            })
        }
        else if model.hasMore {
            ProgressView()
                .controlSize(.small)
                .tint(AppColor.titanium)
                .frame(maxWidth: .infinity)
                .padding(.vertical, AppSpacing.md)
                .onAppear {
                    guard let last = model.products.last else { return }
                    Task {
                        await model.loadMoreIfNeeded(currentProduct: last)
                    }
                }
        }
        else if !model.products.isEmpty {
            Text("已经加载全部产品")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .frame(maxWidth: .infinity)
                .padding(.vertical, AppSpacing.md)
        }
    }

    private var filterButton: some View {
        ZStack(alignment: .topTrailing) {
            QsGlassIconButton(
                systemImage: "slider.horizontal.3",
                accessibilityLabel: "筛选产品"
            ) {
                isFilterPresented = true
            }

            if model.filters.activeFilterCount > 0 {
                Text("\(model.filters.activeFilterCount)")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(AppColor.onDestructive)
                    .frame(minWidth: 16, minHeight: 16)
                    .background(AppColor.destructive, in: Capsule())
                    .offset(x: 4, y: -4)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityValue(model.filters.activeFilterCount > 0 ? "已选 \(model.filters.activeFilterCount) 个筛选" : "")
    }

    private var activeFilterChips: [ActiveFilterChipItem] {
        var chips: [ActiveFilterChipItem] = []
        let filters = model.filters

        if filters.status != .active {
            chips.append(ActiveFilterChipItem(id: "status", title: "状态：\(filters.status.title)") {
                Task {
                    await model.removeStatusFilter()
                }
            })
        }
        if let supplierValue = filters.supplierValue {
            let label = model.supplierOptions.first { $0.value == supplierValue }?.filterTitle ?? supplierValue
            chips.append(ActiveFilterChipItem(id: "supplier", title: "供应商：\(label)") {
                Task {
                    await model.removeSupplierFilter()
                }
            })
        }
        if let categoryID = filters.categoryID {
            let title = model.categoryOptions(for: filters.supplierValue).first { $0.id == categoryID }?.title ?? "已选分类"
            chips.append(ActiveFilterChipItem(id: "category", title: "分类：\(title)") {
                Task {
                    await model.removeCategoryFilter()
                }
            })
        }
        if let productHeadID = filters.productHeadID {
            let title = model.productHeadOptions(for: filters.categoryID).first { $0.id == productHeadID }?.title ?? "已选产品头"
            chips.append(ActiveFilterChipItem(id: "productHead", title: "产品头：\(title)") {
                Task {
                    await model.removeProductHeadFilter()
                }
            })
        }
        return chips
    }
}

/// 已选筛选条件 chip 数据。
private struct ActiveFilterChipItem: Identifiable {
    let id: String
    let title: String
    let action: () -> Void
}

/// 产品列表卡片：顶部缩略图（右下角启停指示灯）+ 名称/SKU 徽标，中部别名条，底部三列价格 tile。
private struct ProductLibraryCard: View {
    let product: Product
    let aliasDisplay: ProductAliasDisplay
    let canReadMedia: Bool
    let canManageAlias: Bool
    let imageStore: ProductImageStore
    let onOpen: () -> Void
    let onEditAlias: () -> Void

    var body: some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                HStack(alignment: .top, spacing: AppSpacing.md) {
                    thumbnail
                    titleBlock
                }

                aliasRow
                priceTile
            }
        }
    }

    private var thumbnail: some View {
        Button(action: onOpen) {
            Group {
                if let mainImage = product.media.mainImage {
                    ProductImageView(
                        productID: product.id,
                        mediaID: mainImage.id,
                        imageStore: imageStore,
                        preferredVariant: .thumb,
                        canReadMedia: canReadMedia,
                        accessibilityLabel: "查看 \(product.name) 主图"
                    )
                }
                else {
                    ProductImagePlaceholder(
                        systemImage: canReadMedia ? "photo" : "eye.slash",
                        accessibilityLabel: canReadMedia ? "暂无图片" : "无图片权限"
                    )
                }
            }
            .frame(width: 80, height: 80)
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                    .strokeBorder(AppColor.hair, lineWidth: 0.5)
            }
            .overlay(alignment: .bottomTrailing) {
                statusIndicator
            }
            .contentShape(RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous))
        }
        .buttonStyle(.plain)
        // 指示灯仅靠颜色表达启停，无障碍语义并入缩略图按钮的朗读文案。
        .accessibilityLabel("查看 \(product.name) 详情，状态：\(product.status.title)")
    }

    /// 缩略图右下角的启用/停用指示灯：绿=启用，红=停用；白色描边隔离图片与占位背景。
    private var statusIndicator: some View {
        Circle()
            .fill(product.status == .active ? AppColor.success : AppColor.destructive)
            .frame(width: 12, height: 12)
            .overlay {
                Circle()
                    .strokeBorder(Color.white, lineWidth: 2)
            }
            .padding(6)
            .accessibilityHidden(true)
    }

    private var titleBlock: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text(product.name)
                    .font(AppTypography.accountName)
                    .foregroundStyle(AppColor.ink)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                skuBadge
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("查看 \(product.name) 详情，状态：\(product.status.title)")
    }

    /// SKU 编号徽标：等宽字体 + 浅底圆角，与标题紧密排列。
    private var skuBadge: some View {
        Text(product.productNo)
            .font(AppTypography.captionData)
            .foregroundStyle(AppColor.titanium)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, AppSpacing.sm)
            .padding(.vertical, AppSpacing.xs)
            .background(
                AppColor.titanium2.opacity(0.16),
                in: RoundedRectangle(cornerRadius: AppRadius.small, style: .continuous)
            )
            .accessibilityLabel("产品编号 \(product.productNo)")
    }

    /// 别名条：轻量 tile 容器，左侧来源小标签 + 别名文案，右侧带浅底背景的「修改」按钮。
    private var aliasRow: some View {
        HStack(spacing: AppSpacing.sm) {
            Text(aliasDisplay.badgeLabel)
                .font(AppTypography.captionSmall.weight(.medium))
                .foregroundStyle(AppColor.titanium)
                .lineLimit(1)
                .padding(.horizontal, AppSpacing.sm)
                .padding(.vertical, AppSpacing.xs)
                .background(
                    AppColor.titanium2.opacity(0.18),
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
                .accessibilityHidden(true)

            Text(aliasDisplay.name)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .accessibilityLabel(aliasDisplay.title)

            Spacer(minLength: 0)

            if canManageAlias {
                Button(action: onEditAlias) {
                    HStack(spacing: AppSpacing.xs) {
                        Image(systemName: "pencil")
                            .font(.system(size: 12, weight: .semibold))
                        Text("修改")
                            .font(AppTypography.caption.weight(.medium))
                    }
                    .foregroundStyle(AppColor.brand)
                    .padding(.horizontal, AppSpacing.sm)
                    .frame(height: 32)
                    .background(
                        AppColor.surface,
                        in: RoundedRectangle(cornerRadius: AppRadius.small, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: AppRadius.small, style: .continuous)
                            .strokeBorder(AppColor.hair, lineWidth: 0.5)
                    }
                    // 视觉按钮 32pt，通过透明上下留白把命中区扩到 44pt。
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("修改 \(product.name) 的个人别名")
            }
        }
        .padding(.horizontal, AppSpacing.sm)
        .frame(minHeight: AppControlSize.minimumTouchTarget)
        .frame(maxWidth: .infinity, alignment: .leading)
        .qsInnerTile(cornerRadius: AppRadius.innerTile)
    }

    /// 三列价格 tile：售价用深色突出，采购成本用较浅钛灰色区分；列间以 hairline 分割。
    private var priceTile: some View {
        HStack(alignment: .top, spacing: AppSpacing.sm) {
            priceColumn("台币售价", product.twdSalePrice, isCost: false)
            priceDivider
            priceColumn("马币售价", product.myrSalePrice, isCost: false)
            priceDivider
            priceColumn("采购成本", product.purchaseCost, isCost: true)
        }
        .padding(AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .qsInnerTile(cornerRadius: AppRadius.innerTile)
    }

    private var priceDivider: some View {
        Divider()
            .overlay(AppColor.hair)
    }

    private func priceColumn(_ title: String, _ money: ProductMoney, isCost: Bool) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text(title)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
                .lineLimit(1)

            priceAmount(money, isCost: isCost)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 金额排版：缩小币种代码，放大等宽整数金额并省略 .00；空金额显示破折号。
    @ViewBuilder
    private func priceAmount(_ money: ProductMoney, isCost: Bool) -> some View {
        let amountText = ProductFormatting.formatCompactAmount(money.amount)
        let currency = money.currency.trimmingCharacters(in: .whitespacesAndNewlines)
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
            if let amount = money.amount, !amount.isNaN, !currency.isEmpty {
                Text(currency)
                    .font(AppTypography.captionSmall.weight(.medium))
                    .foregroundStyle(AppColor.titanium)
                    .lineLimit(1)
            }
            Text(amountText)
                .font(AppTypography.accountName.monospacedDigit())
                .foregroundStyle(isCost ? AppColor.titanium : AppColor.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
    }
}
