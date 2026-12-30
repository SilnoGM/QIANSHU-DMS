import Foundation
import ShipmentStorage
import Testing

@Suite("ShipmentStorageLogic")
struct ShipmentStorageLogicTests {
    @Test
    func queryNormalizationUsesSentinelsAndTrimsKeyword() {
        #expect(ShipmentStorageLogic.normalizedKeyword("  PKG-1  ") == "PKG-1")
        #expect(ShipmentStorageLogic.normalizedKeyword("   ") == nil)
        #expect(ShipmentStorageLogic.normalizedKeyword(nil) == nil)
        let long = String(repeating: "柜", count: 140)
        #expect(ShipmentStorageLogic.normalizedKeyword(long)?.unicodeScalars.count == 128)
        #expect(ShipmentStorageLogic.normalizedWarehouseValue("ALL") == nil)
        #expect(ShipmentStorageLogic.normalizedWarehouseValue(" ") == nil)
        #expect(ShipmentStorageLogic.normalizedWarehouseValue(" WH-1 ") == "WH-1")

        let allQuery = ShipmentStorageLogic.makeQuery(
            page: 0,
            keyword: "  ",
            statusTab: .all,
            scopeFilter: .all,
            warehouseValue: "ALL"
        )
        #expect(allQuery == ShipmentStorageQuery(
            page: 1,
            pageSize: 20,
            keyword: nil,
            status: nil,
            locationScope: nil,
            warehouseValue: nil
        ))

        let filtered = ShipmentStorageLogic.makeQuery(
            page: 2,
            keyword: " PKG ",
            statusTab: .inStorage,
            scopeFilter: .mainland,
            warehouseValue: "SLH.SZ"
        )
        #expect(filtered == ShipmentStorageQuery(
            page: 2,
            pageSize: 20,
            keyword: "PKG",
            status: .inStorage,
            locationScope: .mainland,
            warehouseValue: "SLH.SZ"
        ))

        let statusQuery = ShipmentStorageLogic.makeStatusQuery(
            keyword: " SO/1 ",
            scopeFilter: .overseas,
            warehouseValue: "RF_LK"
        )
        #expect(statusQuery == ShipmentStorageStatusQuery(
            keyword: "SO/1",
            locationScope: .overseas,
            warehouseValue: "RF_LK"
        ))
    }

    @Test
    func statusTabsCountsAndScopeOptionsMatchWeb() {
        #expect(ShipmentStorageLogic.defaultTab == .inStorage)
        #expect(ShipmentStorageLogic.statusTabs == [.inStorage, .claimed, .voided, .all])
        #expect(ShipmentStorageLogic.statusTabs.map(\.title) == ["寄仓中", "已调货", "已作废", "全部"])
        #expect(ShipmentStorageStatus.inStorage.title == "寄仓中")
        #expect(ShipmentStorageStatus.reserved.title == "已预留")
        #expect(ShipmentStorageStatus.claimed.title == "已调货")
        #expect(ShipmentStorageStatus.voided.title == "已作废")
        #expect(ShipmentStorageStatus.inStorage.tone == .warning)
        #expect(ShipmentStorageStatus.reserved.tone == .info)
        #expect(ShipmentStorageStatus.claimed.tone == .success)
        #expect(ShipmentStorageStatus.voided.tone == .neutral)
        #expect(ShipmentStorageLogic.scopeFilters == [.all, .mainland, .overseas])
        #expect(ShipmentStorageLogic.scopeFilters.map(\.title) == ["全部位置", "内地仓", "海外仓"])
        #expect(ShipmentStorageScopeFilter.mainland.locationScope == .mainland)
        #expect(ShipmentStorageScopeFilter.all.locationScope == nil)
        #expect(ShipmentStorageLogic.emptyDescription == "释放货件后会在这里显示。")
        #expect(ShipmentStorageLogic.claimLockText == "调货申请中，已锁定")

        let counts = ShipmentStorageStatusCounts(all: 55, inStorage: 1, claimed: 51, voided: 3)
        #expect(counts.count(for: .all) == 55)
        #expect(counts.count(for: .inStorage) == 1)
        #expect(counts.count(for: .claimed) == 51)
        #expect(counts.count(for: .voided) == 3)
    }

    @Test
    func locationLabelsAndHistoryFallbacks() {
        #expect(ShipmentStorageLogic.locationLabel(
            scope: .mainland,
            warehouseLabel: "顺联航 B5",
            warehouseValue: "WH-1"
        ) == "内地 · 顺联航 B5")
        #expect(ShipmentStorageLogic.locationLabel(
            scope: .overseas,
            warehouseLabel: nil,
            warehouseValue: "RF_LK"
        ) == "海外 · RF_LK")
        let eventWithLabel = makeEvent(
            fromScope: .overseas,
            fromValue: "RF_TZ",
            fromLabel: "瑞锋-台中仓",
            toLabel: "瑞锋-林口仓"
        )
        #expect(ShipmentStorageLogic.locationEventFromLabel(eventWithLabel) == "瑞锋-台中仓")
        #expect(ShipmentStorageLogic.locationEventToLabel(eventWithLabel) == "瑞锋-林口仓")
        let eventWithoutLabel = makeEvent(fromScope: nil, fromValue: "OLD", fromLabel: nil, toLabel: nil)
        #expect(ShipmentStorageLogic.locationEventFromLabel(eventWithoutLabel) == "OLD")
        #expect(ShipmentStorageLogic.locationEventToLabel(eventWithoutLabel) == "RF_LK")
        let eventWithoutFrom = makeEvent(fromScope: nil, fromValue: nil, fromLabel: nil, toLabel: nil)
        #expect(ShipmentStorageLogic.locationEventFromLabel(eventWithoutFrom) == "—")
    }

    @Test
    func productSummaryMarksAndContainerGrouping() {
        let products = [
            makeProduct(lineID: "l1", lineType: .catalog, productNo: "P-1", name: "爬梯", quantity: 2),
            makeProduct(lineID: "l2", lineType: .custom, productNo: nil, name: "固定架", quantity: 1),
            makeProduct(lineID: "l3", lineType: .custom, productNo: " ", name: "破碎锤", quantity: 1),
        ]
        let summary = ShipmentStorageLogic.productSummary(
            ShipmentStorageLineSummary(lineCount: 3, totalQuantity: 4, previews: products)
        )
        #expect(summary.first?.lineID == "l1")
        #expect(summary.totalCount == 3)
        #expect(summary.extraCount == 2)
        #expect(ShipmentStorageLogic.productNoText(products[0]) == "P-1")
        #expect(ShipmentStorageLogic.productNoText(products[1]) == "自定义产品")
        #expect(ShipmentStorageLogic.productNoText(products[2]) == "自定义产品")
        let emptySummary = ShipmentStorageLogic.productSummary(
            ShipmentStorageLineSummary(lineCount: 0, totalQuantity: 0, previews: [])
        )
        #expect(emptySummary.first == nil)
        #expect(emptySummary.totalCount == 0)
        #expect(emptySummary.extraCount == 0)

        let marks = ShipmentStorageLogic.markSummary(["", " A-01 ", "A-02", "A-03"])
        #expect(marks.visibleText == "A-01、A-02")
        #expect(marks.fullText == "A-01、A-02、A-03")
        #expect(marks.hiddenCount == 1)
        let emptyMarks = ShipmentStorageLogic.markSummary([" ", ""])
        #expect(emptyMarks.visibleText == "—")
        #expect(emptyMarks.fullText == "—")
        #expect(emptyMarks.hiddenCount == 0)

        let items = [
            makeContainerItem(id: "i1", mark: " J-1 ", lineNumber: 1),
            makeContainerItem(id: "i2", mark: nil, lineNumber: 2),
            makeContainerItem(id: "i3", mark: "J-1", lineNumber: 3),
            makeContainerItem(id: "i4", mark: "  ", lineNumber: 4),
            makeContainerItem(id: "i5", mark: "J-2", lineNumber: 5),
        ]
        let groups = ShipmentStorageLogic.groupContainerItems(items)
        #expect(groups.map(\.mark) == ["J-1", "未记录装柜唛头", "J-2"])
        #expect(groups[0].items.map(\.id) == ["i1", "i3"])
        #expect(groups[1].items.map(\.id) == ["i2", "i4"])
        #expect(groups[2].items.map(\.id) == ["i5"])
        #expect(ShipmentStorageLogic.detailContainerMarkText(items: items) == "J-1、J-2")
        #expect(ShipmentStorageLogic.detailContainerMarkText(items: [items[1]]) == nil)
    }

    @Test
    func containerFormattingAndMoneyDisplay() {
        #expect(ShipmentStorageLogic.containerQuantity(count: 3, unit: "箱") == "3 箱")
        #expect(ShipmentStorageLogic.containerQuantity(count: 3, unit: nil) == "3")
        #expect(ShipmentStorageLogic.containerQuantity(count: 3, unit: " ") == "3")
        #expect(ShipmentStorageLogic.containerDimensions(lengthCm: "126", widthCm: "154", heightCm: "68")
            == "126 × 154 × 68 cm")
        #expect(ShipmentStorageLogic.containerDimensions(lengthCm: "126", widthCm: nil, heightCm: "68") == "—")
        #expect(ShipmentStorageLogic.containerWeightText("180.00") == "180 kg")
        #expect(ShipmentStorageLogic.containerWeightText("180.50") == "180.5 kg")
        #expect(ShipmentStorageLogic.containerWeightText(nil) == "—")
        #expect(ShipmentStorageLogic.containerWeightText("-1") == "—")
        #expect(ShipmentStorageLogic.formatChargeableVolume(2) == "2")
        #expect(ShipmentStorageLogic.formatChargeableVolume(1.5) == "1.5")
        #expect(ShipmentStorageLogic.formatChargeableVolume(1.55) == "1.55")
        #expect(ShipmentStorageLogic.formatChargeableVolume(nil) == "—")

        #expect(ShipmentStorageLogic.displayAmount("1630", currencyCode: "CNY") == "CNY 1630.00")
        #expect(ShipmentStorageLogic.displayAmount("1630.5", currencyCode: "CNY") == "CNY 1630.50")
        #expect(ShipmentStorageLogic.displayAmount(nil, currencyCode: "CNY") == "—")
        #expect(ShipmentStorageLogic.displayAmount("abc", currencyCode: "CNY") == "—")
        #expect(ShipmentStorageLogic.hasPositiveAmount("30.00"))
        #expect(!ShipmentStorageLogic.hasPositiveAmount("0.00"))
        #expect(!ShipmentStorageLogic.hasPositiveAmount("-1"))
        #expect(!ShipmentStorageLogic.hasPositiveAmount(nil))
        #expect(ShipmentStorageLogic.costTransferBatchText([]) == "未生成资金批次")
        #expect(ShipmentStorageLogic.costTransferBatchText(["B1", "B2"]) == "资金批次 B1、B2")
        #expect(ShipmentStorageLogic.costTransferBatchText(["B1"]) == "资金批次 B1")

        let date = try! #require(ISO8601DateFormatter().date(from: "2026-12-22T07:59:16Z"))
        #expect(ShipmentStorageLogic.formatDateTime(date) == "2026-12-22 15:59")
    }
}

