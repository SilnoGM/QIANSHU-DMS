import Foundation

/// 发海快纯逻辑：入口资格、仓库渠道映射、摘要字段、优集必填校验与请求裁剪。
public enum SeaExpressDispatchLogic {
    /// 发海快所需权限。
    public static let dispatchPermission = "sea-express:dispatch"

    /// 允许发海快的仓库稳定值 → 渠道映射（与 Server/Web 一致）。
    ///
    /// 瑞达仓库值以 `YOUJI.` 开头，不能按 `YJ.` 前缀推断。
    public static let warehouseVendors: [String: SeaExpressVendor] = [
        "SLH.SZ.BA.SJJD.HSNP.B5": .slh,
        "SLH.SZ.BA.SJ.BRDWLY.17-21": .slh,
        "YJ.594540.DGHM.ZTBHCG.B.DXM": .youji,
        "YOUJI.SZ.BA.RUIDA.CB.WH.NO.2": .youji,
    ]

    // MARK: - 入口与仓库

    /// 按目的地仓库稳定值解析海快渠道；不支持发海快的仓库返回 nil。
    public static func resolveVendor(destinationWarehouseValue: String?) -> SeaExpressVendor? {
        guard let destinationWarehouseValue else { return nil }
        return warehouseVendors[destinationWarehouseValue]
    }

    /// 目的地仓库是否支持发海快。
    public static func isSeaExpressWarehouse(_ destinationWarehouseValue: String?) -> Bool {
        resolveVendor(destinationWarehouseValue: destinationWarehouseValue) != nil
    }

    /// 是否优集渠道仓库。
    public static func isYoujiWarehouse(_ destinationWarehouseValue: String?) -> Bool {
        resolveVendor(destinationWarehouseValue: destinationWarehouseValue) == .youji
    }

    /// 到仓货件列表是否展示「发海快」行内动作。
    ///
    /// 仅已到仓视图且行状态为 `WAREHOUSE_RECEIVED`、仓库在渠道映射内且具备
    /// `sea-express:dispatch` 权限时展示；与 Web 入口条件一致。
    public static func canShowDispatchAction(
        row: ShipmentListItem,
        view: ShipmentView,
        permissions: [String]
    ) -> Bool {
        view == .warehouseReceived
            && row.viewStatus == .warehouseReceived
            && permissions.contains(dispatchPermission)
            && isSeaExpressWarehouse(row.destinationWarehouseValue)
    }

    // MARK: - 摘要

    /// 生成发海快弹窗的货件摘要字段（顺序与 Web 一致）。
    public static func summaryFields(for item: ShipmentListItem) -> [SeaExpressSummaryField] {
        let shipmentNo = trimmed(item.shipmentNo) ?? "未编号"
        let partLabel = String(format: "货件-%02d", item.partNumber)
        let purchaseOrder = "\(item.purchaseOrder.orderNo) · \(partLabel)"
        let salesOrderNo = trimmed(item.salesSource?.orderNo) ?? "备货采购"
        let customer = trimmed(item.salesSource?.customerName) ?? "—"
        let warehouse = trimmed(item.destinationWarehouse?.label)
            ?? trimmed(item.destinationWarehouseValue)
            ?? "—"
        let supplier = trimmed(item.supplier.label) ?? "—"
        let carrierMark = trimmed(item.shippingMarkText) ?? "—"
        let products = item.lineSummary.previews.map { preview -> String in
            preview.quantity > 1 ? "\(preview.productName)×\(preview.quantity)" : preview.productName
        }.joined(separator: "、")
        return [
            SeaExpressSummaryField(key: "shipmentNo", label: "货件编号", value: shipmentNo),
            SeaExpressSummaryField(key: "purchaseOrder", label: "所属采购单", value: purchaseOrder),
            SeaExpressSummaryField(key: "salesOrderNo", label: "销售单号", value: salesOrderNo),
            SeaExpressSummaryField(key: "customer", label: "客户", value: customer),
            SeaExpressSummaryField(key: "warehouse", label: "出货仓库", value: warehouse),
            SeaExpressSummaryField(key: "supplier", label: "供应商", value: supplier),
            SeaExpressSummaryField(key: "carrierMark", label: "发货唛头", value: carrierMark),
            SeaExpressSummaryField(key: "products", label: "产品", value: products.isEmpty ? "—" : products),
        ]
    }

