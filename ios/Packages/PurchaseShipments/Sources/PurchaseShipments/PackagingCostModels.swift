import Foundation

/// 包装厂商（与 Web `PackagingCostVendorDto` 对齐）。
public enum PackagingCostVendor: String, Sendable, Equatable, CaseIterable, Identifiable {
    /// 沙井·诚信木箱：使用管理员配置的固定收款资料。
    case chengxin = "CHENGXIN"
    /// 其他：本次提报需随单填写支付宝/微信收款资料与收款码。
    case other = "OTHER"

    public var id: String { rawValue }

    /// 表单、历史记录与复制文案中的厂商名称。
    public var title: String {
        switch self {
        case .chengxin: "沙井·诚信木箱"
        case .other: "其他"
        }
    }
}

/// 木架提报记录状态。
public enum PackagingRequestStatus: String, Sendable, Equatable {
    /// 待付款：可修改金额。
    case pendingPayment = "PENDING_PAYMENT"
    /// 已支付：金额锁定。
    case paid = "PAID"
    /// 已取消：金额锁定。
    case cancelled = "CANCELLED"

    /// 历史提报记录状态文案（与 Web 历史弹窗一致）。
    public var title: String {
        switch self {
        case .pendingPayment: "已提报 · 待付款"
        case .paid: "已支付"
        case .cancelled: "已取消"
        }
    }

    /// 木架付款列表使用的状态文案（与 Web `packagingPayment.status` 一致）。
    public var paymentTitle: String {
        switch self {
        case .pendingPayment: "待付款"
        case .paid: "已付款"
        case .cancelled: "已取消"
        }
    }

    /// 是否允许修改金额（仅待付款）。
    public var canEditAmount: Bool {
        self == .pendingPayment
    }
}

/// 货件上下文不可提报原因。
public enum PackagingUnavailableReason: String, Sendable, Equatable {
    /// 货件状态/编号/采购单状态不满足提报条件。
    case invalidShipment
    /// 货件没有有效的销售来源。
    case noSalesSource

    /// 不可提报直接展示文案（与 Web i18n 一致）。
    public var message: String {
        switch self {
        case .invalidShipment: "货件状态已变更，当前无法提报包装费用。"
        case .noSalesSource: "无销售来源"
        }
    }
}

/// 木架提报相关业务人员。
public struct PackagingPerson: Equatable, Sendable, Identifiable {
    /// 用户标识。
    public let id: String
    /// 展示姓名。
    public let name: String
    /// 头像访问地址；空串表示无头像。
    public let avatarURL: String

    public init(id: String, name: String, avatarURL: String) {
        self.id = id
        self.name = name
        self.avatarURL = avatarURL
    }

    /// 展示名兜底。
    public var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "未知人员" : trimmed
    }
}

/// 某个货件已有的木架提报摘要（用于历史记录弹窗与金额修改）。
public struct PackagingRequestSummary: Equatable, Sendable, Identifiable {
    /// 提报记录标识。
    public let id: String
    /// 乐观锁版本号；修改金额时回传。
    public let version: Int
    /// 包装类型名称。
    public let packagingTypeName: String
    /// 包装厂商。
    public let packagingVendor: PackagingCostVendor
    /// 人民币金额（两位小数字符串）。
    public let amount: String
    /// 币种编码（固定 CNY）。
    public let currencyCode: String
    /// 当前状态。
    public let status: PackagingRequestStatus
    /// 提报人。
    public let submittedBy: PackagingPerson
    /// 提报时间。
    public let submittedAt: Date
    /// 付款人（已支付时有值）。
    public let paidBy: PackagingPerson?
    /// 付款时间（已支付时有值）。
    public let paidAt: Date?
    /// 备注（无备注为 nil）。
    public let remark: String?

    public init(
        id: String,
        version: Int,
        packagingTypeName: String,
        packagingVendor: PackagingCostVendor,
        amount: String,
        currencyCode: String,
        status: PackagingRequestStatus,
        submittedBy: PackagingPerson,
        submittedAt: Date,
        paidBy: PackagingPerson?,
        paidAt: Date?,
        remark: String?
    ) {
        self.id = id
        self.version = version
        self.packagingTypeName = packagingTypeName
        self.packagingVendor = packagingVendor
        self.amount = amount
        self.currencyCode = currencyCode
        self.status = status
        self.submittedBy = submittedBy
        self.submittedAt = submittedAt
        self.paidBy = paidBy
        self.paidAt = paidAt
        self.remark = remark
    }
}

