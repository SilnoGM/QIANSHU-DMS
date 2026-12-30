import Auth
import Foundation
import Networking

/// 木架付款只读服务协议：分页列表（含状态计数）与凭证图片内容读取。
public protocol PackagingPaymentsServing: Sendable {
    /// 分页查询木架付款列表。
    func list(query: PackagingPaymentQuery) async throws -> PackagingPaymentPage
    /// 读取指定提报的凭证图片内容。
    func requestImageData(requestID: String, kind: PackagingProofKind) async throws -> Data
}

/// 木架付款服务实现：token 读取、DTO 映射与错误归一化。
public struct PackagingPaymentService: PackagingPaymentsServing, Sendable {
    let api: any PackagingPaymentsAPI
    let tokenStore: any TokenStoring

    public init(api: any PackagingPaymentsAPI, tokenStore: any TokenStoring) {
        self.api = api
        self.tokenStore = tokenStore
    }

    public func list(query: PackagingPaymentQuery) async throws -> PackagingPaymentPage {
        let trimmedKeyword = query.keyword?.trimmingCharacters(in: .whitespacesAndNewlines)
        let keyword = trimmedKeyword?.isEmpty == false ? trimmedKeyword : nil
        let status = query.status.status.map { value -> PackagingPaymentStatusValue in
            switch value {
            case .pendingPayment: .pendingPayment
            case .paid: .paid
            case .cancelled: .cancelled
            }
        }
        return try await perform { token in
            let response = try await api.listPackagingCosts(
                token: token,
                page: query.page,
                pageSize: query.pageSize,
                status: status,
                keyword: keyword
            )
            return PackagingPaymentPage(
                items: response.items.map(Self.mapRecord),
                page: Int(response.page),
                pageSize: Int(response.pageSize),
                total: Int(response.total),
                statusCounts: PackagingPaymentStatusCounts(
                    pendingPayment: Int(response.statusCounts.pendingPayment),
                    paid: Int(response.statusCounts.paid),
                    cancelled: Int(response.statusCounts.cancelled)
                )
            )
        }
    }

    public func requestImageData(requestID: String, kind: PackagingProofKind) async throws -> Data {
        let imageKind: PackagingPaymentImageKindValue = switch kind {
        case .packaging: .packaging
        case .quotation: .quotation
        case .payment: .payment
        }
        return try await perform { token in
            try await api.packagingCostImageData(
                token: token,
                requestID: requestID,
                kind: imageKind
            )
        }
    }

    // MARK: - DTO 映射

    private static func mapPerson(_ dto: Components.Schemas.PackagingCostPersonDto) -> PackagingPerson {
        PackagingPerson(id: dto.id, name: dto.name, avatarURL: dto.avatarUrl ?? "")
    }

    private static func mapImage(_ dto: Components.Schemas.PackagingCostImageDto) -> PackagingProofImage {
        PackagingProofImage(
            mediaAssetID: dto.mediaAssetId,
            mimeType: dto.mimeType.rawValue,
            originalFilename: dto.originalFilename
        )
    }

    private static func mapRecord(
        _ dto: Components.Schemas.PackagingCostRequestDto
    ) -> PackagingPaymentRecord {
        let paymentReceipt: PackagingPaymentReceipt? = dto.paymentReceipt.map { payload in
            let receipt = payload.value1
            return PackagingPaymentReceipt(
                voucher: receipt.voucher.map { mapImage($0.value1) },
                remark: receipt.remark
            )
        }
        return PackagingPaymentRecord(
            id: dto.id,
            shipmentID: dto.shipmentId,
            shipmentNo: dto.shipmentNo,
            shippingMarkText: dto.shippingMarkText,
            purchaseOrderNo: dto.purchaseOrderNo,
            salesOrderNo: dto.salesOrderNo,
            owner: mapPerson(dto.owner),
            packagingTypeName: dto.packagingTypeName,
            packagingVendor: PackagingCostVendor(rawValue: dto.packagingVendor.rawValue) ?? .other,
            amount: dto.amount,
            currencyCode: dto.currencyCode.rawValue,
            remark: dto.remark,
            status: PackagingRequestStatus(rawValue: dto.status.rawValue) ?? .pendingPayment,
            submittedBy: mapPerson(dto.submittedBy),
            submittedAt: dto.submittedAt,
            paidBy: dto.paidBy.map { mapPerson($0.value1) },
            paidAt: dto.paidAt,
            version: Int(dto.version),
            packagingImage: mapImage(dto.packagingImage),
            quotationImage: mapImage(dto.quotationImage),
            paymentReceipt: paymentReceipt
        )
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
