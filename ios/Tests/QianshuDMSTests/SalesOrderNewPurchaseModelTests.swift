import Foundation
import Networking
import Testing
@testable import SalesOrders
@testable import QianshuDMS

@Suite("新增采购表单模型")
@MainActor
struct SalesOrderNewPurchaseModelTests {
    private let supplier = SalesOrderWarehouseOption(value: "supplier-a", label: "供应商A", isEnabled: true)
    private let partKey = "11111111-1111-4111-8111-111111111111"

    private func catalogSource(remaining: Int = 2) -> SalesOrderPurchaseSourceLine {
        SalesOrderPurchaseSourceLine(
            id: "line-1",
            lineNumber: 1,
            lineType: .catalog,
            productID: "44444444-4444-4444-8444-444444444444",
            productNo: "P001",
            productName: "破碎机",
            description: nil,
            quantity: 2,
            purchasedQuantity: 0,
            claimedQuantity: 0,
            remainingQuantity: remaining
        )
    }

    private func customSource() -> SalesOrderPurchaseSourceLine {
        SalesOrderPurchaseSourceLine(
            id: "line-2",
            lineNumber: 1,
            lineType: .custom,
            productID: nil,
            productNo: nil,
            productName: "旧名称",
            description: "旧描述",
            quantity: 1,
            purchasedQuantity: 0,
            claimedQuantity: 0,
            remainingQuantity: 1
        )
    }

    @Test
    func loadInitialAndSupplierLoadsLinesAndSubmitsWithDerivedTotals() async {
        let service = FakePhase4Serving()
        service.pending = [
            SalesOrderPendingPurchaseProduct(id: "line-1", productName: "破碎机", lineType: .catalog, remainingQuantity: 2),
        ]
        service.dictionary = [supplier]
        service.sourceLines = [catalogSource()]
        service.productOptions = [
            SalesOrderPurchaseProductOption(
                id: "44444444-4444-4444-8444-444444444444",
                productNo: "P001",
                name: "破碎机",
                supplierValue: "supplier-a",
                referencePurchaseUnitPriceAmount: "12.50"
            ),
        ]
        service.resolution = SalesOrderShippingMarkResolution(isAvailable: true, message: "ok", resolutionToken: String(repeating: "a", count: 64))
        service.created = SalesOrderCreatedPurchaseOrder(
            id: "po-1",
            orderNo: "PO/20261228-0001",
            orderStatus: "PENDING_REVIEW",
            fulfillmentStatus: "ORDERED",
            purchaseTotalAmount: "25.00"
        )
        var completedMessage: String?
        let model = SalesOrderNewPurchaseModel(
            detail: salesOrderTestDetail(orderStatus: .confirmed, fulfillmentStatus: .pending),
            service: service,
            onUnauthorized: {},
            onCompleted: { completedMessage = $0 },
            onRefreshRequested: {}
        )
        await model.loadInitialIfNeeded()
        #expect(model.productMode == .catalog)
        #expect(model.suppliers.map(\.value) == ["supplier-a"])
        #expect(model.pendingProducts.count == 1)
        #expect(model.lines.isEmpty)
        #expect(model.lineErrorMessage == nil)

        await model.selectSupplier("supplier-a")
        #expect(model.selectedSupplierLabel == "供应商A")
        #expect(model.lines.count == 1)
        #expect(model.lines.first?.price == "12.50")
        #expect(model.lines.first?.quantity == "2")
        #expect(model.totalString == "25.00")
        #expect(model.depositDueInput == "0.00")
        #expect(model.balanceString == "25.00")

        model.depositDueInput = "5"
        #expect(model.balanceString == "20.00")
        model.remark = "  尽快  "
        await model.submit()
        #expect(service.createdInputs.count == 1)
        let input = service.createdInputs.first
        #expect(service.createdKeys.first?.count == 36)
        #expect(input?.supplierValue == "supplier-a")
        #expect(input?.purchaseTotalAmount == "25.00")
        #expect(input?.depositDueAmount == "5.00")
        #expect(input?.balanceDueAmount == "20.00")
        #expect(input?.parts.first?.key.count == 36)
        #expect(input?.parts.first?.items.count == 1)
        #expect(completedMessage == "采购单 PO/20261228-0001 已创建")
        #expect(model.completedOrderNo == "PO/20261228-0001")
    }