/// 木架提报货件上下文：货件/单据/归属人、历史提报与可提报性。
public struct PackagingCostShipmentContext: Equatable, Sendable {
    /// 货件标识。
    public let shipmentID: String
    /// 货件编号（缺失为 nil）。
    public let shipmentNo: String?
    /// 货件唛头（缺失为 nil）。
    public let shippingMarkText: String?
    /// 采购订单编号（缺失为 nil）。
    public let purchaseOrderNo: String?
    /// 销售来源编号（缺失为 nil）。
    public let salesOrderNo: String?
    /// 归属人（取关联销售单出单人；无销售来源为 nil）。
    public let owner: PackagingPerson?
    /// 该货件已有的提报记录（按提报时间与 id 倒序）。
    public let existingRequests: [PackagingRequestSummary]
    /// 服务端判定是否具备提报条件。
    public let eligible: Bool
    /// 不可提报原因。
    public let unavailableReason: PackagingUnavailableReason?

    public init(
        shipmentID: String,
        shipmentNo: String?,
        shippingMarkText: String?,
        purchaseOrderNo: String?,
        salesOrderNo: String?,
        owner: PackagingPerson?,
        existingRequests: [PackagingRequestSummary],
        eligible: Bool,
        unavailableReason: PackagingUnavailableReason?
    ) {
        self.shipmentID = shipmentID
        self.shipmentNo = shipmentNo
        self.shippingMarkText = shippingMarkText
        self.purchaseOrderNo = purchaseOrderNo
        self.salesOrderNo = salesOrderNo
        self.owner = owner
        self.existingRequests = existingRequests
        self.eligible = eligible
        self.unavailableReason = unavailableReason
    }
}

/// 提报表单可选的包装类型字典项（来自 `warehouse.packaging_type`）。
public struct PackagingTypeOption: Equatable, Sendable, Identifiable {
    /// 字典值。
    public let value: String
    /// 字典显示名。
    public let label: String
    /// 是否生效可选。
    public let isEnabled: Bool

    public var id: String { value }

    public init(value: String, label: String, isEnabled: Bool) {
        self.value = value
        self.label = label
        self.isEnabled = isEnabled
    }
}

/// 包装收款方式（仅支付宝与微信）。
public enum PackagingRecipientMethod: String, Sendable, Equatable, CaseIterable, Identifiable {
    /// 支付宝收款。
    case alipay = "ALIPAY"
    /// 微信收款。
    case wechat = "WECHAT"

    public var id: String { rawValue }

    /// 展示名称（与 Web 收款资料配置一致）。
    public var title: String {
        switch self {
        case .alipay: "支付宝收款"
        case .wechat: "微信收款"
        }
    }
}

/// 收款资料中的单个账户（只读；用于诚信木箱固定收款资料）。
public struct PackagingRecipientAccount: Equatable, Sendable, Identifiable {
    /// 账户标识。
    public let id: String
    /// 收款方式。
    public let paymentMethod: PackagingRecipientMethod
    /// 收款人姓名。
    public let recipientName: String
    /// 收款码媒体资产标识（未配置为 nil）。
    public let qrMediaAssetID: String?
    /// 收款码内容地址（未配置为 nil）。
    public let qrContentURL: String?

    public init(
        id: String,
        paymentMethod: PackagingRecipientMethod,
        recipientName: String,
        qrMediaAssetID: String?,
        qrContentURL: String?
    ) {
        self.id = id
        self.paymentMethod = paymentMethod
        self.recipientName = recipientName
        self.qrMediaAssetID = qrMediaAssetID
        self.qrContentURL = qrContentURL
    }
}

/// 包装厂商固定收款资料（CHENGXIN）。
public struct PackagingPaymentProfile: Equatable, Sendable {
    /// 厂商编码。
    public let vendor: String
    /// 厂商名称。
    public let vendorName: String
    /// 乐观锁版本号。
    public let version: Int
    /// 已配置账户列表。
    public let accounts: [PackagingRecipientAccount]

    public init(
        vendor: String,
        vendorName: String,
        version: Int,
        accounts: [PackagingRecipientAccount]
    ) {
        self.vendor = vendor
        self.vendorName = vendorName
        self.version = version
        self.accounts = accounts
    }
}

