import Foundation

/// 木架提报货件上下文响应（货件/归属人/历史提报与可提报性）。
public typealias PackagingCostShipmentContextResponse = Components.Schemas.PackagingCostShipmentContextDto
/// 创建木架提报响应（含复制付款申请所需货件唛头、类型名称与金额）。
public typealias PackagingCostCreateResponse = Components.Schemas.PackagingCostRequestDto
/// 木架提报截图上传响应（媒体资产标识与可信类型信息）。
public typealias PackagingCostUploadImageResponse = Components.Schemas.PackagingCostImageUploadDto
/// 修改待付款木架提报金额响应（最新摘要与版本号）。
public typealias PackagingCostUpdateAmountResponse = Components.Schemas.PackagingCostRequestSummaryDto
/// 沙井·诚信木箱固定收款资料响应。
public typealias PackagingPaymentProfileResponse = Components.Schemas.PackagingPaymentProfileDto
/// 发海快成功响应（海快出货记录）。
public typealias SeaExpressDispatchResponse = Components.Schemas.SeaExpressRowDto

/// 包装厂商枚举（与契约 `packagingVendor` 对齐）。
public enum PackagingCostVendorValue: String, Sendable, Equatable, CaseIterable {
    /// 沙井·诚信木箱。
    case chengxin = "CHENGXIN"
    /// 其他包装厂商（需随单提交收款资料）。
    case other = "OTHER"
}

/// OTHER 厂商随单提交的收款方式输入。
///
/// 仅支持支付宝或微信；调用方必须确保 `qrMediaAssetID` 已通过收款码上传接口获得。
public struct PackagingCostRecipientInput: Sendable, Equatable {
    /// 收款方式：`ALIPAY` 或 `WECHAT`。
    public let paymentMethod: String
    /// 收款人姓名（已去首尾空白）。
    public let recipientName: String
    /// 收款码媒体资产标识。
    public let qrMediaAssetID: String

    /// 创建收款方式输入。
    public init(paymentMethod: String, recipientName: String, qrMediaAssetID: String) {
        self.paymentMethod = paymentMethod
        self.recipientName = recipientName
        self.qrMediaAssetID = qrMediaAssetID
    }
}

/// 创建木架提报请求输入。
///
/// 服务端按严格字段白名单解析：`remark` 与 `paymentRecipients` 为空时必须省略，
/// 且 CHENGXIN 不允许携带 `paymentRecipients`。
public struct PackagingCostCreateRequestInput: Sendable, Equatable {
    /// 货件标识。
    public let shipmentID: String
    /// 包装类型字典值。
    public let packagingType: String
    /// 包装厂商。
    public let packagingVendor: PackagingCostVendorValue
    /// 人民币金额（已规范为两位小数字符串）。
    public let amount: String
    /// 包装完成截图媒体资产标识。
    public let packagingImageMediaAssetID: String
    /// 报价截图媒体资产标识（必须与包装截图不同）。
    public let quotationImageMediaAssetID: String
    /// 备注（选填；nil 时不发送）。
    public let remark: String?
    /// OTHER 厂商收款方式（CHENGXIN 时为 nil 且不发送）。
    public let paymentRecipients: [PackagingCostRecipientInput]?

    /// 创建木架提报请求输入。
    public init(
        shipmentID: String,
        packagingType: String,
        packagingVendor: PackagingCostVendorValue,
        amount: String,
        packagingImageMediaAssetID: String,
        quotationImageMediaAssetID: String,
        remark: String? = nil,
        paymentRecipients: [PackagingCostRecipientInput]? = nil
    ) {
        self.shipmentID = shipmentID
        self.packagingType = packagingType
        self.packagingVendor = packagingVendor
        self.amount = amount
        self.packagingImageMediaAssetID = packagingImageMediaAssetID
        self.quotationImageMediaAssetID = quotationImageMediaAssetID
        self.remark = remark
        self.paymentRecipients = paymentRecipients
    }
}

