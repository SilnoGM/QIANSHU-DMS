import Foundation
import Networking

/// 销售订单 Phase 2 写操作提交载荷（领域层，不暴露网络 DTO）。
public struct SalesOrderDeliveryReceiptSubmission: Equatable, Sendable {
    public let mediaAssetID: String
    public let remark: String?

    public init(mediaAssetID: String, remark: String? = nil) {
        self.mediaAssetID = mediaAssetID
        self.remark = remark
    }
}

/// 表外收款申请提交载荷：金额使用两位小数字符串，凭证使用已上传媒体资产 ID。
public struct SalesOrderReceiptRequestSubmission: Equatable, Sendable {
    public let paymentType: SalesOrderPaymentType
    public let amount: String
    public let receivedAt: Date
    public let paymentMethod: String
    public let remark: String?
    public let voucherMediaAssetID: String

    public init(
        paymentType: SalesOrderPaymentType,
        amount: String,
        receivedAt: Date,
        paymentMethod: String,
        remark: String? = nil,
        voucherMediaAssetID: String
    ) {
        self.paymentType = paymentType
        self.amount = amount
        self.receivedAt = receivedAt
        self.paymentMethod = paymentMethod
        self.remark = remark
        self.voucherMediaAssetID = voucherMediaAssetID
    }
}

/// 已上传的销售订单临时单据（供签收单/收款凭证提交复用）。
public struct SalesOrderTemporaryDocument: Equatable, Sendable {
    public let mediaAssetID: String
    public let mimeType: String
    public let sizeBytes: String
    public let originalFilename: String

    public init(
        mediaAssetID: String,
        mimeType: String,
        sizeBytes: String,
        originalFilename: String
    ) {
        self.mediaAssetID = mediaAssetID
        self.mimeType = mimeType
        self.sizeBytes = sizeBytes
        self.originalFilename = originalFilename
    }
}

/// 临时单据上传用途（与后端 purpose 对齐；出单凭证上传时省略 purpose）。
public enum SalesOrderUploadPurpose: String, Sendable, Equatable, CaseIterable {
    case issuanceVoucher = "ORDER_ISSUANCE_VOUCHER"
    case paymentVoucher = "PAYMENT_VOUCHER"
    case deliveryReceipt = "DELIVERY_RECEIPT"

    /// 展示名称。
    public var title: String {
        switch self {
        case .issuanceVoucher: "出单凭证"
        case .paymentVoucher: "收款凭证"
        case .deliveryReceipt: "签收单"
        }
    }
}

/// 收款方式字典选项（来自 `payment.method` 字典）。
public struct SalesOrderPaymentMethodOption: Equatable, Sendable, Identifiable, Hashable {
    public let value: String
    public let label: String
    public let isEnabled: Bool

    public var id: String { value }

    public init(value: String, label: String, isEnabled: Bool) {
        self.value = value
        self.label = label
        self.isEnabled = isEnabled
    }
}

/// Phase 2 写操作权限与状态资格、输入规范化规则。
///
/// 服务端状态机与写事务仍是最终权威；这里只做入口展示与表单快照校验，409/422 后由页面刷新说明。
public enum SalesOrderActionLogic {
    public static let reasonMaxLength = 500
    public static let remarkMaxLength = 500
    public static let paymentMethodMaxLength = 64
    public static let documentPermission = "sales-orders:document"
    public static let paymentPermission = "sales-orders:payment"
    public static let updatePermission = "sales-orders:update"

    /// 签收单提交资格：拥有单据权限、已确认订单且处于待签收阶段。
    public static func canSubmitDeliveryReceipt(
        detail: SalesOrderDetail,
        permissions: [String]
    ) -> Bool {
        permissions.contains(documentPermission)
            && detail.orderStatus == .confirmed
            && detail.fulfillmentStatus == .seaTransit
    }

    /// 表外收款资格：同时具备收款与单据权限、订单未终结且尚未付清。
    public static func canCreateReceiptRequest(
        detail: SalesOrderDetail,
        permissions: [String]
    ) -> Bool {
        permissions.contains(paymentPermission)
            && permissions.contains(documentPermission)
            && (detail.orderStatus == .confirmed || detail.orderStatus == .pendingReconciliation)
            && detail.paymentStatus != .paid
    }

    /// 收款申请取消资格：拥有收款+单据权限，且处于待发群/待确认状态。
    public static func canCancelReceiptRequest(
        request: SalesReceiptRequest,
        permissions: [String]
    ) -> Bool {
        permissions.contains(paymentPermission)
            && permissions.contains(documentPermission)
            && (request.status == .pendingReview || request.status == .pendingConfirm)
    }

