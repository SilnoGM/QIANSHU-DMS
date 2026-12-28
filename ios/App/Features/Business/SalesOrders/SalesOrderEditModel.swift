import Foundation
import Networking
import Observation
import SalesOrders

/// 改单页签。
enum SalesOrderEditTab: String, CaseIterable, Identifiable {
    case info
    case products

    var id: String { rawValue }

    var title: String {
        switch self {
        case .info: "订单信息"
        case .products: "产品"
        }
    }
}

/// 产品改单提交前确认提示数据。
struct SalesOrderProductSavePrompt: Equatable {
    let preview: SalesOrderProductEditPreview
    let input: SalesOrderProductsUpdateInput
    let message: String
    let confirmTitle: String
}

/// 改单页模型：订单信息与产品两个页签独立加载、独立保存。
///
/// 信息修改与产品修改都没有幂等键；4xx 明确失败回填字段/冲突提示，绝不自动重放。
/// 任一页签保存成功后同步本地版本号，避免随后保存另一页签时出现版本冲突。
@MainActor
@Observable
final class SalesOrderEditModel {
    let orderID: String
    private let service: (any SalesOrdersServing)?
    private let onUnauthorized: @MainActor () -> Void
    private let onOrderChanged: () -> Void

    var tab: SalesOrderEditTab = .info

    // MARK: 订单信息状态
    private(set) var context: SalesOrderEditContext?
    var infoDraft: SalesOrderInfoEditDraft?
    private(set) var infoFieldErrors: [SalesOrderInfoEditField: String] = [:]
    private(set) var infoErrorMessage: String?
    private(set) var infoConflictMessage: String?
    private(set) var infoSuccessMessage: String?
    private(set) var isLoadingContext = false
    private(set) var isSavingInfo = false
    private var hasLoadedContext = false

    // MARK: 产品状态
    private(set) var productContext: SalesOrderProductEditContext?
    var productDraft = SalesOrderProductEditDraft(lines: [])
    private(set) var productFieldErrors: [SalesOrderProductEditField: String] = [:]
    private(set) var productErrorMessage: String?
    private(set) var productConflictMessage: String?
    private(set) var productSuccessMessage: String?
    private(set) var productServerUnavailableMessage: String?
    private(set) var isLoadingProductContext = false
    private(set) var isSavingProducts = false
    private(set) var productSavePrompt: SalesOrderProductSavePrompt?
    private var hasLoadedProductContext = false

    init(
        orderID: String,
        service: (any SalesOrdersServing)?,
        onUnauthorized: @escaping @MainActor () -> Void,
        onOrderChanged: @escaping () -> Void
    ) {
        self.orderID = orderID
        self.service = service
        self.onUnauthorized = onUnauthorized
        self.onOrderChanged = onOrderChanged
    }

    // MARK: - 派生状态

    var hasInfoChanges: Bool {
        guard let context, let infoDraft else { return false }
        return SalesOrderEditLogic.hasInfoChanges(context: context, draft: infoDraft)
    }

    var canSaveInfo: Bool {
        !isSavingInfo && context != nil && infoDraft != nil && hasInfoChanges
    }

    var canEditInfo: Bool {
        infoDraft != nil && !isSavingInfo && !isLoadingContext
    }

    var hasProductChanges: Bool {
        guard let productContext else { return false }
        return productDraft != SalesOrderEditLogic.productEditDraft(context: productContext)
    }

    /// 是否存在未保存改动（用于返回确认）。
    var hasUnsavedChanges: Bool {
        let reasonEdited = infoDraft.map {
            !SalesOrderEditingSupport.normalizeText($0.reason).isEmpty
        } ?? false
        return hasInfoChanges || reasonEdited || hasProductChanges
    }

    /// 产品页签不可用原因（本地按上下文状态预判，服务端仍会重复校验）。
    var productUnavailableReason: String? {
        if let productServerUnavailableMessage {
            return productServerUnavailableMessage
        }
        if let order = productContext?.order {
            return SalesOrderEditingSupport.productEditUnavailableReason(
                orderStatus: order.orderStatus,
                fulfillmentStatus: order.fulfillmentStatus
            )
        }
        if let context {
            return SalesOrderEditingSupport.productEditUnavailableReason(
                orderStatus: context.orderStatus,
                fulfillmentStatus: context.fulfillmentStatus
            )
        }
        return nil
    }

