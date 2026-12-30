import Auth
import Foundation
import Networking

/// 货物寄仓领域错误：统一网络、登录状态、权限、未配置与存储错误。
public enum ShipmentStorageError: Error, Sendable, Equatable {
    case network(NetworkError)
    case missingToken
    case storage
    case notConfigured

    /// 服务端结构化错误（如有）。
    public var apiError: APIErrorResponse? {
        if case .network(.api(let response)) = self {
            return response
        }
        return nil
    }

    /// 可直接展示的文案。
    public var userMessage: String {
        switch self {
        case .network(.api(let response)):
            if response.statusCode == 401 {
                return "登录已失效，请重新登录"
            }
            if response.statusCode == 403 {
                return "当前账号没有查看货物寄仓的权限"
            }
            return response.message
        case .network(let error):
            return error.userMessage
        case .missingToken:
            return "登录已失效，请重新登录"
        case .storage:
            return "无法读取登录状态，请重试"
        case .notConfigured:
            return "货物寄仓服务暂不可用，请稍后重试"
        }
    }

    /// 是否登录失效。
    public var isUnauthorized: Bool {
        switch self {
        case .missingToken: true
        default: apiError?.statusCode == 401
        }
    }

    /// 寄仓记录不存在（404）。
    public var isNotFound: Bool {
        apiError?.statusCode == 404
    }

    /// 当前账号缺少操作权限（403）。
    public var isForbidden: Bool {
        apiError?.statusCode == 403
    }

    /// 状态/版本冲突或业务规则冲突（409）。
    public var isConflict: Bool {
        apiError?.statusCode == 409
    }

    /// 写操作是否结果未知（传输失败、响应解码失败或服务端 5xx）。
    public var isOutcomeUnknown: Bool {
        switch self {
        case .network(.transport), .network(.decoding):
            return true
        case .network(.api(let response)):
            return response.statusCode >= 500
        default:
            return false
        }
    }
}

/// 货物寄仓服务协议：列表、状态计数、详情、仓库词典与产品主图。
public protocol ShipmentStorageServing: Sendable {
    /// 分页查询寄仓记录。
    func list(query: ShipmentStorageQuery) async throws -> ShipmentStoragePage
    /// 查询状态计数（不带状态过滤）。
    func statusCounts(query: ShipmentStorageStatusQuery) async throws -> ShipmentStorageStatusCounts
    /// 读取寄仓详情。
    func detail(id: String) async throws -> ShipmentStorageDetail
    /// 读取内地与海外仓库筛选词典。
    func warehouseDictionaries() async throws -> ShipmentStorageWarehouseDictionaries
    /// 读取产品主图字节（缩略图变体）。
    func productImageData(
        storageRecordID: String,
        lineID: String,
        productMediaID: String
    ) async throws -> Data
    /// 提交货件寄仓调货申请。
    func createClaimRequest(
        storageRecordID: String,
        submission: ShipmentStorageClaimSubmission
    ) async throws
    /// 撤回货件寄仓调货申请（仅申请人可撤回）。
    func withdrawClaimRequest(
        storageRecordID: String,
        requestID: String
    ) async throws
}

/// 货物寄仓服务实现：token 读取、DTO 映射与错误归一化。
public struct ShipmentStorageService: ShipmentStorageServing, Sendable {
    private static let mainlandWarehouseCode = "mainland.warehouse"
    private static let overseasWarehouseCode = "overseas.warehouse"

    let api: any ShipmentStorageAPI
    let tokenStore: any TokenStoring

    public init(api: any ShipmentStorageAPI, tokenStore: any TokenStoring) {
        self.api = api
        self.tokenStore = tokenStore
    }

    public func list(query: ShipmentStorageQuery) async throws -> ShipmentStoragePage {
        try await perform { token in
            let response = try await api.listShipmentStorage(
                token: token,
                status: query.status.flatMap { ShipmentStorageStatusValue(rawValue: $0.rawValue) },
                locationScope: query.locationScope.flatMap {
                    ShipmentStorageLocationScopeValue(rawValue: $0.rawValue)
                },
                warehouseValue: query.warehouseValue,
                keyword: query.keyword,
                page: query.page,
                pageSize: query.pageSize
            )
            return ShipmentStoragePage(
                items: response.items.map(Self.mapRecord),
                page: Int(response.page),
                pageSize: Int(response.pageSize),
                total: Int(response.total)
            )
        }
    }

