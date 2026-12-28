import Foundation
import Observation
import SalesOrders
import SwiftUI
import UIKit

/// 新增采购明细草稿（绑定来源销售订单行）。
struct SalesOrderPurchaseLineDraft: Identifiable, Equatable {
    let id: String
    let sourceLine: SalesOrderPurchaseSourceLine
    var name: String
    var description: String
    var price: String
    var quantity: String
}

/// 自定义采购收款账户草稿。
struct SalesOrderPaymentAccountDraft: Identifiable, Equatable {
    let id: UUID
    var method: SalesOrderPaymentRecipientMethod
    var recipientName: String
    var qrMediaAssetID: String?
    var qrPreviewData: Data?
    var bankName: String
    var bankAccount: String
    var bankBranch: String
    var isUploadingQR: Bool
    var qrError: String?

    init(method: SalesOrderPaymentRecipientMethod = .alipay) {
        self.id = UUID()
        self.method = method
        self.recipientName = ""
        self.qrMediaAssetID = nil
        self.qrPreviewData = nil
        self.bankName = ""
        self.bankAccount = ""
        self.bankBranch = ""
        self.isUploadingQR = false
        self.qrError = nil
    }

    var submission: SalesOrderPaymentRecipientAccountSubmission {
        switch method {
        case .alipay, .wechat:
            return SalesOrderPaymentRecipientAccountSubmission(
                paymentMethod: method,
                recipientName: recipientName,
                qrMediaAssetID: qrMediaAssetID
            )
        case .bankTransfer:
            return SalesOrderPaymentRecipientAccountSubmission(
                paymentMethod: .bankTransfer,
                recipientName: recipientName,
                bankName: bankName,
                bankAccount: bankAccount,
                bankBranch: bankBranch
            )
        }
    }
}

/// 新增采购表单模型：加载待采购产品/供应商、按模式与供应商加载来源行、冻结幂等键并提交创建。
@MainActor
@Observable
final class SalesOrderNewPurchaseModel {
    let detail: SalesOrderDetail
    let service: (any SalesOrdersPhase4Serving)?
    private let onUnauthorized: @MainActor () -> Void
    private let onCompleted: (String) -> Void
    private let onRefreshRequested: @MainActor () async -> Void

    private(set) var pendingProducts: [SalesOrderPendingPurchaseProduct] = []
    private(set) var suppliers: [SalesOrderWarehouseOption] = []
    private(set) var isLoadingInitial = true
    private(set) var initialErrorMessage: String?
    private(set) var lineErrorMessage: String?
    private(set) var isLoadingLines = false
    private(set) var resolution: SalesOrderShippingMarkResolution?
    private(set) var referencePrices: [String: String] = [:]
    private(set) var lines: [SalesOrderPurchaseLineDraft] = []
    private(set) var accounts: [SalesOrderPaymentAccountDraft] = [SalesOrderPaymentAccountDraft()]
    private(set) var errorMessage: String?
    private(set) var isSubmitting = false
    private(set) var isOutcomeUnknown = false
    private(set) var completedOrderNo: String?

    var productMode: SalesOrderPurchaseProductMode = .catalog
    var supplierValue: String?
    var customSupplierName = ""
    var orderDate = SalesOrderEditingSupport.businessToday()
    var depositDueInput = "0.00"
    var remark = ""

    private var idempotencyKey: String?
    private var partKey = UUID().uuidString.lowercased()
    private var lineLoadGeneration = 0
    private var hasLoadedInitial = false

    init(
        detail: SalesOrderDetail,
        service: (any SalesOrdersPhase4Serving)?,
        onUnauthorized: @escaping @MainActor () -> Void,
        onCompleted: @escaping (String) -> Void,
        onRefreshRequested: @escaping @MainActor () async -> Void
    ) {
        self.detail = detail
        self.service = service
        self.onUnauthorized = onUnauthorized
        self.onCompleted = onCompleted
        self.onRefreshRequested = onRefreshRequested
    }

    /// 加载初始数据：待采购产品与供应商字典；默认模式按待采购产品类型推断。
    func loadInitialIfNeeded() async {
        guard !hasLoadedInitial else { return }
        hasLoadedInitial = true
        await loadInitial()
    }