    /// 本地实时金额预览；草稿存在字段错误时为 nil。
    var productPreview: SalesOrderProductEditPreview? {
        guard let productContext else { return nil }
        if case .success(let preview) = SalesOrderEditLogic.previewProductEdit(
            context: productContext,
            draft: productDraft
        ) {
            return preview
        }
        return nil
    }

    var canEditProductFields: Bool {
        !isSavingProducts && productContext != nil && productSavePrompt == nil
    }

    func infoError(_ field: SalesOrderInfoEditField) -> String? {
        infoFieldErrors[field]
    }

    func clearInfoErrors(_ fields: [SalesOrderInfoEditField]) {
        for field in fields {
            infoFieldErrors.removeValue(forKey: field)
        }
    }

    func dismissInfoMessages() {
        infoErrorMessage = nil
        infoSuccessMessage = nil
    }

    // MARK: - 加载

    /// 首次加载编辑上下文。
    func loadIfNeeded() async {
        guard !hasLoadedContext else { return }
        hasLoadedContext = true
        await loadEditContext()
    }

    /// 重新加载编辑上下文（冲突恢复/重试）。
    func loadEditContext() async {
        guard !isLoadingContext else { return }
        guard let service else {
            infoErrorMessage = SalesOrderError.notConfigured.userMessage
            return
        }
        isLoadingContext = true
        infoErrorMessage = nil
        infoConflictMessage = nil
        defer { isLoadingContext = false }
        do {
            let response = try await service.editContext(orderID: orderID)
            context = response
            infoDraft = SalesOrderInfoEditDraft(context: response)
            infoFieldErrors = [:]
            infoSuccessMessage = nil
            infoConflictMessage = nil
        }
        catch is CancellationError {
            return
        }
        catch {
            if let salesOrderError = error as? SalesOrderError, salesOrderError.isUnauthorized {
                onUnauthorized()
                return
            }
            infoErrorMessage = (error as? SalesOrderError)?.userMessage ?? "订单编辑资料加载失败，请重试"
        }
    }

    /// 切换页签时懒加载产品编辑上下文。
    func selectTab(_ newTab: SalesOrderEditTab) async {
        tab = newTab
        if newTab == .products {
            await loadProductContextIfNeeded()
        }
    }

    /// 懒加载产品编辑上下文。
    ///
    /// `preserveDraft` 为 true 时用于冲突/错误后的重新加载：用 `reconcileProductDraft`
    /// 保留仍合法的本地草稿，而非直接重置为服务端基线。
    func loadProductContextIfNeeded(force: Bool = false, preserveDraft: Bool = false) async {
        guard !isLoadingProductContext else { return }
        if hasLoadedProductContext, !force {
            return
        }
        guard productUnavailableReason == nil else {
            return
        }
        guard let service else {
            productErrorMessage = SalesOrderError.notConfigured.userMessage
            return
        }
        isLoadingProductContext = true
        productErrorMessage = nil
        productConflictMessage = nil
        defer { isLoadingProductContext = false }
        do {
            let response = try await service.productEditContext(orderID: orderID)
            if preserveDraft, let previousContext = productContext {
                let previousDraft = productDraft
                productContext = response
                productDraft = SalesOrderEditLogic.reconcileProductDraft(
                    newContext: response,
                    previousContext: previousContext,
                    previousDraft: previousDraft
                )
            }
            else {
                applyProductContext(response)
            }
            hasLoadedProductContext = true
            productServerUnavailableMessage = nil
            productErrorMessage = nil
            productConflictMessage = nil
            productFieldErrors = [:]
            productSuccessMessage = nil
        }
        catch is CancellationError {
            return
        }
        catch let error as SalesOrderError {
            handleProductError(error, fallback: "产品编辑资料加载失败，请重试")
        }
        catch {
            productErrorMessage = "产品编辑资料加载失败，请重试"
        }
    }

