import Auth
import Foundation
import Networking

/// 货件写操作前置校验错误（如本地幂等键格式不合法），文案可直接展示。
public struct ShipmentActionValidationError: Error, Equatable, Sendable {
    /// 可直接展示的错误文案。
    public let message: String

    public init(_ message: String) {
        self.message = message
    }
}

/// 木架提报服务协议：货件上下文、包装类型字典、诚信木箱收款资料、截图/收款码上传、
/// 创建提报、修改待付款金额与收款码内容读取。
public protocol PackagingCostsServing: Sendable {
    /// 查询货件木架提报上下文与历史提报。
    func shipmentContext(shipmentID: String) async throws -> PackagingCostShipmentContext
    /// 查询包装类型选项（`warehouse.packaging_type`）。
    func packagingTypeOptions() async throws -> [PackagingTypeOption]
    /// 查询沙井·诚信木箱固定收款资料。
    func vendorProfile() async throws -> PackagingPaymentProfile
    /// 上传包装完成/报价截图并返回媒体资产标识。
    func uploadPackagingImage(data: Data, fileName: String, mimeType: String) async throws -> PackagingUploadedImage
    /// 上传 OTHER 厂商收款码并返回媒体资产标识。
    func uploadRecipientImage(data: Data, fileName: String, mimeType: String) async throws -> PackagingUploadedImage
    /// 创建木架提报（使用调用方冻结的幂等键与请求快照）。
    func createRequest(idempotencyKey: String, submission: PackagingCostSubmission) async throws -> PackagingCreatedRequest
    /// 修改待付款提报金额（乐观锁版本校验）。
    func updateAmount(requestID: String, amount: String, expectedVersion: Int) async throws -> PackagingRequestSummary
    /// 读取收款码图片二进制内容（用于诚信木箱收款码预览）。
    func recipientImageData(mediaAssetID: String) async throws -> Data
}

/// 木架提报服务实现：token 读取、DTO 映射与错误归一化。
public struct PackagingCostService: PackagingCostsServing, Sendable {
    private static let packagingTypeDictionaryCode = "warehouse.packaging_type"
    let api: any PurchaseShipmentActionsAPI
    let tokenStore: any TokenStoring

    public init(api: any PurchaseShipmentActionsAPI, tokenStore: any TokenStoring) {
        self.api = api
        self.tokenStore = tokenStore
    }

    public func shipmentContext(shipmentID: String) async throws -> PackagingCostShipmentContext {
        try await perform { token in
            let dto = try await api.packagingCostShipmentContext(token: token, shipmentID: shipmentID)
            return PackagingCostShipmentContext(
                shipmentID: dto.shipmentId,
                shipmentNo: dto.shipmentNo,
                shippingMarkText: dto.shippingMarkText,
                purchaseOrderNo: dto.purchaseOrderNo,
                salesOrderNo: dto.salesOrderNo,
                owner: dto.owner.map { Self.mapPerson($0.value1) },
                existingRequests: dto.existingRequests.map(Self.mapSummary),
                eligible: dto.eligible,
                unavailableReason: dto.unavailableReason.flatMap { payload in
                    PackagingUnavailableReason(rawValue: payload.rawValue)
                }
            )
        }
    }

    public func packagingTypeOptions() async throws -> [PackagingTypeOption] {
        try await perform { token in
            let response = try await api.packagingTypeCatalog(
                token: token,
                code: Self.packagingTypeDictionaryCode
            )
            let options = response.items.map {
                PackagingTypeOption(
                    value: $0.value,
                    label: $0.label,
                    isEnabled: $0.effectiveEnabled
                )
            }
            return PackagingCostLogic.packagingTypeOptions(from: options)
        }
    }

    public func vendorProfile() async throws -> PackagingPaymentProfile {
        try await perform { token in
            let dto = try await api.packagingPaymentProfile(token: token)
            return PackagingPaymentProfile(
                vendor: dto.vendor.rawValue,
                vendorName: dto.vendorName,
                version: Int(dto.version),
                accounts: dto.accounts.compactMap(Self.mapRecipientAccount)
            )
        }
    }

    public func uploadPackagingImage(
        data: Data,
        fileName: String,
        mimeType: String
    ) async throws -> PackagingUploadedImage {
        try await perform { token in
            let dto = try await api.uploadPackagingCostImage(
                token: token,
                data: data,
                fileName: fileName,
                mimeType: mimeType
            )
            return PackagingUploadedImage(
                mediaAssetID: dto.mediaAssetId,
                mimeType: dto.mimeType.rawValue,
                originalFilename: dto.originalFilename
            )
        }
    }

    public func uploadRecipientImage(
        data: Data,
        fileName: String,
        mimeType: String
    ) async throws -> PackagingUploadedImage {
        try await perform { token in
            let dto = try await api.uploadPaymentRecipientImage(
                token: token,
                data: data,
                fileName: fileName,
                mimeType: mimeType
            )
            return PackagingUploadedImage(
                mediaAssetID: dto.mediaAssetId,
                mimeType: dto.mimeType,
                originalFilename: dto.originalFilename
            )
        }
    }

