import Foundation

/// 货件寄仓状态。
public enum ShipmentStorageStatus: String, Sendable, Equatable, CaseIterable {
    case inStorage = "IN_STORAGE"
    case reserved = "RESERVED"
    case claimed = "CLAIMED"
    case voided = "VOIDED"

    /// 展示文案（与 Web 寄仓域一致）。
    public var title: String {
        switch self {
        case .inStorage: "寄仓中"
        case .reserved: "已预留"
        case .claimed: "已调货"
        case .voided: "已作废"
        }
    }

    /// 状态胶囊语义色。
    public var tone: ShipmentStorageTone {
        switch self {
        case .inStorage: .warning
        case .reserved: .info
        case .claimed: .success
        case .voided: .neutral
        }
    }
}

/// 寄仓状态胶囊语义色。
public enum ShipmentStorageTone: Sendable, Equatable {
    case warning
    case info
    case success
    case neutral
}

/// 状态页签（默认寄仓中，全部放最后）。
public enum ShipmentStorageStatusTab: String, Sendable, Equatable, CaseIterable, Identifiable {
    case inStorage = "IN_STORAGE"
    case claimed = "CLAIMED"
    case voided = "VOIDED"
    case all = "ALL"

    public var id: String { rawValue }

    /// 页签文案。
    public var title: String {
        switch self {
        case .inStorage: "寄仓中"
        case .claimed: "已调货"
        case .voided: "已作废"
        case .all: "全部"
        }
    }

    /// 对应列表状态过滤；全部返回 nil。
    public var status: ShipmentStorageStatus? {
        switch self {
        case .inStorage: .inStorage
        case .claimed: .claimed
        case .voided: .voided
        case .all: nil
        }
    }
}

/// 寄仓位置范围。
public enum ShipmentStorageLocationScope: String, Sendable, Equatable, CaseIterable {
    case mainland = "MAINLAND"
    case overseas = "OVERSEAS"

    /// 展示文案（内地 / 海外）。
    public var title: String {
        switch self {
        case .mainland: "内地"
        case .overseas: "海外"
        }
    }
}

/// 列表位置筛选（含「全部位置」哨兵）。
public enum ShipmentStorageScopeFilter: String, Sendable, Equatable, CaseIterable, Identifiable {
    case all = "ALL"
    case mainland = "MAINLAND"
    case overseas = "OVERSEAS"

    public var id: String { rawValue }

    /// 筛选文案。
    public var title: String {
        switch self {
        case .all: "全部位置"
        case .mainland: "内地仓"
        case .overseas: "海外仓"
        }
    }

    /// 对应请求参数；全部返回 nil。
    public var locationScope: ShipmentStorageLocationScope? {
        switch self {
        case .all: nil
        case .mainland: .mainland
        case .overseas: .overseas
        }
    }
}

/// 寄仓记录相关人员的展示信息。
public struct ShipmentStoragePerson: Equatable, Sendable, Identifiable {
    public let id: String
    public let displayName: String
    public let avatarURL: String?

    public init(id: String, displayName: String, avatarURL: String?) {
        self.id = id
        self.displayName = displayName
        self.avatarURL = avatarURL
    }
}

/// 产品预览主图引用。
public struct ShipmentStorageProductImage: Equatable, Sendable {
    public let id: String
    public let contentURL: String

    public init(id: String, contentURL: String) {
        self.id = id
        self.contentURL = contentURL
    }
}

/// 寄仓产品行类型。
public enum ShipmentStorageLineType: String, Sendable, Equatable {
    case catalog = "CATALOG"
    case custom = "CUSTOM"
    case unresolved = "UNRESOLVED"
}

/// 寄仓产品预览行。
public struct ShipmentStorageProductPreview: Equatable, Sendable, Identifiable {
    public let lineID: String
    public let lineNumber: Int
    public let lineType: ShipmentStorageLineType
    public let productID: String?
    public let productNo: String?
    public let productName: String
    public let productDescription: String?
    public let sourceSalesProductName: String?
    public let normalizedNames: [String]
    public let quantity: Int
    public let mainImage: ShipmentStorageProductImage?

    public var id: String { lineID }