    private func applyProductContext(_ response: SalesOrderProductEditContext) {
        productContext = response
        productDraft = SalesOrderEditLogic.productEditDraft(context: response)
    }

    // MARK: - 订单信息保存

    /// 保存订单信息；成功回填最新上下文并同步版本。
    func saveInfo() async {
        guard !isSavingInfo, let context, let infoDraft else { return }
        infoErrorMessage = nil
        infoConflictMessage = nil
        infoSuccessMessage = nil
        guard case .success(let input) = SalesOrderEditLogic.buildInfoUpdate(
            context: context,
            draft: infoDraft
        ) else {
            if case .failure(let errors) = SalesOrderEditLogic.buildInfoUpdate(
                context: context,
                draft: infoDraft
            ) {
                infoFieldErrors.merge(errors) { _, new in new }
            }
            return
        }
        guard let service else {
            infoErrorMessage = SalesOrderError.notConfigured.userMessage
            return
        }
        isSavingInfo = true
        defer { isSavingInfo = false }
        do {
            let updated = try await service.updateInfo(orderID: orderID, input: input)
            self.context = updated
            self.infoDraft = SalesOrderInfoEditDraft(context: updated)
            infoFieldErrors = [:]
            infoSuccessMessage = "订单信息已保存"
            if let productContext {
                syncProductContext(with: updated)
            }
            onOrderChanged()
        }
        catch is CancellationError {
            return
        }
        catch let error as SalesOrderError {
            if error.isUnauthorized {
                onUnauthorized()
                return
            }
            handleInfoError(error)
        }
        catch {
            infoErrorMessage = "订单信息保存失败，请重试"
        }
    }

    private func handleInfoError(_ error: SalesOrderError) {
        if let apiError = error.apiError {
            if apiError.statusCode == 409 {
                infoConflictMessage = "订单信息已变化，请重新加载最新数据"
            }
            let mapped = SalesOrderEditLogic.mapInfoServerFieldErrors(apiError.fieldErrors)
            var merged = mapped
            for (field, message) in SalesOrderEditLogic.mapInfoServerCode(
                apiError.code,
                message: apiError.message
            ) where merged[field] == nil {
                merged[field] = message
            }
            infoFieldErrors.merge(merged) { _, new in new }
        }
        infoErrorMessage = error.userMessage
    }

    /// 更新信息保存后同步已加载产品上下文的订单版本与状态（保留产品草稿）。
    private func syncProductContext(with updated: SalesOrderEditContext) {
        guard let productContext else { return }
        let order = productContext.order
        let nextOrder = SalesOrderProductEditOrder(
            id: order.id,
            orderNo: order.orderNo,
            customerName: updated.customer.name,
            currency: order.currency,
            orderStatus: updated.orderStatus,
            fulfillmentStatus: updated.fulfillmentStatus,
            paymentStatus: updated.paymentStatus,
            version: updated.version
        )
        self.productContext = SalesOrderProductEditContext(
            order: nextOrder,
            amounts: productContext.amounts,
            existingLines: productContext.existingLines,
            availableLineCapacity: productContext.availableLineCapacity
        )
    }

    // MARK: - 产品改单操作

    func clearProductErrors(_ fields: [SalesOrderProductEditField]) {
        for field in fields {
            productFieldErrors.removeValue(forKey: field)
        }
    }

    func clearProductLineErrors() {
        productFieldErrors = productFieldErrors.filter { key, _ in
            switch key {
            case .lines, .line:
                false
            default:
                true
            }
        }
    }

    func dismissProductMessages() {
        productErrorMessage = nil
        productSuccessMessage = nil
    }

    func cancelProductSavePrompt() {
        productSavePrompt = nil
    }

    /// 产品行字段错误读取。
    func productLineError(lineID: String, field: SalesOrderLineField) -> String? {
        guard let index = productDraft.lines.firstIndex(where: { $0.id == lineID }) else { return nil }
        return productFieldErrors[.line(index: index, field: field)]
    }

