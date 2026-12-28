import Foundation

/// 销售订单 Phase 3（开单/改单）接口响应类型别名。
public typealias SalesOrderEditContextResponse = Components.Schemas.SalesOrderEditContextDto
public typealias SalesOrderProductEditContextResponse = Components.Schemas.SalesOrderProductEditContextDto
public typealias SalesOrderProductOptionsResponse = Components.Schemas.SalesOrderProductOptionsDto
public typealias SalesOrderProductsUpdateResponse = Components.Schemas.SalesOrderProductsUpdateResultDto
public typealias SalesOrderRegionOptionResponse = Components.Schemas.RegionOptionDto
public typealias SalesOrderRegionSearchResponse = Components.Schemas.RegionSearchResponseDto
public typealias SalesOrderCurrencyCatalogResponse = Components.Schemas.CurrencyCatalogItemDto

/// 销售订单写请求的行类型（与契约 `lineType` 对齐）。
public enum SalesOrderLineTypeValue: String, Sendable, Equatable, CaseIterable {
    case catalog = "CATALOG"
    case custom = "CUSTOM"
}

/// 销售订单客户写请求载荷：地区只传 UUID，地址与社交名称由服务端归一化。
public struct SalesOrderCustomerPayload: Sendable, Equatable {
    public let name: String
    public let phone: String
    public let countryRegionID: String
    public let provinceStateID: String
    public let cityID: String
    public let addressDetail: String
    public let fbName: String?
    public let lineName: String?

    public init(
        name: String,
        phone: String,
        countryRegionID: String,
        provinceStateID: String,
        cityID: String,
        addressDetail: String,
        fbName: String? = nil,
        lineName: String? = nil
    ) {
        self.name = name
        self.phone = phone
        self.countryRegionID = countryRegionID
        self.provinceStateID = provinceStateID
        self.cityID = cityID
        self.addressDetail = addressDetail
        self.fbName = fbName
        self.lineName = lineName
    }
}

/// 销售订单新明细行写请求载荷。
///
/// CATALOG 行只携带 `productID`，CUSTOM 行只携带 `name`；未使用的身份字段必须为 `nil`，
/// 序列化时会省略对应键，避免触发服务端严格字段白名单校验。
public struct SalesOrderLinePayload: Sendable, Equatable {
    public let lineType: SalesOrderLineTypeValue
    public let productID: String?
    public let name: String?
    public let description: String?
    public let actualUnitPriceAmount: String
    public let quantity: Int

    public init(
        lineType: SalesOrderLineTypeValue,
        productID: String? = nil,
        name: String? = nil,
        description: String? = nil,
        actualUnitPriceAmount: String,
        quantity: Int
    ) {
        self.lineType = lineType
        self.productID = productID
        self.name = name
        self.description = description
        self.actualUnitPriceAmount = actualUnitPriceAmount
        self.quantity = quantity
    }
}

/// 创建销售订单写请求载荷（幂等键由调用方冻结后单独传入）。
public struct SalesOrderCreateInput: Sendable, Equatable {
    public let orderDate: String
    public let currency: SalesOrderCurrencyValue
    public let customer: SalesOrderCustomerPayload
    public let lines: [SalesOrderLinePayload]
    public let agreedTotalAmount: String
    public let depositDueAmount: String
    public let balanceDueAmount: String
    public let voucherMediaAssetID: String
    public let remark: String?
    public let isReplacementParts: Bool

    public init(
        orderDate: String,
        currency: SalesOrderCurrencyValue,
        customer: SalesOrderCustomerPayload,
        lines: [SalesOrderLinePayload],
        agreedTotalAmount: String,
        depositDueAmount: String,
        balanceDueAmount: String,
        voucherMediaAssetID: String,
        remark: String? = nil,
        isReplacementParts: Bool = false
    ) {
        self.orderDate = orderDate
        self.currency = currency
        self.customer = customer
        self.lines = lines
        self.agreedTotalAmount = agreedTotalAmount
        self.depositDueAmount = depositDueAmount
        self.balanceDueAmount = balanceDueAmount
        self.voucherMediaAssetID = voucherMediaAssetID
        self.remark = remark
        self.isReplacementParts = isReplacementParts
    }
}

