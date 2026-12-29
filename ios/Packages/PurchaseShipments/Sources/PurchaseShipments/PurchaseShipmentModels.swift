import Foundation
import Networking

/// 到仓货件页签视图（两个互斥视图）。
public enum ShipmentView: String, Sendable, Equatable, CaseIterable, Identifiable {
    case shipped = "SHIPPED"
    case warehouseReceived = "WAREHOUSE_RECEIVED"

    public var id: String { rawValue }

    /// 页签文案。
    public var title: String {
        switch self {
        case .shipped: "待到仓"
        case .warehouseReceived: "已到仓"
        }
    }

    /// 空态说明。
    public var emptyDescription: String {
        switch self {
        case .shipped: "当前视图下暂无待到仓货件，可调整仓库或关键词筛选。"
        case .warehouseReceived: "当前视图下暂无已到仓货件，可调整仓库或关键词筛选。"
        }
    }

    /// 对应视图状态。
    public var viewStatus: ShipmentViewStatus {
        switch self {
        case .shipped: .shipped
        case .warehouseReceived: .warehouseReceived
        }
    }

    /// 网络查询 `view` 值。
    public var networkValue: PurchaseShipmentViewValue {
        switch self {
        case .shipped: .shipped
        case .warehouseReceived: .warehouseReceived
        }
    }

    /// 固定排序：待到仓按发货时间倒序，已到仓按实际到仓时间倒序。
    public var sortValue: PurchaseShipmentSortValue {
        switch self {
        case .shipped: .shippedDesc
        case .warehouseReceived: .warehouseReceivedDesc
        }
    }
}

/// 货件状态语义色。
public enum ShipmentTone: Equatable, Sendable {
    case success
    case warning
    case info
    case danger
    case neutral
}

/// 货件视图状态（列表/详情 `viewStatus`）。
public enum ShipmentViewStatus: String, Sendable, Equatable, CaseIterable {
    case pendingReview = "PENDING_REVIEW"
    case awaitingShipment = "AWAITING_SHIPMENT"
    case shipped = "SHIPPED"
    case warehouseReceived = "WAREHOUSE_RECEIVED"
    case containerLoaded = "CONTAINER_LOADED"
    case seaExpressDispatched = "SEA_EXPRESS_DISPATCHED"
    case delivered = "DELIVERED"
    case cancelled = "CANCELLED"

    /// 展示文案。
    public var title: String {
        switch self {
        case .pendingReview: "待审核"
        case .awaitingShipment: "待发货"
        case .shipped: "已发货"
        case .warehouseReceived: "已到仓"
        case .containerLoaded: "已装柜"
        case .seaExpressDispatched: "海快在途"
        case .delivered: "已签收"
        case .cancelled: "已取消"
        }
    }

    /// 状态语义色。
    public var tone: ShipmentTone {
        switch self {
        case .pendingReview: .warning
        case .awaitingShipment, .shipped, .seaExpressDispatched: .info
        case .warehouseReceived: .success
        case .containerLoaded: .warning
        case .delivered: .success
        case .cancelled: .danger
        }
    }
}

/// 采购类型（展示口径与采购单一致）。
public enum ShipmentPurchaseType: String, Sendable, Equatable {
    case salesLinked = "SALES_LINKED"
    case stock = "STOCK"

    /// 展示文案。
    public var title: String {
        switch self {
        case .salesLinked: "销售关联采购"
        case .stock: "备货采购"
        }
    }
}

/// 采购产品模式。
public enum ShipmentProductMode: String, Sendable, Equatable {
    case catalog = "CATALOG"
    case custom = "CUSTOM"
    case mixed = "MIXED"

    /// 展示文案。
    public var title: String {
        switch self {
        case .catalog: "产品库"
        case .custom: "自定义"
        case .mixed: "混合"
        }
    }
}

/// 货件相关操作人。
public struct ShipmentPerson: Equatable, Sendable, Identifiable {
    public let id: String
    public let name: String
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

    /// 无头像首字。
    public var initial: String {
        String(displayName.prefix(1))
    }
}

/// 供应商展示信息。
public struct ShipmentSupplier: Equatable, Sendable {
    public let label: String

    public init(label: String) {
        self.label = label
    }

    /// 展示文案兜底。
    public var displayName: String {
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "未记录供应商" : trimmed
    }
}

