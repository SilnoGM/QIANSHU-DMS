import Foundation

/// 海快渠道（由货件目的地仓库决定，与 Web 渠道映射一致）。
public enum SeaExpressVendor: String, Sendable, Equatable, CaseIterable, Identifiable {
    /// 顺联航海快：只提交货件 ID。
    case slh = "SLH"
    /// 优集海快：需补充重量、运费、入仓单号与品名。
    case youji = "YOUJI"

    public var id: String { rawValue }

    /// 渠道正式名称。
    public var title: String {
        switch self {
        case .slh: "顺联航海快"
        case .youji: "优集海快"
        }
    }

    /// 发海快抽屉标题。
    public var dispatchTitle: String {
        switch self {
        case .slh: "顺联航发海快"
        case .youji: "优集发海快"
        }
    }

    /// 发海快抽屉副标题/提示文案。
    public var dispatchHint: String {
        switch self {
        case .slh: "确认将该货件发往顺联航海快？"
        case .youji: "优集海快需要填写出货重量、运费、入仓单号与货物品名；账单导入后会以账单值为准覆盖。"
        }
    }

    /// 成功提示文案。
    public var successMessage: String {
        "已登记发海快"
    }
}

/// 发海快摘要字段（与 Web 弹窗货件信息一致）。
public struct SeaExpressSummaryField: Equatable, Sendable, Identifiable {
    /// 字段键。
    public let key: String
    /// 字段标签。
    public let label: String
    /// 展示值（空值已回退为占位文案）。
    public let value: String

    public var id: String { key }

    public init(key: String, label: String, value: String) {
        self.key = key
        self.label = label
        self.value = value
    }
}

/// 优集海快校验错误（文案与 Web 一致）。
public enum SeaExpressDispatchValidationError: Error, Equatable, Sendable {
    /// 四个必填项未填写完整。
    case youjiRequired
    /// 重量不是最多两位小数的正数。
    case weightInvalid
    /// 运费不是最多两位小数的非负数。
    case freightInvalid

    /// 可直接展示的文案。
    public var message: String {
        switch self {
        case .youjiRequired: "优集海快必须填写出货重量、运费、入仓单号与货物品名"
        case .weightInvalid: "出货重量必须是最多两位小数的正数"
        case .freightInvalid: "运费必须是最多两位小数的非负数"
        }
    }
}

/// 发海快提交快照（字段按渠道裁剪；顺联航四个可选字段为 nil）。
public struct SeaExpressDispatchSubmission: Equatable, Sendable {
    /// 到仓货件标识。
    public let shipmentID: String
    /// 渠道（仅用于结果展示；请求体不携带渠道）。
    public let vendor: SeaExpressVendor
    /// 优集必填：出货重量（已去首尾空白）。
    public let grossWeightKg: String?
    /// 优集必填：运费（已去首尾空白）。
    public let freightAmountCny: String?
    /// 优集必填：入仓单号（已去首尾空白）。
    public let warehouseReceiptReference: String?
    /// 优集必填：货物品名（已去首尾空白）。
    public let goodsName: String?

    public init(
        shipmentID: String,
        vendor: SeaExpressVendor,
        grossWeightKg: String?,
        freightAmountCny: String?,
        warehouseReceiptReference: String?,
        goodsName: String?
    ) {
        self.shipmentID = shipmentID
        self.vendor = vendor
        self.grossWeightKg = grossWeightKg
        self.freightAmountCny = freightAmountCny
        self.warehouseReceiptReference = warehouseReceiptReference
        self.goodsName = goodsName
    }
}

/// 发海快成功结果（供关闭抽屉与刷新列表）。
public struct SeaExpressDispatchResult: Equatable, Sendable {
    /// 海快记录标识。
    public let id: String
    /// 渠道。
    public let vendor: String
    /// 记录状态。
    public let status: String
    /// 货件编号（缺失为空串）。
    public let shipmentNo: String

    public init(id: String, vendor: String, status: String, shipmentNo: String) {
        self.id = id
        self.vendor = vendor
        self.status = status
        self.shipmentNo = shipmentNo
    }
}
