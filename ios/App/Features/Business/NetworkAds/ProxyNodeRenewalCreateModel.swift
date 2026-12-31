import Foundation
import NetworkAds
import Observation

/// 新增静态续费弹窗模型：可续费节点加载、必选校验、幂等请求冻结与未知结果重试。
@MainActor
@Observable
final class ProxyNodeRenewalCreateModel {
    let service: (any NetworkAdsServing)?
    let initialNodeID: String?
    private let onUnauthorized: @MainActor () -> Void

    private(set) var eligibleNodes: [EligibleProxyNode] = []
    private(set) var isLoadingNodes = false
    private(set) var nodesError: String?
    private(set) var selectedNodeID: String?
    private(set) var localError: String?
    private(set) var errorMessage: String?
    private(set) var isSubmitting = false
    private(set) var isOutcomeUnknown = false
    private(set) var completionMessage: String?

    private var frozenNodeID: String?
    private var requestKey: String?

    init(
        service: (any NetworkAdsServing)?,
        initialNodeID: String?,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.service = service
        self.initialNodeID = initialNodeID
        self.onUnauthorized = onUnauthorized
    }

    /// 弹窗是否允许关闭（提交中或结果未知时锁定）。
    var canClose: Bool {
        !isSubmitting && !isOutcomeUnknown
    }

    /// 表单是否锁定。
    var isFormLocked: Bool {
        isSubmitting || isOutcomeUnknown
    }

    /// 提交按钮标题。
    var submitButtonTitle: String {
        isOutcomeUnknown ? "重试确认" : "提交申请"
    }

    /// 当前选中节点。
    var selectedNode: EligibleProxyNode? {
        guard let selectedNodeID else { return nil }
        return eligibleNodes.first { $0.id == selectedNodeID }
    }

    /// 选中的节点不在候选列表内时清空，避免提交已不存在的节点。
    func normalizeSelection() {
        if let selectedNodeID, !eligibleNodes.contains(where: { $0.id == selectedNodeID }) {
            self.selectedNodeID = nil
        }
        if selectedNodeID == nil, let initialNodeID, eligibleNodes.contains(where: { $0.id == initialNodeID }) {
            selectedNodeID = initialNodeID
        }
    }

    /// 加载可续费节点；首次进入或重试。
    func loadNodes() async {
        guard !isLoadingNodes else { return }
        isLoadingNodes = true
        nodesError = nil
        do {
            guard let service else {
                nodesError = "网络与广告服务暂不可用，请稍后重试"
                isLoadingNodes = false
                return
            }
            eligibleNodes = try await service.eligibleProxyNodes()
            normalizeSelection()
        }
        catch is CancellationError {
            isLoadingNodes = false
            return
        }
        catch let error as NetworkAdsError {
            if error.isUnauthorized {
                onUnauthorized()
                isLoadingNodes = false
                return
            }
            nodesError = error.userMessage.isEmpty ? "加载可续费节点失败" : error.userMessage
        }
        catch {
            nodesError = "加载可续费节点失败"
        }
        isLoadingNodes = false
    }

    /// 选择续费节点。
    func selectNode(_ id: String) {
        guard !isFormLocked else { return }
        selectedNodeID = id
        localError = nil
        errorMessage = nil
    }

    /// 提交（或未知结果后重试同一冻结请求）。
    func submit() async {
        guard !isSubmitting else { return }
        let frozen: (nodeID: String, key: String)
        if let frozenNodeID, let requestKey {
            frozen = (frozenNodeID, requestKey)
        }
        else {
            guard let selectedNodeID,
                  eligibleNodes.contains(where: { $0.id == selectedNodeID })
            else {
                localError = "还需填写：续费节点"
                return
            }
            localError = nil
            let key = UUID().uuidString.lowercased()
            frozenNodeID = selectedNodeID
            requestKey = key
            frozen = (selectedNodeID, key)
        }
        guard let service else {
            frozenNodeID = nil
            requestKey = nil
            isOutcomeUnknown = false
            errorMessage = "网络与广告服务暂不可用，请稍后重试"
            return
        }
        isSubmitting = true
        errorMessage = nil
        do {
            let result = try await service.createProxyNodeRenewal(
                proxyNodeID: frozen.nodeID,
                requestKey: frozen.key
            )
            frozenNodeID = nil
            requestKey = nil
            isSubmitting = false
            isOutcomeUnknown = false
            completionMessage = result.status == .pendingPaymentCode
                ? "申请已提交，等待管理员补充收款码"
                : "续费申请已提交"
        }
        catch is CancellationError {
            isSubmitting = false
        }
        catch {
            isSubmitting = false
            if let adsError = error as? NetworkAdsError {
                if adsError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                if adsError.isOutcomeUnknown {
                    isOutcomeUnknown = true
                    errorMessage = "暂时无法确认续费申请是否已提交，请再次点击“重试确认”核对结果。系统会重试同一次申请。"
                    return
                }
                frozenNodeID = nil
                requestKey = nil
                isOutcomeUnknown = false
                errorMessage = adsError.userMessage.isEmpty ? "提交静态续费申请失败" : adsError.userMessage
                return
            }
            frozenNodeID = nil
            requestKey = nil
            isOutcomeUnknown = false
            errorMessage = "提交静态续费申请失败"
        }
    }
}
