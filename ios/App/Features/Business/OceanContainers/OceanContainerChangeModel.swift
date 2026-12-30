import Foundation
import Observation
import OceanContainers
import UIKit

/// 保存请求冻结快照：未知结果重试必须复用同一幂等键、版本与修改意图。
private struct FrozenOceanChangeSave: Equatable {
    let requestKey: String
    let expectedVersion: Int
    let intent: OceanContainerChangeIntent
}

/// 撤销请求冻结快照：未知结果重试复用同一幂等键与版本。
private struct FrozenOceanUndo: Equatable {
    let requestKey: String
    let expectedVersion: Int
}

/// 海运柜次明细修改抽屉模型：加载最新明细 → 编辑 → 核对并复制通知 → 确认已发送并保存
/// → 成功（5 秒倒计时/撤销）。保存与撤销的未知结果各自冻结原请求重试，冲突要求重新读取。
@MainActor
@Observable
final class OceanContainerChangeModel {
    let containerID: String
    let lineID: String
    let containerName: String
    let kind: OceanContainerChangeKind

    let service: (any OceanContainersServing)?
    private let onUnauthorized: @MainActor () -> Void
    private let onClosed: @MainActor (OceanContainerLine?, String?) -> Void
    private let countdownInterval: Duration
    private let clipboardWriter: (String) -> Bool
    private let idGenerator: () -> String

    private(set) var line: OceanContainerLine?
    private(set) var draft = OceanContainerChangeDraft()
    private(set) var step = 0
    private(set) var isLoading = false
    private(set) var loadErrorMessage: String?
    private(set) var errorMessage: String?
    private(set) var intent: OceanContainerChangeIntent?
    private(set) var diff: [OceanContainerChangeDiffRow] = []
    private(set) var isSaving = false
    private(set) var isPending = false
    private(set) var needsReload = false
    private(set) var result: OceanContainerChangeResult?
    private(set) var isUndoing = false
    private(set) var isUndoPending = false
    private(set) var undoConflict = false
    private(set) var isUndone = false
    private(set) var countdown: Int?
    private(set) var isCloseRequested = false
    private(set) var closedLatestLine: OceanContainerLine?
    private(set) var closedToastMessage: String?

    private var requestKey = ""
    private var frozenSave: FrozenOceanChangeSave?
    private var frozenUndo: FrozenOceanUndo?
    private var sequence = 0
    private var countdownTask: Task<Void, Never>?
    private var isClosed = false

    init(
        containerID: String,
        lineID: String,
        containerName: String,
        kind: OceanContainerChangeKind,
        service: (any OceanContainersServing)?,
        onUnauthorized: @escaping @MainActor () -> Void,
        countdownInterval: Duration = .seconds(1),
        clipboardWriter: @escaping (String) -> Bool = OceanContainerChangeModel.defaultClipboardWriter,
        idGenerator: @escaping () -> String = { UUID().uuidString.lowercased() },
        onClosed: @escaping @MainActor (OceanContainerLine?, String?) -> Void
    ) {
        self.containerID = containerID
        self.lineID = lineID
        self.containerName = containerName
        self.kind = kind
        self.service = service
        self.onUnauthorized = onUnauthorized
        self.onClosed = onClosed
        self.countdownInterval = countdownInterval
        self.clipboardWriter = clipboardWriter
        self.idGenerator = idGenerator
    }

    // MARK: - 计算属性

    /// 是否取消代收流程。
    var isCancellation: Bool {
        kind.isCancellation
    }

    /// 步骤标题。
    var stepTitles: [String] {
        kind.stepTitles
    }

    /// 展示用步骤索引（取消代收跳过编辑步）。
    var displayStepIndex: Int {
        isCancellation ? max(0, step - 1) : step
    }

    /// 是否处于保存/撤销请求中。
    var isBusy: Bool {
        isSaving || isUndoing
    }

    /// 表单是否锁定。
    var isLocked: Bool {
        isBusy || isPending || needsReload || step == 3
    }

    /// 是否可关闭抽屉（未知结果等待核对时禁止关闭）。
    var canClose: Bool {
        !isClosed && !isSaving && !isUndoing && !isPending && !isUndoPending
    }

    /// 是否可保存（待确认重试时仍可点击）。
    var canSave: Bool {
        !isClosed && step == 2 && intent != nil && line != nil && !isBusy && !needsReload
    }

    /// 是否可撤销。
    var canUndo: Bool {
        !isClosed && step == 3 && result != nil && !isBusy && !undoConflict && !isUndone
    }

    /// 编辑态已修改字段（用于「已修改」标记）。
    var changedRecipientFields: Set<OceanContainerChangeField> {
        guard kind == .recipient, let line else { return [] }
        return OceanContainerChangeLogic.changedFields(line: line, draft: draft)
    }

    // MARK: - 加载最新明细

