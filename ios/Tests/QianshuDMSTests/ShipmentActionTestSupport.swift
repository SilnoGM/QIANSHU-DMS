import Auth
import Foundation
import Networking
import PurchaseShipments
import Testing

/// 构造到仓货件动作测试用列表行。
func makeActionShipmentItem(
    id: String = "part-1",
    shipmentNo: String? = "SH/20261229-0001",
    partNumber: Int = 1,
    viewStatus: ShipmentViewStatus = .warehouseReceived,
    shippingMarkText: String? = "MK-1",
    destinationWarehouseValue: String? = "SLH.SZ.BA.SJJD.HSNP.B5",
    destinationWarehouse: ShipmentDestinationWarehouse? = ShipmentDestinationWarehouse(
        value: "SLH.SZ.BA.SJJD.HSNP.B5",
        label: "顺联航 B5",
        known: true,
        effectiveEnabled: true
    ),
    salesSource: ShipmentSalesSource? = ShipmentSalesSource(
        id: "so-1",
        orderNo: "SO/1",
        customerName: "陈先生",
        issuerPrefix: "谢"
    )
) -> ShipmentListItem {
    let actor = ShipmentPerson(id: "u1", name: "张三", avatarURL: "")
    return ShipmentListItem(
        id: id,
        shipmentNo: shipmentNo,
        partNumber: partNumber,
        viewStatus: viewStatus,
        shippingMarkText: shippingMarkText,
        createdAt: Date(timeIntervalSince1970: 1_800_000_000),
        shippedAt: Date(timeIntervalSince1970: 1_800_000_100),
        shippedBy: actor,
        shipmentRecordedAt: Date(timeIntervalSince1970: 1_800_000_120),
        shipmentRemark: nil,
        trackingNo: "SF123",
        destinationWarehouseValue: destinationWarehouseValue,
        destinationWarehouse: destinationWarehouse,
        warehouseReceivedAt: Date(timeIntervalSince1970: 1_800_000_200),
        warehouseRecordedAt: Date(timeIntervalSince1970: 1_800_000_220),
        warehouseRemark: nil,
        warehouseReceivedBy: actor,
        purchaseOrder: ShipmentPurchaseOrder(
            id: "po-1",
            orderNo: "PO/20261229-0001",
            orderDate: "2026-12-29",
            purchaseType: .salesLinked,
            productMode: .catalog,
            shippingMarkText: "BASE-MK",
            createdBy: actor
        ),
        supplier: ShipmentSupplier(label: "供应商A"),
        salesSource: salesSource,
        lineSummary: ShipmentLineSummary(
            lineCount: 2,
            totalQuantity: 3,
            previews: [
                ShipmentLinePreview(
                    lineID: "l1",
                    lineNumber: 1,
                    productNo: "P1",
                    productName: "破碎机",
                    quantity: 1,
                    mainImage: nil
                ),
                ShipmentLinePreview(
                    lineID: "l2",
                    lineNumber: 2,
                    productNo: "P2",
                    productName: "配件",
                    quantity: 2,
                    mainImage: nil
                ),
            ]
        )
    )
}

/// 木架/海快测试用 TokenStoring 替身。
final class ShipmentActionTestTokenStore: TokenStoring, @unchecked Sendable {
    let token: String?

    init(token: String? = "token-1") {
        self.token = token
    }

    func read() throws -> String? { token }
    func save(_ token: String) throws {}
    func delete() throws {}
}

/// `PurchaseShipmentActionsAPI` 测试替身：记录调用并可注入结果或错误。
final class FakePurchaseShipmentActionsAPI: PurchaseShipmentActionsAPI, @unchecked Sendable {
    var contextResult: PackagingCostShipmentContextResponse?
    var catalogResult: DictionaryCatalogResponse?
    var profileResult: PackagingPaymentProfileResponse?
    var uploadPackagingResult: PackagingCostUploadImageResponse?
    var uploadRecipientResult: PaymentRecipientImageUploadResponse?
    var createResult: PackagingCostCreateResponse?
    var updateResult: PackagingCostUpdateAmountResponse?
    var recipientImageResult: Data?
    var dispatchResult: SeaExpressDispatchResponse?

    var contextError: NetworkError?
    var catalogError: NetworkError?
    var profileError: NetworkError?
    var uploadPackagingError: NetworkError?
    var uploadRecipientError: NetworkError?
    var createError: NetworkError?
    var updateError: NetworkError?
    var recipientImageError: NetworkError?
    var dispatchError: NetworkError?

    private(set) var lastContext: (token: String, shipmentID: String)?
    private(set) var lastCatalog: (token: String, code: String)?
    private(set) var lastProfileToken: String?
    private(set) var lastCreate: (token: String, idempotencyKey: String, input: PackagingCostCreateRequestInput)?
    private(set) var lastUploadPackaging: (token: String, data: Data, fileName: String, mimeType: String)?
    private(set) var lastUpdate: (token: String, requestID: String, input: PackagingCostUpdateAmountInput)?
    private(set) var lastUploadRecipient: (token: String, data: Data, fileName: String, mimeType: String)?
    private(set) var lastRecipientImage: (token: String, mediaAssetID: String)?
    private(set) var lastDispatch: (token: String, input: SeaExpressDispatchRequestInput)?

    func packagingCostShipmentContext(
        token: String,
        shipmentID: String
    ) async throws -> PackagingCostShipmentContextResponse {
        lastContext = (token, shipmentID)
        if let contextError { throw contextError }
        return try #require(contextResult)
    }

