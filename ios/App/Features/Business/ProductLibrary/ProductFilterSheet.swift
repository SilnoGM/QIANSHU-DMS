import DesignSystem
import ProductCatalog
import SwiftUI

/// 产品库筛选 Sheet：状态、供应商、分类、产品头级联选择。
///
/// 与 Web 产品库筛选能力对齐：默认状态启用；供应商来自字典目录，分类/产品头来自
/// 分类树；供应商变化清空分类/产品头，分类变化清空产品头。
/// UI 采用自适应高度底部抽屉：标题固定、内容区独立滚动、操作栏吸底固定；
/// 底部主按钮按草稿条件实时预览匹配数量，重置仅作用于草稿，点击主按钮才应用并关闭。
struct ProductFilterSheet: View {
    let model: ProductLibraryModel

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var status: ProductStatusFilter
    @State private var supplierValue: String?
    @State private var categoryID: String?
    @State private var productHeadID: String?
    @State private var keyword: String
    @State private var previewTotal: Int?
    @State private var headerHeight: CGFloat = 100
    @State private var sectionsHeight: CGFloat = 360
    @State private var footerHeight: CGFloat = 80

    private static let allOptionID = "ALL"
    /// 内容区滚动高度上限；超过后仅内容区滚动，标题与底部操作栏保持固定。
    private static let maxSectionsHeight: CGFloat = 480
    /// Sheet 总高度上限，避免大字体或超长内容把抽屉顶到满屏。
    private static let maxSheetHeight: CGFloat = 780

    init(model: ProductLibraryModel) {
        self.model = model
        let filters = model.filters
        _status = State(initialValue: filters.status)
        _supplierValue = State(initialValue: filters.supplierValue)
        _categoryID = State(initialValue: filters.categoryID)
        _productHeadID = State(initialValue: filters.productHeadID)
        _keyword = State(initialValue: filters.keyword)
        _previewTotal = State(initialValue: model.hasLoaded && model.errorMessage == nil ? model.total : nil)
    }

    /// 当前草稿筛选条件（尚未应用到列表）。
    private var draftFilters: ProductFilters {
        ProductFilters(
            keyword: keyword,
            status: status,
            supplierValue: supplierValue,
            categoryID: categoryID,
            productHeadID: productHeadID
        )
    }

    private var visibleSectionsHeight: CGFloat {
        min(max(sectionsHeight, 1), Self.maxSectionsHeight)
    }

    /// 自适应 Sheet 高度 = 标题 + 可见内容 + 底部操作栏；底部安全区由系统垫开。
    private var sheetHeight: CGFloat {
        min(headerHeight + visibleSectionsHeight + footerHeight, Self.maxSheetHeight)
    }

    var body: some View {
        ZStack {
            AirBackground()

            VStack(spacing: 0) {
                headerSection

                ScrollView {
                    sectionsContent
                }
                .scrollIndicators(.hidden)
                .frame(height: visibleSectionsHeight)

                footerSection
            }
        }
        .presentationDetents([.height(sheetHeight)])
        .presentationDragIndicator(.hidden)
        .task {
            await model.loadFilterOptionsIfNeeded()
        }
        .task(id: draftFilters) {
            await updatePreview(for: draftFilters)
        }
    }

    // MARK: - 顶部标题区