    /// 读取产品行字段。
    func productLineValue(id: String, field: SalesOrderLineField) -> String {
        guard let line = productDraft.lines.first(where: { $0.id == id }) else { return "" }
        switch field {
        case .name: return line.name
        case .description: return line.description
        case .actualUnitPriceAmount: return line.actualUnitPriceAmount
        case .quantity: return line.quantity
        case .productID: return line.productID ?? ""
        }
    }

    /// 更新产品行字段并清除对应错误。
    func updateProductLine(id: String, field: SalesOrderLineField, value: String) {
        guard canEditProductFields,
              let index = productDraft.lines.firstIndex(where: { $0.id == id })
        else {
            return
        }
        switch field {
        case .name: productDraft.lines[index].name = value
        case .description: productDraft.lines[index].description = value
        case .actualUnitPriceAmount: productDraft.lines[index].actualUnitPriceAmount = value
        case .quantity: productDraft.lines[index].quantity = value
        case .productID: break
        }
        productFieldErrors.removeValue(forKey: .line(index: index, field: field))
        clearProductLineSummaryError()
    }

    private func clearProductLineSummaryError() {
        productFieldErrors.removeValue(forKey: .lines)
    }

    /// 查找相同目录产品所在行（用于重复选择时提示加量）。
    func existingCatalogLineID(for productID: String) -> String? {
        productDraft.lines.first(where: { $0.productID == productID && $0.existingLineID == nil })?.id
    }

    /// 添加目录产品行（初始售价 0.00，与 Web 改单一致）；重复返回 false。
    @discardableResult
    func addCatalogProduct(_ option: SalesOrderProductOption) -> Bool {
        guard canEditProductFields else { return false }
        if existingCatalogLineID(for: option.id) != nil {
            return false
        }
        guard productDraft.lines.count < SalesOrderEditingSupport.maxLineCount else {
            productFieldErrors[.lines] = "最多添加 100 个产品明细"
            return false
        }
        productDraft.lines.append(.catalogNew(
            option: option,
            actualUnitPriceAmount: "0.00",
            quantity: 1
        ))
        clearProductLineErrors()
        return true
    }

    /// 添加自定义产品行（初始售价 0.00）。
    func addCustomLine() {
        guard canEditProductFields else { return }
        guard productDraft.lines.count < SalesOrderEditingSupport.maxLineCount else {
            productFieldErrors[.lines] = "最多添加 100 个产品明细"
            return
        }
        productDraft.lines.append(.customNew(actualUnitPriceAmount: "0.00", quantity: 1))
        clearProductLineErrors()
    }

    /// 删除产品行（有效采购锁定行不可删除）。
    func removeProductLine(id: String) {
        guard canEditProductFields,
              let index = productDraft.lines.firstIndex(where: { $0.id == id })
        else {
            return
        }
        let line = productDraft.lines[index]
        if line.existingLineID != nil, line.activePurchasedQuantity > 0 {
            productFieldErrors[.lines] = "存在有效采购单的产品不能删除"
            return
        }
        productDraft.lines.remove(at: index)
        clearProductLineErrors()
    }

    /// 数量增加（上限 2,147,483,647）。
    func incrementProductQuantity(id: String) {
        guard canEditProductFields,
              let index = productDraft.lines.firstIndex(where: { $0.id == id })
        else {
            return
        }
        let current = SalesOrderEditingSupport.positiveQuantity(productDraft.lines[index].quantity) ?? 0
        guard current < SalesOrderEditingSupport.maxQuantity else { return }
        productDraft.lines[index].quantity = String(current + 1)
        productFieldErrors.removeValue(forKey: .line(index: index, field: .quantity))
        clearProductLineSummaryError()
    }

    /// 数量减少（已采购行下限为已采购数量，未采购行下限为 1）。
    func decrementProductQuantity(id: String) {
        guard canEditProductFields,
              let index = productDraft.lines.firstIndex(where: { $0.id == id })
        else {
            return
        }
        let line = productDraft.lines[index]
        let current = SalesOrderEditingSupport.positiveQuantity(line.quantity) ?? 1
        let minimum = max(1, line.existingLineID != nil ? line.activePurchasedQuantity : 0)
        if current <= minimum {
            if line.existingLineID != nil, line.activePurchasedQuantity > 0 {
                productFieldErrors[.line(index: index, field: .quantity)] =
                    "该产品数量不能低于已采购数量 \(line.activePurchasedQuantity) 件"
            }
            return
        }
        productDraft.lines[index].quantity = String(current - 1)
        productFieldErrors.removeValue(forKey: .line(index: index, field: .quantity))
        clearProductLineSummaryError()
    }

