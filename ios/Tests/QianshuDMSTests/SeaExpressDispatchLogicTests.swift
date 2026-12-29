import Foundation
import PurchaseShipments
import Testing

@Suite("SeaExpressDispatchLogic")
struct SeaExpressDispatchLogicTests {
    @Test
    func warehouseVendorMappingAndActionGating() {
        #expect(SeaExpressDispatchLogic.resolveVendor(destinationWarehouseValue: "SLH.SZ.BA.SJJD.HSNP.B5") == .slh)
        #expect(SeaExpressDispatchLogic.resolveVendor(destinationWarehouseValue: "SLH.SZ.BA.SJ.BRDWLY.17-21") == .slh)
        #expect(SeaExpressDispatchLogic.resolveVendor(destinationWarehouseValue: "YJ.594540.DGHM.ZTBHCG.B.DXM") == .youji)
        #expect(SeaExpressDispatchLogic.resolveVendor(destinationWarehouseValue: "YOUJI.SZ.BA.RUIDA.CB.WH.NO.2") == .youji)
        #expect(SeaExpressDispatchLogic.resolveVendor(destinationWarehouseValue: "WH-1") == nil)
        #expect(SeaExpressDispatchLogic.resolveVendor(destinationWarehouseValue: nil) == nil)
        #expect(SeaExpressDispatchLogic.isYoujiWarehouse("YOUJI.SZ.BA.RUIDA.CB.WH.NO.2"))
        #expect(!SeaExpressDispatchLogic.isYoujiWarehouse("SLH.SZ.BA.SJJD.HSNP.B5"))

        let b5 = makeActionShipmentItem()
        #expect(SeaExpressDispatchLogic.canShowDispatchAction(
            row: b5,
            view: .warehouseReceived,
            permissions: ["sea-express:dispatch"]
        ))
        #expect(!SeaExpressDispatchLogic.canShowDispatchAction(
            row: b5,
            view: .warehouseReceived,
            permissions: []
        ))
        #expect(!SeaExpressDispatchLogic.canShowDispatchAction(
            row: b5,
            view: .shipped,
            permissions: ["sea-express:dispatch"]
        ))
        let other = makeActionShipmentItem(destinationWarehouseValue: "WH-1")
        #expect(!SeaExpressDispatchLogic.canShowDispatchAction(
            row: other,
            view: .warehouseReceived,
            permissions: ["sea-express:dispatch"]
        ))
        let shipped = makeActionShipmentItem(viewStatus: .shipped)
        #expect(!SeaExpressDispatchLogic.canShowDispatchAction(
            row: shipped,
            view: .warehouseReceived,
            permissions: ["sea-express:dispatch"]
        ))
    }

    @Test
    func summaryFieldsMatchWebOrderAndFallbacks() {
        let item = makeActionShipmentItem(partNumber: 2)
        let fields = SeaExpressDispatchLogic.summaryFields(for: item)
        #expect(fields.map(\.label) == [
            "货件编号", "所属采购单", "销售单号", "客户", "出货仓库", "供应商", "发货唛头", "产品",
        ])
        #expect(fields.first { $0.key == "shipmentNo" }?.value == "SH/20261229-0001")
        #expect(fields.first { $0.key == "purchaseOrder" }?.value == "PO/20261229-0001 · 货件-02")
        #expect(fields.first { $0.key == "salesOrderNo" }?.value == "SO/1")
        #expect(fields.first { $0.key == "customer" }?.value == "陈先生")
        #expect(fields.first { $0.key == "warehouse" }?.value == "顺联航 B5")
        #expect(fields.first { $0.key == "supplier" }?.value == "供应商A")
        #expect(fields.first { $0.key == "carrierMark" }?.value == "MK-1")
        #expect(fields.first { $0.key == "products" }?.value == "破碎机、配件×2")

        let fallback = makeActionShipmentItem(
            shipmentNo: " ",
            shippingMarkText: nil,
            destinationWarehouseValue: "SLH.SZ.BA.SJJD.HSNP.B5",
            destinationWarehouse: nil,
            salesSource: nil
        )
        let fallbackFields = SeaExpressDispatchLogic.summaryFields(for: fallback)
        #expect(fallbackFields.first { $0.key == "shipmentNo" }?.value == "未编号")
        #expect(fallbackFields.first { $0.key == "salesOrderNo" }?.value == "备货采购")
        #expect(fallbackFields.first { $0.key == "customer" }?.value == "—")
        #expect(fallbackFields.first { $0.key == "warehouse" }?.value == "SLH.SZ.BA.SJJD.HSNP.B5")
        #expect(fallbackFields.first { $0.key == "carrierMark" }?.value == "—")
    }

    @Test
    func dispatchValidationForSlhAndYouji() {
        #expect(SeaExpressDispatchLogic.validateDispatch(
            vendor: .slh,
            grossWeightKg: "",
            freightAmountCny: "",
            warehouseReceiptReference: "",
            goodsName: ""
        ) == nil)

        #expect(SeaExpressDispatchLogic.validateDispatch(
            vendor: .youji,
            grossWeightKg: "12.5",
            freightAmountCny: "0",
            warehouseReceiptReference: " ",
            goodsName: "货"
        ) == .youjiRequired)
        #expect(SeaExpressDispatchLogic.validateDispatch(
            vendor: .youji,
            grossWeightKg: "0",
            freightAmountCny: "10",
            warehouseReceiptReference: "W1",
            goodsName: "货"
        ) == .weightInvalid)
        #expect(SeaExpressDispatchLogic.validateDispatch(
            vendor: .youji,
            grossWeightKg: "0.00",
            freightAmountCny: "10",
            warehouseReceiptReference: "W1",
            goodsName: "货"
        ) == .weightInvalid)
        #expect(SeaExpressDispatchLogic.validateDispatch(
            vendor: .youji,
            grossWeightKg: "01",
            freightAmountCny: "10",
            warehouseReceiptReference: "W1",
            goodsName: "货"
        ) == .weightInvalid)
        #expect(SeaExpressDispatchLogic.validateDispatch(
            vendor: .youji,
            grossWeightKg: "12.345",
            freightAmountCny: "10",
            warehouseReceiptReference: "W1",
            goodsName: "货"
        ) == .weightInvalid)
        #expect(SeaExpressDispatchLogic.validateDispatch(
            vendor: .youji,
            grossWeightKg: "12.5",
            freightAmountCny: "-1",
            warehouseReceiptReference: "W1",
            goodsName: "货"
        ) == .freightInvalid)
        #expect(SeaExpressDispatchLogic.validateDispatch(
            vendor: .youji,
            grossWeightKg: "12.5",
            freightAmountCny: "1.234",
            warehouseReceiptReference: "W1",
            goodsName: "货"
        ) == .freightInvalid)
        #expect(SeaExpressDispatchLogic.validateDispatch(
            vendor: .youji,
            grossWeightKg: "12.5",
            freightAmountCny: "0.00",
            warehouseReceiptReference: "W1",
            goodsName: "货"
        ) == nil)
        #expect(SeaExpressDispatchLogic.validateDispatch(
            vendor: .youji,
            grossWeightKg: "12.5",
            freightAmountCny: "95",
            warehouseReceiptReference: " WSLH00679 ",
            goodsName: "充电器"
        ) == nil)
    }

    @Test
    func decimalPatternAndSubmissionTrimming() {
        #expect(SeaExpressDispatchLogic.isValidDispatchDecimal("0"))
        #expect(SeaExpressDispatchLogic.isValidDispatchDecimal("12.50"))
        #expect(!SeaExpressDispatchLogic.isValidDispatchDecimal("00"))
        #expect(!SeaExpressDispatchLogic.isValidDispatchDecimal("1."))
        #expect(!SeaExpressDispatchLogic.isValidDispatchDecimal(".1"))
        #expect(!SeaExpressDispatchLogic.isValidDispatchDecimal("1e2"))
        #expect(SeaExpressDispatchLogic.isPositiveDispatchDecimal("0.01"))
        #expect(!SeaExpressDispatchLogic.isPositiveDispatchDecimal("0"))
        #expect(!SeaExpressDispatchLogic.isPositiveDispatchDecimal("0.00"))

        let slh = SeaExpressDispatchLogic.makeSubmission(
            shipmentID: "part-1",
            vendor: .slh,
            grossWeightKg: " 12.5 ",
            freightAmountCny: " 95 ",
            warehouseReceiptReference: " W1 ",
            goodsName: " 货 "
        )
        #expect(slh.grossWeightKg == nil)
        #expect(slh.freightAmountCny == nil)
        #expect(slh.warehouseReceiptReference == nil)
        #expect(slh.goodsName == nil)

        let youji = SeaExpressDispatchLogic.makeSubmission(
            shipmentID: "part-1",
            vendor: .youji,
            grossWeightKg: " 12.5 ",
            freightAmountCny: " 95 ",
            warehouseReceiptReference: " W1 ",
            goodsName: " 货 "
        )
        #expect(youji.grossWeightKg == "12.5")
        #expect(youji.freightAmountCny == "95")
        #expect(youji.warehouseReceiptReference == "W1")
        #expect(youji.goodsName == "货")
        #expect(youji.vendor == .youji)
    }
}
