import Foundation

/// 木架付款列表纯逻辑：改金额资格、可用凭证分类、展示金额与复制付款申请文案。
public enum PackagingPaymentLogic {
    /// 修改金额所需权限（与 Web 一致：列表权限外还需提报权限）。
    public static let changeAmountPermission = "packaging-costs:create"
    /// 复制申请成功提示。
    public static let copySuccessMessage = "已复制付款申请，可粘贴发送给财务"
    /// 金额修改成功提示。
    public static let amountUpdatedMessage = "金额已更新"
    /// 列表页简介（与 Web 一致）。
    public static let listDescription = "查看本人打木架费用提报的付款状态；待付款可修改金额，付款由财务确认。"
    /// 金额修改输入错误文案。
    public static let invalidAmountMessage = "请输入大于 0 且最多两位小数的金额"
    /// 金额修改失败/结果未知后的重新加载提示。
    public static let reloadBeforeEditMessage = "保存结果未知或提报已被付款，请先重新加载最新状态再修改。"

    /// 当前账号是否可修改该记录的金额：需具备 `packaging-costs:create` 且仅待付款。
    public static func canChangeAmount(
        record: PackagingPaymentRecord,
        permissions: [String]
    ) -> Bool {
        permissions.contains(changeAmountPermission) && record.status == .pendingPayment
    }

    /// 记录应展示的凭证分类：始终包含包装完成与报价，仅已付款且存在付款截图时追加付款。
    public static func availableProofKinds(for record: PackagingPaymentRecord) -> [PackagingProofKind] {
        var kinds: [PackagingProofKind] = [.packaging, .quotation]
        if record.status == .paid, record.paymentReceipt?.voucher != nil {
            kinds.append(.payment)
        }
        return kinds
    }

    /// 列表金额展示（如 `CNY 45.00`）。
    public static func displayAmount(_ record: PackagingPaymentRecord) -> String {
        "\(record.currencyCode) \(PackagingCostLogic.formatAmount(record.amount))"
    }

    /// 列表关键词归一化：去首尾空白，空串返回空串供调用方转 nil。
    public static func normalizedKeyword(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 生成与 Web 一致的付款申请复制文案；缺少合法 Web 地址返回 nil。
    public static func copyText(
        for record: PackagingPaymentRecord,
        webBaseURL: URL?
    ) -> String? {
        PackagingCostLogic.buildPaymentText(
            requestID: record.id,
            shippingMarkText: record.shippingMarkText,
            packagingVendor: record.packagingVendor,
            packagingTypeName: record.packagingTypeName,
            amount: record.amount,
            webBaseURL: webBaseURL
        )
    }

    /// 页签标题：名称 + 计数（计数未加载时仅显示名称）。
    public static func tabTitle(
        for filter: PackagingPaymentStatusFilter,
        counts: PackagingPaymentStatusCounts?
    ) -> String {
        guard let counts else { return filter.title }
        return "\(filter.title) \(counts.count(for: filter))"
    }
}
