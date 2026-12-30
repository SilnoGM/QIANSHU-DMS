import Foundation
import OceanContainers
import Testing

@Suite("OceanContainerLogic")
struct OceanContainerLogicTests {
    // MARK: - 搜索与范围判定

    @Test
    func searchNormalizationAndTruncation() {
        #expect(OceanContainerLogic.normalizedSearch("  ABC  ") == "ABC")
        #expect(OceanContainerLogic.normalizedSearch("   ") == nil)
        #expect(OceanContainerLogic.normalizedSearch("") == nil)
        let long = String(repeating: "柜", count: 140)
        let normalized = OceanContainerLogic.normalizedSearch(long)
        #expect(normalized?.unicodeScalars.count == 128)
        #expect(OceanContainerLogic.normalizedSearch(" \(long) ")?.unicodeScalars.count == 128)
    }

    @Test
    func hasDetailsAndMineByScope() {
        let own = makeOverview(itemCount: 5, myItemCount: 2)
        let other = makeOverview(itemCount: 5, myItemCount: 0)
        #expect(OceanContainerLogic.hasDetails(container: own, scope: .selfOnly))
        #expect(!OceanContainerLogic.hasDetails(container: other, scope: .selfOnly))
        #expect(OceanContainerLogic.hasDetails(container: own, scope: .all))
        #expect(OceanContainerLogic.hasDetails(container: other, scope: .all))
        #expect(own.isOwnContainer)
        #expect(!other.isOwnContainer)

        let ownLine = makeLine(id: "l1", isMine: true)
        let otherLine = makeLine(id: "l2", isMine: false)
        #expect(OceanContainerLogic.isLineMine(line: ownLine, scope: .selfOnly))
        #expect(OceanContainerLogic.isLineMine(line: otherLine, scope: .selfOnly))
        #expect(OceanContainerLogic.isLineMine(line: ownLine, scope: .all))
        #expect(!OceanContainerLogic.isLineMine(line: otherLine, scope: .all))

        #expect(OceanContainerLogic.summaryLabels(scope: .selfOnly).weight == "我的总毛重")
        #expect(OceanContainerLogic.summaryLabels(scope: .selfOnly).volume == "我的总材积")
        #expect(OceanContainerLogic.summaryLabels(scope: .all).weight == "整柜总毛重")
        #expect(OceanContainerLogic.summaryLabels(scope: .all).volume == "整柜总材积")
    }