    public func createRequest(
        idempotencyKey: String,
        submission: PackagingCostSubmission
    ) async throws -> PackagingCreatedRequest {
        guard Self.isLowercaseUUIDv4(idempotencyKey) else {
            throw ShipmentActionValidationError("幂等键无效，请重新打开表单")
        }
        let vendorValue: PackagingCostVendorValue = switch submission.packagingVendor {
        case .chengxin: .chengxin
        case .other: .other
        }
        let recipients: [PackagingCostRecipientInput]?
        switch submission.packagingVendor {
        case .chengxin:
            recipients = nil
        case .other:
            guard let items = submission.paymentRecipients, !items.isEmpty else {
                throw ShipmentActionValidationError("请填写收款人并上传至少一种收款码")
            }
            recipients = items.map {
                PackagingCostRecipientInput(
                    paymentMethod: $0.paymentMethod.rawValue,
                    recipientName: $0.recipientName,
                    qrMediaAssetID: $0.qrMediaAssetID
                )
            }
        }
        let input = PackagingCostCreateRequestInput(
            shipmentID: submission.shipmentID,
            packagingType: submission.packagingType,
            packagingVendor: vendorValue,
            amount: submission.amount,
            packagingImageMediaAssetID: submission.packagingImageMediaAssetID,
            quotationImageMediaAssetID: submission.quotationImageMediaAssetID,
            remark: submission.remark,
            paymentRecipients: recipients
        )
        return try await perform { token in
            let dto = try await api.createPackagingCostRequest(
                token: token,
                idempotencyKey: idempotencyKey,
                input: input
            )
            return Self.mapCreatedRequest(dto)
        }
    }

    public func updateAmount(
        requestID: String,
        amount: String,
        expectedVersion: Int
    ) async throws -> PackagingRequestSummary {
        try await perform { token in
            let dto = try await api.updatePackagingCostAmount(
                token: token,
                requestID: requestID,
                input: PackagingCostUpdateAmountInput(amount: amount, expectedVersion: expectedVersion)
            )
            return Self.mapSummary(dto)
        }
    }

    public func recipientImageData(mediaAssetID: String) async throws -> Data {
        try await perform { token in
            try await api.paymentRecipientImageData(token: token, mediaAssetID: mediaAssetID)
        }
    }

    // MARK: - DTO 映射

    private static func mapPerson(_ dto: Components.Schemas.PackagingCostPersonDto) -> PackagingPerson {
        PackagingPerson(id: dto.id, name: dto.name, avatarURL: dto.avatarUrl ?? "")
    }

    private static func mapRecipientAccount(
        _ dto: Components.Schemas.PaymentRecipientAccountDto
    ) -> PackagingRecipientAccount? {
        guard let method = PackagingRecipientMethod(rawValue: dto.paymentMethod.rawValue) else {
            return nil
        }
        return PackagingRecipientAccount(
            id: dto.id,
            paymentMethod: method,
            recipientName: dto.recipientName,
            qrMediaAssetID: dto.qrMediaAssetId,
            qrContentURL: dto.qrContentUrl
        )
    }

    private static func mapSummary(
        _ dto: Components.Schemas.PackagingCostRequestSummaryDto
    ) -> PackagingRequestSummary {
        PackagingRequestSummary(
            id: dto.id,
            version: Int(dto.version),
            packagingTypeName: dto.packagingTypeName,
            packagingVendor: PackagingCostVendor(rawValue: dto.packagingVendor.rawValue) ?? .other,
            amount: dto.amount,
            currencyCode: dto.currencyCode.rawValue,
            status: PackagingRequestStatus(rawValue: dto.status.rawValue) ?? .pendingPayment,
            submittedBy: mapPerson(dto.submittedBy),
            submittedAt: dto.submittedAt,
            paidBy: dto.paidBy.map { mapPerson($0.value1) },
            paidAt: dto.paidAt,
            remark: dto.remark
        )
    }

    private static func mapCreatedRequest(
        _ dto: Components.Schemas.PackagingCostRequestDto
    ) -> PackagingCreatedRequest {
        PackagingCreatedRequest(
            id: dto.id,
            shipmentID: dto.shipmentId,
            shipmentNo: dto.shipmentNo,
            shippingMarkText: dto.shippingMarkText,
            purchaseOrderNo: dto.purchaseOrderNo,
            salesOrderNo: dto.salesOrderNo,
            packagingTypeName: dto.packagingTypeName,
            packagingVendor: PackagingCostVendor(rawValue: dto.packagingVendor.rawValue) ?? .other,
            amount: dto.amount,
            currencyCode: dto.currencyCode.rawValue,
            status: PackagingRequestStatus(rawValue: dto.status.rawValue) ?? .pendingPayment,
            version: Int(dto.version)
        )
    }

    private static func isLowercaseUUIDv4(_ value: String) -> Bool {
        value.range(
            of: "^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$",
            options: .regularExpression
        ) != nil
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
        catch let error as ShipmentActionValidationError {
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