    /// 读取最新个人明细并重置整个流程（打开抽屉/重试/冲突后重新读取）。
    func loadLatest() async {
        guard !isClosed, !isBusy, !isPending, !isUndoPending, step != 3 else { return }
        sequence += 1
        let currentSequence = sequence
        stopCountdown()
        intent = nil
        diff = []
        frozenSave = nil
        frozenUndo = nil
        requestKey = idGenerator()
        step = 0
        line = nil
        draft = OceanContainerChangeDraft()
        errorMessage = nil
        loadErrorMessage = nil
        needsReload = false
        isPending = false
        result = nil
        isUndoPending = false
        undoConflict = false
        isUndone = false
        isLoading = true
        guard let service else {
            isLoading = false
            loadErrorMessage = OceanContainerError.notConfigured.userMessage
            return
        }
        do {
            let loaded = try await service.lineDetail(
                containerID: containerID,
                lineID: lineID,
                scope: .selfOnly
            )
            guard !isClosed, currentSequence == sequence else { return }
            line = loaded
            draft = OceanContainerChangeLogic.draft(from: loaded)
            isLoading = false
        }
        catch is CancellationError {
            guard currentSequence == sequence else { return }
            isLoading = false
        }
        catch {
            guard !isClosed, currentSequence == sequence else { return }
            isLoading = false
            if let containerError = error as? OceanContainerError, containerError.isUnauthorized {
                onUnauthorized()
                return
            }
            loadErrorMessage = Self.loadFailureMessage(error)
        }
    }

    // MARK: - 编辑态输入

    func updateRecipientName(_ value: String) {
        guard !isLocked, kind == .recipient else { return }
        draft.recipientName = value
        errorMessage = nil
    }

    func updateRecipientPhone(_ value: String) {
        guard !isLocked, kind == .recipient else { return }
        draft.recipientPhone = value
        errorMessage = nil
    }

    func updateRecipientAddress(_ value: String) {
        guard !isLocked, kind == .recipient else { return }
        draft.recipientAddress = value
        errorMessage = nil
    }

    func updateRemark(_ value: String) {
        guard !isLocked, kind == .recipient else { return }
        draft.remark = value
        errorMessage = nil
    }

    func updateCodAmount(_ value: String) {
        guard !isLocked, kind == .cod else { return }
        draft.codAmountTwd = value.isEmpty ? nil : value
        errorMessage = nil
    }

    // MARK: - 步骤流转

    /// 校验草稿并进入核对步骤；无变化时提示。
    @discardableResult
    func review() -> Bool {
        guard !isClosed, !isLocked, !isLoading, step == 0, let line else { return false }
        switch OceanContainerChangeLogic.normalize(kind: kind, draft: draft) {
        case .failure(let error):
            errorMessage = error.message
            return false
        case .success(let normalized):
            let rows = OceanContainerChangeLogic.diff(line: line, intent: normalized)
            if rows.isEmpty {
                errorMessage = kind == .cancelCOD
                    ? OceanContainerChangeError.alreadyNoCod.message
                    : OceanContainerChangeError.unchanged.message
                return false
            }
            errorMessage = nil
            intent = normalized
            diff = rows
            step = 1
            return true
        }
    }

    /// 复制修改通知到剪贴板并进入发送确认步骤。
    @discardableResult
    func copyNotice() -> Bool {
        guard !isClosed, !isLocked, step == 1, let line, let intent else { return false }
        let text = OceanContainerChangeLogic.copyText(
            containerName: containerName,
            line: line,
            intent: intent,
            kind: kind
        )
        errorMessage = nil
        guard clipboardWriter(text) else {
            errorMessage = OceanContainerChangeError.copyFailed.message
            return false
        }
        step = 2
        return true
    }

    /// 取消代收首屏直接校验并复制取消通知。
    @discardableResult
    func copyCancellation() -> Bool {
        guard kind == .cancelCOD else { return false }
        if step == 0, !review() {
            return false
        }
        return copyNotice()
    }

    /// 返回修改步骤：重新生成幂等键并清空意图/冻结快照。
    func edit() {
        guard !isClosed, !isLocked else { return }
        sequence += 1
        stopCountdown()
        requestKey = idGenerator()
        frozenSave = nil
        intent = nil
        diff = []
        errorMessage = nil
        step = 0
    }

