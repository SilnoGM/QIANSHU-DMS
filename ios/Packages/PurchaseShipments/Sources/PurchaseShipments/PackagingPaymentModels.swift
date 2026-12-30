import Foundation

/// 木架付款列表状态筛选（全部与三状态）。
public enum PackagingPaymentStatusFilter: String, Sendable, Equatable, CaseIterable, Identifiable {
    /// 全部（请求不携带 status）。
    case all = "ALL"
    /// 待付款。
    case pendingPayment = "PENDING_PAYMENT"
    /// 已付款。
    case paid = "PAID"
    /// 已取消。
    case cancelled = "CANCELLED"

    public var id: String { rawValue }

    /// 页签标题。
    public var title: String {
        switch self {
        case .all: "全部"
        case .pendingPayment: "待付款"
        case .paid: "已付款"
        case .cancelled: "已取消"
        }
    }

    /// 对应接口状态值；全部返回 nil。
    public var status: PackagingRequestStatus? {
        switch self {
        case .all: nil
        case .pendingPayment: .pendingPayment
        case .paid: .paid
        case .cancelled: .cancelled
        }
    }

    /// 该状态空列表说明（与 Web 一致）。
    public var emptyDescription: String {
        switch self {
        case .all: "本人提报的打木架费用会显示在这里，包含已装柜货件。"
        case .pendingPayment: "仓储提交的包装费用将显示在这里，等待确认付款。"
        case .paid: "确认付款后的费用记录将显示在这里。"
        case .cancelled: "被纠正流程取消的提报会显示在这里。"
        }
    }
}

/// 木架付款列表查询参数。
public struct PackagingPaymentQuery: Equatable, Sendable {
    /// 页码（从 1 开始）。
    public let page: Int
    /// 每页条数。
    public let pageSize: Int
    /// 状态筛选。
    public let status: PackagingPaymentStatusFilter
    /// 关键词（已去空白；空为 nil）。
    public let keyword: String?

    public init(
        page: Int,
        pageSize: Int,
        status: PackagingPaymentStatusFilter,
        keyword: String?
    ) {
        self.page = page
        self.pageSize = pageSize
        self.status = status
        self.keyword = keyword
    }
}

/// 木架提报/付款凭证图片类别。
public enum PackagingProofKind: String, Sendable, Equatable, CaseIterable, Identifiable {
    /// 包装完成截图。
    case packaging = "PACKAGING"
    /// 报价截图。
    case quotation = "QUOTATION"
    /// 付款截图。
    case payment = "PAYMENT"

    public var id: String { rawValue }

    /// 完整标题（预览抽屉/无障碍）。
    public var title: String {
        switch self {
        case .packaging: "包装完成截图"
        case .quotation: "报价截图"
        case .payment: "付款截图"
        }
    }

    /// 卡片缩略图短标签（与 Web `packagingPayment.imageShort` 一致）。
    public var shortTitle: String {
        switch self {
        case .packaging: "包装完成"
        case .quotation: "报价"
        case .payment: "付款"
        }
    }
}

/// 凭证图片元数据（媒体资产信息）。
public struct PackagingProofImage: Equatable, Sendable {
    /// 媒体资产标识。
    public let mediaAssetID: String
    /// 服务端识别的 MIME 类型。
    public let mimeType: String
    /// 上传时的原始文件名。
    public let originalFilename: String

    public init(mediaAssetID: String, mimeType: String, originalFilename: String) {
        self.mediaAssetID = mediaAssetID
        self.mimeType = mimeType
        self.originalFilename = originalFilename
    }
}

/// 已付款记录的付款信息快照（列表仅需凭证与付款备注）。
public struct PackagingPaymentReceipt: Equatable, Sendable {
    /// 付款截图（未上传为 nil）。
    public let voucher: PackagingProofImage?
    /// 付款备注（无备注为 nil）。
    public let remark: String?

    public init(voucher: PackagingProofImage?, remark: String?) {
        self.voucher = voucher
        self.remark = remark
    }
}

