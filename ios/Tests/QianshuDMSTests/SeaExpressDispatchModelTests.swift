import Foundation
import Networking
import PurchaseShipments
import Testing
@testable import QianshuDMS

@Suite("SeaExpressDispatchModel")
@MainActor
struct SeaExpressDispatchModelTests {
    @Test
    func slhDispatchesOnlyShipmentID() async throws {
        let service = FakeSeaExpressDispatchServing()
        service.handler = { _ in
            SeaExpressDispatchResult(id: "row-1", vendor: "SLH", status: "DISPATCHED", shipmentNo: "SH/1")
        }
        let model = SeaExpressDispatchModel(
            shipment: makeActionShipmentItem(),
            service: service,
            onUnauthorized: {}
        )
        #expect(model.vendor == .slh)
        #expect(!model.isYouji)
        #expect(model.title == "顺联航发海快")
        #expect(model.subtitle == "确认将该货件发往顺联航海快？")
        #expect(model.summaryFields.count == 8)
        #expect(model.canSubmit)

        model.updateGrossWeightKg("12.5")
        model.updateFreightAmountCny("95")
        model.updateWarehouseReceiptReference("W1")
        model.updateGoodsName("货")
        await model.submit()
        let call = try #require(service.calls.first)
        #expect(call.shipmentID == "part-1")
        #expect(call.vendor == .slh)
        #expect(call.grossWeightKg == nil)
        #expect(call.freightAmountCny == nil)
        #expect(call.warehouseReceiptReference == nil)
        #expect(call.goodsName == nil)
        #expect(model.completionMessage == "已登记发海快")
        #expect(model.errorMessage == nil)
        #expect(!model.isSubmitting)
    }

    @Test
    func youjiValidatesRequiredFieldsFormatsAndTrims() async throws {
        let service = FakeSeaExpressDispatchServing()
        service.handler = { _ in
            SeaExpressDispatchResult(id: "row-2", vendor: "YOUJI", status: "DISPATCHED", shipmentNo: "SH/1")
        }
        let shipment = makeActionShipmentItem(
            destinationWarehouseValue: "YOUJI.SZ.BA.RUIDA.CB.WH.NO.2",
            destinationWarehouse: ShipmentDestinationWarehouse(
                value: "YOUJI.SZ.BA.RUIDA.CB.WH.NO.2",
                label: "优集瑞达",
                known: true,
                effectiveEnabled: true
            )
        )
        let model = SeaExpressDispatchModel(shipment: shipment, service: service, onUnauthorized: {})
        #expect(model.vendor == .youji)
        #expect(model.isYouji)
        #expect(model.title == "优集发海快")
        #expect(model.subtitle.contains("优集海快需要填写出货重量"))

        await model.submit()
        #expect(model.errorMessage == "优集海快必须填写出货重量、运费、入仓单号与货物品名")
        #expect(service.calls.isEmpty)

        model.updateGrossWeightKg("0")
        model.updateFreightAmountCny("10")
        model.updateWarehouseReceiptReference("W1")
        model.updateGoodsName("货")
        await model.submit()
        #expect(model.errorMessage == "出货重量必须是最多两位小数的正数")
        #expect(service.calls.isEmpty)

        model.updateGrossWeightKg("12.5")
        model.updateFreightAmountCny("-1")
        await model.submit()
        #expect(model.errorMessage == "运费必须是最多两位小数的非负数")
        #expect(service.calls.isEmpty)

        model.updateFreightAmountCny(" 0 ")
        #expect(model.errorMessage == nil)
        model.updateGrossWeightKg(" 12.5 ")
        model.updateWarehouseReceiptReference(" WSLH00679 ")
        model.updateGoodsName(" 充电器 ")
        await model.submit()
        let call = try #require(service.calls.first)
        #expect(call.shipmentID == "part-1")
        #expect(call.vendor == .youji)
        #expect(call.grossWeightKg == "12.5")
        #expect(call.freightAmountCny == "0")
        #expect(call.warehouseReceiptReference == "WSLH00679")
        #expect(call.goodsName == "充电器")
        #expect(model.completionMessage == "已登记发海快")
        #expect(model.errorMessage == nil)
    }

    @Test
    func errorsUnauthorizedAndUnsupportedWarehouse() async {
        let service = FakeSeaExpressDispatchServing()
        service.handler = { _ in
            throw ShipmentError.network(.api(APIErrorResponse(
                statusCode: 409,
                code: "SEA_EXPRESS_ALREADY_DISPATCHED",
                message: "货件已发过海快",
                fieldErrors: [:],
                requestId: nil
            )))
        }
        let model = SeaExpressDispatchModel(
            shipment: makeActionShipmentItem(),
            service: service,
            onUnauthorized: {}
        )
        await model.submit()
        #expect(model.errorMessage == "货件已发过海快")
        #expect(model.completionMessage == nil)
        #expect(!model.isSubmitting)

        var expired = false
        let expiringService = FakeSeaExpressDispatchServing()
        expiringService.handler = { _ in throw ShipmentError.missingToken }
        let expiring = SeaExpressDispatchModel(
            shipment: makeActionShipmentItem(),
            service: expiringService,
            onUnauthorized: { expired = true }
        )
        await expiring.submit()
        #expect(expired)
        #expect(expiring.completionMessage == nil)

        let unsupported = SeaExpressDispatchModel(
            shipment: makeActionShipmentItem(destinationWarehouseValue: "WH-1"),
            service: service,
            onUnauthorized: {}
        )
        #expect(unsupported.vendor == nil)
        #expect(unsupported.title == "发海快")
        #expect(!unsupported.canSubmit)
        await unsupported.submit()
        #expect(unsupported.errorMessage == "该目的地仓库不支持发海快")

        let noService = SeaExpressDispatchModel(
            shipment: makeActionShipmentItem(),
            service: nil,
            onUnauthorized: {}
        )
        await noService.submit()
        #expect(noService.errorMessage == "货件服务暂不可用，请稍后重试")
    }
}

private final class FakeSeaExpressDispatchServing: SeaExpressDispatchServing, @unchecked Sendable {
    var handler: (SeaExpressDispatchSubmission) async throws -> SeaExpressDispatchResult = { _ in
        fatalError("handler not configured")
    }
    private(set) var calls: [SeaExpressDispatchSubmission] = []

    func dispatch(_ submission: SeaExpressDispatchSubmission) async throws -> SeaExpressDispatchResult {
        calls.append(submission)
        return try await handler(submission)
    }
}