    public init(
        lineID: String,
        lineNumber: Int,
        lineType: ShipmentStorageLineType,
        productID: String?,
        productNo: String?,
        productName: String,
        productDescription: String?,
        sourceSalesProductName: String?,
        normalizedNames: [String],
        quantity: Int,
        mainImage: ShipmentStorageProductImage?
    ) {
        self.lineID = lineID
        self.lineNumber = lineNumber
        self.lineType = lineType
        self.productID = productID
        self.productNo = productNo
        self.productName = productName
        self.productDescription = productDescription
        self.sourceSalesProductName = sourceSalesProductName
        self.normalizedNames = normalizedNames
        self.quantity = quantity
        self.mainImage = mainImage
    }
}

/// 寄仓记录产品摘要。
public struct ShipmentStorageLineSummary: Equatable, Sendable {
    public let lineCount: Int
    public let totalQuantity: Int
    public let previews: [ShipmentStorageProductPreview]

    public init(lineCount: Int, totalQuantity: Int, previews: [ShipmentStorageProductPreview]) {
        self.lineCount = lineCount
        self.totalQuantity = totalQuantity
        self.previews = previews
    }
}

/// 寄仓成本快照（CNY 字符串）。
public struct ShipmentStorageCost: Equatable, Sendable {
    public let purchaseCostCny: String
    public let packagingCostCny: String
    public let totalCostCny: String

    public init(purchaseCostCny: String, packagingCostCny: String, totalCostCny: String) {
        self.purchaseCostCny = purchaseCostCny
        self.packagingCostCny = packagingCostCny
        self.totalCostCny = totalCostCny
    }
}

/// 成本转移方向。
public enum ShipmentStorageCostTransferDirection: String, Sendable, Equatable {
    case release = "RELEASE"
    case claim = "CLAIM"
    case releaseReversal = "RELEASE_REVERSAL"

    /// 展示文案。
    public var title: String {
        switch self {
        case .release: "释放转出"
        case .claim: "认领转入"
        case .releaseReversal: "释放成本冲正"
        }
    }
}

/// 成本转移记录。
public struct ShipmentStorageCostTransfer: Equatable, Sendable, Identifiable {
    public let direction: ShipmentStorageCostTransferDirection
    public let amountCny: String
    public let batchNos: [String]
    public let occurredAt: Date

    public var id: String { "\(direction.rawValue)|\(occurredAt.timeIntervalSince1970)|\(batchNos.joined(separator: ","))" }

    public init(
        direction: ShipmentStorageCostTransferDirection,
        amountCny: String,
        batchNos: [String],
        occurredAt: Date
    ) {
        self.direction = direction
        self.amountCny = amountCny
        self.batchNos = batchNos
        self.occurredAt = occurredAt
    }
}

/// 位置历史事件。
public struct ShipmentStorageLocationEvent: Equatable, Sendable, Identifiable {
    public let sequence: Int
    public let fromLocationScope: ShipmentStorageLocationScope?
    public let fromWarehouseValue: String?
    public let fromWarehouseLabel: String?
    public let locationScope: ShipmentStorageLocationScope
    public let warehouseValue: String
    public let warehouseLabel: String?
    public let reason: String
    public let occurredAt: Date

    public var id: Int { sequence }

    public init(
        sequence: Int,
        fromLocationScope: ShipmentStorageLocationScope?,
        fromWarehouseValue: String?,
        fromWarehouseLabel: String?,
        locationScope: ShipmentStorageLocationScope,
        warehouseValue: String,
        warehouseLabel: String?,
        reason: String,
        occurredAt: Date
    ) {
        self.sequence = sequence
        self.fromLocationScope = fromLocationScope
        self.fromWarehouseValue = fromWarehouseValue
        self.fromWarehouseLabel = fromWarehouseLabel
        self.locationScope = locationScope
        self.warehouseValue = warehouseValue
        self.warehouseLabel = warehouseLabel
        self.reason = reason
        self.occurredAt = occurredAt
    }
}

/// 装柜明细所属柜次信息。
public struct ShipmentStorageContainerBatch: Equatable, Sendable {
    public let id: String
    public let containerBatchNo: String
    public let containerBatchName: String
    public let loadingDate: String

    public init(id: String, containerBatchNo: String, containerBatchName: String, loadingDate: String) {
        self.id = id
        self.containerBatchNo = containerBatchNo
        self.containerBatchName = containerBatchName
        self.loadingDate = loadingDate
    }
}