/// 木架付款列表记录（完整映射 `PackagingCostRequestDto`）。
public struct PackagingPaymentRecord: Equatable, Sendable, Identifiable {
    /// 提报记录标识。
    public let id: String
    /// 货件标识。
    public let shipmentID: String
    /// 货件编号（服务端非空字段，可能为空串）。
    public let shipmentNo: String
    /// 货件唛头。
    public let shippingMarkText: String
    /// 采购订单编号。
    public let purchaseOrderNo: String
    /// 销售来源编号。
    public let salesOrderNo: String
    /// 归属人（关联销售单出单人）。
    public let owner: PackagingPerson
    /// 包装类型名称。
    public let packagingTypeName: String
    /// 包装厂商。
    public let packagingVendor: PackagingCostVendor
    /// 人民币金额（两位小数字符串）。
    public let amount: String
    /// 币种编码（固定 CNY）。
    public let currencyCode: String
    /// 提报备注（无备注为 nil）。
    public let remark: String?
    /// 当前状态。
    public let status: PackagingRequestStatus
    /// 提报人。
    public let submittedBy: PackagingPerson
    /// 提报时间。
    public let submittedAt: Date
    /// 付款人（未付款为 nil）。
    public let paidBy: PackagingPerson?
    /// 付款时间（未付款为 nil）。
    public let paidAt: Date?
    /// 乐观锁版本号；修改金额时回传。
    public let version: Int
    /// 包装完成截图元数据。
    public let packagingImage: PackagingProofImage
    /// 报价截图元数据。
    public let quotationImage: PackagingProofImage
    /// 付款信息（未付款或历史记录可能为 nil）。
    public let paymentReceipt: PackagingPaymentReceipt?

    public init(
        id: String,
        shipmentID: String,
        shipmentNo: String,
        shippingMarkText: String,
        purchaseOrderNo: String,
        salesOrderNo: String,
        owner: PackagingPerson,
        packagingTypeName: String,
        packagingVendor: PackagingCostVendor,
        amount: String,
        currencyCode: String,
        remark: String?,
        status: PackagingRequestStatus,
        submittedBy: PackagingPerson,
        submittedAt: Date,
        paidBy: PackagingPerson?,
        paidAt: Date?,
        version: Int,
        packagingImage: PackagingProofImage,
        quotationImage: PackagingProofImage,
        paymentReceipt: PackagingPaymentReceipt?
    ) {
        self.id = id
        self.shipmentID = shipmentID
        self.shipmentNo = shipmentNo
        self.shippingMarkText = shippingMarkText
        self.purchaseOrderNo = purchaseOrderNo
        self.salesOrderNo = salesOrderNo
        self.owner = owner
        self.packagingTypeName = packagingTypeName
        self.packagingVendor = packagingVendor
        self.amount = amount
        self.currencyCode = currencyCode
        self.remark = remark
        self.status = status
        self.submittedBy = submittedBy
        self.submittedAt = submittedAt
        self.paidBy = paidBy
        self.paidAt = paidAt
        self.version = version
        self.packagingImage = packagingImage
        self.quotationImage = quotationImage
        self.paymentReceipt = paymentReceipt
    }
}

/// 木架付款三状态计数。
public struct PackagingPaymentStatusCounts: Equatable, Sendable {
    /// 待付款数量。
    public let pendingPayment: Int
    /// 已付款数量。
    public let paid: Int
    /// 已取消数量。
    public let cancelled: Int

    public init(pendingPayment: Int, paid: Int, cancelled: Int) {
        self.pendingPayment = pendingPayment
        self.paid = paid
        self.cancelled = cancelled
    }

    /// 全部数量（三状态之和）。
    public var allCount: Int {
        pendingPayment + paid + cancelled
    }

    /// 按状态筛选读取计数。
    public func count(for filter: PackagingPaymentStatusFilter) -> Int {
        switch filter {
        case .all: allCount
        case .pendingPayment: pendingPayment
        case .paid: paid
        case .cancelled: cancelled
        }
    }
}

/// 木架付款分页结果。
public struct PackagingPaymentPage: Equatable, Sendable {
    /// 当前页记录。
    public let items: [PackagingPaymentRecord]
    /// 当前页码。
    public let page: Int
    /// 每页条数。
    public let pageSize: Int
    /// 符合条件的总记录数。
    public let total: Int
    /// 三状态计数（受关键词与数据范围约束，不受当前状态筛选影响）。
    public let statusCounts: PackagingPaymentStatusCounts

    public init(
        items: [PackagingPaymentRecord],
        page: Int,
        pageSize: Int,
        total: Int,
        statusCounts: PackagingPaymentStatusCounts
    ) {
        self.items = items
        self.page = page
        self.pageSize = pageSize
        self.total = total
        self.statusCounts = statusCounts
    }
}
