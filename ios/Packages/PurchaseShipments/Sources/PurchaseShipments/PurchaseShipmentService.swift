import Auth
import Foundation
import Networking

private typealias PurchaseShipmentListItemDto = Components.Schemas.PurchaseShipmentListItemDto
private typealias PurchaseShipmentDetailDto = Components.Schemas.PurchaseShipmentDetailDto

/// 到仓货件领域错误：统一网络、登录状态与权限错误，供页面区分未配置、404 与普通失败。
public enum ShipmentError: Error, Sendable, Equatable {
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
                return "当前账号没有访问货件的权限"
            }
            return response.message
        case .network(let error):
            return error.userMessage
        case .missingToken:
            return "登录已失效，请重新登录"
        case .storage:
            return "无法读取登录状态，请重试"
        case .notConfigured:
            return "货件服务暂不可用，请稍后重试"
        }
    }

    /// 是否登录失效。
    public var isUnauthorized: Bool {
        switch self {
        case .missingToken: true
        default: apiError?.statusCode == 401
        }
    }

    /// 是否货件不存在或不可见（404）。
    public var isNotFound: Bool {
        apiError?.statusCode == 404
    }

    /// 当前账号缺少操作权限（403）。
    public var isForbidden: Bool {
        apiError?.statusCode == 403
    }

    /// 写操作是否结果未知（传输失败、响应解码失败或服务端 5xx，服务端可能已成功落库）。
    ///
    /// 木架提报这类带幂等键的写操作必须保留原快照与原键重试，不能换键或改金额后重发。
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

/// 到仓货件只读服务协议：列表、状态计数、详情与目的地仓库字典。
public protocol PurchaseShipmentsServing: Sendable {
    /// 分页查询到仓货件列表（固定排除寄仓池）。
    func list(query: ShipmentListQuery) async throws -> ShipmentPage
    /// 查询状态计数与逐仓库计数（固定排除寄仓池）。
    func statusCounts(keyword: String?) async throws -> ShipmentStatusCounts
    /// 读取货件详情。
    func detail(id: String) async throws -> ShipmentDetail
    /// 读取目的地仓库字典（`mainland.warehouse`）。
    func warehouseDictionary() async throws -> [ShipmentWarehouseDictionaryItem]
}

/// 到仓货件只读服务实现：token 读取、DTO 映射与错误归一化。
public struct PurchaseShipmentService: PurchaseShipmentsServing, Sendable {
    private static let warehouseDictionaryCode = "mainland.warehouse"
    let api: any PurchaseShipmentsAPI
    let tokenStore: any TokenStoring

    public init(api: any PurchaseShipmentsAPI, tokenStore: any TokenStoring) {
        self.api = api
        self.tokenStore = tokenStore
    }

    public func list(query: ShipmentListQuery) async throws -> ShipmentPage {
        try await perform { token in
            let response = try await api.listPurchaseShipments(
                token: token,
                view: query.view.networkValue,
                sort: query.view.sortValue,
                keyword: query.keyword,
                destinationWarehouseValue: query.destinationWarehouseValue,
                page: query.page,
                pageSize: query.pageSize
            )
            return ShipmentPage(
                items: response.items.map(Self.mapListItem),
                page: response.page,
                pageSize: response.pageSize,
                total: response.total
            )
        }
    }

    public func statusCounts(keyword: String?) async throws -> ShipmentStatusCounts {
        try await perform { token in
            let response = try await api.purchaseShipmentStatusCounts(token: token, keyword: keyword)
            var counts: [ShipmentViewStatus: Int] = [:]
            for item in response.items {
                guard let status = ShipmentViewStatus(rawValue: item.value.rawValue) else { continue }
                counts[status] = item.count
            }
            var warehouseCounts: [String: [ShipmentViewStatus: Int]] = [:]
            for group in response.warehouseCounts ?? [] {
                var byStatus: [ShipmentViewStatus: Int] = [:]
                for item in group.items {
                    guard let status = ShipmentViewStatus(rawValue: item.value.rawValue) else { continue }
                    byStatus[status] = item.count
                }
                warehouseCounts[group.value] = byStatus
            }
            return ShipmentStatusCounts(counts: counts, warehouseCounts: warehouseCounts)
        }
    }

    public func detail(id: String) async throws -> ShipmentDetail {
        try await perform { token in
            Self.mapDetail(try await api.purchaseShipmentDetail(token: token, partID: id))
        }
    }