/// 寄仓记录关联的当前装柜明细。
public struct ShipmentStorageContainerItem: Equatable, Sendable, Identifiable {
    public let id: String
    public let version: Int
    public let lineNumber: Int
    public let oceanShippingMarkText: String?
    public let goodsName: String
    public let packageCount: Int
    public let packageUnit: String?
    public let grossWeightKg: String?
    public let lengthCm: String?
    public let widthCm: String?
    public let heightCm: String?
    public let volumeCai: String?
    public let chargeableVolumeCai: Double?
    public let reportedVolumeCai: String?
    public let recipientName: String?
    public let recipientPhone: String?
    public let recipientAddress: String?
    public let codAmountTwd: String?
    public let warehouseReceiptReference: String?
    public let remark: String?
    public let containerBatch: ShipmentStorageContainerBatch

    public init(
        id: String,
        version: Int,
        lineNumber: Int,
        oceanShippingMarkText: String?,
        goodsName: String,
        packageCount: Int,
        packageUnit: String?,
        grossWeightKg: String?,
        lengthCm: String?,
        widthCm: String?,
        heightCm: String?,
        volumeCai: String?,
        chargeableVolumeCai: Double?,
        reportedVolumeCai: String?,
        recipientName: String?,
        recipientPhone: String?,
        recipientAddress: String?,
        codAmountTwd: String?,
        warehouseReceiptReference: String?,
        remark: String?,
        containerBatch: ShipmentStorageContainerBatch
    ) {
        self.id = id
        self.version = version
        self.lineNumber = lineNumber
        self.oceanShippingMarkText = oceanShippingMarkText
        self.goodsName = goodsName
        self.packageCount = packageCount
        self.packageUnit = packageUnit
        self.grossWeightKg = grossWeightKg
        self.lengthCm = lengthCm
        self.widthCm = widthCm
        self.heightCm = heightCm
        self.volumeCai = volumeCai
        self.chargeableVolumeCai = chargeableVolumeCai
        self.reportedVolumeCai = reportedVolumeCai
        self.recipientName = recipientName
        self.recipientPhone = recipientPhone
        self.recipientAddress = recipientAddress
        self.codAmountTwd = codAmountTwd
        self.warehouseReceiptReference = warehouseReceiptReference
        self.remark = remark
        self.containerBatch = containerBatch
    }
}

/// 进行中的调货申请摘要。
public struct ShipmentStorageClaimRequestSummary: Equatable, Sendable, Identifiable {
    public let id: String
    public let applicant: ShipmentStoragePerson
    public let targetSalesOrderNo: String
    public let createdAt: Date

    public init(
        id: String,
        applicant: ShipmentStoragePerson,
        targetSalesOrderNo: String,
        createdAt: Date
    ) {
        self.id = id
        self.applicant = applicant
        self.targetSalesOrderNo = targetSalesOrderNo
        self.createdAt = createdAt
    }
}

/// 寄仓列表记录。
public struct ShipmentStorageRecord: Equatable, Sendable, Identifiable {
    public let id: String
    public let shipmentID: String
    public let status: ShipmentStorageStatus
    public let locationScope: ShipmentStorageLocationScope
    public let warehouseValue: String
    public let warehouseLabel: String?
    public let shipmentNo: String?
    public let shippingMarkText: String?
    public let containerMarks: [String]
    public let lineSummary: ShipmentStorageLineSummary
    public let originPurchaseOrderNo: String
    public let originPurchaseCreator: ShipmentStoragePerson?
    public let originSalesOrderNo: String
    public let originIssuer: ShipmentStoragePerson?
    public let originCustomerName: String
    public let originSalesOrderID: String
    public let originIssuerUserID: String
    public let cost: ShipmentStorageCost
    public let claimRequest: ShipmentStorageClaimRequestSummary?
    public let createdAt: Date