    @Test
    func definitiveFailureReleasesIdempotencyKeyForNextAttempt() async {
        let service = FakePhase4Serving()
        service.pending = [
            SalesOrderPendingPurchaseProduct(id: "line-1", productName: "破碎机", lineType: .catalog, remainingQuantity: 2),
        ]
        service.sourceLines = [catalogSource()]
        service.resolution = SalesOrderShippingMarkResolution(isAvailable: true, message: "ok", resolutionToken: String(repeating: "c", count: 64))
        service.createError = SalesOrderError.network(.api(APIErrorResponse(
            statusCode: 422,
            code: "VALIDATION_FAILED",
            message: "价格无效",
            fieldErrors: [:],
            requestId: nil
        )))
        let model = SalesOrderNewPurchaseModel(
            detail: salesOrderTestDetail(orderStatus: .confirmed, fulfillmentStatus: .pending),
            service: service,
            onUnauthorized: {},
            onCompleted: { _ in },
            onRefreshRequested: {}
        )
        await model.loadInitial()
        await model.selectSupplier("supplier-a")
        await model.submit()
        #expect(model.isOutcomeUnknown == false)
        #expect(service.createdKeys.count == 1)

        service.createError = nil
        service.created = SalesOrderCreatedPurchaseOrder(
            id: "po-3",
            orderNo: "PO/3",
            orderStatus: "PENDING_REVIEW",
            fulfillmentStatus: "ORDERED",
            purchaseTotalAmount: "25.00"
        )
        await model.submit()
        #expect(service.createdKeys.count == 2)
        #expect(service.createdKeys[0] != service.createdKeys[1])
        #expect(service.createdInputs[0].parts.first?.key != service.createdInputs[1].parts.first?.key)
        #expect(model.completedOrderNo == "PO/3")
    }

    @Test
    func unknownOutcomeLocksFormAndPreventsRepeatedSubmit() async {
        let service = FakePhase4Serving()
        service.pending = [
            SalesOrderPendingPurchaseProduct(id: "line-1", productName: "破碎机", lineType: .catalog, remainingQuantity: 2),
        ]
        service.sourceLines = [catalogSource()]
        service.resolution = SalesOrderShippingMarkResolution(isAvailable: true, message: "ok", resolutionToken: String(repeating: "a", count: 64))
        service.createError = SalesOrderError.network(.transport)
        let model = SalesOrderNewPurchaseModel(
            detail: salesOrderTestDetail(orderStatus: .confirmed, fulfillmentStatus: .pending),
            service: service,
            onUnauthorized: {},
            onCompleted: { _ in },
            onRefreshRequested: {}
        )
        await model.loadInitial()
        await model.selectSupplier("supplier-a")
        await model.submit()
        #expect(model.isOutcomeUnknown)
        #expect(model.errorMessage?.contains("结果未知") == true)
        #expect(service.createdInputs.count == 1)

        await model.submit()
        #expect(service.createdInputs.count == 1)
        #expect(model.isOutcomeUnknown)
        #expect(model.completedOrderNo == nil)
    }

    @Test
    func customModeRequiresPaymentAccountQRCodeBeforeSubmit() async {
        let service = FakePhase4Serving()
        service.pending = [
            SalesOrderPendingPurchaseProduct(id: "line-2", productName: "旧名称", lineType: .custom, remainingQuantity: 1),
        ]
        service.sourceLines = [customSource()]
        service.resolution = SalesOrderShippingMarkResolution(isAvailable: true, message: "ok", resolutionToken: String(repeating: "b", count: 64))
        let model = SalesOrderNewPurchaseModel(
            detail: salesOrderTestDetail(orderStatus: .confirmed, fulfillmentStatus: .pending),
            service: service,
            onUnauthorized: {},
            onCompleted: { _ in },
            onRefreshRequested: {}
        )
        await model.loadInitial()
        #expect(model.productMode == .custom)
        #expect(model.lines.count == 1)
        #expect(model.lines.first?.price == "")
        model.updateLine(id: "line-2") { draft in
            draft.price = "8"
        }
        model.customSupplierName = "临时工厂"
        model.updateAccount(id: try! #require(model.accounts.first?.id)) { draft in
            draft.recipientName = "张三"
        }
        #expect(model.totalString == "8.00")
        #expect(model.balanceString == "8.00")

        await model.submit()
        #expect(service.createdInputs.isEmpty)
        #expect(model.errorMessage?.contains("收款码") == true)
        #expect(model.isOutcomeUnknown == false)

        model.updateAccount(id: try! #require(model.accounts.first?.id)) { draft in
            draft.qrMediaAssetID = "55555555-5555-4555-8555-555555555555"
        }
        service.created = SalesOrderCreatedPurchaseOrder(
            id: "po-2",
            orderNo: "PO/2",
            orderStatus: "PENDING_REVIEW",
            fulfillmentStatus: "ORDERED",
            purchaseTotalAmount: "8.00"
        )
        await model.submit()
        #expect(service.createdInputs.count == 1)
        #expect(service.createdInputs.first?.customSupplierName == "临时工厂")
        #expect(service.createdInputs.first?.paymentAccounts.first?.paymentMethod == .alipay)
        #expect(service.createdInputs.first?.paymentAccounts.first?.qrMediaAssetID == "55555555-5555-4555-8555-555555555555")
        #expect(service.createdInputs.first?.lines.first?.name == "旧名称")
        #expect(service.createdInputs.first?.lines.first?.referencePurchaseUnitPriceAmount == "8.00")
        #expect(model.completedOrderNo == "PO/2")
    }
}