/// 修改待付款木架提报金额请求输入。
public struct PackagingCostUpdateAmountInput: Sendable, Equatable {
    /// 新金额（两位小数字符串）。
    public let amount: String
    /// 客户端读取到的记录版本号，用于乐观锁校验。
    public let expectedVersion: Int

    /// 创建修改金额请求输入。
    public init(amount: String, expectedVersion: Int) {
        self.amount = amount
        self.expectedVersion = expectedVersion
    }
}

/// 发海快请求输入（渠道由服务端按货件目的地仓库决定）。
///
/// 顺联航仅需 `shipmentID`；优集需额外提供重量、运费、入仓单号与品名。
public struct SeaExpressDispatchRequestInput: Sendable, Equatable {
    /// 到仓货件标识。
    public let shipmentID: String
    /// 优集必填：出货重量（kg，最多两位小数正数）。
    public let grossWeightKg: String?
    /// 优集必填：运费（RMB，最多两位小数非负数）。
    public let freightAmountCny: String?
    /// 优集必填：入仓单号。
    public let warehouseReceiptReference: String?
    /// 优集必填：货物品名。
    public let goodsName: String?

    /// 创建发海快请求输入。
    public init(
        shipmentID: String,
        grossWeightKg: String? = nil,
        freightAmountCny: String? = nil,
        warehouseReceiptReference: String? = nil,
        goodsName: String? = nil
    ) {
        self.shipmentID = shipmentID
        self.grossWeightKg = grossWeightKg
        self.freightAmountCny = freightAmountCny
        self.warehouseReceiptReference = warehouseReceiptReference
        self.goodsName = goodsName
    }
}

/// 到仓货件写操作显式 JSON 请求构造器（木架提报、改金额、发海快）。
///
/// 写接口由服务端按严格字段白名单解析：未填写的可选键必须省略；木架提报必须携带
/// `Idempotency-Key`（UUID）并在结果未知重试时复用同一值；全部写请求携带 CSRF 标记头。
public enum PurchaseShipmentActionWriteRequest {
    /// 构造创建木架提报请求（POST；携带幂等键）。
    public static func makePackagingCreate(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        idempotencyKey: String,
        input: PackagingCostCreateRequestInput
    ) throws -> URLRequest {
        var body: [String: Any] = [
            "shipmentId": input.shipmentID,
            "packagingType": input.packagingType,
            "packagingVendor": input.packagingVendor.rawValue,
            "amount": input.amount,
            "packagingImageMediaAssetId": input.packagingImageMediaAssetID,
            "quotationImageMediaAssetId": input.quotationImageMediaAssetID,
        ]
        if let remark = input.remark, !remark.isEmpty {
            body["remark"] = remark
        }
        if input.packagingVendor == .other, let recipients = input.paymentRecipients, !recipients.isEmpty {
            body["paymentRecipients"] = recipients.map { recipient -> [String: Any] in
                [
                    "paymentMethod": recipient.paymentMethod,
                    "recipientName": recipient.recipientName,
                    "qrMediaAssetId": recipient.qrMediaAssetID,
                ]
            }
        }
        return try SalesOrderWriteRequest.make(
            method: "POST",
            path: "api/packaging-cost-requests",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            idempotencyKey: idempotencyKey,
            body: body
        )
    }

    /// 构造修改木架提报金额请求（PATCH `{id}/amount`）。
    public static func makePackagingUpdateAmount(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        requestID: String,
        input: PackagingCostUpdateAmountInput
    ) throws -> URLRequest {
        let body: [String: Any] = [
            "amount": input.amount,
            "expectedVersion": input.expectedVersion,
        ]
        return try SalesOrderWriteRequest.make(
            method: "PATCH",
            path: "api/packaging-cost-requests/\(requestID)/amount",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            body: body
        )
    }