    /// 重新加载初始数据（用于错误重试）。
    func loadInitial() async {
        guard let service else {
            isLoadingInitial = false
            initialErrorMessage = SalesOrderError.notConfigured.userMessage
            return
        }
        isLoadingInitial = true
        initialErrorMessage = nil
        do {
            let products = try await service.pendingPurchaseProducts(orderID: detail.id)
            let supplierOptions = try await service.dictionaryOptions(code: "service_provider.supplier")
            pendingProducts = products
            suppliers = supplierOptions.filter(\.isEnabled)
            if products.contains(where: { $0.lineType == .catalog }) {
                productMode = .catalog
            }
            else if products.contains(where: { $0.lineType == .custom }) {
                productMode = .custom
            }
            isLoadingInitial = false
            if productMode == .custom {
                await reloadLines()
            }
        }
        catch is CancellationError {
            return
        }
        catch {
            isLoadingInitial = false
            if SalesOrderPhase4ErrorMapper.isUnauthorized(error) {
                onUnauthorized()
                return
            }
            initialErrorMessage = SalesOrderPhase4ErrorMapper.message(for: error, fallback: "待采购数据加载失败，请重试")
        }
    }

    /// 当前供应商展示名称。
    var selectedSupplierLabel: String? {
        guard let supplierValue else { return nil }
        return suppliers.first { $0.value == supplierValue }?.label ?? supplierValue
    }

    /// 采购总价（明细单价 × 数量精确求和；输入不合法返回 nil）。
    var totalAmount: SalesOrderAmount? {
        var total = SalesOrderAmount.zero
        guard !lines.isEmpty else { return nil }
        for line in lines {
            guard let amount = SalesOrderAmount(line.price.trimmingCharacters(in: .whitespacesAndNewlines)),
                  let quantity = SalesOrderEditingSupport.positiveQuantity(line.quantity)
            else {
                return nil
            }
            total = total + amount.multiplied(by: quantity)
        }
        return total
    }

    /// 采购总价规范化文本。
    var totalString: String? {
        guard let total = totalAmount, !total.isNegative else { return nil }
        return total.canonicalString
    }

    /// 尾款（总价减定金；任一非法返回 nil）。
    var balanceString: String? {
        guard let total = totalAmount,
              let deposit = SalesOrderAmount(depositDueInput.trimmingCharacters(in: .whitespacesAndNewlines)),
              !deposit.isNegative,
              deposit <= total
        else {
            return nil
        }
        return (total - deposit).canonicalString
    }

    /// 选择产品模式：清空旧来源行与唛头预检；产品库需等待选择供应商。
    func selectProductMode(_ mode: SalesOrderPurchaseProductMode) async {
        guard !isSubmitting, !isOutcomeUnknown, mode != productMode else { return }
        productMode = mode
        errorMessage = nil
        lineErrorMessage = nil
        resolution = nil
        lines = []
        referencePrices = [:]
        if mode == .custom {
            await reloadLines()
        }
        else if supplierValue != nil {
            await reloadLines()
        }
    }

    /// 选择供应商（产品库模式）：清空旧行并重新加载来源行与唛头预检。
    func selectSupplier(_ value: String?) async {
        guard !isSubmitting, !isOutcomeUnknown else { return }
        supplierValue = value
        errorMessage = nil
        lineErrorMessage = nil
        resolution = nil
        lines = []
        referencePrices = [:]
        if value != nil {
            await reloadLines()
        }
    }

