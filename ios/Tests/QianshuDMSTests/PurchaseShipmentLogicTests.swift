import Foundation
import Testing
@testable import PurchaseShipments

@Suite("PurchaseShipmentLogic")
struct PurchaseShipmentLogicTests {
    // MARK: - 视图与查询

    @Test
    func viewOrderTitlesAndNetworkMappings() {
        #expect(ShipmentView.allCases == [.shipped, .warehouseReceived])
        #expect(ShipmentView.shipped.title == "待到仓")
        #expect(ShipmentView.warehouseReceived.title == "已到仓")
        #expect(ShipmentView.shipped.networkValue == .shipped)
        #expect(ShipmentView.warehouseReceived.networkValue == .warehouseReceived)
        #expect(ShipmentView.shipped.sortValue == .shippedDesc)
        #expect(ShipmentView.warehouseReceived.sortValue == .warehouseReceivedDesc)
        #expect(ShipmentViewStatus.warehouseReceived.title == "已到仓")
        #expect(ShipmentViewStatus.seaExpressDispatched.title == "海快在途")
        #expect(ShipmentViewStatus.cancelled.tone == .danger)
    }

    @Test
    func queryNormalizesKeywordWarehouseAndPagination() {
        let query = ShipmentListQuery(
            view: .warehouseReceived,
            keyword: "  SH/2026  ",
            destinationWarehouseValue: "  WH-1  ",
            page: 0,
            pageSize: 500
        )
        #expect(query.keyword == "SH/2026")
        #expect(query.destinationWarehouseValue == "WH-1")
        #expect(query.page == 1)
        #expect(query.pageSize == 100)
        #expect(ShipmentLogic.normalizedKeyword(String(repeating: "a", count: 140)).count == 128)

        let empty = ShipmentListQuery(
            view: .shipped,
            keyword: "   ",
            destinationWarehouseValue: "  ",
            page: 2
        )
        #expect(empty.keyword == nil)
        #expect(empty.destinationWarehouseValue == nil)
        #expect(empty.page == 2)
        #expect(empty.pageSize == 20)
    }

    // MARK: - 展示与仓库筛选

    @Test
    func warehouseTextAndEmptyFallbacks() {
        let knownEnabled = ShipmentDestinationWarehouse(
            value: "WH-1",
            label: "顺联航 B5",
            known: true,
            effectiveEnabled: true
        )
        let knownDisabled = ShipmentDestinationWarehouse(
            value: "WH-2",
            label: "旧仓",
            known: true,
            effectiveEnabled: false
        )
        let unknown = ShipmentDestinationWarehouse(
            value: "LEGACY",
            label: nil,
            known: false,
            effectiveEnabled: false
        )
        #expect(ShipmentLogic.destinationWarehouseText(value: "WH-1", descriptor: knownEnabled) == "顺联航 B5")
        #expect(ShipmentLogic.destinationWarehouseText(value: "WH-2", descriptor: knownDisabled) == "旧仓（已停用）")
        #expect(ShipmentLogic.destinationWarehouseText(value: "LEGACY", descriptor: unknown) == "LEGACY（未知仓库）")
        #expect(ShipmentLogic.destinationWarehouseText(value: "WH-3", descriptor: nil) == "WH-3（未知仓库）")
        #expect(ShipmentLogic.destinationWarehouseText(value: nil, descriptor: nil) == "未记录")
        #expect(ShipmentLogic.shipmentNoText(nil) == "未编号")
        #expect(ShipmentLogic.shipmentNoText("  ") == "未编号")
        #expect(ShipmentLogic.shipmentNoText(" SH/1 ") == "SH/1")
        #expect(ShipmentLogic.missingShippingMarkText(for: .pendingReview) == "待派发")
        #expect(ShipmentLogic.missingShippingMarkText(for: .warehouseReceived) == "未记录唛头")
        #expect(ShipmentLogic.sourceEmptyText(purchaseType: .stock) == "备货采购，无关联销售订单")
        #expect(ShipmentLogic.sourceEmptyText(purchaseType: .salesLinked) == "未记录销售来源")
    }

