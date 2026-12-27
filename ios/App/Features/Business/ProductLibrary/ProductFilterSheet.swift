import DesignSystem
import ProductCatalog
import SwiftUI

/// 产品库筛选 Sheet：状态、供应商、分类、产品头级联选择。
///
/// 与 Web 产品库筛选能力对齐：默认状态启用；供应商来自字典目录，分类/产品头来自
/// 分类树；供应商变化清空分类/产品头，分类变化清空产品头；应用后回到第 1 页。
struct ProductFilterSheet: View {
    let model: ProductLibraryModel

    @Environment(\.dismiss) private var dismiss
    @State private var status: ProductStatusFilter
    @State private var supplierValue: String?
    @State private var categoryID: String?
    @State private var productHeadID: String?

    private static let allOptionID = "ALL"

    init(model: ProductLibraryModel) {
        self.model = model
        let filters = model.filters
        _status = State(initialValue: filters.status)
        _supplierValue = State(initialValue: filters.supplierValue)
        _categoryID = State(initialValue: filters.categoryID)
        _productHeadID = State(initialValue: filters.productHeadID)
    }

    var body: some View {
        ZStack {
            AirBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.xl) {
                    header

                    section("状态") {
                        QsSegmentedTabs(
                            options: ProductStatusFilter.allCases.map {
                                QsSegmentedTabOption(title: $0.title, value: $0)
                            },
                            selection: $status,
                            layout: .equalWidth
                        )
                    }

                    section("供应商") {
                        if model.supplierOptions.isEmpty {
                            hint("筛选项加载中或暂不可用")
                        }
                        else {
                            chipRow(
                                options: supplierOptions,
                                selectedID: supplierValue
                            ) { selected in
                                supplierValue = selected
                                categoryID = nil
                                productHeadID = nil
                            }
                        }
                    }

                    section("分类") {
                        let options = categoryOptions
                        if model.taxonomy == nil {
                            hint("筛选项加载中或暂不可用")
                        }
                        else if options.isEmpty {
                            hint("暂无可选分类")
                        }
                        else {
                            chipRow(options: options, selectedID: categoryID) { selected in
                                categoryID = selected
                                productHeadID = nil
                            }
                        }
                    }

                    section("产品头") {
                        let options = productHeadOptions
                        if categoryID == nil {
                            hint("选择分类后可选择产品头")
                        }
                        else if options.isEmpty {
                            hint("该分类暂无可选产品头")
                        }
                        else {
                            chipRow(options: options, selectedID: productHeadID) { selected in
                                productHeadID = selected
                            }
                        }
                    }

                    controls
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.xl)
                .padding(.bottom, AppSpacing.xxl)
            }
            .scrollIndicators(.hidden)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .task {
            await model.loadFilterOptionsIfNeeded()
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: AppSpacing.md) {
            Text("筛选产品")
                .font(AppTypography.pageTitle)
                .foregroundStyle(AppColor.ink)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 0)

            QsGlassIconButton(systemImage: "xmark", accessibilityLabel: "关闭筛选") {
                dismiss()
            }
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

    private var productHeadOptions: [ProductFilterOption] {
        [ProductFilterOption(id: Self.allOptionID, title: "全部")]
            + model.productHeadOptions(for: categoryID)
    }

    private var controls: some View {
        VStack(spacing: AppSpacing.sm) {
            QsPrimaryButton("应用筛选") {
                apply()
            }
            HStack(spacing: AppSpacing.sm) {
                QsSecondaryButton("重置") {
                    Task {
                        await model.resetAllFilters()
                        dismiss()
                    }
                }
                QsSecondaryButton("取消") {
                    dismiss()
                }
            }
        }
    }

    private func apply() {
        let next = ProductFilters(
            keyword: model.filters.keyword,
            status: status,
            supplierValue: supplierValue,
            categoryID: categoryID,
            productHeadID: productHeadID
        )
        Task {
            await model.applyFilters(next)
            dismiss()
        }
    }

    private func section<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text(title)
                .font(AppTypography.secondary.weight(.semibold))
                .foregroundStyle(AppColor.ink)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(AppTypography.caption)
            .foregroundStyle(AppColor.titanium2Text)
            .padding(.vertical, AppSpacing.sm)
    }

    private func chipRow(
        options: [ProductFilterOption],
        selectedID: String?,
        onSelect: @escaping (String?) -> Void
    ) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: AppSpacing.sm) {
                ForEach(options) { option in
                    let isSelected = (selectedID == nil && option.id == Self.allOptionID)
                        || selectedID == option.id
                    ProductSelectableChip(title: option.title, isSelected: isSelected) {
                        onSelect(option.id == Self.allOptionID ? nil : option.id)
                    }
                }
            }
            .padding(.vertical, AppSpacing.xs)
        }
        .scrollIndicators(.hidden)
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
                .frame(minHeight: AppControlSize.minimumTouchTarget)
                .background(isSelected ? AppColor.brand : AppColor.tile, in: Capsule())
                .overlay {
                    if !isSelected {
                        Capsule()
                            .strokeBorder(AppColor.hair, lineWidth: 0.5)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