/// 销售来源摘要。
public struct ShipmentSalesSource: Equatable, Sendable, Identifiable {
    public let id: String
    public let orderNo: String
    public let customerName: String
    public let issuerPrefix: String?

    public init(id: String, orderNo: String, customerName: String, issuerPrefix: String?) {
        self.id = id
        self.orderNo = orderNo
        self.customerName = customerName
        self.issuerPrefix = issuerPrefix
    }
}

/// 目的地仓库解析结果。
public struct ShipmentDestinationWarehouse: Equatable, Sendable {
    public let value: String
    public let label: String?
    public let known: Bool
    public let effectiveEnabled: Bool

    public init(value: String, label: String?, known: Bool, effectiveEnabled: Bool) {
        self.value = value
        self.label = label
        self.known = known
        self.effectiveEnabled = effectiveEnabled
    }
}

/// 货件/产品行预览主图引用；内容复用采购单产品主图接口读取。
public struct ShipmentLineImage: Equatable, Sendable {
    public let mediaID: String
    public let contentURL: String

    public init(mediaID: String, contentURL: String) {
        self.mediaID = mediaID
        self.contentURL = contentURL
    }
}

/// 货件产品预览行。
public struct ShipmentLinePreview: Equatable, Sendable, Identifiable {
    public let lineID: String
    public let lineNumber: Int
    public let productNo: String?
    public let productName: String
    public let quantity: Int
    public let mainImage: ShipmentLineImage?

    public var id: String { lineID }

    public init(
        lineID: String,
        lineNumber: Int,
        productNo: String?,
        productName: String,
        quantity: Int,
        mainImage: ShipmentLineImage?
    ) {
        self.lineID = lineID
        self.lineNumber = lineNumber
        self.productNo = productNo
        self.productName = productName
        self.quantity = quantity
        self.mainImage = mainImage
    }
}

/// 货件产品摘要。
public struct ShipmentLineSummary: Equatable, Sendable {
    public let lineCount: Int
    public let totalQuantity: Int
    public let previews: [ShipmentLinePreview]

    public init(lineCount: Int, totalQuantity: Int, previews: [ShipmentLinePreview]) {
        self.lineCount = lineCount
        self.totalQuantity = totalQuantity
        self.previews = previews
    }

    /// 最大叠加展示图片数。
    public static let maxVisibleImages = 3

    /// 有图预览项（最多前 3 张）。
    public var visibleImages: [ShipmentLinePreview] {
        Array(previews.filter { $0.mainImage != nil }.prefix(Self.maxVisibleImages))
    }

    /// 超出前 3 张的图片数量。
    public var hiddenImageCount: Int {
        max(previews.filter { $0.mainImage != nil }.count - Self.maxVisibleImages, 0)
    }

    /// 无图产品名列表。
    public var missingImagePreviews: [ShipmentLinePreview] {
        previews.filter { $0.mainImage == nil }
    }

    /// 概要文案。
    public var summaryText: String {
        "\(lineCount) 项产品 · 共 \(totalQuantity) 件"
    }
}

/// 货件详情产品属性。
public struct ShipmentLineAttribute: Equatable, Sendable, Identifiable {
    public let title: String
    public let value: String

    public var id: String { "\(title)|\(value)" }

    public init(title: String, value: String) {
        self.title = title
        self.value = value
    }
}

/// 货件详情产品行类型。
public enum ShipmentLineType: String, Sendable, Equatable {
    case catalog = "CATALOG"
    case custom = "CUSTOM"

    /// 展示文案：自定义行显示「临时产品」。
    public var title: String {
        switch self {
        case .catalog: "产品库"
        case .custom: "临时产品"
        }
    }
}

/// 货件内产品明细（详情接口）。
public struct ShipmentItem: Equatable, Sendable, Identifiable {
    public let purchaseOrderLineID: String
    public let lineNumber: Int
    public let lineType: ShipmentLineType
    public let productID: String?
    public let productNo: String?
    public let productName: String
    public let attributes: [ShipmentLineAttribute]
    public let description: String?
    public let quantity: Int
    public let mainImage: ShipmentLineImage?

    public var id: String { purchaseOrderLineID }