/// 图片上传成功结果（木架截图与收款码通用）。
public struct PackagingUploadedImage: Equatable, Sendable {
    /// 媒体资产标识。
    public let mediaAssetID: String
    /// 服务端识别出的 MIME 类型。
    public let mimeType: String
    /// 上传时的原始文件名。
    public let originalFilename: String

    public init(mediaAssetID: String, mimeType: String, originalFilename: String) {
        self.mediaAssetID = mediaAssetID
        self.mimeType = mimeType
        self.originalFilename = originalFilename
    }
}

/// OTHER 厂商随单提交的收款方式输入。
///
/// 仅支持支付宝/微信；每个方式最多一个账户，收款码媒体资产必须已上传。
public struct PackagingRecipientSubmission: Equatable, Sendable {
    /// 收款方式。
    public let paymentMethod: PackagingRecipientMethod
    /// 收款人姓名（已去首尾空白）。
    public let recipientName: String
    /// 收款码媒体资产标识。
    public let qrMediaAssetID: String

    public init(
        paymentMethod: PackagingRecipientMethod,
        recipientName: String,
        qrMediaAssetID: String
    ) {
        self.paymentMethod = paymentMethod
        self.recipientName = recipientName
        self.qrMediaAssetID = qrMediaAssetID
    }
}

/// 创建木架提报的冻结请求快照。
///
/// 提报失败且结果未知时必须复用同一快照与幂等键重试，不能修改金额或更换截图。
public struct PackagingCostSubmission: Equatable, Sendable {
    /// 货件标识。
    public let shipmentID: String
    /// 包装类型字典值。
    public let packagingType: String
    /// 包装厂商。
    public let packagingVendor: PackagingCostVendor
    /// 规范化后的两位小数金额。
    public let amount: String
    /// 包装完成截图媒体资产标识。
    public let packagingImageMediaAssetID: String
    /// 报价截图媒体资产标识。
    public let quotationImageMediaAssetID: String
    /// 备注（已去空白；空备注为 nil）。
    public let remark: String?
    /// OTHER 厂商的收款方式（CHENGXIN 为 nil）。
    public let paymentRecipients: [PackagingRecipientSubmission]?

    public init(
        shipmentID: String,
        packagingType: String,
        packagingVendor: PackagingCostVendor,
        amount: String,
        packagingImageMediaAssetID: String,
        quotationImageMediaAssetID: String,
        remark: String?,
        paymentRecipients: [PackagingRecipientSubmission]?
    ) {
        self.shipmentID = shipmentID
        self.packagingType = packagingType
        self.packagingVendor = packagingVendor
        self.amount = amount
        self.packagingImageMediaAssetID = packagingImageMediaAssetID
        self.quotationImageMediaAssetID = quotationImageMediaAssetID
        self.remark = remark
        self.paymentRecipients = paymentRecipients
    }
}

/// 创建木架提报成功后的结果（供复制付款申请文案与刷新列表）。
public struct PackagingCreatedRequest: Equatable, Sendable {
    /// 提报记录标识。
    public let id: String
    /// 货件标识。
    public let shipmentID: String
    /// 货件编号。
    public let shipmentNo: String
    /// 货件唛头。
    public let shippingMarkText: String
    /// 采购订单编号。
    public let purchaseOrderNo: String
    /// 销售来源编号。
    public let salesOrderNo: String
    /// 包装类型名称。
    public let packagingTypeName: String
    /// 包装厂商。
    public let packagingVendor: PackagingCostVendor
    /// 人民币金额（两位小数字符串）。
    public let amount: String
    /// 币种编码。
    public let currencyCode: String
    /// 状态。
    public let status: PackagingRequestStatus
    /// 版本号。
    public let version: Int

    public init(
        id: String,
        shipmentID: String,
        shipmentNo: String,
        shippingMarkText: String,
        purchaseOrderNo: String,
        salesOrderNo: String,
        packagingTypeName: String,
        packagingVendor: PackagingCostVendor,
        amount: String,
        currencyCode: String,
        status: PackagingRequestStatus,
        version: Int
    ) {
        self.id = id
        self.shipmentID = shipmentID
        self.shipmentNo = shipmentNo
        self.shippingMarkText = shippingMarkText
        self.purchaseOrderNo = purchaseOrderNo
        self.salesOrderNo = salesOrderNo
        self.packagingTypeName = packagingTypeName
        self.packagingVendor = packagingVendor
        self.amount = amount
        self.currencyCode = currencyCode
        self.status = status
        self.version = version
    }
}