    func packagingTypeCatalog(
        token: String,
        code: String
    ) async throws -> DictionaryCatalogResponse {
        lastCatalog = (token, code)
        if let catalogError { throw catalogError }
        return try #require(catalogResult)
    }

    func packagingPaymentProfile(
        token: String
    ) async throws -> PackagingPaymentProfileResponse {
        lastProfileToken = token
        if let profileError { throw profileError }
        return try #require(profileResult)
    }

    func createPackagingCostRequest(
        token: String,
        idempotencyKey: String,
        input: PackagingCostCreateRequestInput
    ) async throws -> PackagingCostCreateResponse {
        lastCreate = (token, idempotencyKey, input)
        if let createError { throw createError }
        return try #require(createResult)
    }

    func uploadPackagingCostImage(
        token: String,
        data: Data,
        fileName: String,
        mimeType: String
    ) async throws -> PackagingCostUploadImageResponse {
        lastUploadPackaging = (token, data, fileName, mimeType)
        if let uploadPackagingError { throw uploadPackagingError }
        return try #require(uploadPackagingResult)
    }

    func updatePackagingCostAmount(
        token: String,
        requestID: String,
        input: PackagingCostUpdateAmountInput
    ) async throws -> PackagingCostUpdateAmountResponse {
        lastUpdate = (token, requestID, input)
        if let updateError { throw updateError }
        return try #require(updateResult)
    }

    func paymentRecipientImageData(
        token: String,
        mediaAssetID: String
    ) async throws -> Data {
        lastRecipientImage = (token, mediaAssetID)
        if let recipientImageError { throw recipientImageError }
        return try #require(recipientImageResult)
    }

    func uploadPaymentRecipientImage(
        token: String,
        data: Data,
        fileName: String,
        mimeType: String
    ) async throws -> PaymentRecipientImageUploadResponse {
        lastUploadRecipient = (token, data, fileName, mimeType)
        if let uploadRecipientError { throw uploadRecipientError }
        return try #require(uploadRecipientResult)
    }

    func dispatchSeaExpress(
        token: String,
        input: SeaExpressDispatchRequestInput
    ) async throws -> SeaExpressDispatchResponse {
        lastDispatch = (token, input)
        if let dispatchError { throw dispatchError }
        return try #require(dispatchResult)
    }
}

/// `PackagingPaymentsAPI` 测试替身：记录列表与凭证图片请求并可注入结果或错误。
final class FakePackagingPaymentsAPI: PackagingPaymentsAPI, @unchecked Sendable {
    var listResult: PackagingCostListResponse?
    var imageResult: Data?
    var listError: NetworkError?
    var imageError: NetworkError?

    private(set) var lastList: (
        token: String,
        page: Int,
        pageSize: Int,
        status: PackagingPaymentStatusValue?,
        keyword: String?
    )?
    private(set) var lastImage: (
        token: String,
        requestID: String,
        kind: PackagingPaymentImageKindValue
    )?

    func listPackagingCosts(
        token: String,
        page: Int,
        pageSize: Int,
        status: PackagingPaymentStatusValue?,
        keyword: String?
    ) async throws -> PackagingCostListResponse {
        lastList = (token, page, pageSize, status, keyword)
        if let listError { throw listError }
        return try #require(listResult)
    }

    func packagingCostImageData(
        token: String,
        requestID: String,
        kind: PackagingPaymentImageKindValue
    ) async throws -> Data {
        lastImage = (token, requestID, kind)
        if let imageError { throw imageError }
        return try #require(imageResult)
    }
}

/// 构造木架付款列表/逻辑测试用记录。
func makePackagingPaymentRecord(
    id: String = "req-1",
    shipmentNo: String = "SH/20261229-0001",
    shippingMarkText: String = "MK-1",
    owner: PackagingPerson = PackagingPerson(id: "u1", name: "张三", avatarURL: ""),
    packagingTypeName: String = "打木架",
    packagingVendor: PackagingCostVendor = .chengxin,
    amount: String = "45.00",
    remark: String? = nil,
    status: PackagingRequestStatus = .pendingPayment,
    submittedBy: PackagingPerson = PackagingPerson(id: "u2", name: "李四", avatarURL: ""),
    paidBy: PackagingPerson? = nil,
    paidAt: Date? = nil,
    version: Int = 1,
    paymentReceipt: PackagingPaymentReceipt? = nil
) -> PackagingPaymentRecord {
    PackagingPaymentRecord(
        id: id,
        shipmentID: "part-1",
        shipmentNo: shipmentNo,
        shippingMarkText: shippingMarkText,
        purchaseOrderNo: "PO/20261229-0001",
        salesOrderNo: "SO/20261229-0001",
        owner: owner,
        packagingTypeName: packagingTypeName,
        packagingVendor: packagingVendor,
        amount: amount,
        currencyCode: "CNY",
        remark: remark,
        status: status,
        submittedBy: submittedBy,
        submittedAt: Date(timeIntervalSince1970: 1_800_000_000),
        paidBy: paidBy,
        paidAt: paidAt,
        version: version,
        packagingImage: PackagingProofImage(
            mediaAssetID: "media-1",
            mimeType: "image/png",
            originalFilename: "packaging.png"
        ),
        quotationImage: PackagingProofImage(
            mediaAssetID: "media-2",
            mimeType: "image/png",
            originalFilename: "quotation.png"
        ),
        paymentReceipt: paymentReceipt
    )
}
