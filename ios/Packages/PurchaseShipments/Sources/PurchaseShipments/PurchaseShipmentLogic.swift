import Foundation

/// 到仓货件纯逻辑：查询规范化、仓库选项与计数、展示回退、动作资格（仅只读能力）。
public enum ShipmentLogic {
    /// 到仓货件页读取销售资料（复制出货信息/销售详情）所需权限。
    public static let salesOrdersReadPermission = "sales-orders:read"

    /// 关键词规范化：trim 后按服务端 128 上限截断。
    public static func normalizedKeyword(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return String(trimmed.prefix(ShipmentLimits.maxKeywordLength))
    }

    /// 是否显示「复制出货信息」：仅已到仓且货件自身处于已到仓视图、具备销售读取权限。
    public static func canShowShippingInfo(
        row: ShipmentListItem,
        permissions: [String]
    ) -> Bool {
        row.viewStatus == .warehouseReceived
            && permissions.contains(salesOrdersReadPermission)
    }

    /// 是否可在详情中查看销售订单。
    public static func canOpenSalesDetail(
        salesSource: ShipmentSalesSource?,
        permissions: [String]
    ) -> Bool {
        salesSource != nil && permissions.contains(salesOrdersReadPermission)
    }

    /// 货件编号展示：缺失显示「未编号」。
    public static func shipmentNoText(_ shipmentNo: String?) -> String {
        let trimmed = shipmentNo?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? "未编号" : trimmed
    }

    /// 唛头缺失文案：待审核为「待派发」，其余为「未记录唛头」。
    public static func missingShippingMarkText(for status: ShipmentViewStatus) -> String {
        status == .pendingReview ? "待派发" : "未记录唛头"
    }

    /// 无销售来源文案。
    public static func sourceEmptyText(purchaseType: ShipmentPurchaseType) -> String {
        purchaseType == .stock
            ? "备货采购，无关联销售订单"
            : "未记录销售来源"
    }

    /// 目的地仓库展示文案：未记录 / 未知仓库 / 已停用 / 正常 label。
    public static func destinationWarehouseText(
        value: String?,
        descriptor: ShipmentDestinationWarehouse?
    ) -> String {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty else { return "未记录" }
        guard let descriptor, descriptor.known else {
            return "\(trimmed)（未知仓库）"
        }
        let label = descriptor.label?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let display = label.isEmpty ? trimmed : label
        return descriptor.effectiveEnabled ? display : "\(display)（已停用）"
    }

    /// 列表项目的地仓库展示。
    public static func destinationWarehouseText(for item: ShipmentListItem) -> String {
        destinationWarehouseText(
            value: item.destinationWarehouseValue,
            descriptor: item.destinationWarehouse
        )
    }

    /// 详情目的地仓库展示。
    public static func destinationWarehouseText(for detail: ShipmentDetail) -> String {
        destinationWarehouseText(
            value: detail.destinationWarehouseValue,
            descriptor: detail.destinationWarehouse
        )
    }

    /// 构建仓库筛选页签：全部仓库 + 字典项（停用标注）+ 历史未知选中值。
    ///
    /// `dictionary == nil` 表示字典尚未加载或缺失，此时仅保留全部仓库与已选历史值。
    public static func warehouseOptions(
        dictionary: [ShipmentWarehouseDictionaryItem]?,
        selectedValue: String?
    ) -> [ShipmentWarehouseOption] {
        var options = [ShipmentWarehouseOption(value: nil, title: "全部仓库")]
        let items = dictionary ?? []
        for item in items {
            let title = item.isEnabled ? item.label : "\(item.label)（已停用）"
            options.append(ShipmentWarehouseOption(value: item.value, title: title))
        }
        let selected = selectedValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !selected.isEmpty, !items.contains(where: { $0.value == selected }) {
            let title = dictionary == nil ? selected : "\(selected)（未知仓库）"
            options.append(ShipmentWarehouseOption(value: selected, title: title))
        }
        return options
    }

    /// 状态页签计数：计数失败或未加载返回 nil（不显示虚假 0）。
    public static func viewTabCount(
        view: ShipmentView,
        counts: ShipmentStatusCounts?,
        countsFailed: Bool
    ) -> Int? {
        guard !countsFailed, let counts else { return nil }
        return counts.count(for: view)
    }

    /// 仓库页签计数：全部仓库取全局计数；具体仓库取逐仓库计数（无该仓库条目返回 nil）。
    public static func warehouseTabCount(
        warehouseValue: String?,
        view: ShipmentView,
        counts: ShipmentStatusCounts?,
        countsFailed: Bool
    ) -> Int? {
        guard !countsFailed, let counts else { return nil }
        guard let warehouseValue else {
            return counts.count(for: view)
        }
        return counts.warehouseCount(for: warehouseValue, view: view)
    }
}