    public init(
        purchaseOrderLineID: String,
        lineNumber: Int,
        lineType: ShipmentLineType,
        productID: String?,
        productNo: String?,
        productName: String,
        attributes: [ShipmentLineAttribute],
        description: String?,
        quantity: Int,
        mainImage: ShipmentLineImage?
    ) {
        self.purchaseOrderLineID = purchaseOrderLineID
        self.lineNumber = lineNumber
        self.lineType = lineType
        self.productID = productID
        self.productNo = productNo
        self.productName = productName
        self.attributes = attributes
        self.description = description
        self.quantity = quantity
        self.mainImage = mainImage
    }
}

/// 货件移仓记录。
public struct ShipmentWarehouseMove: Equatable, Sendable, Identifiable {
    public let id: String
    public let sequence: Int
    public let fromWarehouseValue: String
    public let fromWarehouseLabel: String?
    public let toWarehouseValue: String
    public let toWarehouseLabel: String?
    public let reason: String
    public let occurredAt: Date
    public let actor: ShipmentPerson

    public init(
        id: String,
        sequence: Int,
        fromWarehouseValue: String,
        fromWarehouseLabel: String?,
        toWarehouseValue: String,
        toWarehouseLabel: String?,
        reason: String,
        occurredAt: Date,
        actor: ShipmentPerson
    ) {
        self.id = id
        self.sequence = sequence
        self.fromWarehouseValue = fromWarehouseValue
        self.fromWarehouseLabel = fromWarehouseLabel
        self.toWarehouseValue = toWarehouseValue
        self.toWarehouseLabel = toWarehouseLabel
        self.reason = reason
        self.occurredAt = occurredAt
        self.actor = actor
    }
}

/// 货件关联采购单摘要。
public struct ShipmentPurchaseOrder: Equatable, Sendable, Identifiable {
    public let id: String
    public let orderNo: String
    public let orderDate: String
    public let purchaseType: ShipmentPurchaseType
    public let productMode: ShipmentProductMode
    public let shippingMarkText: String?
    public let createdBy: ShipmentPerson

    public init(
        id: String,
        orderNo: String,
        orderDate: String,
        purchaseType: ShipmentPurchaseType,
        productMode: ShipmentProductMode,
        shippingMarkText: String?,
        createdBy: ShipmentPerson
    ) {
        self.id = id
        self.orderNo = orderNo
        self.orderDate = orderDate
        self.purchaseType = purchaseType
        self.productMode = productMode
        self.shippingMarkText = shippingMarkText
        self.createdBy = createdBy
    }
}

/// 到仓货件列表条目。
public struct ShipmentListItem: Equatable, Sendable, Identifiable {
    public let id: String
    public let shipmentNo: String?
    public let partNumber: Int
    public let viewStatus: ShipmentViewStatus
    public let shippingMarkText: String?
    public let createdAt: Date
    public let shippedAt: Date?
    public let shippedBy: ShipmentPerson?
    public let shipmentRecordedAt: Date?
    public let shipmentRemark: String?
    public let trackingNo: String?
    public let destinationWarehouseValue: String?
    public let destinationWarehouse: ShipmentDestinationWarehouse?
    public let warehouseReceivedAt: Date?
    public let warehouseRecordedAt: Date?
    public let warehouseRemark: String?
    public let warehouseReceivedBy: ShipmentPerson?
    public let purchaseOrder: ShipmentPurchaseOrder
    public let supplier: ShipmentSupplier
    public let salesSource: ShipmentSalesSource?
    public let lineSummary: ShipmentLineSummary

