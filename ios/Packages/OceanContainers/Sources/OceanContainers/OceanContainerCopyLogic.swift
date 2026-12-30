import Foundation

/// 海运柜次收件信息复制纯逻辑（与 Web `recipient-copy.logic.ts` / `address-copy.ts` 对齐）。
public enum OceanContainerCopyLogic {
    /// 复制成功提示。
    public static let copySuccessMessage = "收件信息已复制"
    /// 复制失败提示。
    public static let copyFailedMessage = "复制失败，请重试或检查剪贴板权限"

    /// 去掉地址开头一级「中国台湾/中國台灣」及随后空白；地址恰好只有国家名时按业务口径保留「台湾」。
    ///
    /// 仅处理开头一处，不改动正文；不剥离「台湾/臺灣」省名（与出货信息复制的两级剥离规则不同）。
    public static func stripAddressCountryPrefix(_ address: String?) -> String {
        let value = address?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !value.isEmpty else { return "" }
        let countryPrefixes = ["中国台湾", "中國台灣"]
        for prefix in countryPrefixes where value.hasPrefix(prefix) {
            var stripped = String(value.dropFirst(prefix.count))
            stripped = String(stripped.drop(while: { $0.isWhitespace }))
            if !stripped.isEmpty {
                return stripped
            }
            // 边界：地址只有「中国台湾」时只去掉「中国/中國」，保留「台湾/台灣」。
            return String(value.dropFirst(2))
        }
        return value
    }

    /// 生成复制到剪贴板的收件信息文本：固定中文模板，缺失值留空，不输出占位符。
    public static func recipientCopyText(
        recipientName: String?,
        recipientPhone: String?,
        recipientAddress: String?,
        remark: String?
    ) -> String {
        [
            "客户姓名：\(trimmed(recipientName))",
            "客户电话：\(trimmed(recipientPhone))",
            "收件地址：\(stripAddressCountryPrefix(recipientAddress))",
            "备注：\(trimmed(remark))",
        ].joined(separator: "\n")
    }

    /// 基于明细行生成复制文本。
    public static func recipientCopyText(for line: OceanContainerLine) -> String {
        recipientCopyText(
            recipientName: line.recipientName,
            recipientPhone: line.recipientPhone,
            recipientAddress: line.recipientAddress,
            remark: line.remark
        )
    }

    private static func trimmed(_ value: String?) -> String {
        value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }
}