    /// 点击「检查并确认修改」：校验并生成待确认提示。
    func requestProductSave() {
        guard canEditProductFields, let productContext else { return }
        productErrorMessage = nil
        productConflictMessage = nil
        productSuccessMessage = nil
        productFieldErrors = [:]
        let previewResult = SalesOrderEditLogic.previewProductEdit(
            context: productContext,
            draft: productDraft
        )
        let preview: SalesOrderProductEditPreview
        switch previewResult {
        case .failure(let errors):
            productFieldErrors = errors
            return
        case .success(let value):
            preview = value
        }
        let buildResult = SalesOrderEditLogic.buildProductsUpdate(
            context: productContext,
            draft: productDraft,
            confirmDepositReduction: preview.requiresDepositReduction
        )
        switch buildResult {
        case .failure(let errors):
            productFieldErrors = errors
        case .success(let input):
            productSavePrompt = SalesOrderProductSavePrompt(
                preview: preview,
                input: input,
                message: productSaveConfirmationMessage(preview: preview, context: productContext),
                confirmTitle: preview.requiresDepositReduction ? "确认调整定金并保存" : "确认保存"
            )
        }
    }

    /// 确认保存产品修改；成功后刷新产品上下文并同步订单版本。
    func confirmProductSave() async {
        guard !isSavingProducts, let prompt = productSavePrompt, let service else { return }
        productSavePrompt = nil
        isSavingProducts = true
        defer { isSavingProducts = false }
        do {
            let result = try await service.updateProducts(
                orderID: orderID,
                input: prompt.input
            )
            productFieldErrors = [:]
            productConflictMessage = nil
            productErrorMessage = nil
            productSuccessMessage = "销售订单产品已更新"
            applyProductsUpdateResult(result)
            await loadProductContextAfterSave()
            onOrderChanged()
        }
        catch is CancellationError {
            return
        }
        catch let error as SalesOrderError {
            if error.isUnauthorized {
                onUnauthorized()
                return
            }
            handleProductError(error, fallback: "销售订单产品更新失败，请重试")
        }
        catch {
            productErrorMessage = "销售订单产品更新失败，请重试"
        }
    }

    /// 保存成功后更新订单信息页签的版本与状态，并刷新产品上下文基线。
    private func applyProductsUpdateResult(_ result: SalesOrderProductsUpdateResult) {
        if let context {
            let updated = SalesOrderEditContext(
                salesOrderID: context.salesOrderID,
                orderNo: context.orderNo,
                version: result.version,
                orderStatus: context.orderStatus,
                fulfillmentStatus: result.fulfillmentStatus,
                paymentStatus: result.paymentStatus,
                customer: context.customer,
                orderDate: context.orderDate,
                remark: context.remark
            )
            self.context = updated
            // 保留信息页签未保存草稿，仅同步版本与状态。
        }
        guard let productContext else { return }
        let order = productContext.order
        self.productContext = SalesOrderProductEditContext(
            order: SalesOrderProductEditOrder(
                id: order.id,
                orderNo: order.orderNo,
                customerName: order.customerName,
                currency: order.currency,
                orderStatus: order.orderStatus,
                fulfillmentStatus: result.fulfillmentStatus,
                paymentStatus: result.paymentStatus,
                version: result.version
            ),
            amounts: result.amounts,
            existingLines: productContext.existingLines,
            availableLineCapacity: productContext.availableLineCapacity
        )
    }

    private func loadProductContextAfterSave() async {
        guard let service else { return }
        do {
            let response = try await service.productEditContext(orderID: orderID)
            applyProductContext(response)
            hasLoadedProductContext = true
            productErrorMessage = nil
        }
        catch is CancellationError {
            return
        }
        catch let error as SalesOrderError {
            if error.isUnauthorized {
                onUnauthorized()
                return
            }
            productErrorMessage = error.userMessage
        }
        catch {
            productErrorMessage = "产品数据刷新失败，请手动重新加载"
        }
    }

