import Foundation
import Networking

/// 海运柜次列表模式：个人页按服务端数据范围，全部柜次页显式跨人员只读。
public enum OceanContainerListMode: Sendable, Equatable {
    /// 个人页（服务端按 DataScope 返回 SELF 或 ALL）。
    case personal
    /// 全部柜次页（固定 ALL，只隐藏来源与写操作）。
    case all
}

/// 海运柜次明细数据范围。
public enum OceanContainerDataScope: Sendable, Equatable {
    /// 仅本人明细。
    case selfOnly
    /// 全部明细。
    case all

    /// 网络枚举值映射。
    public var networkValue: OceanContainerDataScopeValue {
        switch self {
        case .selfOnly: .selfOnly
        case .all: .all
        }
    }
}

/// 海运柜次概览卡片数据。
public struct OceanContainerOverview: Equatable, Sendable, Identifiable {
    /// 柜次标识。
    public let id: String
    /// 柜次批次编号。
    public let containerBatchNo: String
    /// 柜次批次名称。
    public let containerBatchName: String
    /// 装柜日期（`YYYY-MM-DD`，原样展示不做时区转换）。
    public let loadingDate: String
    /// 装柜仓库稳定值。
    public let warehouseValue: String
    /// 装柜仓库展示名（服务端已解析历史停用值）。
    public let warehouseName: String
    /// 柜次内全部装柜明细数（不受数据范围限制）。
    public let itemCount: Int
    /// 当前用户可见的装柜明细数。
    public let myItemCount: Int
    /// 毛重合计（服务端已按范围统计；缺值时为 nil）。
    public let grossWeightKgTotal: String?
    /// 材积合计（服务端已按范围统计；缺值时为 nil）。
    public let volumeCaiTotal: String?

    public init(
        id: String,
        containerBatchNo: String,
        containerBatchName: String,
        loadingDate: String,
        warehouseValue: String,
        warehouseName: String,
        itemCount: Int,
        myItemCount: Int,
        grossWeightKgTotal: String?,
        volumeCaiTotal: String?
    ) {
        self.id = id
        self.containerBatchNo = containerBatchNo
        self.containerBatchName = containerBatchName
        self.loadingDate = loadingDate
        self.warehouseValue = warehouseValue
        self.warehouseName = warehouseName
        self.itemCount = itemCount
        self.myItemCount = myItemCount
        self.grossWeightKgTotal = grossWeightKgTotal
        self.volumeCaiTotal = volumeCaiTotal
    }

    /// 是否本人柜次（包含至少一条本人明细）。
    public var isOwnContainer: Bool {
        myItemCount > 0
    }
}

/// 海运柜次分页结果。
public struct OceanContainerPage: Equatable, Sendable {
    /// 服务端实际数据范围（个人页 SELF/ALL；全部柜次页固定 ALL）。
    public let dataScope: OceanContainerDataScope
    /// 当前页柜次。
    public let items: [OceanContainerOverview]
    /// 符合条件的总柜次数。
    public let total: Int

    public init(
        dataScope: OceanContainerDataScope,
        items: [OceanContainerOverview],
        total: Int
    ) {
        self.dataScope = dataScope
        self.items = items
        self.total = total
    }
}

/// 海运柜次查询参数。
public struct OceanContainerQuery: Equatable, Sendable {
    /// 页码（从 1 开始）。
    public let page: Int
    /// 每页条数。
    public let pageSize: Int
    /// 搜索关键词（已归一化；空为 nil）。
    public let search: String?

    public init(page: Int, pageSize: Int, search: String?) {
        self.page = page
        self.pageSize = pageSize
        self.search = search
    }
}