    @Test
    func warehouseOptionsIncludeDisabledAndHistoricalUnknown() {
        let dictionary = [
            ShipmentWarehouseDictionaryItem(value: "WH-1", label: "顺联航 B5", isEnabled: true),
            ShipmentWarehouseDictionaryItem(value: "WH-2", label: "旧仓", isEnabled: false),
        ]
        let options = ShipmentLogic.warehouseOptions(dictionary: dictionary, selectedValue: "LEGACY")
        #expect(options.map(\.title) == ["全部仓库", "顺联航 B5", "旧仓（已停用）", "LEGACY（未知仓库）"])
        #expect(options.map(\.value) == [nil, "WH-1", "WH-2", "LEGACY"])

        let knownSelection = ShipmentLogic.warehouseOptions(dictionary: dictionary, selectedValue: "WH-1")
        #expect(knownSelection.count == 3)
        #expect(knownSelection.map(\.title) == ["全部仓库", "顺联航 B5", "旧仓（已停用）"])

        let missingDictionary = ShipmentLogic.warehouseOptions(dictionary: nil, selectedValue: "LEGACY")
        #expect(missingDictionary.map(\.title) == ["全部仓库", "LEGACY"])

        let onlyAll = ShipmentLogic.warehouseOptions(dictionary: [], selectedValue: nil)
        #expect(onlyAll.map(\.title) == ["全部仓库"])
    }

    @Test
    func countsTabVisibilityAndWarehouseFallback() {
        let counts = ShipmentStatusCounts(
            counts: [.shipped: 5, .warehouseReceived: 34],
            warehouseCounts: [
                "WH-1": [.shipped: 2, .warehouseReceived: 10],
                "WH-2": [.shipped: 0],
            ]
        )
        #expect(ShipmentLogic.viewTabCount(view: .shipped, counts: counts, countsFailed: false) == 5)
        #expect(ShipmentLogic.viewTabCount(view: .warehouseReceived, counts: counts, countsFailed: true) == nil)
        #expect(ShipmentLogic.viewTabCount(view: .shipped, counts: nil, countsFailed: false) == nil)
        #expect(ShipmentLogic.warehouseTabCount(warehouseValue: nil, view: .warehouseReceived, counts: counts, countsFailed: false) == 34)
        #expect(ShipmentLogic.warehouseTabCount(warehouseValue: "WH-1", view: .warehouseReceived, counts: counts, countsFailed: false) == 10)
        // 仓库存在于分组但该视图为 0 时显示 0。
        #expect(ShipmentLogic.warehouseTabCount(warehouseValue: "WH-2", view: .warehouseReceived, counts: counts, countsFailed: false) == 0)
        // 仓库完全无数据时隐藏计数而非虚假 0。
        #expect(ShipmentLogic.warehouseTabCount(warehouseValue: "WH-3", view: .warehouseReceived, counts: counts, countsFailed: false) == nil)
        #expect(ShipmentLogic.warehouseTabCount(warehouseValue: "WH-1", view: .warehouseReceived, counts: counts, countsFailed: true) == nil)
    }

    @Test
    func actionEligibilityRequiresReceivedAndSalesRead() {
        let received = makeListItem(viewStatus: .warehouseReceived)
        let shipped = makeListItem(viewStatus: .shipped)
        #expect(ShipmentLogic.canShowShippingInfo(row: received, permissions: ["sales-orders:read"]))
        #expect(!ShipmentLogic.canShowShippingInfo(row: received, permissions: ["purchase-orders:read"]))
        #expect(!ShipmentLogic.canShowShippingInfo(row: shipped, permissions: ["sales-orders:read"]))
        let source = ShipmentSalesSource(id: "so-1", orderNo: "SO/1", customerName: "陈先生", issuerPrefix: "谢")
        #expect(ShipmentLogic.canOpenSalesDetail(salesSource: source, permissions: ["sales-orders:read"]))
        #expect(!ShipmentLogic.canOpenSalesDetail(salesSource: source, permissions: []))
        #expect(!ShipmentLogic.canOpenSalesDetail(salesSource: nil, permissions: ["sales-orders:read"]))
    }