    public init(
        id: String,
        shipmentID: String,
        status: ShipmentStorageStatus,
        locationScope: ShipmentStorageLocationScope,
        warehouseValue: String,
        warehouseLabel: String?,
        shipmentNo: String?,
        shippingMarkText: String?,
        containerMarks: [String],
        lineSummary: ShipmentStorageLineSummary,
        originPurchaseOrderNo: String,
        originPurchaseCreator: ShipmentStoragePerson?,
        originSalesOrderNo: String,
        originIssuer: ShipmentStoragePerson?,
        originCustomerName: String,
        originSalesOrderID: String,
        originIssuerUserID: String,
        cost: ShipmentStorageCost,
        claimRequest: ShipmentStorageClaimRequestSummary?,
        createdAt: Date
    ) {
        self.id = id
        self.shipmentID = shipmentID
        self.status = status
        self.locationScope = locationScope
        self.warehouseValue = warehouseValue
        self.warehouseLabel = warehouseLabel
        self.shipmentNo = shipmentNo
        self.shippingMarkText = shippingMarkText
        self.containerMarks = containerMarks
        self.lineSummary = lineSummary
        self.originPurchaseOrderNo = originPurchaseOrderNo
        self.originPurchaseCreator = originPurchaseCreator
        self.originSalesOrderNo = originSalesOrderNo
        self.originIssuer = originIssuer
        self.originCustomerName = originCustomerName
        self.originSalesOrderID = originSalesOrderID
        self.originIssuerUserID = originIssuerUserID
        self.cost = cost
        self.claimRequest = claimRequest
        self.createdAt = createdAt
    }
}

/// 寄仓详情：记录快照 + 装柜明细 + 成本转移 + 位置历史。
public struct ShipmentStorageDetail: Equatable, Sendable {
    public let record: ShipmentStorageRecord
    public let containerLoadingItems: [ShipmentStorageContainerItem]
    public let locationEvents: [ShipmentStorageLocationEvent]
    public let costTransfers: [ShipmentStorageCostTransfer]

    public init(
        record: ShipmentStorageRecord,
        containerLoadingItems: [ShipmentStorageContainerItem],
        locationEvents: [ShipmentStorageLocationEvent],
        costTransfers: [ShipmentStorageCostTransfer]
    ) {
        self.record = record
        self.containerLoadingItems = containerLoadingItems
        self.locationEvents = locationEvents
        self.costTransfers = costTransfers
    }
}

/// 寄仓列表查询条件（「全部」哨兵由逻辑层转 nil）。
public struct ShipmentStorageQuery: Equatable, Sendable {
    public let page: Int
    public let pageSize: Int
    public let keyword: String?
    public let status: ShipmentStorageStatus?
    public let locationScope: ShipmentStorageLocationScope?
    public let warehouseValue: String?

    public init(
        page: Int,
        pageSize: Int,
        keyword: String?,
        status: ShipmentStorageStatus?,
        locationScope: ShipmentStorageLocationScope?,
        warehouseValue: String?
    ) {
        self.page = page
        self.pageSize = pageSize
        self.keyword = keyword
        self.status = status
        self.locationScope = locationScope
        self.warehouseValue = warehouseValue
    }
}

/// 状态计数查询条件（始终不带状态）。
public struct ShipmentStorageStatusQuery: Equatable, Sendable {
    public let keyword: String?
    public let locationScope: ShipmentStorageLocationScope?
    public let warehouseValue: String?

    public init(
        keyword: String?,
        locationScope: ShipmentStorageLocationScope?,
        warehouseValue: String?
    ) {
        self.keyword = keyword
        self.locationScope = locationScope
        self.warehouseValue = warehouseValue
    }
}

/// 寄仓列表分页响应。
public struct ShipmentStoragePage: Equatable, Sendable {
    public let items: [ShipmentStorageRecord]
    public let page: Int
    public let pageSize: Int
    public let total: Int

    public init(items: [ShipmentStorageRecord], page: Int, pageSize: Int, total: Int) {
        self.items = items
        self.page = page
        self.pageSize = pageSize
        self.total = total
    }
}

/// 状态计数映射。
public struct ShipmentStorageStatusCounts: Equatable, Sendable {
    public let all: Int
    public let inStorage: Int
    public let claimed: Int
    public let voided: Int

    public init(all: Int, inStorage: Int, claimed: Int, voided: Int) {
        self.all = all
        self.inStorage = inStorage
        self.claimed = claimed
        self.voided = voided
    }

    /// 指定页签的计数。
    public func count(for tab: ShipmentStorageStatusTab) -> Int {
        switch tab {
        case .inStorage: inStorage
        case .claimed: claimed
        case .voided: voided
        case .all: all
        }
    }
}