/// 订单信息修改写请求载荷；`remark` 始终显式序列化（清空必须传 `null`）。
public struct SalesOrderInfoUpdateInput: Sendable, Equatable {
    public let expectedVersion: Int
    public let reason: String
    public let customer: SalesOrderCustomerPayload
    public let orderDate: String
    public let remark: String?

    public init(
        expectedVersion: Int,
        reason: String,
        customer: SalesOrderCustomerPayload,
        orderDate: String,
        remark: String?
    ) {
        self.expectedVersion = expectedVersion
        self.reason = reason
        self.customer = customer
        self.orderDate = orderDate
        self.remark = remark
    }
}

/// 产品改单既有行目标：`desiredQuantity = 0` 表示软删除该行。
public struct SalesOrderExistingLineTarget: Sendable, Equatable {
    public let lineID: String
    public let name: String
    public let description: String?
    public let actualUnitPriceAmount: String
    public let desiredQuantity: Int

    public init(
        lineID: String,
        name: String,
        description: String?,
        actualUnitPriceAmount: String,
        desiredQuantity: Int
    ) {
        self.lineID = lineID
        self.name = name
        self.description = description
        self.actualUnitPriceAmount = actualUnitPriceAmount
        self.desiredQuantity = desiredQuantity
    }
}

/// 产品修改写请求载荷；`confirmDepositReduction` 由客户端按预览结果显式确认。
public struct SalesOrderProductsUpdateInput: Sendable, Equatable {
    public let expectedVersion: Int
    public let reason: String
    public let confirmDepositReduction: Bool
    public let existingLines: [SalesOrderExistingLineTarget]
    public let newLines: [SalesOrderLinePayload]

    public init(
        expectedVersion: Int,
        reason: String,
        confirmDepositReduction: Bool,
        existingLines: [SalesOrderExistingLineTarget],
        newLines: [SalesOrderLinePayload]
    ) {
        self.expectedVersion = expectedVersion
        self.reason = reason
        self.confirmDepositReduction = confirmDepositReduction
        self.existingLines = existingLines
        self.newLines = newLines
    }
}

/// 销售订单产品选项查询参数。
///
/// 创建订单时必须提供币种；改单时服务端固定使用订单币种，调用方传 `nil`。
public struct SalesOrderProductOptionsQuery: Sendable, Equatable {
    public let currency: SalesOrderCurrencyValue?
    public let keyword: String?
    public let supplierValue: String
    public let categoryName: String?
    public let productHeadName: String?
    public let unclassified: Bool?
    public let page: Int
    public let pageSize: Int

    public init(
        currency: SalesOrderCurrencyValue? = nil,
        keyword: String? = nil,
        supplierValue: String,
        categoryName: String? = nil,
        productHeadName: String? = nil,
        unclassified: Bool? = nil,
        page: Int = 1,
        pageSize: Int = 20
    ) {
        self.currency = currency
        self.keyword = keyword
        self.supplierValue = supplierValue
        self.categoryName = categoryName
        self.productHeadName = productHeadName
        self.unclassified = unclassified
        self.page = page
        self.pageSize = pageSize
    }
}

/// 销售订单 JSON 写请求构造器（创建/信息修改/产品修改）。
///
/// 生成客户端的 Codable 模型会把 `nil` 省略，而服务端三类写接口要求 `remark`/`description`
/// 等可空字段显式出现（`null`）且对未知键严格拒绝，因此这三类请求使用显式 JSON 对象编码：
/// 空值写为 `null`，CATALOG 行省略 `name`、CUSTOM 行省略 `productId`，确保键集合与服务端白名单一致。
public enum SalesOrderWriteRequest {
    /// 构建创建销售订单请求（POST，携带幂等键与 CSRF 头）。
    public static func makeCreate(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        idempotencyKey: String,
        input: SalesOrderCreateInput
    ) throws -> URLRequest {
        let body: [String: Any] = [
            "orderDate": input.orderDate,
            "currencyCode": input.currency.rawValue,
            "customer": customerObject(input.customer),
            "lines": input.lines.map(lineObject),
            "agreedTotalAmount": input.agreedTotalAmount,
            "depositDueAmount": input.depositDueAmount,
            "balanceDueAmount": input.balanceDueAmount,
            "issuanceVoucher": ["mediaAssetId": input.voucherMediaAssetID],
            "remark": input.remark ?? NSNull(),
            "isReplacementParts": input.isReplacementParts,
        ]
        return try make(
            method: "POST",
            path: "api/sales-orders",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            idempotencyKey: idempotencyKey,
            body: body
        )
    }

