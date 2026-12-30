import Foundation
import InvoiceRequests
import Observation

/// 开票申请详情抽屉模型：每次打开重新请求详情，支持失败重试与关联/清空销售单写操作。
@MainActor
@Observable
final class InvoiceRequestDetailModel {
    let record: InvoiceRequestRecord
    let service: (any InvoiceRequestsServing)?
    let permissions: [String]
    private let onUnauthorized: @MainActor () -> Void
    private let onUpdated: @MainActor () -> Void

    private(set) var detail: InvoiceRequestDetail?
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    private(set) var isLinking = false
    private(set) var linkErrorMessage: String?
    private(set) var actionNotice: String?

    private var generation = 0
    @ObservationIgnored private var noticeTask: Task<Void, Never>?

    init(
        record: InvoiceRequestRecord,
        service: (any InvoiceRequestsServing)?,
        permissions: [String],
        onUnauthorized: @escaping @MainActor () -> Void,
        onUpdated: @escaping @MainActor () -> Void
    ) {
        self.record = record
        self.service = service
        self.permissions = permissions
        self.onUnauthorized = onUnauthorized
        self.onUpdated = onUpdated
    }

    /// 当前展示记录：详情加载完成后使用最新详情。
    var displayRecord: InvoiceRequestRecord {
        detail?.record ?? record
    }

    /// 是否可在详情内关联/修改/清空销售单（与 Web 条件一致）。
    var canLinkSalesOrder: Bool {
        let hasWritePermission = permissions.contains("invoice-requests:create")
            || permissions.contains("invoice-requests:read-all")
        return displayRecord.status != .cancelled
            && hasWritePermission
            && permissions.contains("sales-orders:read")
    }

    /// 是否可清空当前已关联的销售单。
    var canClearSalesOrder: Bool {
        canLinkSalesOrder && displayRecord.salesOrderID != nil
    }

    /// 当前有效版本号（详情优先）。
    var currentVersion: Int {
        detail?.record.version ?? record.version
    }

    /// 重新读取详情；每次调用清空旧详情并展示加载态。
    func load() async {
        generation += 1
        let current = generation
        detail = nil
        errorMessage = nil
        linkErrorMessage = nil
        isLoading = true
        guard let service else {
            isLoading = false
            errorMessage = InvoiceRequestError.notConfigured.userMessage
            return
        }
        do {
            let loaded = try await service.detail(id: record.id)
            guard current == generation else { return }
            detail = loaded
            isLoading = false
        }
        catch is CancellationError {
            guard current == generation else { return }
            isLoading = false
        }
        catch {
            guard current == generation else { return }
            isLoading = false
            if let invoiceError = error as? InvoiceRequestError, invoiceError.isUnauthorized {
                onUnauthorized()
                return
            }
            errorMessage = Self.failureMessage(error)
        }
    }

    /// 清除上一次关联操作的错误提示（重新打开选择器时调用）。
    func clearLinkError() {
        linkErrorMessage = nil
    }

    /// 关联/清空销售单：成功后刷新详情并通知列表；失败保留当前详情并展示服务端文案。
    @discardableResult
    func updateSalesOrder(_ salesOrderID: String?) async -> Bool {
        guard canLinkSalesOrder, !isLinking else { return false }
        guard let service else {
            linkErrorMessage = InvoiceRequestError.notConfigured.userMessage
            return false
        }
        isLinking = true
        linkErrorMessage = nil
        let version = currentVersion
        do {
            _ = try await service.linkSalesOrder(
                id: record.id,
                salesOrderID: salesOrderID,
                expectedVersion: version
            )
            showNotice(salesOrderID == nil ? "已清空关联销售单" : "关联销售单已更新")
            onUpdated()
            // 写成功后再取最新详情；刷新失败不回滚成功事实，只提示重新打开查看。
            do {
                let refreshed = try await service.detail(id: record.id)
                detail = refreshed
            }
            catch {
                if let invoiceError = error as? InvoiceRequestError, invoiceError.isUnauthorized {
                    onUnauthorized()
                    return true
                }
                linkErrorMessage = "关联销售单已更新，但详情刷新失败，请重新打开查看"
            }
            isLinking = false
            return true
        }
        catch is CancellationError {
            isLinking = false
            return false
        }
        catch {
            isLinking = false
            if let invoiceError = error as? InvoiceRequestError, invoiceError.isUnauthorized {
                onUnauthorized()
                return false
            }
            linkErrorMessage = Self.failureMessage(error, fallback: "关联销售单更新失败")
            return false
        }
    }

    private func showNotice(_ message: String) {
        noticeTask?.cancel()
        actionNotice = message
        noticeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled, let self else { return }
            if self.actionNotice == message {
                self.actionNotice = nil
            }
        }
    }

    private static func failureMessage(_ error: Error, fallback: String = "详情加载失败") -> String {
        if let invoiceError = error as? InvoiceRequestError {
            let message = invoiceError.userMessage.trimmingCharacters(in: .whitespacesAndNewlines)
            if !message.isEmpty {
                return message
            }
        }
        return fallback
    }
}
