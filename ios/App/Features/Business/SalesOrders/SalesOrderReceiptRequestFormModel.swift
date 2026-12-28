import Foundation
import Observation
import SalesOrders
import UIKit

/// 表外收款申请表单模型：字典加载、凭证上传、校验、幂等冻结与提交。
///
/// 首次提交时冻结 payload 与 `Idempotency-Key`；网络结果未知时保留原快照供用户显式重试同一提交，
/// 只有确定失败（422/409 等）或成功后才会丢弃旧键；401 交给会话失效处理。
@MainActor
@Observable
final class SalesOrderReceiptRequestFormModel {
    enum Field: Hashable {
        case paymentType
        case amount
        case receivedAt
        case paymentMethod
        case remark
        case voucher
    }

    let orderID: String
    let detail: SalesOrderDetail
    let availableAmount: String?
    let service: (any SalesOrdersServing)?
    private let onUnauthorized: @MainActor () -> Void

    var paymentType: SalesOrderPaymentType?
    var amount = ""
    var receivedAt = Date()
    var paymentMethod = ""
    var remark = ""

    private(set) var paymentMethods: [SalesOrderPaymentMethodOption] = []
    private(set) var isLoadingMethods = false
    private(set) var methodsErrorMessage: String?
    private(set) var preparedImage: SalesOrderPreparedImage?
    private(set) var uploadedVoucher: SalesOrderTemporaryDocument?
    private(set) var isUploadingVoucher = false
    private(set) var fieldErrors: [Field: String] = [:]
    private(set) var errorMessage: String?
    private(set) var isSubmitting = false
    private(set) var isOutcomeUnknown = false

    private var frozenSubmission: (key: String, input: SalesOrderReceiptRequestSubmission)?
    private var hasLoadedMethods = false

    init(
        detail: SalesOrderDetail,
        availableAmount: String?,
        service: (any SalesOrdersServing)?,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.orderID = detail.id
        self.detail = detail
        self.availableAmount = availableAmount
        self.service = service
        self.onUnauthorized = onUnauthorized
    }

    /// 当前是否已冻结待重试的原提交；冻结期间表单只读。
    var isLockedForUnknownResult: Bool {
        frozenSubmission != nil
    }

    /// 是否允许发起提交（未传凭证时点击提交会展示字段错误）。
    var canSubmit: Bool {
        !isSubmitting && (isLockedForUnknownResult || !isUploadingVoucher)
    }

    /// 提交按钮文案：结果未知时提示重试同一提交。
    var submitTitle: String {
        isOutcomeUnknown ? "重试原提交" : "提交收款申请"
    }

    /// 可用的收款方式选项（仅生效启用项）。
    var enabledPaymentMethods: [SalesOrderPaymentMethodOption] {
        paymentMethods.filter(\.isEnabled)
    }

    /// 当前选中的收款方式展示名。
    var selectedPaymentMethodLabel: String? {
        enabledPaymentMethods.first { $0.value == paymentMethod }?.label
    }

    /// 加载 `payment.method` 字典；失败允许内联重试。
    func loadPaymentMethodsIfNeeded(force: Bool = false) async {
        guard !isLoadingMethods, !isLockedForUnknownResult else {
            return
        }
        if hasLoadedMethods, !force {
            return
        }
        guard let service else {
            methodsErrorMessage = SalesOrderError.notConfigured.userMessage
            return
        }
        isLoadingMethods = true
        methodsErrorMessage = nil
        defer {
            isLoadingMethods = false
        }
        do {
            let options = try await service.paymentMethodOptions()
            paymentMethods = options
            hasLoadedMethods = true
            if let selected = options.first(where: { $0.value == paymentMethod }), !selected.isEnabled {
                paymentMethod = ""
            }
        }
        catch let error as SalesOrderError {
            if error.isUnauthorized {
                onUnauthorized()
                return
            }
            methodsErrorMessage = error.userMessage
        }
        catch is CancellationError {
            return
        }
        catch {
            methodsErrorMessage = "收款方式加载失败，请重试"
        }
    }

    /// 清除字段错误（用户修改对应字段时调用）。
    func clearError(_ field: Field) {
        fieldErrors.removeValue(forKey: field)
        if field == .voucher {
            errorMessage = nil
        }
    }

    /// 写入图片读取/校验错误。
    func setVoucherError(_ message: String) {
        fieldErrors[.voucher] = message
    }