    // MARK: - 校验与提交

    /// 校验优集必填字段与重量/运费格式；顺联航恒通过。
    public static func validateDispatch(
        vendor: SeaExpressVendor,
        grossWeightKg: String,
        freightAmountCny: String,
        warehouseReceiptReference: String,
        goodsName: String
    ) -> SeaExpressDispatchValidationError? {
        guard vendor == .youji else { return nil }
        let weight = trimmed(grossWeightKg) ?? ""
        let freight = trimmed(freightAmountCny) ?? ""
        let receipt = trimmed(warehouseReceiptReference) ?? ""
        let goods = trimmed(goodsName) ?? ""
        if weight.isEmpty || freight.isEmpty || receipt.isEmpty || goods.isEmpty {
            return .youjiRequired
        }
        guard isValidDispatchDecimal(weight), isPositiveDispatchDecimal(weight) else {
            return .weightInvalid
        }
        guard isValidDispatchDecimal(freight) else {
            return .freightInvalid
        }
        return nil
    }

    /// 按渠道构造提交快照：顺联航固定只带货件 ID；优集携带去空白后的四个字段。
    public static func makeSubmission(
        shipmentID: String,
        vendor: SeaExpressVendor,
        grossWeightKg: String,
        freightAmountCny: String,
        warehouseReceiptReference: String,
        goodsName: String
    ) -> SeaExpressDispatchSubmission {
        switch vendor {
        case .slh:
            return SeaExpressDispatchSubmission(
                shipmentID: shipmentID,
                vendor: .slh,
                grossWeightKg: nil,
                freightAmountCny: nil,
                warehouseReceiptReference: nil,
                goodsName: nil
            )
        case .youji:
            return SeaExpressDispatchSubmission(
                shipmentID: shipmentID,
                vendor: .youji,
                grossWeightKg: trimmed(grossWeightKg),
                freightAmountCny: trimmed(freightAmountCny),
                warehouseReceiptReference: trimmed(warehouseReceiptReference),
                goodsName: trimmed(goodsName)
            )
        }
    }

    /// 校验最多两位小数的非负十进制字符串（与 Server/Web 正则一致）。
    ///
    /// 允许整数 0 或以 1–9 开头且最多 28 位；禁止前导零、符号、千分位与科学计数法。
    public static func isValidDispatchDecimal(_ raw: String) -> Bool {
        let segments = raw.split(separator: ".", omittingEmptySubsequences: false)
        guard segments.count == 1 || segments.count == 2 else { return false }
        let integer = String(segments[0])
        guard !integer.isEmpty, integer.count <= 28 else { return false }
        guard integer.allSatisfy({ $0.isASCII && $0.isNumber }) else { return false }
        if integer.count > 1, integer.hasPrefix("0") {
            return false
        }
        if segments.count == 2 {
            let fraction = String(segments[1])
            guard (1...2).contains(fraction.count) else { return false }
            guard fraction.allSatisfy({ $0.isASCII && $0.isNumber }) else { return false }
        }
        return true
    }

    /// 判断合法十进制字符串是否大于 0。
    public static func isPositiveDispatchDecimal(_ raw: String) -> Bool {
        let segments = raw.split(separator: ".", omittingEmptySubsequences: false)
        guard let integer = segments.first else { return false }
        if integer.contains(where: { $0 != "0" }) {
            return true
        }
        guard segments.count == 2 else { return false }
        return segments[1].contains(where: { $0 != "0" })
    }

    private static func trimmed(_ value: String?) -> String? {
        let text = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return text.isEmpty ? nil : text
    }
}