    private var headerSection: some View {
        VStack(spacing: 0) {
            QsSheetGrabber()

            HStack(alignment: .center, spacing: AppSpacing.md) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("筛选产品")
                        .font(AppTypography.pageTitle)
                        .foregroundStyle(AppColor.ink)
                        .accessibilityAddTraits(.isHeader)

                    Text("当前条件：\(conditionSummary)")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }

                Spacer(minLength: 0)

                QsGlassIconButton(systemImage: "xmark", accessibilityLabel: "关闭筛选") {
                    dismiss()
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
            .padding(.bottom, AppSpacing.md)

            Divider()
                .overlay(AppColor.hair)
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { newValue in
            if abs(newValue - headerHeight) > 0.5 {
                headerHeight = newValue
            }
        }
    }

    /// 当前草稿条件摘要：状态 + 已选供应商/分类/产品头/关键字。
    private var conditionSummary: String {
        var parts = [status.title]
        if let supplierValue {
            let label = model.supplierOptions.first { $0.value == supplierValue }?.filterTitle ?? supplierValue
            parts.append(label)
        }
        if let categoryID {
            let title = categoryOptions.first { $0.id == categoryID }?.title ?? "已选分类"
            parts.append(title)
        }
        if let productHeadID {
            let title = model.productHeadOptions(for: categoryID).first { $0.id == productHeadID }?.title ?? "已选产品头"
            parts.append(title)
        }
        let trimmedKeyword = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedKeyword.isEmpty {
            parts.append("关键词「\(trimmedKeyword)」")
        }
        return parts.joined(separator: " · ")
    }

    // MARK: - 滚动内容区

    private var sectionsContent: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xl) {
            section("产品状态") {
                QsSegmentedTabs(
                    options: ProductStatusFilter.allCases.map {
                        QsSegmentedTabOption(title: $0.title, value: $0)
                    },
                    selection: $status,
                    layout: .equalWidth,
                    style: .light
                )
            }

            section("供应商", trailing: "单选") {
                if model.supplierOptions.isEmpty {
                    hint("筛选项加载中或暂不可用")
                }
                else {
                    chipFlow(
                        options: supplierOptions,
                        selectedID: supplierValue
                    ) { selected in
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                            supplierValue = selected
                            categoryID = nil
                            productHeadID = nil
                        }
                    }
                }
            }