    public func statusCounts(
        query: ShipmentStorageStatusQuery
    ) async throws -> ShipmentStorageStatusCounts {
        try await perform { token in
            let response = try await api.shipmentStorageStatusCounts(
                token: token,
                locationScope: query.locationScope.flatMap {
                    ShipmentStorageLocationScopeValue(rawValue: $0.rawValue)
                },
                warehouseValue: query.warehouseValue,
                keyword: query.keyword
            )
            var all = 0
            var inStorage = 0
            var claimed = 0
            var voided = 0
            for item in response.items {
                switch item.value.rawValue {
                case "ALL":
                    all = Int(item.count)
                case ShipmentStorageStatusValue.inStorage.rawValue:
                    inStorage = Int(item.count)
                case ShipmentStorageStatusValue.claimed.rawValue:
                    claimed = Int(item.count)
                case ShipmentStorageStatusValue.voided.rawValue:
                    voided = Int(item.count)
                default:
                    continue
                }
            }
            return ShipmentStorageStatusCounts(
                all: all,
                inStorage: inStorage,
                claimed: claimed,
                voided: voided
            )
        }
    }

    public func detail(id: String) async throws -> ShipmentStorageDetail {
        try await perform { token in
            let response = try await api.shipmentStorageDetail(
                token: token,
                storageRecordID: id
            )
            return ShipmentStorageDetail(
                record: Self.mapRecord(response),
                containerLoadingItems: response.containerLoadingItems.map(Self.mapContainerItem),
                locationEvents: response.locationEvents.map(Self.mapLocationEvent),
                costTransfers: response.costTransfers.map(Self.mapCostTransfer)
            )
        }
    }

    public func warehouseDictionaries() async throws -> ShipmentStorageWarehouseDictionaries {
        try await perform { token in
            async let mainland = api.shipmentStorageDictionaryCatalog(
                token: token,
                code: Self.mainlandWarehouseCode
            )
            async let overseas = api.shipmentStorageDictionaryCatalog(
                token: token,
                code: Self.overseasWarehouseCode
            )
            let (mainlandResponse, overseasResponse) = try await (mainland, overseas)
            return ShipmentStorageWarehouseDictionaries(
                mainland: Self.mapWarehouseOptions(mainlandResponse),
                overseas: Self.mapWarehouseOptions(overseasResponse)
            )
        }
    }

    public func productImageData(
        storageRecordID: String,
        lineID: String,
        productMediaID: String
    ) async throws -> Data {
        try await perform { token in
            try await api.shipmentStorageProductMainImageData(
                token: token,
                storageRecordID: storageRecordID,
                lineID: lineID,
                productMediaID: productMediaID
            )
        }
    }

    public func createClaimRequest(
        storageRecordID: String,
        submission: ShipmentStorageClaimSubmission
    ) async throws {
        let input = ShipmentStorageClaimRequestInput(
            salesOrderID: submission.salesOrderID,
            lines: submission.lines.map { line in
                ShipmentStorageClaimLineInput(
                    purchaseOrderLineID: line.purchaseOrderLineID,
                    salesOrderLineID: line.salesOrderLineID,
                    quantity: line.quantity,
                    productMatchOverride: line.productMatchOverride,
                    productMatchNote: line.productMatchNote
                )
            },
            containerChanges: submission.containerChanges.map { change in
                ShipmentStorageClaimContainerChangeInput(
                    loadingItemID: change.loadingItemID,
                    expectedVersion: change.expectedVersion,
                    recipientName: change.recipientName,
                    recipientPhone: change.recipientPhone,
                    recipientAddress: change.recipientAddress,
                    codTouched: change.codTouched,
                    codAmountTwd: change.codAmountTwd
                )
            },
            requestKey: submission.requestKey
        )
        try await perform { token in
            _ = try await api.createShipmentStorageClaimRequest(
                token: token,
                storageRecordID: storageRecordID,
                input: input
            )
        }
    }

    public func withdrawClaimRequest(
        storageRecordID: String,
        requestID: String
    ) async throws {
        try await perform { token in
            _ = try await api.withdrawShipmentStorageClaimRequest(
                token: token,
                storageRecordID: storageRecordID,
                requestID: requestID
            )
        }
    }

    // MARK: - DTO 映射

    private static func mapWarehouseOptions(
        _ response: DictionaryCatalogResponse
    ) -> [ShipmentStorageWarehouseOption] {
        response.items.compactMap { item in
            guard item.effectiveEnabled else { return nil }
            return ShipmentStorageWarehouseOption(value: item.value, label: item.label)
        }
    }