    @Test
    func sourceEligibilityRules() {
        let salesLine = makeLine(id: "l1", salesOrderID: "so1", salesOrderNo: "SO/1", purchaseOrderID: "po1", purchaseOrderNo: "PO/1", isMine: true)
        let otherLine = makeLine(id: "l2", salesOrderID: "so1", salesOrderNo: "SO/1", purchaseOrderID: "po1", purchaseOrderNo: "PO/1", isMine: false)
        let noIDs = makeLine(id: "l3", salesOrderID: nil, purchaseOrderID: nil, isMine: true)

        #expect(OceanContainerLogic.canOpenSource(
            kind: .sales,
            line: salesLine,
            scope: .selfOnly,
            mode: .personal,
            permissions: ["sales-orders:read"]
        ))
        #expect(!OceanContainerLogic.canOpenSource(
            kind: .sales,
            line: salesLine,
            scope: .selfOnly,
            mode: .all,
            permissions: ["sales-orders:read"]
        ))
        #expect(!OceanContainerLogic.canOpenSource(
            kind: .sales,
            line: otherLine,
            scope: .all,
            mode: .personal,
            permissions: ["sales-orders:read"]
        ))
        #expect(!OceanContainerLogic.canOpenSource(
            kind: .sales,
            line: salesLine,
            scope: .selfOnly,
            mode: .personal,
            permissions: []
        ))
        #expect(!OceanContainerLogic.canOpenSource(
            kind: .purchase,
            line: salesLine,
            scope: .selfOnly,
            mode: .personal,
            permissions: ["sales-orders:read"]
        ))
        #expect(OceanContainerLogic.canOpenSource(
            kind: .purchase,
            line: salesLine,
            scope: .selfOnly,
            mode: .personal,
            permissions: ["sales-orders:read", "purchase-orders:read"]
        ))
        #expect(!OceanContainerLogic.canOpenSource(
            kind: .sales,
            line: noIDs,
            scope: .selfOnly,
            mode: .personal,
            permissions: ["sales-orders:read"]
        ))
    }

    @Test
    func emptyStateCopy() {
        let container = makeOverview(itemCount: 2, myItemCount: 0)
        #expect(OceanContainerLogic.emptyDetailsTitle(scope: .selfOnly, container: container) == "本柜次暂无你的装柜明细")
        #expect(OceanContainerLogic.emptyDetailsHint(scope: .selfOnly, container: container) == "关联到你的销售订单后，可在此查看。")
        #expect(OceanContainerLogic.emptyDetailsTitle(scope: .all, container: container) == "本柜次暂无装柜明细")
        #expect(OceanContainerLogic.emptyDetailsHint(scope: .all, container: container) == "装柜明细录入后将在此展示。")
        let zero = makeOverview(itemCount: 0, myItemCount: 0)
        #expect(OceanContainerLogic.emptyDetailsTitle(scope: .selfOnly, container: zero) == "本柜次暂无装柜明细")
        #expect(OceanContainerLogic.listEmptyDescription(mode: .personal, scope: .selfOnly)
            == "当前列表只显示包含你装柜明细的柜次，可查看全部柜次。")
        #expect(OceanContainerLogic.listEmptyDescription(mode: .personal, scope: .all)
            == "有可查看的柜次后，将在这里展示。")
        #expect(OceanContainerLogic.listEmptyDescription(mode: .all, scope: .all)
            == "有可查看的柜次后，将在这里展示。")
    }

    // MARK: - 展示格式化

    @Test
    func formattingMatchesWeb() {
        #expect(OceanContainerLogic.formatWeight("180.00") == "180")
        #expect(OceanContainerLogic.formatWeight("180.50") == "180.5")
        #expect(OceanContainerLogic.formatWeight("0.00") == "0")
        #expect(OceanContainerLogic.formatWeight("12.34") == "12.34")
        #expect(OceanContainerLogic.formatWeight(nil) == nil)
        #expect(OceanContainerLogic.formatWeight("abc") == nil)
        #expect(OceanContainerLogic.formatWeight("-1") == nil)

        #expect(OceanContainerLogic.formatVolume("17.66") == "17.66")
        #expect(OceanContainerLogic.formatVolume("0") == "0.00")
        #expect(OceanContainerLogic.formatVolume(nil) == nil)

        #expect(OceanContainerLogic.formatDimension("100") == "100")
        #expect(OceanContainerLogic.formatDimension("100.6") == "101")
        #expect(OceanContainerLogic.formatDimensions(lengthCm: "10", widthCm: "20", heightCm: "30") == "10 × 20 × 30")
        #expect(OceanContainerLogic.formatDimensions(lengthCm: "10", widthCm: nil, heightCm: "30") == nil)

        #expect(OceanContainerLogic.packageText(count: 3, unit: nil) == "3 件")
        #expect(OceanContainerLogic.packageText(count: 3, unit: "箱") == "3 箱")
        #expect(OceanContainerLogic.displayAmount("45", currencyCode: "TWD") == "TWD 45.00")
        #expect(OceanContainerLogic.displayAmount(" 100.5 ", currencyCode: "CNY") == "CNY 100.50")
        #expect(OceanContainerLogic.displayAmount(nil, currencyCode: "TWD") == "—")
        #expect(OceanContainerLogic.displayAmount("  ", currencyCode: "TWD") == "—")
        #expect(OceanContainerLogic.displayText("  ") == "—")
        #expect(OceanContainerLogic.displayText(" MK ") == "MK")
    }

    // MARK: - 收件信息复制

    @Test
    func recipientCopyTemplateAndAddressPrefix() {
        #expect(OceanContainerCopyLogic.stripAddressCountryPrefix("中国台湾 台北市信义区") == "台北市信义区")
        #expect(OceanContainerCopyLogic.stripAddressCountryPrefix("中國台灣台北市") == "台北市")
        #expect(OceanContainerCopyLogic.stripAddressCountryPrefix("中国台湾") == "台湾")
        #expect(OceanContainerCopyLogic.stripAddressCountryPrefix("中國台灣") == "台灣")
        #expect(OceanContainerCopyLogic.stripAddressCountryPrefix("中国台湾省台北") == "省台北")
        #expect(OceanContainerCopyLogic.stripAddressCountryPrefix("台灣台北市") == "台灣台北市")
        #expect(OceanContainerCopyLogic.stripAddressCountryPrefix("") == "")
        #expect(OceanContainerCopyLogic.stripAddressCountryPrefix(nil) == "")

        let text = OceanContainerCopyLogic.recipientCopyText(
            recipientName: " 张三 ",
            recipientPhone: " 0983 ",
            recipientAddress: "中国台湾 台北市信义区",
            remark: " 备注内容 "
        )
        #expect(text == """
        客户姓名：张三
        客户电话：0983
        收件地址：台北市信义区
        备注：备注内容
        """)

        let empty = OceanContainerCopyLogic.recipientCopyText(
            recipientName: nil,
            recipientPhone: "  ",
            recipientAddress: nil,
            remark: nil
        )
        #expect(empty == "客户姓名：\n客户电话：\n收件地址：\n备注：")

        let line = makeLine(
            id: "l1",
            recipientName: "李四",
            recipientPhone: "0912",
            recipientAddress: "中國台灣新北市",
            remark: nil
        )
        #expect(OceanContainerCopyLogic.recipientCopyText(for: line) == """
        客户姓名：李四
        客户电话：0912
        收件地址：新北市
        备注：
        """)
    }

    // MARK: - 运费预估

    @Test
    func chargeableVolumeRoundsUpToHalfCai() {
        // 100*50*50*2 = 500,000；2*500000/28316 = 35.317 → ceil 36 / 2 = 18 材
        let volume = OceanContainerFreightLogic.calculateChargeableVolume(
            lengthCm: "100",
            widthCm: "50",
            heightCm: "50",
            packageCount: 2
        )
        #expect(volume == Decimal(18))
        // 10*10*10*1 = 1000；2*1000/28316 = 0.0706 → ceil 1 / 2 = 0.5 材
        let half = OceanContainerFreightLogic.calculateChargeableVolume(
            lengthCm: "10",
            widthCm: "10",
            heightCm: "10",
            packageCount: 1
        )
        #expect(half == Decimal(string: "0.5"))
        #expect(OceanContainerFreightLogic.calculateChargeableVolume(
            lengthCm: nil,
            widthCm: "10",
            heightCm: "10",
            packageCount: 1
        ) == nil)
        #expect(OceanContainerFreightLogic.calculateChargeableVolume(
            lengthCm: "10",
            widthCm: "10",
            heightCm: "10",
            packageCount: 0
        ) == nil)
        #expect(OceanContainerFreightLogic.calculateChargeableVolume(
            lengthCm: "10.5",
            widthCm: "10",
            heightCm: "10",
            packageCount: 1
        ) == nil)
    }

    @Test
    func freightEstimateBranchesAndSurcharges() {
        let empty = OceanContainerFreightLogic.calculate(OceanFreightEstimateInput(
            grossWeightKg: nil,
            lengthCm: nil,
            widthCm: nil,
            heightCm: nil,
            packageCount: 1,
            codAmountTwd: nil
        ))
        #expect(empty.total == nil)
        #expect(empty.freight == nil)
        #expect(empty.basis == nil)

        let volumeOnly = OceanContainerFreightLogic.calculate(OceanFreightEstimateInput(
            grossWeightKg: "invalid",
            lengthCm: "100",
            widthCm: "50",
            heightCm: "50",
            packageCount: 2,
            codAmountTwd: nil
        ))
        #expect(volumeOnly.chargeableVolumeCai == "18")
        #expect(volumeOnly.weightKg == nil)
        #expect(volumeOnly.byVolume == "540.00")
        #expect(volumeOnly.byWeight == nil)
        #expect(volumeOnly.freight == "540.00")
        #expect(volumeOnly.basis == .volume)
        #expect(volumeOnly.surcharge == nil)
        #expect(volumeOnly.codHandling == nil)
        #expect(volumeOnly.total == "540.00")

        let weightOnly = OceanContainerFreightLogic.calculate(OceanFreightEstimateInput(
            grossWeightKg: "10.00",
            lengthCm: nil,
            widthCm: nil,
            heightCm: nil,
            packageCount: 1,
            codAmountTwd: "100"
        ))
        #expect(weightOnly.chargeableVolumeCai == nil)
        #expect(weightOnly.weightKg == "10.00")
        #expect(weightOnly.byWeight == "50.00")
        #expect(weightOnly.freight == "50.00")
        #expect(weightOnly.basis == .weight)
        #expect(weightOnly.codHandling == "30.00")
        #expect(weightOnly.total == "80.00")

        let bothVolumeWins = OceanContainerFreightLogic.calculate(OceanFreightEstimateInput(
            grossWeightKg: "100.00",
            lengthCm: "100",
            widthCm: "50",
            heightCm: "50",
            packageCount: 2,
            codAmountTwd: "0"
        ))
        #expect(bothVolumeWins.basis == .both)
        #expect(bothVolumeWins.byVolume == "540.00")
        #expect(bothVolumeWins.byWeight == "500.00")
        #expect(bothVolumeWins.freight == "540.00")
        #expect(bothVolumeWins.surcharge == nil)
        #expect(bothVolumeWins.codHandling == nil)
        #expect(bothVolumeWins.total == "540.00")

        let bothWeightWins = OceanContainerFreightLogic.calculate(OceanFreightEstimateInput(
            grossWeightKg: "200.00",
            lengthCm: "100",
            widthCm: "50",
            heightCm: "50",
            packageCount: 2,
            codAmountTwd: "1"
        ))
        #expect(bothWeightWins.basis == .both)
        #expect(bothWeightWins.freight == "1000.00")
        #expect(bothWeightWins.surcharge == "100.00")
        #expect(bothWeightWins.codHandling == "30.00")
        #expect(bothWeightWins.total == "1130.00")

        let belowThreshold = OceanContainerFreightLogic.calculate(OceanFreightEstimateInput(
            grossWeightKg: "149.99",
            lengthCm: nil,
            widthCm: nil,
            heightCm: nil,
            packageCount: 1,
            codAmountTwd: nil
        ))
        #expect(belowThreshold.surcharge == nil)
        let atThreshold = OceanContainerFreightLogic.calculate(OceanFreightEstimateInput(
            grossWeightKg: "150",
            lengthCm: nil,
            widthCm: nil,
            heightCm: nil,
            packageCount: 1,
            codAmountTwd: nil
        ))
        #expect(atThreshold.surcharge == "100.00")
        #expect(atThreshold.total == "850.00")
    }

    @Test
    func volumeFormulaMatchesWeb() {
        let input = OceanFreightEstimateInput(
            grossWeightKg: "12.50",
            lengthCm: "100",
            widthCm: "50",
            heightCm: "50",
            packageCount: 2,
            codAmountTwd: nil
        )
        #expect(OceanContainerFreightLogic.volumeFormula(input: input, storedVolumeCai: "17.66")
            == "100×50×50×2 ÷ 28316 = 17.66")
        #expect(OceanContainerFreightLogic.volumeFormula(input: input, storedVolumeCai: nil)
            == "100×50×50×2 ÷ 28316")
        let missing = OceanFreightEstimateInput(
            grossWeightKg: nil,
            lengthCm: "100",
            widthCm: nil,
            heightCm: "50",
            packageCount: 2,
            codAmountTwd: nil
        )
        #expect(OceanContainerFreightLogic.volumeFormula(input: missing, storedVolumeCai: "1.00") == nil)
    }

    // MARK: - 夹具

    private func makeOverview(itemCount: Int, myItemCount: Int) -> OceanContainerOverview {
        OceanContainerOverview(
            id: "c1",
            containerBatchNo: "C-1",
            containerBatchName: "柜次 1",
            loadingDate: "2026-12-30",
            warehouseValue: "WH-1",
            warehouseName: "仓库 1",
            itemCount: itemCount,
            myItemCount: myItemCount,
            grossWeightKgTotal: "0.00",
            volumeCaiTotal: "0.00"
        )
    }

    private func makeLine(
        id: String,
        recipientName: String? = nil,
        recipientPhone: String? = nil,
        recipientAddress: String? = nil,
        remark: String? = nil,
        salesOrderID: String? = nil,
        salesOrderNo: String? = nil,
        purchaseOrderID: String? = nil,
        purchaseOrderNo: String? = nil,
        isMine: Bool = true
    ) -> OceanContainerLine {
        OceanContainerLine(
            id: id,
            containerBatchID: "c1",
            lineNumber: 1,
            oceanShippingMarkText: "MK",
            goodsName: "货物",
            shippingMark: "SM",
            shipmentNo: "SH/1",
            salesOrderID: salesOrderID,
            salesOrderNo: salesOrderNo,
            purchaseOrderID: purchaseOrderID,
            purchaseOrderNo: purchaseOrderNo,
            recipientName: recipientName,
            recipientPhone: recipientPhone,
            recipientAddress: recipientAddress,
            codAmountTwd: "100.00",
            warehouseReceiptReference: "W1",
            packageCount: 1,
            packageUnit: nil,
            remark: remark,
            version: 1,
            grossWeightKg: "10.00",
            lengthCm: "10",
            widthCm: "20",
            heightCm: "30",
            volumeCai: "1.00",
            shipmentID: isMine ? "ship-1" : nil,
            isMine: isMine
        )
    }
}