private func makeProduct(
    lineID: String,
    lineType: ShipmentStorageLineType,
    productNo: String?,
    name: String,
    quantity: Int
) -> ShipmentStorageProductPreview {
    ShipmentStorageProductPreview(
        lineID: lineID,
        lineNumber: 1,
        lineType: lineType,
        productID: nil,
        productNo: productNo,
        productName: name,
        productDescription: nil,
        sourceSalesProductName: nil,
        normalizedNames: [],
        quantity: quantity,
        mainImage: nil
    )
}

private func makeContainerItem(id: String, mark: String?, lineNumber: Int) -> ShipmentStorageContainerItem {
    ShipmentStorageContainerItem(
        id: id,
        version: 1,
        lineNumber: lineNumber,
        oceanShippingMarkText: mark,
        goodsName: "货品",
        packageCount: 1,
        packageUnit: nil,
        grossWeightKg: nil,
        lengthCm: nil,
        widthCm: nil,
        heightCm: nil,
        volumeCai: nil,
        chargeableVolumeCai: nil,
        reportedVolumeCai: nil,
        recipientName: nil,
        recipientPhone: nil,
        recipientAddress: nil,
        codAmountTwd: nil,
        warehouseReceiptReference: nil,
        remark: nil,
        containerBatch: ShipmentStorageContainerBatch(
            id: "batch-1",
            containerBatchNo: "CTN/1",
            containerBatchName: "柜一",
            loadingDate: "2026-12-22"
        )
    )
}

private func makeEvent(
    fromScope: ShipmentStorageLocationScope?,
    fromValue: String?,
    fromLabel: String?,
    toLabel: String?
) -> ShipmentStorageLocationEvent {
    ShipmentStorageLocationEvent(
        sequence: 1,
        fromLocationScope: fromScope,
        fromWarehouseValue: fromValue,
        fromWarehouseLabel: fromLabel,
        locationScope: .overseas,
        warehouseValue: "RF_LK",
        warehouseLabel: toLabel,
        reason: "移仓",
        occurredAt: Date(timeIntervalSince1970: 1_800_000_000)
    )
}