    // MARK: - 出货信息

    @Test
    func shippingInfoJoinBalanceAndAddressRules() {
        #expect(ShipmentShippingInfoLogic.joinProductNames([" 破碎机 ", "", "配件 2"]) == "破碎机+配件 2")
        #expect(ShipmentShippingInfoLogic.joinProductNames([" ", ""]) == nil)
        #expect(ShipmentShippingInfoLogic.formatBalance("90000.5", currencyCode: "TWD") == "90000.50 TWD")
        #expect(ShipmentShippingInfoLogic.formatBalance("0.00", currencyCode: "TWD") == "0.00 TWD")
        #expect(ShipmentShippingInfoLogic.formatBalance("1.234", currencyCode: "TWD") == nil)
        #expect(ShipmentShippingInfoLogic.formatBalance("-1.00", currencyCode: "TWD") == nil)
        #expect(ShipmentShippingInfoLogic.formatBalance("abc", currencyCode: "TWD") == nil)
        #expect(ShipmentShippingInfoLogic.formatBalance(nil, currencyCode: "TWD") == nil)

        #expect(ShipmentShippingInfoLogic.formatAddress("中国台湾台湾臺中市烏日區") == "臺中市烏日區")
        #expect(ShipmentShippingInfoLogic.formatAddress("中國台灣 台湾 台北市") == "台北市")
        #expect(ShipmentShippingInfoLogic.formatAddress("台湾 台北市") == "台北市")
        #expect(ShipmentShippingInfoLogic.formatAddress("臺灣高雄市") == "高雄市")
        #expect(ShipmentShippingInfoLogic.formatAddress("广东省深圳市") == "广东省深圳市")
        #expect(ShipmentShippingInfoLogic.formatAddress(" 中国台湾 ") == nil)
        #expect(ShipmentShippingInfoLogic.formatAddress("  ") == nil)
    }