    /// 取消订单资格：仅全部订单入口、具备更新权限、已确认/未签收/未收款。
    ///
    /// 活动采购单与在途收款申请等并发事实由服务端拒绝并在页面提示；详情 DTO 不携带这些计数。
    public static func canCancelOrder(
        detail: SalesOrderDetail,
        entryMode: SalesOrderViewMode,
        permissions: [String]
    ) -> Bool {
        entryMode == .all
            && permissions.contains(updatePermission)
            && detail.orderStatus == .confirmed
            && detail.fulfillmentStatus != .signed
            && detail.paymentStatus == .unpaid
    }

    /// 统一文本规范化：去首尾空白并做 NFKC 兼容归一化。
    public static func normalizeText(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCompatibilityMapping
    }

    /// 必填原因规范化；空或超过长度上限返回 nil。
    public static func normalizedRequiredReason(_ raw: String) -> String? {
        let text = normalizeText(raw)
        guard !text.isEmpty, text.unicodeScalars.count <= reasonMaxLength else {
            return nil
        }
        return text
    }

    /// 选填备注规范化；空文本返回 nil；超过长度上限返回 nil（调用方需先区分空与超长）。
    public static func normalizedOptionalRemark(_ raw: String) -> String? {
        let text = normalizeText(raw)
        guard text.unicodeScalars.count <= remarkMaxLength else {
            return nil
        }
        return text.isEmpty ? nil : text
    }

    /// 选填备注是否超长。
    public static func isRemarkTooLong(_ raw: String) -> Bool {
        normalizeText(raw).unicodeScalars.count > remarkMaxLength
    }

    /// 必填原因是否为空。
    public static func isReasonEmpty(_ raw: String) -> Bool {
        normalizeText(raw).isEmpty
    }

    /// 收款方式规范化；空或超出 1...64 字返回 nil。
    public static func normalizedPaymentMethod(_ raw: String) -> String? {
        let text = normalizeText(raw)
        guard !text.isEmpty, text.unicodeScalars.count <= paymentMethodMaxLength else {
            return nil
        }
        return text
    }

    /// 金额规范化：正数、最多两位小数、整数不超过 25 位；返回固定两位小数字符串。
    public static func normalizedPositiveAmount(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let pattern = "^(?:0|[1-9]\\d{0,25})(?:\\.\\d{1,2})?$"
        guard
            trimmed.range(of: pattern, options: .regularExpression) != nil,
            let value = SalesOrdersFormatting.parseDecimal(trimmed),
            value > 0
        else {
            return nil
        }
        return plainTwoDecimalString(value)
    }

    /// 生成新的 UUIDv4 幂等键（小写），供表外收款申请提交冻结使用。
    public static func newIdempotencyKey() -> String {
        UUID().uuidString.lowercased()
    }

    /// 可提交收款申请的剩余额度：约定总额 - 已收 - 在途申请，结果不小于 0。
    public static func availableReceiptAmount(
        detail: SalesOrderDetail,
        pendingAmount: String?
    ) -> String? {
        guard
            let agreed = SalesOrdersFormatting.parseDecimal(detail.amounts.agreedTotalAmount),
            let received = SalesOrdersFormatting.parseDecimal(detail.amounts.receivedAmount)
        else {
            return nil
        }
        let pending = SalesOrdersFormatting.parseDecimal(pendingAmount) ?? 0
        let available = max(agreed - received - pending, 0)
        return plainTwoDecimalString(available)
    }

    /// 收款时间校验：必须有效且不晚于当前时间（允许少量时钟误差的调用方自行传 now）。
    public static func isValidReceivedAt(_ date: Date, now: Date = Date()) -> Bool {
        date.timeIntervalSince1970.isFinite && date <= now
    }

    /// 无千分位固定两位小数字符串（接口金额契约不接受逗号）。
    private static func plainTwoDecimalString(_ value: Decimal) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        formatter.roundingMode = .halfUp
        return formatter.string(from: NSDecimalNumber(decimal: value)) ?? "\(value)"
    }
}

extension SalesOrderPaymentType {
    /// 表外收款申请可选的付款类型（不含系统专用 COD_BALANCE）。
    public static let receiptRequestOptions: [SalesOrderPaymentType] = [
        .deposit,
        .progress,
        .invoiceTax,
        .balance,
        .other,
    ]
}

extension SalesOrderUploadPurpose {
    /// 领域用途转网络层上传用途；出单凭证按契约省略 `purpose` 表单字段。
    var networkPurpose: SalesOrderTemporaryDocumentPurpose? {
        switch self {
        case .issuanceVoucher: nil
        case .paymentVoucher: .paymentVoucher
        case .deliveryReceipt: .deliveryReceipt
        }
    }
}
