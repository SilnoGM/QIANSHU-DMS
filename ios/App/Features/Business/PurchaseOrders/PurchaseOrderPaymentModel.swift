import Foundation
import Observation
import PurchaseOrders

/// 待办采购「付款」复制付款信息模型：并行重读最新订单详情与定金/尾款应付明细。
///
/// 必须显式选择可付款项后才允许复制；订单状态变化或没有可付款项时刷新父列表并展示不可用提示，
/// 401 交会话失效；只生成文案与 Web 深链，不执行付款或跳转财务工作台。
@MainActor
@Observable
final class PurchaseOrderPaymentModel {
    let orderID: String
    let detailService: (any PurchaseOrdersServing)?
    let paymentService: (any PurchaseOrderPaymentsServing)?
    let webBaseURL: URL?
    private let onUnauthorized: @MainActor () -> Void
    private let onRefreshRequested: @MainActor () async -> Void

    private(set) var detail: PurchaseOrderDetail?
    private(set) var payableOrder: PurchaseOrderPayableOrder?
    private(set) var selectedPayableID: String?
    private(set) var isLoading = true
    private(set) var errorMessage: String?

    init(
        orderID: String,
        detailService: (any PurchaseOrdersServing)?,
        paymentService: (any PurchaseOrderPaymentsServing)?,
        webBaseURL: URL?,
        onUnauthorized: @escaping @MainActor () -> Void,
        onRefreshRequested: @escaping @MainActor () async -> Void
    ) {
        self.orderID = orderID
        self.detailService = detailService
        self.paymentService = paymentService
        self.webBaseURL = webBaseURL
        self.onUnauthorized = onUnauthorized
        self.onRefreshRequested = onRefreshRequested
    }

    /// 按定金在前、尾款在后排序的应付款项。
    var orderedItems: [PurchaseOrderPayable] {
        PurchaseOrderPaymentLogic.orderedItems(payableOrder?.items ?? [])
    }

    /// 当前选中的应付款项。
    var selectedPayable: PurchaseOrderPayable? {
        guard let selectedPayableID else { return nil }
        return orderedItems.first { $0.id == selectedPayableID }
    }

    /// 是否存在可复制的待付款项。
    var hasSelectablePayable: Bool {
        orderedItems.contains { PurchaseOrderPaymentLogic.canPay($0) }
    }

    /// 当前环境是否具备合法 Web 深链基础地址。
    var isWebBaseURLValid: Bool {
        PurchaseOrderPaymentLogic.buildPaymentLink(
            webBaseURL: webBaseURL,
            payableID: "probe"
        ) != nil
    }

    /// 复制按钮是否可用。
    var canCopy: Bool {
        guard !isLoading, detail != nil, let selected = selectedPayable else { return false }
        return PurchaseOrderPaymentLogic.canPay(selected) && isWebBaseURLValid
    }

    /// 款项选择区提示文案（与 Web 一致）。
    var selectionHint: String {
        hasSelectablePayable
            ? "选择定金或尾款后复制付款信息。已付清或无需付款的款项不可选。"
            : "采购订单已付清或状态已变化，当前无法复制付款信息，已刷新列表。"
    }

    /// 加载或重试：重读订单详情与应付明细并清空旧选择。
    func load() async {
        guard let detailService, let paymentService else {
            isLoading = false
            errorMessage = PurchaseOrderError.notConfigured.userMessage
            return
        }
        isLoading = true
        errorMessage = nil
        detail = nil
        payableOrder = nil
        selectedPayableID = nil
        do {
            async let orderTask = detailService.detail(id: orderID)
            async let payableTask = paymentService.payables(orderID: orderID)
            let (loadedDetail, loadedPayables) = try await (orderTask, payableTask)
            isLoading = false
            guard loadedDetail.orderStatus == .confirmed else {
                errorMessage = "采购订单已付清或状态已变化，当前无法复制付款信息，已刷新列表。"
                await onRefreshRequested()
                return
            }
            detail = loadedDetail
            payableOrder = loadedPayables
            if !loadedPayables.items.contains(where: PurchaseOrderPaymentLogic.canPay) {
                await onRefreshRequested()
            }
        }
        catch is CancellationError {
            isLoading = false
        }
        catch {
            isLoading = false
            if let purchaseError = error as? PurchaseOrderError {
                if purchaseError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                errorMessage = purchaseError.userMessage
            }
            else {
                errorMessage = "付款信息加载失败，请重试"
            }
        }
    }

    /// 选择可付款项；不可付款项忽略。
    func select(_ payable: PurchaseOrderPayable) {
        guard PurchaseOrderPaymentLogic.canPay(payable) else { return }
        selectedPayableID = payable.id
        errorMessage = nil
    }

    /// 生成复制文案；校验失败抛出中文原因。
    func makeCopyText() throws -> String {
        guard let detail, let selectedPayable else {
            throw PurchaseOrderValidationError(message: "请选择付款款项")
        }
        return try PurchaseOrderPaymentLogic.buildCopyText(
            detail: detail,
            payable: selectedPayable,
            webBaseURL: webBaseURL
        )
    }

    /// 展示复制失败等一次性错误。
    func reportError(_ message: String) {
        errorMessage = message
    }
}