    @Test
    func shippingInfoBuildFieldsCopyTextAndEligibility() {
        let item = makeListItem(
            viewStatus: .warehouseReceived,
            shippingMarkText: " MK-1 ",
            previews: [
                ShipmentLinePreview(lineID: "l1", lineNumber: 1, productNo: "P1", productName: "破碎机", quantity: 1, mainImage: nil),
                ShipmentLinePreview(lineID: "l2", lineNumber: 2, productNo: "P2", productName: "配件", quantity: 2, mainImage: nil),
            ]
        )
        let snapshot = ShipmentSalesOrderSnapshot(
            customerName: "陈先生",
            customerPhone: "0912345678",
            customerFullAddress: "中国台湾台湾臺中市烏日區",
            balanceDueAmount: "90000.00",
            currencyCode: "TWD"
        )
        let info = ShipmentShippingInfoLogic.build(
            shippingMarkText: item.shippingMarkText,
            lineSummary: item.lineSummary,
            salesOrder: snapshot
        )
        #expect(info.shippingMark == "MK-1")
        #expect(info.productNames == "破碎机+配件")
        #expect(info.customerName == "陈先生")
        #expect(info.customerPhone == "0912345678")
        #expect(info.customerAddress == "臺中市烏日區")
        #expect(info.balanceText == "90000.00 TWD")
        #expect(info.freightBearer == "我方承担")
        #expect(info.remark == nil)

        let fields = ShipmentShippingInfoLogic.fields(info)
        #expect(fields.map(\.key) == [.shippingMark, .productNames, .customerName, .customerPhone, .customerAddress, .balanceText, .freightBearer, .remark])
        #expect(fields.filter(\.groupStart).map(\.key) == [.customerName, .balanceText, .remark])
        #expect(fields.map(\.title) == ["货件唛头", "产品名称", "客户姓名", "客户电话", "收货地址", "代收尾款", "运费承担", "备注"])

        let copyText = ShipmentShippingInfoLogic.buildCopyText(info)
        #expect(copyText == """
        【出货信息】
        货件唛头：MK-1
        产品名称：破碎机+配件

        客户姓名：陈先生
        客户电话：0912345678
        收货地址：臺中市烏日區

        代收尾款：90000.00 TWD
        运费承担：我方承担

        备注：
        """)

        // 无销售来源：客户/代收/地址为空，不伪造货件行客户名，但仍可复制。
        let noSourceInfo = ShipmentShippingInfoLogic.build(
            shippingMarkText: "MK-1",
            lineSummary: item.lineSummary,
            salesOrder: nil
        )
        #expect(noSourceInfo.customerName == nil)
        #expect(noSourceInfo.customerAddress == nil)
        #expect(noSourceInfo.balanceText == nil)
        #expect(noSourceInfo.productNames == "破碎机+配件")
        let noSourceText = ShipmentShippingInfoLogic.buildCopyText(noSourceInfo)
        #expect(noSourceText.contains("客户姓名：\n客户电话：\n收货地址：\n\n代收尾款：\n运费承担：我方承担"))
        #expect(!noSourceText.contains("—"))

        #expect(ShipmentShippingInfoLogic.canCopy(info: info, isLoading: false, errorMessage: nil))
        #expect(!ShipmentShippingInfoLogic.canCopy(info: info, isLoading: true, errorMessage: nil))
        #expect(!ShipmentShippingInfoLogic.canCopy(info: info, isLoading: false, errorMessage: "失败"))
        #expect(!ShipmentShippingInfoLogic.canCopy(info: nil, isLoading: false, errorMessage: nil))
    }

    // MARK: - 夹具

    private func makeListItem(
        viewStatus: ShipmentViewStatus,
        shippingMarkText: String? = nil,
        previews: [ShipmentLinePreview] = []
    ) -> ShipmentListItem {
        let actor = ShipmentPerson(id: "u1", name: "张三", avatarURL: "")
        let order = ShipmentPurchaseOrder(
            id: "po-1",
            orderNo: "PO/1",
            orderDate: "2026-12-29",
            purchaseType: .salesLinked,
            productMode: .catalog,
            shippingMarkText: "BASE-MK",
            createdBy: actor
        )
        return ShipmentListItem(
            id: "part-1",
            shipmentNo: "SH/20261229-0001",
            partNumber: 1,
            viewStatus: viewStatus,
            shippingMarkText: shippingMarkText,
            createdAt: Date(timeIntervalSince1970: 1_800_000_000),
            shippedAt: Date(timeIntervalSince1970: 1_800_000_100),
            shippedBy: actor,
            shipmentRecordedAt: Date(timeIntervalSince1970: 1_800_000_120),
            shipmentRemark: nil,
            trackingNo: "SF123",
            destinationWarehouseValue: "WH-1",
            destinationWarehouse: ShipmentDestinationWarehouse(value: "WH-1", label: "顺联航 B5", known: true, effectiveEnabled: true),
            warehouseReceivedAt: Date(timeIntervalSince1970: 1_800_000_200),
            warehouseRecordedAt: Date(timeIntervalSince1970: 1_800_000_220),
            warehouseRemark: nil,
            warehouseReceivedBy: actor,
            purchaseOrder: order,
            supplier: ShipmentSupplier(label: "供应商A"),
            salesSource: ShipmentSalesSource(id: "so-1", orderNo: "SO/1", customerName: "陈先生", issuerPrefix: "谢"),
            lineSummary: ShipmentLineSummary(lineCount: previews.count, totalQuantity: previews.reduce(0) { $0 + $1.quantity }, previews: previews)
        )
    }
}