    public func warehouseDictionary() async throws -> [ShipmentWarehouseDictionaryItem] {
        try await perform { token in
            let response = try await api.shipmentDictionaryCatalog(
                token: token,
                code: Self.warehouseDictionaryCode
            )
            return response.items.map {
                ShipmentWarehouseDictionaryItem(
                    value: $0.value,
                    label: $0.label,
                    isEnabled: $0.effectiveEnabled
                )
            }
        }
    }

    // MARK: - DTO 映射

    private static func mapListItem(_ dto: PurchaseShipmentListItemDto) -> ShipmentListItem {
        ShipmentListItem(
            id: dto.id,
            shipmentNo: dto.shipmentNo,
            partNumber: dto.partNumber,
            viewStatus: mapViewStatus(dto.viewStatus.rawValue),
            shippingMarkText: dto.shippingMarkText,
            createdAt: dto.createdAt,
            shippedAt: dto.shippedAt,
            shippedBy: dto.shippedBy.map { mapPerson($0.value1) },
            shipmentRecordedAt: dto.shipmentRecordedAt,
            shipmentRemark: dto.shipmentRemark,
            trackingNo: dto.trackingNo,
            destinationWarehouseValue: dto.destinationWarehouseValue,
            destinationWarehouse: dto.destinationWarehouse.map { mapWarehouse($0.value1) },
            warehouseReceivedAt: dto.warehouseReceivedAt,
            warehouseRecordedAt: dto.warehouseRecordedAt,
            warehouseRemark: dto.warehouseRemark,
            warehouseReceivedBy: dto.warehouseReceivedBy.map { mapPerson($0.value1) },
            purchaseOrder: mapPurchaseOrder(dto.purchaseOrder),
            supplier: ShipmentSupplier(label: dto.supplier.label),
            salesSource: dto.salesSource.map { payload in
                let source = payload.value1
                return ShipmentSalesSource(
                    id: source.id,
                    orderNo: source.orderNo,
                    customerName: source.customerName,
                    issuerPrefix: source.issuerPrefix
                )
            },
            lineSummary: mapLineSummary(dto.lineSummary)
        )
    }

    private static func mapDetail(_ dto: PurchaseShipmentDetailDto) -> ShipmentDetail {
        let warehouse = dto.destinationWarehouse.map { mapWarehouse($0.value1) }
        let salesSource: ShipmentSalesSource? = dto.salesSource.map { payload in
            let source = payload.value1
            return ShipmentSalesSource(
                id: source.id,
                orderNo: source.orderNo,
                customerName: source.customerName,
                issuerPrefix: source.issuerPrefix
            )
        }
        let items = dto.items.map(mapItem).sorted { $0.lineNumber < $1.lineNumber }
        let moves = dto.warehouseMoves.map(mapWarehouseMove)
        return ShipmentDetail(
            id: dto.id,
            shipmentNo: dto.shipmentNo,
            partNumber: dto.partNumber,
            viewStatus: mapViewStatus(dto.viewStatus.rawValue),
            shippingMarkText: dto.shippingMarkText,
            createdAt: dto.createdAt,
            shippedAt: dto.shippedAt,
            shippedBy: dto.shippedBy.map { mapPerson($0.value1) },
            shipmentRecordedAt: dto.shipmentRecordedAt,
            shipmentRemark: dto.shipmentRemark,
            trackingNo: dto.trackingNo,
            destinationWarehouseValue: dto.destinationWarehouseValue,
            destinationWarehouse: warehouse,
            warehouseReceivedAt: dto.warehouseReceivedAt,
            warehouseRecordedAt: dto.warehouseRecordedAt,
            warehouseRemark: dto.warehouseRemark,
            warehouseReceivedBy: dto.warehouseReceivedBy.map { mapPerson($0.value1) },
            loadedAt: dto.loadedAt,
            loadedBy: dto.loadedBy.map { mapPerson($0.value1) },
            loadedRecordedAt: dto.loadedRecordedAt,
            deliveredAt: dto.deliveredAt,
            deliveredBy: dto.deliveredBy.map { mapPerson($0.value1) },
            deliveredRecordedAt: dto.deliveredRecordedAt,
            deliveryRemark: dto.deliveryRemark,
            purchaseOrder: mapPurchaseOrder(dto.purchaseOrder),
            supplier: ShipmentSupplier(label: dto.supplier.label),
            salesSource: salesSource,
            lineSummary: mapLineSummary(dto.lineSummary),
            items: items,
            warehouseMoves: moves,
            hasActivePackagingCost: dto.hasActivePackagingCost
        )
    }