    public init(
        id: String,
        shipmentNo: String?,
        partNumber: Int,
        viewStatus: ShipmentViewStatus,
        shippingMarkText: String?,
        createdAt: Date,
        shippedAt: Date?,
        shippedBy: ShipmentPerson?,
        shipmentRecordedAt: Date?,
        shipmentRemark: String?,
        trackingNo: String?,
        destinationWarehouseValue: String?,
        destinationWarehouse: ShipmentDestinationWarehouse?,
        warehouseReceivedAt: Date?,
        warehouseRecordedAt: Date?,
        warehouseRemark: String?,
        warehouseReceivedBy: ShipmentPerson?,
        purchaseOrder: ShipmentPurchaseOrder,
        supplier: ShipmentSupplier,
        salesSource: ShipmentSalesSource?,
        lineSummary: ShipmentLineSummary
    ) {
        self.id = id
        self.shipmentNo = shipmentNo
        self.partNumber = partNumber
        self.viewStatus = viewStatus
        self.shippingMarkText = shippingMarkText
        self.createdAt = createdAt
        self.shippedAt = shippedAt
        self.shippedBy = shippedBy
        self.shipmentRecordedAt = shipmentRecordedAt
        self.shipmentRemark = shipmentRemark
        self.trackingNo = trackingNo
        self.destinationWarehouseValue = destinationWarehouseValue
        self.destinationWarehouse = destinationWarehouse
        self.warehouseReceivedAt = warehouseReceivedAt
        self.warehouseRecordedAt = warehouseRecordedAt
        self.warehouseRemark = warehouseRemark
        self.warehouseReceivedBy = warehouseReceivedBy
        self.purchaseOrder = purchaseOrder
        self.supplier = supplier
        self.salesSource = salesSource
        self.lineSummary = lineSummary
    }
}

/// 货件完整详情。
public struct ShipmentDetail: Equatable, Sendable, Identifiable {
    public let id: String
    public let shipmentNo: String?
    public let partNumber: Int
    public let viewStatus: ShipmentViewStatus
    public let shippingMarkText: String?
    public let createdAt: Date
    public let shippedAt: Date?
    public let shippedBy: ShipmentPerson?
    public let shipmentRecordedAt: Date?
    public let shipmentRemark: String?
    public let trackingNo: String?
    public let destinationWarehouseValue: String?
    public let destinationWarehouse: ShipmentDestinationWarehouse?
    public let warehouseReceivedAt: Date?
    public let warehouseRecordedAt: Date?
    public let warehouseRemark: String?
    public let warehouseReceivedBy: ShipmentPerson?
    public let loadedAt: Date?
    public let loadedBy: ShipmentPerson?
    public let loadedRecordedAt: Date?
    public let deliveredAt: Date?
    public let deliveredBy: ShipmentPerson?
    public let deliveredRecordedAt: Date?
    public let deliveryRemark: String?
    public let purchaseOrder: ShipmentPurchaseOrder
    public let supplier: ShipmentSupplier
    public let salesSource: ShipmentSalesSource?
    public let lineSummary: ShipmentLineSummary
    public let items: [ShipmentItem]
    public let warehouseMoves: [ShipmentWarehouseMove]
    public let hasActivePackagingCost: Bool

    public init(
        id: String,
        shipmentNo: String?,
        partNumber: Int,
        viewStatus: ShipmentViewStatus,
        shippingMarkText: String?,
        createdAt: Date,
        shippedAt: Date?,
        shippedBy: ShipmentPerson?,
        shipmentRecordedAt: Date?,
        shipmentRemark: String?,
        trackingNo: String?,
        destinationWarehouseValue: String?,
        destinationWarehouse: ShipmentDestinationWarehouse?,
        warehouseReceivedAt: Date?,
        warehouseRecordedAt: Date?,
        warehouseRemark: String?,
        warehouseReceivedBy: ShipmentPerson?,
        loadedAt: Date?,
        loadedBy: ShipmentPerson?,
        loadedRecordedAt: Date?,
        deliveredAt: Date?,
        deliveredBy: ShipmentPerson?,
        deliveredRecordedAt: Date?,
        deliveryRemark: String?,
        purchaseOrder: ShipmentPurchaseOrder,
        supplier: ShipmentSupplier,
        salesSource: ShipmentSalesSource?,
        lineSummary: ShipmentLineSummary,
        items: [ShipmentItem],
        warehouseMoves: [ShipmentWarehouseMove],
        hasActivePackagingCost: Bool
    ) {
        self.id = id
        self.shipmentNo = shipmentNo
        self.partNumber = partNumber
        self.viewStatus = viewStatus
        self.shippingMarkText = shippingMarkText
        self.createdAt = createdAt
        self.shippedAt = shippedAt
        self.shippedBy = shippedBy
        self.shipmentRecordedAt = shipmentRecordedAt
        self.shipmentRemark = shipmentRemark
        self.trackingNo = trackingNo
        self.destinationWarehouseValue = destinationWarehouseValue
        self.destinationWarehouse = destinationWarehouse
        self.warehouseReceivedAt = warehouseReceivedAt
        self.warehouseRecordedAt = warehouseRecordedAt
        self.warehouseRemark = warehouseRemark
        self.warehouseReceivedBy = warehouseReceivedBy
        self.loadedAt = loadedAt
        self.loadedBy = loadedBy
        self.loadedRecordedAt = loadedRecordedAt
        self.deliveredAt = deliveredAt
        self.deliveredBy = deliveredBy
        self.deliveredRecordedAt = deliveredRecordedAt
        self.deliveryRemark = deliveryRemark
        self.purchaseOrder = purchaseOrder
        self.supplier = supplier
        self.salesSource = salesSource
        self.lineSummary = lineSummary
        self.items = items
        self.warehouseMoves = warehouseMoves
        self.hasActivePackagingCost = hasActivePackagingCost
    }

