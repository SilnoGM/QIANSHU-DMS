import Auth
import Foundation
import Networking
import Testing
@testable import PurchaseShipments

@Suite("SeaExpressDispatchService")
struct SeaExpressDispatchServiceTests {
    private let tokenStore = ShipmentActionTestTokenStore(token: "token-1")

    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        let decoder = JSONDecoder()
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let raw = try container.decode(String.self)
            if let date = fractional.date(from: raw) {
                return date
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "invalid date")
        }
        return try decoder.decode(type, from: Data(json.utf8))
    }

    @Test
    func dispatchSlhSendsOnlyShipmentID() async throws {
        let api = FakePurchaseShipmentActionsAPI()
        api.dispatchResult = try decode(SeaExpressDispatchResponse.self, Self.rowJSON)
        let service = SeaExpressDispatchService(api: api, tokenStore: tokenStore)
        let result = try await service.dispatch(SeaExpressDispatchSubmission(
            shipmentID: "part-1",
            vendor: .slh,
            grossWeightKg: "12.5",
            freightAmountCny: "95",
            warehouseReceiptReference: "W1",
            goodsName: "货"
        ))
        #expect(api.lastDispatch?.token == "token-1")
        #expect(api.lastDispatch?.input.shipmentID == "part-1")
        #expect(api.lastDispatch?.input.grossWeightKg == nil)
        #expect(api.lastDispatch?.input.freightAmountCny == nil)
        #expect(api.lastDispatch?.input.warehouseReceiptReference == nil)
        #expect(api.lastDispatch?.input.goodsName == nil)
        #expect(result.id == "row-1")
        #expect(result.vendor == "SLH")
        #expect(result.status == "DISPATCHED")
        #expect(result.shipmentNo == "SH/1")
    }

    @Test
    func dispatchYoujiPassesTrimmedFieldsAndMapsErrors() async throws {
        let api = FakePurchaseShipmentActionsAPI()
        api.dispatchResult = try decode(SeaExpressDispatchResponse.self, Self.rowJSON)
        let service = SeaExpressDispatchService(api: api, tokenStore: tokenStore)
        let result = try await service.dispatch(SeaExpressDispatchSubmission(
            shipmentID: "part-1",
            vendor: .youji,
            grossWeightKg: "12.50",
            freightAmountCny: "95.00",
            warehouseReceiptReference: "WSLH00679",
            goodsName: "充电器"
        ))
        #expect(api.lastDispatch?.input.grossWeightKg == "12.50")
        #expect(api.lastDispatch?.input.freightAmountCny == "95.00")
        #expect(api.lastDispatch?.input.warehouseReceiptReference == "WSLH00679")
        #expect(api.lastDispatch?.input.goodsName == "充电器")
        #expect(result.shipmentNo == "SH/1")

        api.dispatchError = .api(APIErrorResponse(
            statusCode: 409,
            code: "SEA_EXPRESS_ALREADY_DISPATCHED",
            message: "货件已发过海快",
            fieldErrors: [:],
            requestId: nil
        ))
        do {
            _ = try await service.dispatch(SeaExpressDispatchSubmission(
                shipmentID: "part-1",
                vendor: .slh,
                grossWeightKg: nil,
                freightAmountCny: nil,
                warehouseReceiptReference: nil,
                goodsName: nil
            ))
            Issue.record("应抛出 409")
        }
        catch let error as ShipmentError {
            #expect(!error.isOutcomeUnknown)
            #expect(error.userMessage == "货件已发过海快")
        }

        api.dispatchError = .transport
        do {
            _ = try await service.dispatch(SeaExpressDispatchSubmission(
                shipmentID: "part-1",
                vendor: .slh,
                grossWeightKg: nil,
                freightAmountCny: nil,
                warehouseReceiptReference: nil,
                goodsName: nil
            ))
            Issue.record("应抛出传输错误")
        }
        catch let error as ShipmentError {
            #expect(error.isOutcomeUnknown)
        }

        let missingTokenService = SeaExpressDispatchService(
            api: api,
            tokenStore: ShipmentActionTestTokenStore(token: nil)
        )
        do {
            _ = try await missingTokenService.dispatch(SeaExpressDispatchSubmission(
                shipmentID: "part-1",
                vendor: .slh,
                grossWeightKg: nil,
                freightAmountCny: nil,
                warehouseReceiptReference: nil,
                goodsName: nil
            ))
            Issue.record("应抛出缺少 token")
        }
        catch let error as ShipmentError {
            #expect(error == .missingToken)
        }
    }

    static let rowJSON = """
    {
      "id": "row-1",
      "vendor": "SLH",
      "status": "DISPATCHED",
      "shipmentNo": "SH/1",
      "warehouseValue": "SLH.SZ.BA.SJJD.HSNP.B5",
      "warehouseLabel": "顺联航 B5",
      "customerName": "陈先生",
      "recipientName": "陈先生",
      "recipientPhone": "0983",
      "salesOrderNo": "SO/1",
      "issuerDisplayName": "谢",
      "dispatchedAt": "2026-12-29T03:00:00.000Z",
      "transportMode": "海快",
      "loadingDate": null,
      "warehouseReceiptReference": null,
      "carrierMarkText": "MK-1",
      "goodsName": null,
      "packageCount": null,
      "grossWeightKg": null,
      "dimensionsRaw": null,
      "unitPriceAmount": null,
      "volumeCai": null,
      "freightAmountCny": null,
      "taxAmountTwd": null,
      "oversizeAmountTwd": null,
      "codAmountTwd": null,
      "codHandlingAmountTwd": null,
      "deliveryFeeCny": null,
      "payableNetAmountCny": null,
      "recipientInfoRaw": null,
      "billEmbeddedRate": null,
      "billImportedAt": null,
      "settledAt": null,
      "voidedAt": null,
      "voidReason": null,
      "version": 1,
      "createdAt": "2026-12-29T03:00:00.000Z",
      "updatedAt": "2026-12-29T03:00:00.000Z"
    }
    """
}