    private static func mapItem(
        _ item: Components.Schemas.PurchaseShipmentItemDto
    ) -> ShipmentItem {
        let attributes: [ShipmentLineAttribute] = item.productAttributes.compactMap { payload in
            let values = payload.additionalProperties.value
            guard
                let title = displayText(values["title"])?.trimmingCharacters(in: .whitespacesAndNewlines),
                let value = displayText(values["value"])?.trimmingCharacters(in: .whitespacesAndNewlines),
                !title.isEmpty,
                !value.isEmpty
            else {
                return nil
            }
            return ShipmentLineAttribute(title: title, value: value)
        }
        let image: ShipmentLineImage? = item.mainImage.map { payload in
            ShipmentLineImage(
                mediaID: payload.value1.id,
                contentURL: payload.value1.contentUrl
            )
        }
        return ShipmentItem(
            purchaseOrderLineID: item.purchaseOrderLineId,
            lineNumber: item.lineNumber,
            lineType: item.lineType == .catalog ? .catalog : .custom,
            productID: item.productId,
            productNo: item.productNo,
            productName: item.productName,
            attributes: attributes,
            description: item.description,
            quantity: item.quantity,
            mainImage: image
        )
    }

    private static func mapWarehouseMove(
        _ move: Components.Schemas.PurchaseShipmentWarehouseMoveDto
    ) -> ShipmentWarehouseMove {
        ShipmentWarehouseMove(
            id: move.id,
            sequence: move.sequence,
            fromWarehouseValue: move.fromWarehouseValue,
            fromWarehouseLabel: move.fromWarehouseLabel,
            toWarehouseValue: move.toWarehouseValue,
            toWarehouseLabel: move.toWarehouseLabel,
            reason: move.reason,
            occurredAt: move.occurredAt,
            actor: mapPerson(move.actor)
        )
    }

    private static func mapPerson(_ dto: Components.Schemas.PurchaseOrderActorDto) -> ShipmentPerson {
        ShipmentPerson(
            id: dto.id,
            name: dto.displayName,
            avatarURL: dto.avatarUrl ?? ""
        )
    }

    private static func mapWarehouse(
        _ dto: Components.Schemas.PurchaseShipmentDestinationWarehouseDto
    ) -> ShipmentDestinationWarehouse {
        ShipmentDestinationWarehouse(
            value: dto.value,
            label: dto.label,
            known: dto.known,
            effectiveEnabled: dto.effectiveEnabled
        )
    }

    private static func mapPurchaseOrder(
        _ dto: Components.Schemas.PurchaseShipmentOrderDto
    ) -> ShipmentPurchaseOrder {
        ShipmentPurchaseOrder(
            id: dto.id,
            orderNo: dto.orderNo,
            orderDate: dto.orderDate,
            purchaseType: dto.purchaseType.rawValue == "STOCK" ? .stock : .salesLinked,
            productMode: ShipmentProductMode(rawValue: dto.productMode.rawValue) ?? .catalog,
            shippingMarkText: dto.shippingMarkText,
            createdBy: mapPerson(dto.createdBy)
        )
    }

    private static func mapLineSummary(
        _ dto: Components.Schemas.PurchaseShipmentLineSummaryDto
    ) -> ShipmentLineSummary {
        ShipmentLineSummary(
            lineCount: dto.lineCount,
            totalQuantity: dto.totalQuantity,
            previews: dto.previews.map { preview in
                ShipmentLinePreview(
                    lineID: preview.lineId,
                    lineNumber: preview.lineNumber,
                    productNo: preview.productNo,
                    productName: preview.productName,
                    quantity: preview.quantity,
                    mainImage: preview.mainImage.map { payload in
                        ShipmentLineImage(
                            mediaID: payload.value1.id,
                            contentURL: payload.value1.contentUrl
                        )
                    }
                )
            }
        )
    }

    private static func mapViewStatus(_ raw: String) -> ShipmentViewStatus {
        ShipmentViewStatus(rawValue: raw) ?? .cancelled
    }

    private static func displayText(_ value: (any Sendable)?) -> String? {
        switch value {
        case let string as String:
            return string
        case let int as Int:
            return String(int)
        case let double as Double:
            return String(double)
        case let bool as Bool:
            return bool ? "是" : "否"
        default:
            return nil
        }
    }

    // MARK: - 错误归一化

    private func perform<T>(_ operation: (String) async throws -> T) async throws -> T {
        do {
            guard let token = try tokenStore.read() else {
                throw ShipmentError.missingToken
            }
            return try await operation(token)
        }
        catch is CancellationError {
            throw CancellationError()
        }
        catch let error as ShipmentError {
            throw error
        }
        catch let error as NetworkError {
            throw ShipmentError.network(error)
        }
        catch {
            throw ShipmentError.storage
        }
    }
}
