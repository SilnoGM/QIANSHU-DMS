import Foundation

/// 产品库筛选选项组合逻辑（对齐 Web：供应商来自字典目录，分类/产品头来自分类树级联）。
public enum ProductFilterOptions {
    /// 供应商筛选项：优先使用字典目录顺序与名称；字典为空/失败时回退分类树供应商值。
    public static func suppliers(
        tree: ProductTaxonomyTree?,
        dictionary: [ProductSupplierOption]
    ) -> [ProductSupplierOption] {
        if !dictionary.isEmpty {
            return dictionary
        }
        return (tree?.suppliers ?? []).map { supplier in
            ProductSupplierOption(
                value: supplier.supplierValue,
                label: supplier.supplierValue,
                isEnabled: true
            )
        }
    }

    /// 供应商值 → 展示名称映射。
    public static func supplierLabels(
        tree: ProductTaxonomyTree?,
        dictionary: [ProductSupplierOption]
    ) -> [String: String] {
        var labels: [String: String] = [:]
        for supplier in tree?.suppliers ?? [] {
            labels[supplier.supplierValue] = supplier.supplierValue
        }
        for option in dictionary {
            labels[option.value] = option.label
        }
        return labels
    }

    /// 分类筛选项：选定供应商时只返回该供应商下分类，并省略重复的供应商前缀；
    /// 未选供应商时返回全部「供应商 · 分类」。
    public static func categories(
        tree: ProductTaxonomyTree?,
        supplierValue: String?,
        supplierLabels: [String: String]
    ) -> [ProductFilterOption] {
        guard let tree else { return [] }
        let suppliers = tree.suppliers.filter { supplier in
            guard let supplierValue else { return true }
            return supplier.supplierValue == supplierValue
        }
        return suppliers.flatMap { supplier -> [ProductFilterOption] in
            let supplierLabel = supplierLabels[supplier.supplierValue] ?? supplier.supplierValue
            return supplier.categories.map { category in
                ProductFilterOption(
                    id: category.id,
                    title: supplierValue == nil ? "\(supplierLabel) · \(category.name)" : category.name
                )
            }
        }
    }

    /// 产品头筛选项：未选分类时为空；选定分类后返回该分类下的产品头。
    public static func productHeads(
        tree: ProductTaxonomyTree?,
        categoryID: String?
    ) -> [ProductFilterOption] {
        guard let tree, let categoryID else { return [] }
        for supplier in tree.suppliers {
            if let category = supplier.categories.first(where: { $0.id == categoryID }) {
                return category.productHeads.map { head in
                    ProductFilterOption(id: head.id, title: head.name)
                }
            }
        }
        return []
    }
}
