import Foundation

/// 采购单复制文本生成器：与 Web `purchase-order-copy.logic.ts` 同口径。
///
/// 文本用于微信等外部沟通：金额统一两位小数（历史四位读值四舍五入），备注压平为单行，
/// 只包含当前有效货件（不含已取消货件），不派发编号或推断尚未生成的唛头。
public enum PurchaseOrderCopyTextBuilder {
    /// 生成完整可复制的采购单文本。
    public static func build(detail: PurchaseOrderDetail) -> String {
        let sortedLines = detail.lines.sorted { $0.lineNumber < $1.lineNumber }
        var productNames: [String: String] = [:]
        for line in sortedLines {
            productNames[line.id] = text(line.productName)
        }

        let lineText: String
        if sortedLines.isEmpty {
            lineText = "暂无采购产品明细"
        }
        else {
            lineText = sortedLines.map { line in
                let base = "产品名：\(text(line.productName))*\(line.quantity)\n金额小计：\(money(line.actualPurchaseUnitPriceAmount))*\(line.quantity)=\(money(line.lineTotalAmount))"
                if let remark = flattenRemark(line.description) {
                    return "\(base)\n备注：\(remark)"
                }
                return base
            }
            .joined(separator: "\n\n")
        }

        let activeParts = detail.parts
            .filter { $0.status != .cancelled }
            .sorted { $0.partNumber < $1.partNumber }
        let partsText: String
        if activeParts.isEmpty {
            partsText = "暂无预定义货件"
        }
        else {
            partsText = activeParts.map { part in
                let number = String(format: "%02d", part.partNumber)
                let items = part.items
                    .sorted { $0.lineNumber < $1.lineNumber }
                    .map { productNames[$0.purchaseOrderLineID] ?? "产品信息不可用" }
                    .joined(separator: "+")
                let products = items.isEmpty ? "产品信息不可用" : items
                let mark = part.shippingMarkText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let shippingMark = mark.isEmpty
                    ? "待派发"
                    : "【\(mark)】\(part.shippingMarkSuffix ?? "")"
                return "货件-\(number)：\(products)\n唛头：\(shippingMark)"
            }
            .joined(separator: "\n\n")
        }

        let pasteHint = "请将上述货件唛头贴到对应的包装箱 / 货物上"
        let orderRemark: String
        if let customRemark = flattenRemark(detail.remark) {
            orderRemark = "\(pasteHint)；\(customRemark)"
        }
        else {
            orderRemark = pasteHint
        }

        let header = "【\(text(detail.orderNo))】\n供应商：\(text(detail.supplier.label))\n采购日期：\(text(detail.orderDate))"
        let amounts = "总价：\(money(detail.amounts.purchaseTotalAmount))\n订金：\(money(detail.amounts.depositDueAmount))\n尾款：\(money(detail.amounts.balanceDueAmount))"
        return [
            header,
            "[采购产品明细]\n\(lineText)",
            amounts,
            partsText,
            "采购备注：\(orderRemark)",
        ].joined(separator: "\n\n")
    }

    private static func text(_ value: String?, fallback: String = "未记录") -> String {
        let collapsed = value?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ") ?? ""
        return collapsed.isEmpty ? fallback : collapsed
    }

    private static func money(_ raw: String?) -> String {
        PurchaseOrderAmountRevisionLogic.formatPlainMoneyString(raw) ?? "未记录"
    }

    /// 备注在文本通道里压成一行：拆行、去首尾空白、折叠内部空白、丢弃空行后用全角分号连接。
    private static func flattenRemark(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let lines = raw
            .split(whereSeparator: \.isNewline)
            .map { line in
                line.trimmingCharacters(in: .whitespacesAndNewlines)
                    .split(whereSeparator: \.isWhitespace)
                    .joined(separator: " ")
            }
            .filter { !$0.isEmpty }
        return lines.isEmpty ? nil : lines.joined(separator: "；")
    }
}
