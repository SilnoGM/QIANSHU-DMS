import Foundation
import Observation
import PurchaseShipments

/// 发海快抽屉模型：按目的地仓库解析渠道、摘要展示、优集必填校验与提交。
///
/// 顺联航只提交货件 ID；优集要求重量、运费、入仓单号与品名完整且格式合法。
/// 成功后关闭抽屉并刷新到仓货件列表，失败保留输入并展示服务端文案。
@MainActor
@Observable
final class SeaExpressDispatchModel {
    let shipment: ShipmentListItem
    let service: (any SeaExpressDispatchServing)?
    private let onUnauthorized: @MainActor () -> Void

    private(set) var grossWeightKg = ""
    private(set) var freightAmountCny = ""
    private(set) var warehouseReceiptReference = ""
    private(set) var goodsName = ""
    private(set) var isSubmitting = false
    private(set) var errorMessage: String?
    private(set) var completionMessage: String?

    init(
        shipment: ShipmentListItem,
        service: (any SeaExpressDispatchServing)?,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.shipment = shipment
        self.service = service
        self.onUnauthorized = onUnauthorized
    }

    /// 按目的地仓库解析出的渠道。
    var vendor: SeaExpressVendor? {
        SeaExpressDispatchLogic.resolveVendor(
            destinationWarehouseValue: shipment.destinationWarehouseValue
        )
    }

    /// 是否优集渠道（需填写四项补充信息）。
    var isYouji: Bool {
        vendor == .youji
    }

    /// 抽屉标题。
    var title: String {
        vendor?.dispatchTitle ?? "发海快"
    }

    /// 抽屉副标题/提示。
    var subtitle: String {
        vendor?.dispatchHint ?? "该目的地仓库不支持发海快"
    }

    /// 货件摘要字段。
    var summaryFields: [SeaExpressSummaryField] {
        SeaExpressDispatchLogic.summaryFields(for: shipment)
    }

    /// 提交按钮是否可点击。
    var canSubmit: Bool {
        !isSubmitting && vendor != nil
    }

    /// 更新出货重量。
    func updateGrossWeightKg(_ value: String) {
        guard !isSubmitting else { return }
        grossWeightKg = value
        errorMessage = nil
    }

    /// 更新运费。
    func updateFreightAmountCny(_ value: String) {
        guard !isSubmitting else { return }
        freightAmountCny = value
        errorMessage = nil
    }

    /// 更新入仓单号。
    func updateWarehouseReceiptReference(_ value: String) {
        guard !isSubmitting else { return }
        warehouseReceiptReference = value
        errorMessage = nil
    }

    /// 更新货物品名。
    func updateGoodsName(_ value: String) {
        guard !isSubmitting else { return }
        goodsName = value
        errorMessage = nil
    }

    /// 提交发海快。
    func submit() async {
        guard !isSubmitting else { return }
        guard let vendor else {
            errorMessage = "该目的地仓库不支持发海快"
            return
        }
        if let validation = SeaExpressDispatchLogic.validateDispatch(
            vendor: vendor,
            grossWeightKg: grossWeightKg,
            freightAmountCny: freightAmountCny,
            warehouseReceiptReference: warehouseReceiptReference,
            goodsName: goodsName
        ) {
            errorMessage = validation.message
            return
        }
        guard let service else {
            errorMessage = ShipmentError.notConfigured.userMessage
            return
        }
        let submission = SeaExpressDispatchLogic.makeSubmission(
            shipmentID: shipment.id,
            vendor: vendor,
            grossWeightKg: grossWeightKg,
            freightAmountCny: freightAmountCny,
            warehouseReceiptReference: warehouseReceiptReference,
            goodsName: goodsName
        )
        isSubmitting = true
        errorMessage = nil
        do {
            _ = try await service.dispatch(submission)
            isSubmitting = false
            completionMessage = vendor.successMessage
        }
        catch is CancellationError {
            isSubmitting = false
        }
        catch {
            isSubmitting = false
            if let shipmentError = error as? ShipmentError, shipmentError.isUnauthorized {
                onUnauthorized()
                return
            }
            if let shipmentError = error as? ShipmentError {
                errorMessage = shipmentError.userMessage
            }
            else {
                errorMessage = "操作失败，请重试"
            }
        }
    }
}