    /// 构造发海快请求（POST `sea-express/dispatch`；按渠道严格省略未提供字段）。
    public static func makeSeaExpressDispatch(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        input: SeaExpressDispatchRequestInput
    ) throws -> URLRequest {
        var body: [String: Any] = ["shipmentId": input.shipmentID]
        if let grossWeightKg = input.grossWeightKg {
            body["grossWeightKg"] = grossWeightKg
        }
        if let freightAmountCny = input.freightAmountCny {
            body["freightAmountCny"] = freightAmountCny
        }
        if let warehouseReceiptReference = input.warehouseReceiptReference {
            body["warehouseReceiptReference"] = warehouseReceiptReference
        }
        if let goodsName = input.goodsName {
            body["goodsName"] = goodsName
        }
        return try SalesOrderWriteRequest.make(
            method: "POST",
            path: "api/sea-express/dispatch",
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            body: body
        )
    }
}

/// 木架提报截图上传请求构造器（`POST /api/packaging-cost-requests/images`）。
///
/// 与付款码上传共用单文件流式多段格式：`mediaType=IMAGE` 必须在 `file` part 之前，
/// 仅接受 JPEG/PNG/WebP 且不超过 10 MiB；真实内容与类型由服务端再次校验。
public enum PackagingCostImageUploadRequest {
    /// 单张图片上传字节上限（10 MiB）。
    public static let maxUploadBytes = SalesOrderDocumentUploadRequest.maxUploadBytes
    private static let allowedMimeTypes: Set<String> = ["image/jpeg", "image/png", "image/webp"]

    /// 构造 multipart 上传请求。
    public static func make(
        baseURL: URL,
        metadata: ClientMetadata,
        token: String,
        data: Data,
        fileName: String,
        mimeType: String,
        boundary: String = "QsPackagingCostImageBoundary-\(UUID().uuidString)"
    ) throws -> URLRequest {
        guard allowedMimeTypes.contains(mimeType), data.count <= maxUploadBytes else {
            throw NetworkError.invalidResponse(statusCode: 422)
        }
        let url = baseURL.appending(path: "api/packaging-cost-requests/images")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = multipartBody(
            data: data,
            fileName: fileName,
            mimeType: mimeType,
            boundary: boundary
        )
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("1", forHTTPHeaderField: "X-Qianshu-CSRF")
        request.setValue(metadata.clientVersion, forHTTPHeaderField: "X-Client-Version")
        request.setValue(metadata.platform, forHTTPHeaderField: "X-Client-Platform")
        request.setValue(metadata.contractVersion, forHTTPHeaderField: "X-Contract-Version")
        return request
    }

    static func multipartBody(
        data: Data,
        fileName: String,
        mimeType: String,
        boundary: String
    ) -> Data {
        var body = Data()
        body.reserveCapacity(data.count + 320)
        body.appendString("--\(boundary)\r\n")
        body.appendString("Content-Disposition: form-data; name=\"mediaType\"\r\n")
        body.appendString("Content-Type: text/plain; charset=utf-8\r\n\r\n")
        body.appendString("IMAGE\r\n")
        body.appendString("--\(boundary)\r\n")
        body.appendString("Content-Disposition: form-data; name=\"file\"; filename=\"\(sanitizeFileName(fileName))\"\r\n")
        body.appendString("Content-Type: \(mimeType)\r\n\r\n")
        body.append(data)
        body.appendString("\r\n--\(boundary)--\r\n")
        return body
    }

    private static func sanitizeFileName(_ value: String) -> String {
        let cleaned = value.unicodeScalars
            .filter { scalar in
                scalar.value >= 0x20
                    && scalar != "\""
                    && scalar != "\\"
                    && scalar != "/"
                    && scalar != "\r"
                    && scalar != "\n"
            }
            .map(String.init)
            .joined()
        let trimmed = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        return String((trimmed.isEmpty ? "packaging-cost-image.jpg" : trimmed).prefix(160))
    }
}

private extension Data {
    mutating func appendString(_ value: String) {
        append(contentsOf: value.utf8)
    }
}