    /// 是否包含发货记录区块内容。
    public var hasShipmentInformation: Bool {
        shippedAt != nil || shippedBy != nil || shipmentRecordedAt != nil
            || !(shipmentRemark?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
            || !(trackingNo?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    }
}

/// 货件分页结果。
public struct ShipmentPage: Equatable, Sendable {
    public let items: [ShipmentListItem]
    public let page: Int
    public let pageSize: Int
    public let total: Int

    public init(items: [ShipmentListItem], page: Int, pageSize: Int, total: Int) {
        self.items = items
        self.page = page
        self.pageSize = pageSize
        self.total = total
    }
}

/// 货件状态计数：全部视图计数 + 逐仓库各视图计数。
public struct ShipmentStatusCounts: Equatable, Sendable {
    public let counts: [ShipmentViewStatus: Int]
    public let warehouseCounts: [String: [ShipmentViewStatus: Int]]

    public init(
        counts: [ShipmentViewStatus: Int],
        warehouseCounts: [String: [ShipmentViewStatus: Int]]
    ) {
        self.counts = counts
        self.warehouseCounts = warehouseCounts
    }

    /// 某视图的全局计数。
    public func count(for view: ShipmentView) -> Int {
        counts[view.viewStatus] ?? 0
    }

    /// 某仓库某视图的计数；仓库完全无货件时返回 nil（UI 不显示虚假 0）。
    public func warehouseCount(for warehouseValue: String, view: ShipmentView) -> Int? {
        guard let byStatus = warehouseCounts[warehouseValue] else { return nil }
        return byStatus[view.viewStatus] ?? 0
    }
}

/// 到仓货件列表查询参数：固定排除寄仓池，视图决定固定排序。
public struct ShipmentListQuery: Equatable, Sendable {
    public let view: ShipmentView
    public let keyword: String?
    public let destinationWarehouseValue: String?
    public let page: Int
    public let pageSize: Int

    public init(
        view: ShipmentView,
        keyword: String?,
        destinationWarehouseValue: String?,
        page: Int,
        pageSize: Int = ShipmentLimits.defaultPageSize
    ) {
        self.view = view
        let normalizedKeyword = ShipmentLogic.normalizedKeyword(keyword ?? "")
        self.keyword = normalizedKeyword.isEmpty ? nil : normalizedKeyword
        let warehouse = destinationWarehouseValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.destinationWarehouseValue = warehouse.isEmpty ? nil : warehouse
        self.page = max(page, 1)
        self.pageSize = min(max(pageSize, 1), ShipmentLimits.maxPageSize)
    }
}

/// 货件列表限制。
public enum ShipmentLimits {
    public static let maxKeywordLength = 128
    public static let defaultPageSize = 20
    public static let maxPageSize = 100
}

/// 目的地仓库字典项。
public struct ShipmentWarehouseDictionaryItem: Equatable, Sendable {
    public let value: String
    public let label: String
    public let isEnabled: Bool

    public init(value: String, label: String, isEnabled: Bool) {
        self.value = value
        self.label = label
        self.isEnabled = isEnabled
    }
}

/// 仓库筛选页签选项（`destinationWarehouseValue == nil` 表示全部仓库）。
public struct ShipmentWarehouseOption: Equatable, Sendable, Identifiable {
    public let value: String?
    public let title: String

    public var id: String { value ?? "__all__" }

    public init(value: String?, title: String) {
        self.value = value
        self.title = title
    }
}
