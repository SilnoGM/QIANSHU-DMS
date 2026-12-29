import Foundation

/// 采购审核自动托管设置：读取对审核人开放，写入需要 `purchase-orders:auto-review`。
public struct PurchaseAutoReviewSetting: Equatable, Sendable {
    public let enabled: Bool
    public let version: Int
    public let updatedAt: Date?
    public let updatedBy: PurchaseOrderActor?
    public let lastScanAt: Date?
    public let pendingJobCount: Int
    public let failedJobCount: Int

    public init(
        enabled: Bool,
        version: Int,
        updatedAt: Date?,
        updatedBy: PurchaseOrderActor?,
        lastScanAt: Date?,
        pendingJobCount: Int,
        failedJobCount: Int
    ) {
        self.enabled = enabled
        self.version = version
        self.updatedAt = updatedAt
        self.updatedBy = updatedBy
        self.lastScanAt = lastScanAt
        self.pendingJobCount = pendingJobCount
        self.failedJobCount = failedJobCount
    }

    /// 开启后超过 5 分钟没有扫描心跳视为扫描任务疑似未运行。
    public func isScanStale(now: Date = Date()) -> Bool {
        guard enabled else { return false }
        guard let lastScanAt else { return true }
        return now.timeIntervalSince(lastScanAt) > 5 * 60
    }

    /// 设置版本冲突时用于刷新展示，不改变其他字段。
    public func replacing(enabled: Bool, version: Int) -> PurchaseAutoReviewSetting {
        PurchaseAutoReviewSetting(
            enabled: enabled,
            version: version,
            updatedAt: updatedAt,
            updatedBy: updatedBy,
            lastScanAt: lastScanAt,
            pendingJobCount: pendingJobCount,
            failedJobCount: failedJobCount
        )
    }
}

/// 金额修订单行输入（仅实际采购单价可改，数量保持不变）。
public struct PurchaseOrderAmountRevisionLineSubmission: Equatable, Sendable {
    public let lineID: String
    public let actualUnitPriceAmount: String

    public init(lineID: String, actualUnitPriceAmount: String) {
        self.lineID = lineID
        self.actualUnitPriceAmount = actualUnitPriceAmount
    }
}

/// 金额修订提交载荷：覆盖订单全部采购行与规范化后的两位小数金额。
public struct PurchaseOrderAmountRevisionSubmission: Equatable, Sendable {
    public let expectedVersion: Int
    public let reason: String
    public let depositDueAmount: String
    public let lines: [PurchaseOrderAmountRevisionLineSubmission]

    public init(
        expectedVersion: Int,
        reason: String,
        depositDueAmount: String,
        lines: [PurchaseOrderAmountRevisionLineSubmission]
    ) {
        self.expectedVersion = expectedVersion
        self.reason = reason
        self.depositDueAmount = depositDueAmount
        self.lines = lines
    }
}

/// 金额修订实时预览：所有合计均由新单价与定金精确推导，不信任客户端旧总额。
public struct PurchaseOrderAmountRevisionPreview: Equatable, Sendable {
    public let lineTotals: [String: String]
    public let lineSubtotalAmount: String
    public let purchaseTotalAmount: String
    public let depositDueAmount: String
    public let balanceDueAmount: String
    public let changedLineCount: Int
    public let changed: Bool

    public init(
        lineTotals: [String: String],
        lineSubtotalAmount: String,
        purchaseTotalAmount: String,
        depositDueAmount: String,
        balanceDueAmount: String,
        changedLineCount: Int,
        changed: Bool
    ) {
        self.lineTotals = lineTotals
        self.lineSubtotalAmount = lineSubtotalAmount
        self.purchaseTotalAmount = purchaseTotalAmount
        self.depositDueAmount = depositDueAmount
        self.balanceDueAmount = balanceDueAmount
        self.changedLineCount = changedLineCount
        self.changed = changed
    }

    /// 当前预览是否有效可用（非错误态）。
    public var isValid: Bool { true }
}