            section("产品分类", trailing: categoryCountText) {
                let options = categoryOptions
                if model.taxonomy == nil {
                    hint("筛选项加载中或暂不可用")
                }
                else if options.count <= 1 {
                    hint("暂无可选分类")
                }
                else {
                    chipFlow(options: options, selectedID: categoryID) { selected in
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                            categoryID = selected
                            productHeadID = nil
                        }
                    }
                }
            }

            section("产品头 / 型号", trailing: categoryID == nil ? "需先选分类" : "单选") {
                productHeadContent
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.top, AppSpacing.lg)
        .padding(.bottom, AppSpacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { newValue in
            if abs(newValue - sectionsHeight) > 0.5 {
                sectionsHeight = newValue
            }
        }
    }

    @ViewBuilder
    private var productHeadContent: some View {
        if categoryID == nil {
            dependencyHint("请先在上方选择一个「产品分类」以筛选产品头")
        }
        else if productHeadOptions.count <= 1 {
            dependencyHint("该分类暂无可选产品头")
        }
        else {
            chipFlow(options: productHeadOptions, selectedID: productHeadID) { selected in
                productHeadID = selected
            }
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    private var supplierOptions: [ProductFilterOption] {
        [ProductFilterOption(id: Self.allOptionID, title: "全部")]
            + model.supplierOptions.map { ProductFilterOption(id: $0.value, title: $0.filterTitle) }
    }

    private var categoryOptions: [ProductFilterOption] {
        [ProductFilterOption(id: Self.allOptionID, title: "全部")]
            + model.categoryOptions(for: supplierValue)
    }

    private var categoryCountText: String? {
        guard model.taxonomy != nil else {
            return nil
        }
        return "共 \(max(categoryOptions.count - 1, 0)) 个分类"
    }

    private var productHeadOptions: [ProductFilterOption] {
        [ProductFilterOption(id: Self.allOptionID, title: "全部")]
            + model.productHeadOptions(for: categoryID)
    }

    // MARK: - 底部操作栏

    /// 吸底操作栏：左侧重置（1/3）+ 右侧查看结果主按钮（2/3）；主按钮显示实时匹配数量。
    private var footerSection: some View {
        VStack(spacing: 0) {
            Divider()
                .overlay(AppColor.hair)

            GeometryReader { proxy in
                let resetWidth = max((proxy.size.width - AppSpacing.sm) / 3, 0)
                HStack(spacing: AppSpacing.sm) {
                    QsSecondaryButton("重置", systemImage: "arrow.counterclockwise") {
                        resetDraft()
                    }
                    .frame(width: resetWidth)

                    QsPrimaryButton(primaryButtonTitle, isDisabled: previewTotal == 0) {
                        apply()
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: AppControlSize.primaryButtonHeight)
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
            .padding(.bottom, AppSpacing.sm)
        }
        .background(AppColor.surface.ignoresSafeArea(edges: .bottom))
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { newValue in
            if abs(newValue - footerHeight) > 0.5 {
                footerHeight = newValue
            }
        }
    }

    private var primaryButtonTitle: String {
        if let previewTotal {
            return "查看 \(previewTotal) 个产品"
        }
        return "查看产品"
    }

    /// 重置草稿条件（回到默认启用并清空关键字/供应商/分类/产品头），不立即关闭或改动列表。
    private func resetDraft() {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
            keyword = ""
            status = .active
            supplierValue = nil
            categoryID = nil
            productHeadID = nil
        }
    }

    /// 实时查询草稿匹配总数：与已应用条件一致时复用列表 total，否则防抖后轻量查询。
    private func updatePreview(for filters: ProductFilters) async {
        if filters == model.filters, model.hasLoaded, model.errorMessage == nil {
            previewTotal = model.total
            return
        }
        previewTotal = nil
        do {
            try await Task.sleep(for: .milliseconds(220))
        }
        catch {
            return
        }
        guard !Task.isCancelled else {
            return
        }
        let count = await model.previewCount(for: filters)
        guard !Task.isCancelled else {
            return
        }
        if let count {
            previewTotal = count
        }
    }

    private func apply() {
        Task {
            await model.applyFilters(draftFilters)
            dismiss()
        }
    }

    // MARK: - 基础视图

    private func section<Content: View>(
        _ title: String,
        trailing: String? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                Text(title)
                    .font(AppTypography.secondary.weight(.semibold))
                    .foregroundStyle(AppColor.ink)
                    .accessibilityAddTraits(.isHeader)

                Spacer(minLength: 0)

                if let trailing {
                    Text(trailing)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                        .lineLimit(1)
                }
            }
            content()
        }
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(AppTypography.caption)
            .foregroundStyle(AppColor.titanium2Text)
            .padding(.vertical, AppSpacing.sm)
    }

    /// 级联依赖空状态：浅灰虚线框 + 提示图标，清晰表达必须先在上级选择。
    private func dependencyHint(_ text: String) -> some View {
        HStack(spacing: AppSpacing.sm) {
            Image(systemName: "info.circle")
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(AppColor.titanium)
                .accessibilityHidden(true)

            Text(text)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, AppSpacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            AppColor.surface.opacity(0.45),
            in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                .strokeBorder(
                    AppColor.titanium2.opacity(0.5),
                    style: StrokeStyle(lineWidth: 1, dash: [6, 5])
                )
        }
    }

    /// 胶囊选项自动换行布局，替代单行横向滚动，避免长分类名称被截断。
    private func chipFlow(
        options: [ProductFilterOption],
        selectedID: String?,
        onSelect: @escaping (String?) -> Void
    ) -> some View {
        QsFlowLayout(spacing: AppSpacing.sm) {
            ForEach(options) { option in
                let isSelected = (selectedID == nil && option.id == Self.allOptionID)
                    || selectedID == option.id
                ProductSelectableChip(title: option.title, isSelected: isSelected) {
                    onSelect(option.id == Self.allOptionID ? nil : option.id)
                }
            }
        }
    }
}

/// 可选择的胶囊选项（筛选 Sheet 与列表已选条件复用风格）。
struct ProductSelectableChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(AppTypography.caption.weight(isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? AppColor.onBrand : AppColor.ink)
                .lineLimit(1)
                .padding(.horizontal, AppSpacing.md)
                .frame(height: 40)
                .background(isSelected ? AppColor.brand : AppColor.surface, in: Capsule())
                .overlay {
                    if !isSelected {
                        Capsule()
                            .strokeBorder(AppColor.hair, lineWidth: 0.75)
                    }
                }
                // 视觉胶囊 40pt，通过透明上下留白把命中区扩到 44pt。
                .padding(.vertical, 2)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