    /// 准备并上传收款凭证图片；成功后才替换当前凭证。
    func uploadVoucher(data: Data) async {
        guard !isUploadingVoucher, !isLockedForUnknownResult else {
            return
        }
        guard let service else {
            fieldErrors[.voucher] = SalesOrderError.notConfigured.userMessage
            return
        }
        let prepared: SalesOrderPreparedImage
        do {
            prepared = try SalesOrderImagePreparation.prepare(data)
        }
        catch let error as SalesOrderImagePreparationError {
            fieldErrors[.voucher] = error.message
            return
        }
        catch {
            fieldErrors[.voucher] = "所选图片无法读取，请重试"
            return
        }
        isUploadingVoucher = true
        fieldErrors.removeValue(forKey: .voucher)
        defer {
            isUploadingVoucher = false
        }
        do {
            let document = try await service.uploadTemporaryDocument(
                purpose: .paymentVoucher,
                data: prepared.data,
                fileName: prepared.fileName,
                mimeType: prepared.mimeType
            )
            preparedImage = prepared
            uploadedVoucher = document
        }
        catch let error as SalesOrderError {
            if error.isUnauthorized {
                onUnauthorized()
                return
            }
            fieldErrors[.voucher] = error.userMessage
        }
        catch is CancellationError {
            return
        }
        catch {
            fieldErrors[.voucher] = "凭证上传失败，请重试"
        }
    }

    /// 移除当前凭证，允许重新选图。
    func removeVoucher() {
        guard !isUploadingVoucher, !isLockedForUnknownResult else {
            return
        }
        preparedImage = nil
        uploadedVoucher = nil
        fieldErrors.removeValue(forKey: .voucher)
    }

    /// 校验并提交；成功返回新建收款申请，失败写入字段/横幅错误。
    @discardableResult
    func submit() async -> SalesReceiptRequest? {
        guard !isSubmitting else {
            return nil
        }
        if frozenSubmission == nil {
            guard let input = validatedSubmission() else {
                return nil
            }
            frozenSubmission = (SalesOrderActionLogic.newIdempotencyKey(), input)
        }
        guard let frozen = frozenSubmission else {
            return nil
        }
        guard let service else {
            errorMessage = SalesOrderError.notConfigured.userMessage
            return nil
        }
        isSubmitting = true
        errorMessage = nil
        isOutcomeUnknown = false
        defer {
            isSubmitting = false
        }
        do {
            let request = try await service.submitReceiptRequest(
                orderID: orderID,
                idempotencyKey: frozen.key,
                input: frozen.input
            )
            frozenSubmission = nil
            return request
        }
        catch let error as SalesOrderError {
            if error.isUnauthorized {
                onUnauthorized()
                return nil
            }
            if error.isOutcomeUnknown {
                isOutcomeUnknown = true
                errorMessage = "提交结果未知，请重试同一提交，或关闭后刷新订单确认。"
            }
            else {
                frozenSubmission = nil
                errorMessage = error.userMessage
                if let response = error.apiError, response.code == "SALES_RECEIPT_AMOUNT_EXCEEDS_AVAILABLE" {
                    fieldErrors[.amount] = response.message
                }
            }
            return nil
        }
        catch is CancellationError {
            return nil
        }
        catch {
            isOutcomeUnknown = true
            errorMessage = "提交结果未知，请重试同一提交，或关闭后刷新订单确认。"
            return nil
        }
    }

    private func validatedSubmission() -> SalesOrderReceiptRequestSubmission? {
        var errors: [Field: String] = [:]

        let selectedType = paymentType
        if selectedType == nil || !SalesOrderPaymentType.receiptRequestOptions.contains(selectedType!) {
            errors[.paymentType] = "请选择收款类型"
        }

        let normalizedAmount = SalesOrderActionLogic.normalizedPositiveAmount(amount)
        if normalizedAmount == nil {
            errors[.amount] = amount.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "请输入收款金额"
                : "请输入大于 0 且最多两位小数的金额"
        }
        else if
            let normalizedAmount,
            let availableAmount,
            let available = SalesOrdersFormatting.parseDecimal(availableAmount),
            let value = SalesOrdersFormatting.parseDecimal(normalizedAmount),
            value > available
        {
            errors[.amount] = "金额不能超过当前可收金额 \(SalesOrdersFormatting.formatAmount(availableAmount))"
        }

        if !SalesOrderActionLogic.isValidReceivedAt(receivedAt) {
            errors[.receivedAt] = "收款时间不能晚于当前时间"
        }

        let normalizedMethod = SalesOrderActionLogic.normalizedPaymentMethod(paymentMethod)
        if normalizedMethod == nil {
            errors[.paymentMethod] = paymentMethod.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "请选择收款方式"
                : "收款方式最多 64 个字符"
        }

        if SalesOrderActionLogic.isRemarkTooLong(remark) {
            errors[.remark] = "备注最多 500 个字符"
        }

        if uploadedVoucher == nil {
            errors[.voucher] = "请上传收款凭证图片"
        }

        fieldErrors = errors
        guard
            errors.isEmpty,
            let selectedType,
            let normalizedAmount,
            let normalizedMethod,
            let voucher = uploadedVoucher
        else {
            return nil
        }
        return SalesOrderReceiptRequestSubmission(
            paymentType: selectedType,
            amount: normalizedAmount,
            receivedAt: receivedAt,
            paymentMethod: normalizedMethod,
            remark: SalesOrderActionLogic.normalizedOptionalRemark(remark),
            voucherMediaAssetID: voucher.mediaAssetID
        )
    }
}