    /// 重新加载来源行与唛头预检；`preserveDrafts` 用于冲突刷新时尽量保留用户已填价格与说明。
    func reloadLines(preserveDrafts: Bool = false) async {
        guard let service else {
            lineErrorMessage = SalesOrderError.notConfigured.userMessage
            return
        }
        guard productMode == .custom || supplierValue != nil else {
            lines = []
            await loadResolutionOnlyIfNeeded()
            return
        }
        lineLoadGeneration += 1
        let generation = lineLoadGeneration
        isLoadingLines = true
        lineErrorMessage = nil
        let oldDrafts = Dictionary(uniqueKeysWithValues: lines.map { ($0.id, $0) })
        do {
            async let resolutionTask = service.shippingMarkResolution(
                productMode: productMode,
                supplierValue: productMode == .catalog ? supplierValue : nil
            )
            async let sourceLinesTask = service.sourceSalesOrderLines(
                orderID: detail.id,
                productMode: productMode,
                supplierValue: productMode == .catalog ? supplierValue : nil
            )
            let resolvedMark = try await resolutionTask
            let sourceLines = try await sourceLinesTask
            guard generation == lineLoadGeneration else { return }
            resolution = resolvedMark
            var prices: [String: String] = [:]
            if productMode == .catalog, let supplierValue {
                let options = try? await service.purchaseProductOptions(supplierValue: supplierValue)
                for option in options ?? [] {
                    prices[option.id] = option.referencePurchaseUnitPriceAmount
                }
            }
            guard generation == lineLoadGeneration else { return }
            referencePrices = prices
            let drafts = sourceLines
                .filter { $0.remainingQuantity > 0 }
                .map { source -> SalesOrderPurchaseLineDraft in
                    let previous = preserveDrafts ? oldDrafts[source.id] : nil
                    let defaultPrice: String
                    if source.lineType == .catalog {
                        defaultPrice = source.productID.flatMap { prices[$0] } ?? "0.00"
                    }
                    else {
                        defaultPrice = ""
                    }
                    return SalesOrderPurchaseLineDraft(
                        id: source.id,
                        sourceLine: source,
                        name: previous?.name ?? source.productName,
                        description: previous?.description ?? (source.description ?? ""),
                        price: previous?.price ?? defaultPrice,
                        quantity: previous?.quantity ?? "\(source.remainingQuantity)"
                    )
                }
            lines = drafts
            if drafts.isEmpty {
                lineErrorMessage = "当前条件下没有待采购明细，请调整供应商或产品模式"
            }
            isLoadingLines = false
        }
        catch is CancellationError {
            return
        }
        catch {
            guard generation == lineLoadGeneration else { return }
            isLoadingLines = false
            if SalesOrderPhase4ErrorMapper.isUnauthorized(error) {
                onUnauthorized()
                return
            }
            lineErrorMessage = SalesOrderPhase4ErrorMapper.message(for: error, fallback: "待采购明细加载失败，请重试")
        }
    }

    /// 仅刷新唛头预检（自定义模式）。产品库在加载来源行时一并请求。
    private func loadResolutionOnlyIfNeeded() async {
        guard let service else { return }
        do {
            let result = try await service.shippingMarkResolution(productMode: productMode, supplierValue: nil)
            resolution = result
        }
        catch is CancellationError {
            return
        }
        catch {
            if SalesOrderPhase4ErrorMapper.isUnauthorized(error) {
                onUnauthorized()
                return
            }
            lineErrorMessage = SalesOrderPhase4ErrorMapper.message(for: error, fallback: "唛头规则预检失败，请重试")
        }
    }

    // MARK: - 明细绑定

    func updateLine(id: String, transform: (inout SalesOrderPurchaseLineDraft) -> Void) {
        guard let index = lines.firstIndex(where: { $0.id == id }) else { return }
        transform(&lines[index])
        errorMessage = nil
    }

    func bindingForLine(id: String) -> Binding<SalesOrderPurchaseLineDraft>? {
        guard let index = lines.firstIndex(where: { $0.id == id }) else { return nil }
        return Binding(
            get: { self.lines[index] },
            set: { newValue in
                guard self.lines.indices.contains(index) else { return }
                self.lines[index] = newValue
                self.errorMessage = nil
            }
        )
    }

    // MARK: - 收款账户

    var canAddAccount: Bool {
        accounts.count < 3 && !isSubmitting && !isOutcomeUnknown
    }

    func addAccount() {
        guard canAddAccount else { return }
        let unused = SalesOrderPaymentRecipientMethod.allCases.first { method in
            !accounts.contains(where: { $0.method == method })
        } ?? .alipay
        accounts.append(SalesOrderPaymentAccountDraft(method: unused))
    }

    func removeAccount(id: UUID) {
        guard !isSubmitting, !isOutcomeUnknown else { return }
        guard accounts.count > 1 else { return }
        accounts.removeAll { $0.id == id }
        errorMessage = nil
    }

    func updateAccount(id: UUID, transform: (inout SalesOrderPaymentAccountDraft) -> Void) {
        guard let index = accounts.firstIndex(where: { $0.id == id }) else { return }
        transform(&accounts[index])
        errorMessage = nil
    }

    func changeAccountMethod(id: UUID, method: SalesOrderPaymentRecipientMethod) {
        updateAccount(id: id) { draft in
            guard draft.method != method else { return }
            draft.method = method
            draft.qrMediaAssetID = nil
            draft.qrPreviewData = nil
            draft.qrError = nil
            draft.bankName = ""
            draft.bankAccount = ""
            draft.bankBranch = ""
        }
    }