    /// 确认已发送并保存修改；未知结果保留冻结快照，冲突要求重新读取。
    func save() async {
        guard canSave, let line, let intent else { return }
        let sequenceAtStart = sequence
        if frozenSave == nil {
            frozenSave = FrozenOceanChangeSave(
                requestKey: requestKey,
                expectedVersion: line.version,
                intent: intent
            )
        }
        guard let frozen = frozenSave, let service else {
            errorMessage = OceanContainerError.notConfigured.userMessage
            return
        }
        isSaving = true
        errorMessage = nil
        do {
            let response = try await service.changeLine(
                containerID: containerID,
                lineID: lineID,
                requestKey: frozen.requestKey,
                expectedVersion: frozen.expectedVersion,
                intent: frozen.intent
            )
            guard !isClosed, sequenceAtStart == sequence else { return }
            isPending = false
            result = response
            step = 3
            isSaving = false
            startCountdown()
        }
        catch is CancellationError {
            guard sequenceAtStart == sequence else { return }
            isSaving = false
        }
        catch {
            guard !isClosed, sequenceAtStart == sequence else { return }
            isSaving = false
            if let containerError = error as? OceanContainerError {
                if containerError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                if containerError.isConflict {
                    needsReload = true
                    isPending = false
                    frozenSave = nil
                    errorMessage = OceanContainerChangeError.conflict.message
                    return
                }
                if containerError.isOutcomeUnknown {
                    isPending = true
                    errorMessage = OceanContainerChangeError.unknownResult.message
                    return
                }
                errorMessage = Self.serverMessage(containerError)
                    ?? OceanContainerChangeError.saveFailed.message
            }
            else {
                errorMessage = OceanContainerChangeError.saveFailed.message
            }
            frozenSave = nil
        }
    }

    /// 撤销本次修改：立即停止倒计时；未知结果复用原撤销快照，冲突后不可再撤销。
    func undo() async {
        guard canUndo, let result else { return }
        stopCountdown()
        let sequenceAtStart = sequence
        let changeID = result.changeID
        if frozenUndo == nil {
            frozenUndo = FrozenOceanUndo(
                requestKey: idGenerator(),
                expectedVersion: result.line.version
            )
        }
        guard let frozen = frozenUndo, let service else {
            errorMessage = OceanContainerError.notConfigured.userMessage
            return
        }
        isUndoing = true
        errorMessage = nil
        do {
            let response = try await service.undoLineChange(
                containerID: containerID,
                lineID: lineID,
                changeID: changeID,
                requestKey: frozen.requestKey,
                expectedVersion: frozen.expectedVersion
            )
            guard !isClosed, sequenceAtStart == sequence else { return }
            isUndoPending = false
            isUndone = true
            isUndoing = false
            self.result = response
            finishClose(
                latestLine: response.line,
                toast: OceanContainerChangeLogic.undoneMessage
            )
        }
        catch is CancellationError {
            guard sequenceAtStart == sequence else { return }
            isUndoing = false
        }
        catch {
            guard !isClosed, sequenceAtStart == sequence else { return }
            isUndoing = false
            if let containerError = error as? OceanContainerError {
                if containerError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                if containerError.isConflict {
                    undoConflict = true
                    isUndoPending = false
                    errorMessage = OceanContainerChangeError.undoConflict.message
                    return
                }
                if containerError.isOutcomeUnknown {
                    isUndoPending = true
                    errorMessage = OceanContainerChangeError.undoUnknown.message
                    return
                }
                errorMessage = Self.serverMessage(containerError)
                    ?? OceanContainerChangeError.undoFailed.message
            }
            else {
                errorMessage = OceanContainerChangeError.undoFailed.message
            }
        }
    }

    /// 关闭抽屉（未知结果等待核对时由 `canClose` 阻止）。
    func close() {
        guard canClose else { return }
        finishClose(latestLine: result?.line, toast: nil)
    }

    // MARK: - 倒计时与收尾

    private func startCountdown() {
        stopCountdown()
        countdown = 5
        countdownTask = Task { [weak self, countdownInterval] in
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: countdownInterval)
                }
                catch {
                    return
                }
                guard let self, !Task.isCancelled else { return }
                if !self.handleCountdownTick() {
                    return
                }
            }
        }
    }

    /// 处理一次倒计时 tick（生产由 1 秒定时器调用，测试可显式驱动）；返回是否继续计时。
    @discardableResult
    func handleCountdownTick() -> Bool {
        guard !isClosed, step == 3 else { return false }
        guard let current = countdown else { return false }
        if current <= 1 {
            close()
            return false
        }
        countdown = current - 1
        return true
    }

    private func stopCountdown() {
        countdownTask?.cancel()
        countdownTask = nil
        countdown = nil
    }

    private func finishClose(latestLine: OceanContainerLine?, toast: String?) {
        guard !isClosed else { return }
        isClosed = true
        stopCountdown()
        closedLatestLine = latestLine
        closedToastMessage = toast
        isCloseRequested = true
        onClosed(latestLine, toast)
    }

    // MARK: - 文案辅助

    private static let defaultClipboardWriter: (String) -> Bool = { text in
        UIPasteboard.general.string = text
        return UIPasteboard.general.string == text
    }

    private static func loadFailureMessage(_ error: Error) -> String {
        if let containerError = error as? OceanContainerError,
           let message = serverMessage(containerError)
        {
            return message
        }
        return OceanContainerChangeError.loadFailed.message
    }

    private static func serverMessage(_ error: OceanContainerError) -> String? {
        guard let apiError = error.apiError else { return nil }
        let message = apiError.message.trimmingCharacters(in: .whitespacesAndNewlines)
        return message.isEmpty ? nil : message
    }
}