    private func handleProductError(_ error: SalesOrderError, fallback: String) {
        if let apiError = error.apiError {
            switch apiError.code {
            case "SALES_ORDER_PRODUCT_EDIT_NOT_ALLOWED":
                productServerUnavailableMessage = apiError.message
                productErrorMessage = apiError.message
                return
            case "SALES_ORDER_PRODUCT_EDIT_VERSION_CONFLICT",
                 "SALES_ORDER_PRODUCT_EDIT_STATE_CHANGED":
                productConflictMessage = "产品明细或订单版本已变化，请重新加载产品数据后再修改"
            default:
                break
            }
            let mapped: [SalesOrderProductEditField: String] = if let productContext {
                SalesOrderEditLogic.mapProductServerFieldErrors(
                    apiError.fieldErrors,
                    draft: productDraft,
                    context: productContext
                )
            }
            else {
                [:]
            }
            var merged = mapped
            for (field, message) in SalesOrderEditLogic.mapProductServerCode(
                apiError.code,
                message: apiError.message
            ) where merged[field] == nil {
                merged[field] = message
            }
            productFieldErrors.merge(merged) { _, new in new }
            if apiError.code == "SALES_ORDER_DEPOSIT_REDUCTION_CONFIRMATION_REQUIRED" {
                productConflictMessage = nil
            }
            productErrorMessage = error.userMessage
            return
        }
        productErrorMessage = error.userMessage.isEmpty ? fallback : error.userMessage
    }

    /// 重新加载产品上下文（解决冲突/手动重试），保留仍合法的本地草稿。
    func reloadProductContext() async {
        productConflictMessage = nil
        productErrorMessage = nil
        productFieldErrors = [:]
        await loadProductContextIfNeeded(force: true, preserveDraft: true)
    }

    private func productSaveConfirmationMessage(
        preview: SalesOrderProductEditPreview,
        context: SalesOrderProductEditContext
    ) -> String {
        let currency = context.order.currency
        let oldAgreed = SalesOrderFormFormatting.amount(
            context.amounts.agreedTotalAmount,
            currency: currency
        )
        let newAgreed = SalesOrderFormFormatting.amount(
            preview.agreedTotalAmount,
            currency: currency
        )
        var lines: [String] = []
        if preview.addedLineCount > 0 { lines.append("新增 \(preview.addedLineCount) 行") }
        if preview.changedLineCount > 0 { lines.append("修改 \(preview.changedLineCount) 行") }
        if preview.removedLineCount > 0 { lines.append("移除 \(preview.removedLineCount) 行") }
        let changeSummary = lines.isEmpty ? "未改变产品明细" : lines.joined(separator: "、")
        let delta = signedAmount(preview.amountDelta, currency: currency)
        let deposit = SalesOrderFormFormatting.amount(preview.depositDueAmount, currency: currency)
        let balance = SalesOrderFormFormatting.amount(preview.balanceDueAmount, currency: currency)
        var message = """
        \(changeSummary)
        销售总价：\(oldAgreed) → \(newAgreed)
        金额变化：\(delta)
        定金：\(deposit)
        尾款：\(balance)
        """
        if preview.requiresDepositReduction {
            let reduction = SalesOrderFormFormatting.amount(
                preview.depositReductionAmount,
                currency: currency
            )
            message += "\n定金将减少 \(reduction)，请确认后保存。"
        }
        let reason = SalesOrderEditingSupport.normalizeText(productDraft.reason)
        message += "\n修改原因：\(reason)"
        return message
    }

    private func signedAmount(_ canonical: String, currency: SalesOrderCurrency) -> String {
        if canonical.hasPrefix("-") {
            let magnitude = String(canonical.dropFirst())
            return "-\(SalesOrderFormFormatting.amount(magnitude, currency: currency))"
        }
        return "+\(SalesOrderFormFormatting.amount(canonical, currency: currency))"
    }
}