/// 仓库筛选选项。
public struct ShipmentStorageWarehouseOption: Equatable, Sendable, Identifiable {
    public let value: String
    public let label: String

    public var id: String { value }

    public init(value: String, label: String) {
        self.value = value
        self.label = label
    }
}

/// 内地与海外仓筛选词典。
public struct ShipmentStorageWarehouseDictionaries: Equatable, Sendable {
    public let mainland: [ShipmentStorageWarehouseOption]
    public let overseas: [ShipmentStorageWarehouseOption]

    public init(mainland: [ShipmentStorageWarehouseOption], overseas: [ShipmentStorageWarehouseOption]) {
        self.mainland = mainland
        self.overseas = overseas
    }

    /// 按位置范围返回可选项；全部位置合并内地与海外并保留顺序。
    public func options(for scope: ShipmentStorageScopeFilter) -> [ShipmentStorageWarehouseOption] {
        switch scope {
        case .all: mainland + overseas
        case .mainland: mainland
        case .overseas: overseas
        }
    }
}

/// 目标销售订单行（用于调货申请产品映射）。
public struct ShipmentStorageTargetLine: Equatable, Sendable, Identifiable {
    public let id: String
    public let lineNumber: Int
    public let lineType: ShipmentStorageLineType
    public let productID: String?
    public let productName: String
    public let description: String?
    public let quantity: Int

    public init(
        id: String,
        lineNumber: Int,
        lineType: ShipmentStorageLineType,
        productID: String?,
        productName: String,
        description: String?,
        quantity: Int
    ) {
        self.id = id
        self.lineNumber = lineNumber
        self.lineType = lineType
        self.productID = productID
        self.productName = productName
        self.description = description
        self.quantity = quantity
    }
}

/// 调货申请提交的产品行映射。
public struct ShipmentStorageClaimLinePayload: Equatable, Sendable {
    public let purchaseOrderLineID: String
    public let salesOrderLineID: String
    public let quantity: Int
    public let productMatchOverride: Bool?
    public let productMatchNote: String?

    public init(
        purchaseOrderLineID: String,
        salesOrderLineID: String,
        quantity: Int,
        productMatchOverride: Bool? = nil,
        productMatchNote: String? = nil
    ) {
        self.purchaseOrderLineID = purchaseOrderLineID
        self.salesOrderLineID = salesOrderLineID
        self.quantity = quantity
        self.productMatchOverride = productMatchOverride
        self.productMatchNote = productMatchNote
    }
}

/// 调货申请提交的装柜收件人/代收变更。
public struct ShipmentStorageClaimContainerChangePayload: Equatable, Sendable {
    public let loadingItemID: String
    public let expectedVersion: Int
    public let recipientName: String
    public let recipientPhone: String
    public let recipientAddress: String
    public let codTouched: Bool
    public let codAmountTwd: String?

    public init(
        loadingItemID: String,
        expectedVersion: Int,
        recipientName: String,
        recipientPhone: String,
        recipientAddress: String,
        codTouched: Bool,
        codAmountTwd: String?
    ) {
        self.loadingItemID = loadingItemID
        self.expectedVersion = expectedVersion
        self.recipientName = recipientName
        self.recipientPhone = recipientPhone
        self.recipientAddress = recipientAddress
        self.codTouched = codTouched
        self.codAmountTwd = codAmountTwd
    }
}

/// 调货申请完整提交载荷。
public struct ShipmentStorageClaimSubmission: Equatable, Sendable {
    public let salesOrderID: String
    public let lines: [ShipmentStorageClaimLinePayload]
    public let containerChanges: [ShipmentStorageClaimContainerChangePayload]
    public let requestKey: String

    public init(
        salesOrderID: String,
        lines: [ShipmentStorageClaimLinePayload],
        containerChanges: [ShipmentStorageClaimContainerChangePayload],
        requestKey: String
    ) {
        self.salesOrderID = salesOrderID
        self.lines = lines
        self.containerChanges = containerChanges
        self.requestKey = requestKey
    }
}

/// 装柜明细收件人/代收编辑草稿。
public struct ShipmentStorageClaimContainerDraft: Equatable, Sendable, Identifiable {
    public let loadingItemID: String
    public var recipientName: String
    public var recipientPhone: String
    public var recipientAddress: String
    public var codAmountTwd: String?
    public var codTouched: Bool