    private static func mapRecord(
        _ dto: Components.Schemas.ShipmentStorageListItemDto
    ) -> ShipmentStorageRecord {
        makeRecord(
            id: dto.id,
            shipmentID: dto.shipmentId,
            status: mapStatus(dto.status.rawValue),
            locationScope: mapScope(dto.locationScope.rawValue),
            warehouseValue: dto.warehouseValue,
            warehouseLabel: dto.warehouseLabel,
            shipmentNo: dto.shipmentNo,
            shippingMarkText: dto.shippingMarkText,
            containerMarks: dto.containerMarks,
            lineSummary: mapLineSummary(dto.lineSummary),
            originPurchaseOrderNo: dto.originPurchaseOrderNo,
            originPurchaseCreator: dto.originPurchaseCreator.map { mapPerson($0.value1) },
            originSalesOrderNo: dto.originSalesOrderNo,
            originIssuer: dto.originIssuer.map { mapPerson($0.value1) },
            originCustomerName: dto.originCustomerName,
            originSalesOrderID: dto.originSalesOrderId,
            originIssuerUserID: dto.originIssuerUserId,
            cost: mapCost(dto.cost),
            claimRequest: dto.claimRequest.map { mapClaimRequest($0.value1) },
            createdAt: dto.createdAt
        )
    }

    private static func mapRecord(_ dto: ShipmentStorageDetailResponse) -> ShipmentStorageRecord {
        makeRecord(
            id: dto.id,
            shipmentID: dto.shipmentId,
            status: mapStatus(dto.status.rawValue),
            locationScope: mapScope(dto.locationScope.rawValue),
            warehouseValue: dto.warehouseValue,
            warehouseLabel: dto.warehouseLabel,
            shipmentNo: dto.shipmentNo,
            shippingMarkText: dto.shippingMarkText,
            containerMarks: dto.containerMarks,
            lineSummary: mapLineSummary(dto.lineSummary),
            originPurchaseOrderNo: dto.originPurchaseOrderNo,
            originPurchaseCreator: dto.originPurchaseCreator.map { mapPerson($0.value1) },
            originSalesOrderNo: dto.originSalesOrderNo,
            originIssuer: dto.originIssuer.map { mapPerson($0.value1) },
            originCustomerName: dto.originCustomerName,
            originSalesOrderID: dto.originSalesOrderId,
            originIssuerUserID: dto.originIssuerUserId,
            cost: mapCost(dto.cost),
            claimRequest: dto.claimRequest.map { mapClaimRequest($0.value1) },
            createdAt: dto.createdAt
        )
    }

    private static func makeRecord(
        id: String,
        shipmentID: String,
        status: ShipmentStorageStatus,
        locationScope: ShipmentStorageLocationScope,
        warehouseValue: String,
        warehouseLabel: String?,
        shipmentNo: String?,
        shippingMarkText: String?,
        containerMarks: [String],
        lineSummary: ShipmentStorageLineSummary,
        originPurchaseOrderNo: String,
        originPurchaseCreator: ShipmentStoragePerson?,
        originSalesOrderNo: String,
        originIssuer: ShipmentStoragePerson?,
        originCustomerName: String,
        originSalesOrderID: String,
        originIssuerUserID: String,
        cost: ShipmentStorageCost,
        claimRequest: ShipmentStorageClaimRequestSummary?,
        createdAt: Date
    ) -> ShipmentStorageRecord {
        ShipmentStorageRecord(
            id: id,
            shipmentID: shipmentID,
            status: status,
            locationScope: locationScope,
            warehouseValue: warehouseValue,
            warehouseLabel: warehouseLabel,
            shipmentNo: shipmentNo,
            shippingMarkText: shippingMarkText,
            containerMarks: containerMarks,
            lineSummary: lineSummary,
            originPurchaseOrderNo: originPurchaseOrderNo,
            originPurchaseCreator: originPurchaseCreator,
            originSalesOrderNo: originSalesOrderNo,
            originIssuer: originIssuer,
            originCustomerName: originCustomerName,
            originSalesOrderID: originSalesOrderID,
            originIssuerUserID: originIssuerUserID,
            cost: cost,
            claimRequest: claimRequest,
            createdAt: createdAt
        )
    }

    private static func mapPerson(
        _ dto: Components.Schemas.ShipmentStoragePersonDto
    ) -> ShipmentStoragePerson {
        ShipmentStoragePerson(
            id: dto.id,
            displayName: dto.displayName,
            avatarURL: dto.avatarUrl
        )
    }

    private static func mapClaimRequest(
        _ dto: Components.Schemas.ShipmentStorageClaimRequestSummaryDto
    ) -> ShipmentStorageClaimRequestSummary {
        ShipmentStorageClaimRequestSummary(
            id: dto.id,
            applicant: mapPerson(dto.applicant),
            targetSalesOrderNo: dto.targetSalesOrderNo,
            createdAt: dto.createdAt
        )
    }