    /// 构建订单信息修改请求（PATCH；`remark == nil` 显式写为 JSON null 以清空备注）。
    public static func makeInfoUpdate(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        orderID: String,
        input: SalesOrderInfoUpdateInput
    ) throws -> URLRequest {
        let body: [String: Any] = [
            "expectedVersion": input.expectedVersion,
            "reason": input.reason,
            "orderDate": input.orderDate,
            "remark": input.remark ?? NSNull(),
            "customer": customerObject(input.customer),
        ]
        return try make(
            method: "PATCH",
            path: "api/sales-orders/\(orderID)/info",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            body: body
        )
    }

    /// 构建产品修改请求（PATCH；既有行与被删行都携带，描述空值显式写为 null）。
    public static func makeProductsUpdate(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        orderID: String,
        input: SalesOrderProductsUpdateInput
    ) throws -> URLRequest {
        let body: [String: Any] = [
            "expectedVersion": input.expectedVersion,
            "reason": input.reason,
            "confirmDepositReduction": input.confirmDepositReduction,
            "existingLines": input.existingLines.map { line -> [String: Any] in
                [
                    "lineId": line.lineID,
                    "name": line.name,
                    "description": line.description ?? NSNull(),
                    "actualUnitPriceAmount": line.actualUnitPriceAmount,
                    "desiredQuantity": line.desiredQuantity,
                ]
            },
            "newLines": input.newLines.map(lineObject),
        ]
        return try make(
            method: "PATCH",
            path: "api/sales-orders/\(orderID)/products",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            body: body
        )
    }

    private static func make(
        method: String,
        path: String,
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        idempotencyKey: String? = nil,
        body: [String: Any]
    ) throws -> URLRequest {
        let data: Data
        do {
            data = try JSONSerialization.data(withJSONObject: body, options: [])
        }
        catch {
            throw NetworkError.invalidResponse(statusCode: 422)
        }
        var request = URLRequest(url: baseURL.appending(path: path))
        request.httpMethod = method
        request.httpBody = data
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("1", forHTTPHeaderField: "X-Qianshu-CSRF")
        request.setValue(metadata.clientVersion, forHTTPHeaderField: "X-Client-Version")
        request.setValue(metadata.platform, forHTTPHeaderField: "X-Client-Platform")
        request.setValue(metadata.contractVersion, forHTTPHeaderField: "X-Contract-Version")
        if let idempotencyKey {
            request.setValue(idempotencyKey, forHTTPHeaderField: "Idempotency-Key")
        }
        return request
    }

    private static func customerObject(_ input: SalesOrderCustomerPayload) -> [String: Any] {
        [
            "name": input.name,
            "phone": input.phone,
            "countryRegionId": input.countryRegionID,
            "provinceStateId": input.provinceStateID,
            "cityId": input.cityID,
            "addressDetail": input.addressDetail,
            "fbName": input.fbName ?? NSNull(),
            "lineName": input.lineName ?? NSNull(),
        ]
    }

    private static func lineObject(_ line: SalesOrderLinePayload) -> [String: Any] {
        var object: [String: Any] = [
            "lineType": line.lineType.rawValue,
            "description": line.description ?? NSNull(),
            "actualUnitPriceAmount": line.actualUnitPriceAmount,
            "quantity": line.quantity,
        ]
        switch line.lineType {
        case .catalog:
            object["productId"] = line.productID ?? NSNull()
        case .custom:
            object["name"] = line.name ?? NSNull()
        }
        return object
    }
}