    /// 上传收款码：准备图片（HEIC 转 JPEG/压缩）后上传获取媒体资产 ID。
    func uploadQR(accountID: UUID, data: Data) async {
        guard !isSubmitting, !isOutcomeUnknown, let service else {
            if service == nil {
                updateAccount(id: accountID) { $0.qrError = SalesOrderError.notConfigured.userMessage }
            }
            return
        }
        guard accounts.contains(where: { $0.id == accountID }) else { return }
        let prepared: SalesOrderPreparedImage
        do {
            prepared = try SalesOrderImagePreparation.prepare(data)
        }
        catch let error as SalesOrderImagePreparationError {
            updateAccount(id: accountID) { $0.qrError = error.message }
            return
        }
        catch {
            updateAccount(id: accountID) { $0.qrError = "所选图片无法读取，请重试" }
            return
        }
        updateAccount(id: accountID) { draft in
            draft.isUploadingQR = true
            draft.qrError = nil
        }
        defer {
            if let idx = accounts.firstIndex(where: { $0.id == accountID }) {
                accounts[idx].isUploadingQR = false
            }
        }
        do {
            let uploaded = try await service.uploadPaymentRecipientImage(
                data: prepared.data,
                fileName: prepared.fileName,
                mimeType: prepared.mimeType
            )
            guard let idx = accounts.firstIndex(where: { $0.id == accountID }) else { return }
            accounts[idx].qrMediaAssetID = uploaded.mediaAssetID
            accounts[idx].qrPreviewData = prepared.data
            accounts[idx].qrError = nil
        }
        catch is CancellationError {
            return
        }
        catch {
            if SalesOrderPhase4ErrorMapper.isUnauthorized(error) {
                onUnauthorized()
                return
            }
            updateAccount(id: accountID) {
                $0.qrError = SalesOrderPhase4ErrorMapper.message(for: error, fallback: "收款码上传失败，请重试")
            }
        }
    }

    // MARK: - 提交

    func submit() async {
        guard !isSubmitting, !isOutcomeUnknown else { return }
        guard let service else {
            errorMessage = SalesOrderError.notConfigured.userMessage
            return
        }
        errorMessage = nil
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            let lineInputs = lines.map { draft in
                SalesOrderNewPurchaseLineBuildInput(
                    sourceLine: draft.sourceLine,
                    name: draft.name,
                    description: draft.description,
                    price: draft.price,
                    quantity: draft.quantity
                )
            }
            let submission = try SalesOrderPhase4Logic.makePurchaseOrderSubmission(
                salesOrderID: detail.id,
                productMode: productMode,
                supplierValue: supplierValue ?? "",
                customSupplierName: customSupplierName,
                paymentAccounts: productMode == .custom ? accounts.map(\.submission) : [],
                orderDate: orderDate,
                resolutionToken: resolution?.resolutionToken,
                lines: lineInputs,
                depositDueAmount: depositDueInput,
                remark: remark,
                partKey: partKey
            )
            let key = idempotencyKey ?? SalesOrderActionLogic.newIdempotencyKey()
            idempotencyKey = key
            let created = try await service.createPurchaseOrder(
                idempotencyKey: key,
                submission: submission
            )
            onCompleted("采购单 \(created.orderNo) 已创建")
            completedOrderNo = created.orderNo
        }
        catch is CancellationError {
            return
        }
        catch {
            if SalesOrderPhase4ErrorMapper.isUnauthorized(error) {
                onUnauthorized()
                return
            }
            if SalesOrderPhase4ErrorMapper.isOutcomeUnknown(error) {
                isOutcomeUnknown = true
                errorMessage = "采购单创建结果未知，请关闭后刷新订单确认状态，不要重复提交。"
                await onRefreshRequested()
            }
            else {
                // 明确失败（4xx/业务校验）说明服务端未创建采购单：清空幂等键与货件 key，
                // 允许用户修正表单后以新快照重新提交，避免原 key 与新载荷指纹不一致。
                idempotencyKey = nil
                partKey = UUID().uuidString.lowercased()
                errorMessage = SalesOrderPhase4ErrorMapper.message(for: error, fallback: "新增采购失败，请稍后重试")
                if SalesOrderPhase4ErrorMapper.isConflict(error) || (error as? SalesOrderError)?.apiError?.statusCode == 422 {
                    await reloadLines(preserveDrafts: true)
                }
            }
        }
    }
}