private final class FakePhase4Serving: SalesOrdersPhase4Serving, @unchecked Sendable {
    var pending: [SalesOrderPendingPurchaseProduct] = []
    var dictionary: [SalesOrderWarehouseOption] = []
    var sourceLines: [SalesOrderPurchaseSourceLine] = []
    var productOptions: [SalesOrderPurchaseProductOption] = []
    var resolution = SalesOrderShippingMarkResolution(isAvailable: true, message: "", resolutionToken: nil)
    var created: SalesOrderCreatedPurchaseOrder?
    var createError: Error?
    private(set) var createdKeys: [String] = []
    private(set) var createdInputs: [SalesOrderNewPurchaseSubmission] = []

    func pendingPurchaseProducts(orderID: String) async throws -> [SalesOrderPendingPurchaseProduct] { pending }
    func dictionaryOptions(code: String) async throws -> [SalesOrderWarehouseOption] { dictionary }
    func sourceSalesOrderLines(
        orderID: String,
        productMode: SalesOrderPurchaseProductMode,
        supplierValue: String?
    ) async throws -> [SalesOrderPurchaseSourceLine] { sourceLines }
    func purchaseProductOptions(supplierValue: String) async throws -> [SalesOrderPurchaseProductOption] { productOptions }
    func shippingMarkResolution(
        productMode: SalesOrderPurchaseProductMode,
        supplierValue: String?
    ) async throws -> SalesOrderShippingMarkResolution { resolution }

    func createPurchaseOrder(
        idempotencyKey: String,
        submission: SalesOrderNewPurchaseSubmission
    ) async throws -> SalesOrderCreatedPurchaseOrder {
        createdKeys.append(idempotencyKey)
        createdInputs.append(submission)
        if let createError { throw createError }
        guard let created else {
            throw SalesOrderError.notConfigured
        }
        return created
    }

    func uploadPaymentRecipientImage(data: Data, fileName: String, mimeType: String) async throws -> SalesOrderPaymentRecipientImage {
        throw SalesOrderError.notConfigured
    }

    func terminationContext(orderID: String) async throws -> SalesOrderTerminationContext { throw SalesOrderError.notConfigured }
    func terminateOrder(orderID: String, submission: SalesOrderTerminationSubmission) async throws -> SalesOrderDetail { throw SalesOrderError.notConfigured }
    func terminationReversalContext(orderID: String) async throws -> SalesOrderTerminationReversalContext { throw SalesOrderError.notConfigured }
    func reverseTermination(orderID: String, idempotencyKey: String, submission: SalesOrderTerminationReversalSubmission) async throws -> SalesOrderTerminationReversalResult { throw SalesOrderError.notConfigured }
    func closeout(orderID: String) async throws -> SalesOrderCloseout { throw SalesOrderError.notConfigured }
    func fundChanges(orderID: String, page: Int, pageSize: Int, category: SalesOrderFundChangeCategoryFilter, direction: SalesOrderFundChangeDirectionFilter) async throws -> SalesOrderFundChangePage { throw SalesOrderError.notConfigured }
    func voidPayment(orderID: String, paymentID: String, expectedOrderVersion: Int, reason: String) async throws -> SalesOrderDetail { throw SalesOrderError.notConfigured }
    func factoryShipmentContext(orderID: String) async throws -> SalesOrderFactoryShipmentContext { throw SalesOrderError.notConfigured }
    func submitFactoryShipment(orderID: String, submission: SalesOrderFactoryShipmentSubmission) async throws -> SalesOrderFactoryShipmentResult { throw SalesOrderError.notConfigured }
    func warehouseReceiptContext(orderID: String) async throws -> SalesOrderWarehouseReceiptContext { throw SalesOrderError.notConfigured }
    func submitWarehouseReceipt(orderID: String, submission: SalesOrderWarehouseReceiptSubmission) async throws -> SalesOrderWarehouseReceiptResult { throw SalesOrderError.notConfigured }
    func correctionContext(orderID: String) async throws -> SalesOrderCorrectionContext { throw SalesOrderError.notConfigured }
    func applyPurchaseCorrection(idempotencyKey: String, submission: SalesOrderCorrectionSubmission) async throws -> SalesOrderCorrectionResult { throw SalesOrderError.notConfigured }
}