/// 装柜明细行（个人与全部接口统一领域模型）。
public struct OceanContainerLine: Equatable, Sendable, Identifiable {
    /// 明细标识。
    public let id: String
    /// 所属柜次标识。
    public let containerBatchID: String
    /// 行号。
    public let lineNumber: Int
    /// 海运发运唛头。
    public let oceanShippingMarkText: String?
    /// 品名。
    public let goodsName: String
    /// 货件唛头。
    public let shippingMark: String?
    /// 货件编号。
    public let shipmentNo: String?
    /// 销售订单标识（归属销售单）。
    public let salesOrderID: String?
    /// 销售订单编号。
    public let salesOrderNo: String?
    /// 采购订单标识。
    public let purchaseOrderID: String?
    /// 采购订单编号。
    public let purchaseOrderNo: String?
    /// 收件人姓名。
    public let recipientName: String?
    /// 收件人电话。
    public let recipientPhone: String?
    /// 收件地址。
    public let recipientAddress: String?
    /// 代收货款（TWD 字符串）。
    public let codAmountTwd: String?
    /// 入仓参考号。
    public let warehouseReceiptReference: String?
    /// 包装件数。
    public let packageCount: Int
    /// 包装单位（空回退「件」）。
    public let packageUnit: String?
    /// 备注。
    public let remark: String?
    /// 乐观锁版本号。
    public let version: Int
    /// 整行毛重（kg 字符串）。
    public let grossWeightKg: String?
    /// 长度（cm 字符串）。
    public let lengthCm: String?
    /// 宽度（cm 字符串）。
    public let widthCm: String?
    /// 高度（cm 字符串）。
    public let heightCm: String?
    /// 系统材积（材字符串，两位小数）。
    public let volumeCai: String?
    /// 关联货件标识（仅本人行返回，用于木架补报；全部明细非本人行为空）。
    public let shipmentID: String?
    /// 是否归属当前登录用户（个人接口恒为 true，全部接口取服务端 `mine`）。
    public let isMine: Bool

    public init(
        id: String,
        containerBatchID: String,
        lineNumber: Int,
        oceanShippingMarkText: String?,
        goodsName: String,
        shippingMark: String?,
        shipmentNo: String?,
        salesOrderID: String?,
        salesOrderNo: String?,
        purchaseOrderID: String?,
        purchaseOrderNo: String?,
        recipientName: String?,
        recipientPhone: String?,
        recipientAddress: String?,
        codAmountTwd: String?,
        warehouseReceiptReference: String?,
        packageCount: Int,
        packageUnit: String?,
        remark: String?,
        version: Int,
        grossWeightKg: String?,
        lengthCm: String?,
        widthCm: String?,
        heightCm: String?,
        volumeCai: String?,
        shipmentID: String?,
        isMine: Bool
    ) {
        self.id = id
        self.containerBatchID = containerBatchID
        self.lineNumber = lineNumber
        self.oceanShippingMarkText = oceanShippingMarkText
        self.goodsName = goodsName
        self.shippingMark = shippingMark
        self.shipmentNo = shipmentNo
        self.salesOrderID = salesOrderID
        self.salesOrderNo = salesOrderNo
        self.purchaseOrderID = purchaseOrderID
        self.purchaseOrderNo = purchaseOrderNo
        self.recipientName = recipientName
        self.recipientPhone = recipientPhone
        self.recipientAddress = recipientAddress
        self.codAmountTwd = codAmountTwd
        self.warehouseReceiptReference = warehouseReceiptReference
        self.packageCount = packageCount
        self.packageUnit = packageUnit
        self.remark = remark
        self.version = version
        self.grossWeightKg = grossWeightKg
        self.lengthCm = lengthCm
        self.widthCm = widthCm
        self.heightCm = heightCm
        self.volumeCai = volumeCai
        self.shipmentID = shipmentID
        self.isMine = isMine
    }
}

/// 装柜明细分页结果。
public struct OceanContainerLinePage: Equatable, Sendable {
    /// 当前页明细。
    public let items: [OceanContainerLine]
    /// 符合条件的总明细数。
    public let total: Int

    public init(items: [OceanContainerLine], total: Int) {
        self.items = items
        self.total = total
    }
}

/// 来源订单类型。
public enum OceanContainerSourceKind: Sendable, Equatable {
    case sales
    case purchase
}