    private static func mapLineSummary(
        _ dto: Components.Schemas.ShipmentStorageLineSummaryDto
    ) -> ShipmentStorageLineSummary {
        ShipmentStorageLineSummary(
            lineCount: Int(dto.lineCount),
            totalQuantity: Int(dto.totalQuantity),
            previews: dto.previews.map { preview in
                ShipmentStorageProductPreview(
                    lineID: preview.lineId,
                    lineNumber: Int(preview.lineNumber),
                    lineType: ShipmentStorageLineType(rawValue: preview.lineType.rawValue) ?? .unresolved,
                    productID: preview.productId,
                    productNo: preview.productNo,
                    productName: preview.productName,
                    productDescription: preview.productDescription,
                    sourceSalesProductName: preview.sourceSalesProductName,
                    normalizedNames: preview.normalizedNames,
                    quantity: Int(preview.quantity),
                    mainImage: preview.mainImage.map {
                        ShipmentStorageProductImage(
                            id: $0.value1.id,
                            contentURL: $0.value1.contentUrl
                        )
                    }
                )
            }
        )
    }

    private static func mapCost(_ dto: Components.Schemas.ShipmentStorageCostDto) -> ShipmentStorageCost {
        ShipmentStorageCost(
            purchaseCostCny: dto.purchaseCostCny,
            packagingCostCny: dto.packagingCostCny,
            totalCostCny: dto.totalCostCny
        )
    }

    private static func mapContainerItem(
        _ dto: Components.Schemas.ShipmentStorageContainerItemDto
    ) -> ShipmentStorageContainerItem {
        ShipmentStorageContainerItem(
            id: dto.id,
            version: Int(dto.version),
            lineNumber: Int(dto.lineNumber),
            oceanShippingMarkText: dto.oceanShippingMarkText,
            goodsName: dto.goodsName,
            packageCount: Int(dto.packageCount),
            packageUnit: dto.packageUnit,
            grossWeightKg: dto.grossWeightKg,
            lengthCm: dto.lengthCm,
            widthCm: dto.widthCm,
            heightCm: dto.heightCm,
            volumeCai: dto.volumeCai,
            chargeableVolumeCai: dto.chargeableVolumeCai,
            reportedVolumeCai: dto.reportedVolumeCai,
            recipientName: dto.recipientName,
            recipientPhone: dto.recipientPhone,
            recipientAddress: dto.recipientAddress,
            codAmountTwd: dto.codAmountTwd,
            warehouseReceiptReference: dto.warehouseReceiptReference,
            remark: dto.remark,
            containerBatch: ShipmentStorageContainerBatch(
                id: dto.containerBatch.id,
                containerBatchNo: dto.containerBatch.containerBatchNo,
                containerBatchName: dto.containerBatch.containerBatchName,
                loadingDate: dto.containerBatch.loadingDate
            )
        )
    }

    private static func mapLocationEvent(
        _ dto: Components.Schemas.ShipmentStorageLocationEventDto
    ) -> ShipmentStorageLocationEvent {
        ShipmentStorageLocationEvent(
            sequence: Int(dto.sequence),
            fromLocationScope: dto.fromLocationScope.map { mapScope($0.rawValue) },
            fromWarehouseValue: dto.fromWarehouseValue,
            fromWarehouseLabel: dto.fromWarehouseLabel,
            locationScope: mapScope(dto.locationScope.rawValue),
            warehouseValue: dto.warehouseValue,
            warehouseLabel: dto.warehouseLabel,
            reason: dto.reason,
            occurredAt: dto.occurredAt
        )
    }

    private static func mapCostTransfer(
        _ dto: Components.Schemas.ShipmentStorageCostTransferDto
    ) -> ShipmentStorageCostTransfer {
        ShipmentStorageCostTransfer(
            direction: ShipmentStorageCostTransferDirection(rawValue: dto.direction.rawValue) ?? .release,
            amountCny: dto.amountCny,
            batchNos: dto.batchNos,
            occurredAt: dto.occurredAt
        )
    }

    private static func mapStatus(_ rawValue: String) -> ShipmentStorageStatus {
        ShipmentStorageStatus(rawValue: rawValue) ?? .voided
    }

    private static func mapScope(_ rawValue: String) -> ShipmentStorageLocationScope {
        ShipmentStorageLocationScope(rawValue: rawValue) ?? .mainland
    }

    // MARK: - 错误归一化

    private func perform<T>(_ operation: (String) async throws -> T) async throws -> T {
        do {
            guard let token = try tokenStore.read() else {
                throw ShipmentStorageError.missingToken
            }
            return try await operation(token)
        }
        catch is CancellationError {
            throw CancellationError()
        }
        catch let error as ShipmentStorageError {
            throw error
        }
        catch let error as NetworkError {
            throw ShipmentStorageError.network(error)
        }
        catch {
            throw ShipmentStorageError.storage
        }
    }
}