    public var id: String { loadingItemID }

    public init(
        loadingItemID: String,
        recipientName: String,
        recipientPhone: String,
        recipientAddress: String,
        codAmountTwd: String?,
        codTouched: Bool
    ) {
        self.loadingItemID = loadingItemID
        self.recipientName = recipientName
        self.recipientPhone = recipientPhone
        self.recipientAddress = recipientAddress
        self.codAmountTwd = codAmountTwd
        self.codTouched = codTouched
    }
}

/// 调货申请产品映射行。
public struct ShipmentStorageClaimMappingRow: Equatable, Sendable, Identifiable {
    public let key: String
    public let purchaseOrderLineID: String
    public let sourceLineNumber: Int
    public let sourceProductName: String
    public let sourceProductDescription: String?
    public let targetLineID: String
    public let targetLineNumber: Int
    public let targetProductName: String
    public let targetProductDescription: String?
    public let quantity: Int
    public let mismatch: Bool

    public var id: String { key }

    public init(
        key: String,
        purchaseOrderLineID: String,
        sourceLineNumber: Int,
        sourceProductName: String,
        sourceProductDescription: String?,
        targetLineID: String,
        targetLineNumber: Int,
        targetProductName: String,
        targetProductDescription: String?,
        quantity: Int,
        mismatch: Bool
    ) {
        self.key = key
        self.purchaseOrderLineID = purchaseOrderLineID
        self.sourceLineNumber = sourceLineNumber
        self.sourceProductName = sourceProductName
        self.sourceProductDescription = sourceProductDescription
        self.targetLineID = targetLineID
        self.targetLineNumber = targetLineNumber
        self.targetProductName = targetProductName
        self.targetProductDescription = targetProductDescription
        self.quantity = quantity
        self.mismatch = mismatch
    }
}

/// 未能映射的库存分配行。
public struct ShipmentStorageClaimMappingUnmatched: Equatable, Sendable, Identifiable {
    public let purchaseOrderLineID: String
    public let productName: String
    public let remaining: Int

    public var id: String { purchaseOrderLineID }

    public init(purchaseOrderLineID: String, productName: String, remaining: Int) {
        self.purchaseOrderLineID = purchaseOrderLineID
        self.productName = productName
        self.remaining = remaining
    }
}

/// 调货申请产品映射结果。
public struct ShipmentStorageClaimMapping: Equatable, Sendable {
    public let rows: [ShipmentStorageClaimMappingRow]
    public let unmatched: [ShipmentStorageClaimMappingUnmatched]
    public let totalQuantity: Int
    public let mappedQuantity: Int
    public let complete: Bool
    public let requiresConfirmation: Bool

    public init(
        rows: [ShipmentStorageClaimMappingRow],
        unmatched: [ShipmentStorageClaimMappingUnmatched],
        totalQuantity: Int,
        mappedQuantity: Int,
        complete: Bool,
        requiresConfirmation: Bool
    ) {
        self.rows = rows
        self.unmatched = unmatched
        self.totalQuantity = totalQuantity
        self.mappedQuantity = mappedQuantity
        self.complete = complete
        self.requiresConfirmation = requiresConfirmation
    }
}

/// 调货申请校验错误（文案对齐 Web 申请调货弹窗）。
public enum ShipmentStorageClaimValidationError: Error, Equatable, Sendable {
    case mappingIncomplete
    case overrideReasonRequired
    case overrideReasonTooLong
    case recipientRequired
    case invalidRecipientText
    case recipientTooLong
    case invalidCodAmount

    /// 可直接展示的文案。
    public var message: String {
        switch self {
        case .mappingIncomplete: "库存产品无法完整映射到目标订单行"
        case .overrideReasonRequired: "存在自定义跨产品映射，请先确认并填写原因"
        case .overrideReasonTooLong: "确认原因最多 500 字，请缩短后重试。"
        case .recipientRequired: "请完整填写每条装柜明细的收件人姓名、电话和地址"
        case .invalidRecipientText: "收件人信息含有无效控制字符，请移除后重试。"
        case .recipientTooLong: "收件人信息超出长度限制，请缩短后重试。"
        case .invalidCodAmount: "请输入非负金额，最多保留两位小数。"
        }
    }
}
