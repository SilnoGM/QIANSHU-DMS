import Foundation

/// 采购待办「付款」纯逻辑：入口资格、应付款项可选判定、Web 付款链接与复制文案。
///
/// 与 Web `purchase-order-list-payment-action.vue` / `purchase-payments.logic.ts` 保持一致：
/// 仅已确认且未付清的待付款任务展示入口；必须显式选择待付款项；复制文案内链接指向 Web 财务
/// 采购付款页 hash 深链（不在移动端打开财务工作台，也不执行付款）。
public enum PurchaseOrderPaymentLogic {
    /// 待办「付款」入口资格：具备付款权限、订单已确认且未付清。
    public static func canShowPaymentAction(
        item: PurchaseOrderListItem,
        permissions: [String]
    ) -> Bool {
        permissions.contains(PurchaseOrdersLogic.paymentPermission)
            && item.orderStatus == .confirmed
            && item.paymentStatus != .paid
    }

    /// 应付款项是否可复制：状态待付款且待付金额为合法非零两位小数金额。
    public static func canPay(_ payable: PurchaseOrderPayable) -> Bool {
        normalizedRemainingAmount(payable) != nil
    }

    /// 待付款项规范化后的两位小数待付金额；不可付款返回 nil。
    public static func normalizedRemainingAmount(_ payable: PurchaseOrderPayable) -> String? {
        guard payable.status == .pendingPayment else { return nil }
        guard let normalized = try? PurchaseOrderAmountRevisionLogic.normalizeMoneyInput(
            payable.remainingAmount
        ), normalized != "0.00" else {
            return nil
        }
        return normalized
    }

    /// 款项排序：定金在前、尾款在后（与 Web 一致）。
    public static func orderedItems(_ items: [PurchaseOrderPayable]) -> [PurchaseOrderPayable] {
        items.sorted { left, right in
            let leftOrder = left.paymentType == .balance ? 1 : 0
            let rightOrder = right.paymentType == .balance ? 1 : 0
            return leftOrder < rightOrder
        }
    }

    /// 付款弹窗客户展示：优先订单客户名，空值按采购类型回退公司备货/未记录客户。
    public static func customerDisplay(_ detail: PurchaseOrderDetail) -> String {
        let direct = detail.customerName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !direct.isEmpty { return direct }
        let source = detail.sourceSalesOrder?.customerName.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !source.isEmpty { return source }
        return detail.purchaseType == .stock ? "公司备货" : "未记录客户"
    }

    /// 生成与 Web 一致的采购付款深链（保留部署路径并使用 hash 路由）。
    ///
    /// 仅接受 `http`/`https` 且带 host 的基础地址；`payableID` 按路径段编码。
    public static func buildPaymentLink(
        webBaseURL: URL?,
        payableID: String
    ) -> String? {
        guard let baseURL = webBaseURL,
              let scheme = baseURL.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = baseURL.host,
              !host.isEmpty,
              !payableID.isEmpty
        else {
            return nil
        }
        var components = URLComponents()
        components.scheme = scheme
        components.host = host
        components.port = baseURL.port
        var path = baseURL.path
        while path.hasSuffix("/") {
            path.removeLast()
        }
        components.path = path
        guard let baseString = components.string, !baseString.isEmpty else { return nil }
        let encodedID = payableID.addingPercentEncoding(
            withAllowedCharacters: .urlPathAllowed
        ) ?? payableID
        return "\(baseString)/#/qs-finance/realtime-payments/purchase-payments/\(encodedID)"
    }

    /// 生成复制到剪贴板的采购付款申请文案。
    ///
    /// 不可付款或环境缺少合法 Web 地址时抛出 `PurchaseOrderValidationError`（可直接展示）。
    public static func buildCopyText(
        detail: PurchaseOrderDetail,
        payable: PurchaseOrderPayable,
        webBaseURL: URL?
    ) throws -> String {
        guard let amount = normalizedRemainingAmount(payable) else {
            throw PurchaseOrderValidationError(message: "该款项当前不可复制付款信息")
        }
        guard let link = buildPaymentLink(webBaseURL: webBaseURL, payableID: payable.id) else {
            throw PurchaseOrderValidationError(message: "当前环境未配置 Web 地址，无法生成付款链接")
        }
        let supplierName = detail.supplier.label.trimmingCharacters(in: .whitespacesAndNewlines)
        let supplier = supplierName.isEmpty ? "—" : supplierName
        return "【采购付款申请】\n\n采购订单：\(detail.orderNo)\n供应商：\(supplier)\n本次申请支付 [\(payable.paymentType.title)]：\(amount) 元。\n\n付款链接：\n\(link)"
    }
}
