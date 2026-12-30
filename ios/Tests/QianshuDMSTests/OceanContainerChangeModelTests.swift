import Foundation
import Networking
import OceanContainers
import Testing
@testable import QianshuDMS

@Suite("OceanContainerChangeModel")
@MainActor
struct OceanContainerChangeModelTests {
    @Test
    func recipientFlowNormalizesCopiesEditsSavesAndCountsDown() async throws {
        let service = FakeOceanChangeService()
        let original = makeChangeLine()
        let saved = makeChangeLine(version: 4, recipientName: "新客户", recipientAddress: "新地址\n第二行", remark: nil)
        service.detailHandler = { _, _, _ in original }
        service.changeHandler = { _, _, _, _, _ in
            OceanContainerChangeResult(line: saved, changeID: "change-1")
        }
        var keys = KeySequence()
        var copies: [String] = []
        var closes: [(line: OceanContainerLine?, toast: String?)] = []
        let model = makeModel(
            kind: .recipient,
            service: service,
            idGenerator: { keys.next() },
            clipboardWriter: { text in
                copies.append(text)
                return true
            },
            onClosed: { line, toast in closes.append((line, toast)) }
        )

        await model.loadLatest()
        #expect(model.line?.id == original.id)
        #expect(model.step == 0)
        #expect(model.displayStepIndex == 0)
        #expect(model.stepTitles == ["修改", "核对复制", "发送确认", "完成"])
        #expect(model.draft.recipientName == "客户")
        #expect(!model.isLoading)

        // 无修改时不能进入核对步骤。
        #expect(!model.review())
        #expect(model.errorMessage == OceanContainerChangeError.unchanged.message)
        #expect(model.step == 0)

        model.updateRecipientName(" 新客户 ")
        model.updateRecipientPhone(" ")
        model.updateRecipientAddress("新地址\r\n第二行")
        model.updateRemark("")
        #expect(model.changedRecipientFields == Set([
            .recipientName,
            .recipientPhone,
            .recipientAddress,
            .remark,
        ]))
        #expect(model.review())
        #expect(model.step == 1)
        #expect(model.intent == .recipient(
            recipientName: "新客户",
            recipientPhone: nil,
            recipientAddress: "新地址\n第二行",
            remark: nil
        ))
        #expect(model.diff.map(\.key) == [.recipientName, .recipientPhone, .recipientAddress, .remark])

        // 未复制前不能保存。
        await model.save()
        #expect(service.changeCalls.isEmpty)

        #expect(model.copyNotice())
        #expect(model.step == 2)
        #expect(copies.count == 1)
        #expect(copies[0] == "‼️【收件人信息修改】\n柜次：0917柜\n唛头：L-091726-01\n\n客户姓名改为：新客户\n客户电话改为：清空\n收件地址改为：新地址\n第二行\n备注改为：清空")

        // 返回修改使核对与复制失效，幂等键重新生成。
        let keyBeforeEdit = keys.value
        model.edit()
        #expect(model.step == 0)
        #expect(model.intent == nil)
        #expect(model.diff.isEmpty)
        #expect(keys.value != keyBeforeEdit)
        #expect(!model.canSave)

        #expect(model.review())
        #expect(model.copyNotice())
        #expect(model.canSave)
        await model.save()
        #expect(service.changeCalls.count == 1)
        let call = try #require(service.changeCalls.first)
        #expect(call.containerID == "c1")
        #expect(call.lineID == "line-1")
        #expect(call.expectedVersion == 3)
        #expect(call.intent == .recipient(
            recipientName: "新客户",
            recipientPhone: nil,
            recipientAddress: "新地址\n第二行",
            remark: nil
        ))
        #expect(model.step == 3)
        #expect(model.result == OceanContainerChangeResult(line: saved, changeID: "change-1"))
        #expect(model.countdown == 5)
        #expect(model.canUndo)
        #expect(closes.isEmpty)

        for expected in [4, 3, 2, 1] {
            #expect(model.handleCountdownTick())
            #expect(model.countdown == expected)
            #expect(closes.isEmpty)
        }
        #expect(!model.handleCountdownTick())
        #expect(closes.count == 1)
        #expect(closes[0].line == saved)
        #expect(closes[0].toast == nil)
        #expect(model.isCloseRequested)
        #expect(model.countdown == nil)
        // 已关闭后重复关闭不会再次通知父级。
        model.close()
        #expect(closes.count == 1)
    }

    @Test
    func copyFailureStaysOnCompareAndUnsentCloseDoesNotSave() async {
        let service = FakeOceanChangeService()
        service.detailHandler = { _, _, _ in makeChangeLine() }
        var copies = 0
        var closes: [(line: OceanContainerLine?, toast: String?)] = []
        let model = makeModel(
            kind: .cod,
            service: service,
            clipboardWriter: { _ in
                copies += 1
                return false
            },
            onClosed: { line, toast in closes.append((line, toast)) }
        )
        await model.loadLatest()
        model.updateCodAmount("300")
        #expect(model.review())
        #expect(model.step == 1)
        #expect(!model.copyNotice())
        #expect(copies == 1)
        #expect(model.step == 1)
        #expect(model.errorMessage == OceanContainerChangeError.copyFailed.message)
        #expect(!model.canSave)
        await model.save()
        #expect(service.changeCalls.isEmpty)

        #expect(model.canClose)
        model.close()
        #expect(closes.count == 1)
        #expect(closes[0].line == nil)
        #expect(closes[0].toast == nil)
        #expect(service.changeCalls.isEmpty)
    }

    @Test
    func codValidationUnchangedZeroAndClear() async {
        let service = FakeOceanChangeService()
        service.detailHandler = { _, _, _ in makeChangeLine(codAmountTwd: "120.00") }
        var copies: [String] = []
        let model = makeModel(
            kind: .cod,
            service: service,
            clipboardWriter: { copy in
                copies.append(copy)
                return true
            }
        )
        await model.loadLatest()
        #expect(model.draft.codAmountTwd == "120.00")
        #expect(model.stepTitles == ["修改", "核对复制", "发送确认", "完成"])

        for invalid in ["-1", "1.001", "1e2", " 2 "] {
            model.updateCodAmount(invalid)
            #expect(!model.review())
            #expect(model.errorMessage == OceanContainerChangeError.invalidAmount.message)
            #expect(model.step == 0)
        }

        model.updateCodAmount("120")
        #expect(!model.review())
        #expect(model.errorMessage == OceanContainerChangeError.unchanged.message)

        model.updateCodAmount("0")
        #expect(model.review())
        #expect(model.intent == .cod(codAmountTwd: "0.00"))
        #expect(model.copyNotice())
        #expect(copies.last?.hasSuffix("新代收改为：NT$ 0") == true)

        model.edit()
        model.updateCodAmount("")
        #expect(model.review())
        #expect(model.intent == .cod(codAmountTwd: nil))
        #expect(model.copyNotice())
        #expect(copies.last?.hasSuffix("新代收改为：取消代收") == true)
    }

    @Test
    func cancelCodReviewCopyZeroAlreadyAndNilAllowed() async {
        let service = FakeOceanChangeService()
        service.detailHandler = { _, _, _ in makeChangeLine(codAmountTwd: "120.00") }
        var copies: [String] = []
        var closes: [(line: OceanContainerLine?, toast: String?)] = []
        let model = makeModel(
            kind: .cancelCOD,
            service: service,
            clipboardWriter: { copy in
                copies.append(copy)
                return true
            },
            onClosed: { line, toast in closes.append((line, toast)) }
        )
        await model.loadLatest()
        #expect(model.stepTitles == ["确认取消", "发送确认", "完成"])
        #expect(model.displayStepIndex == 0)
        #expect(model.isCancellation)

        #expect(model.copyCancellation())
        #expect(model.step == 2)
        #expect(model.displayStepIndex == 1)
        #expect(model.intent == .cod(codAmountTwd: "0.00"))
        #expect(copies.count == 1)
        #expect(copies[0] == "‼️【代收款取消】\n柜次：0917柜\n唛头：L-091726-01\n\n原代收：NT$ 120，取消代收")

        service.changeHandler = { _, _, _, _, intent in
            #expect(intent == .cod(codAmountTwd: "0.00"))
            return OceanContainerChangeResult(
                line: makeChangeLine(version: 4, codAmountTwd: "0.00"),
                changeID: "change-1"
            )
        }
        await model.save()
        #expect(model.step == 3)
        #expect(model.displayStepIndex == 2)
        #expect(model.result?.line.codAmountTwd == "0.00")
        #expect(model.countdown == 5)
        model.close()
        #expect(closes.count == 1)

        // 已为零不能重复取消；无代收（nil）允许取消为零。
        let zeroService = FakeOceanChangeService()
        zeroService.detailHandler = { _, _, _ in makeChangeLine(codAmountTwd: "0.00") }
        let zeroModel = makeModel(kind: .cancelCOD, service: zeroService)
        await zeroModel.loadLatest()
        #expect(!zeroModel.copyCancellation())
        #expect(zeroModel.errorMessage == OceanContainerChangeError.alreadyNoCod.message)
        #expect(zeroModel.step == 0)

        let nilService = FakeOceanChangeService()
        nilService.detailHandler = { _, _, _ in makeChangeLine(codAmountTwd: nil) }
        var nilCopies: [String] = []
        let nilModel = makeModel(
            kind: .cancelCOD,
            service: nilService,
            clipboardWriter: { copy in
                nilCopies.append(copy)
                return true
            }
        )
        await nilModel.loadLatest()
        #expect(nilModel.copyCancellation())
        #expect(nilModel.step == 2)
        #expect(nilCopies.first?.hasSuffix("原代收：无代收，取消代收") == true)

        // 取消代收复制失败停留首屏，可重试复制而不重新校验。
        let failService = FakeOceanChangeService()
        failService.detailHandler = { _, _, _ in makeChangeLine(codAmountTwd: "120.00") }
        var attempts = 0
        let retryModel = makeModel(
            kind: .cancelCOD,
            service: failService,
            clipboardWriter: { _ in
                attempts += 1
                return attempts > 1
            }
        )
        await retryModel.loadLatest()
        #expect(!retryModel.copyCancellation())
        #expect(retryModel.step == 1)
        #expect(retryModel.errorMessage == OceanContainerChangeError.copyFailed.message)
        #expect(retryModel.displayStepIndex == 0)
        #expect(retryModel.copyCancellation())
        #expect(retryModel.step == 2)
    }

    @Test
    func unknownSaveResultFreezesRequestAndBlocksEditDraftAndClose() async {
        let service = FakeOceanChangeService()
        let original = makeChangeLine(codAmountTwd: "120.00")
        service.detailHandler = { _, _, _ in original }
        service.changeError = OceanContainerError.network(.transport)
        var keys = KeySequence()
        var copies: [String] = []
        var closes: [(line: OceanContainerLine?, toast: String?)] = []
        let model = makeModel(
            kind: .cod,
            service: service,
            idGenerator: { keys.next() },
            clipboardWriter: { copy in
                copies.append(copy)
                return true
            },
            onClosed: { line, toast in closes.append((line, toast)) }
        )
        await model.loadLatest()
        model.updateCodAmount("300")
        #expect(model.review())
        #expect(model.copyNotice())
        await model.save()
        #expect(service.changeCalls.count == 1)
        #expect(model.isPending)
        #expect(!model.needsReload)
        #expect(model.errorMessage == OceanContainerChangeError.unknownResult.message)
        #expect(model.step == 2)
        #expect(model.canSave)
        #expect(!model.canClose)
        #expect(!model.isSaving)

        // 未知结果等待核对期间：不可关闭、不可返回修改、不可改草稿、不可重新加载。
        model.close()
        #expect(closes.isEmpty)
        model.edit()
        #expect(model.step == 2)
        model.updateCodAmount("999")
        #expect(model.draft.codAmountTwd == "300")
        await model.loadLatest()
        #expect(service.detailCalls.count == 1)

        // 重试复用同一幂等键、版本与意图，成功后进入完成步骤。
        service.changeError = nil
        let saved = makeChangeLine(version: 4, codAmountTwd: "300.00")
        service.changeHandler = { _, _, _, _, _ in
            OceanContainerChangeResult(line: saved, changeID: "change-1")
        }
        await model.save()
        #expect(service.changeCalls.count == 2)
        #expect(service.changeCalls[0].requestKey == service.changeCalls[1].requestKey)
        #expect(service.changeCalls[0].expectedVersion == 3)
        #expect(service.changeCalls[1].expectedVersion == 3)
        #expect(service.changeCalls[1].intent == .cod(codAmountTwd: "300.00"))
        #expect(model.step == 3)
        #expect(!model.isPending)
        #expect(model.result?.line == saved)
        model.close()
        #expect(closes.count == 1)
    }

    @Test
    func saveConflictRequiresReloadAndRegeneratesKey() async throws {
        let service = FakeOceanChangeService()
        service.detailHandler = { _, _, _ in makeChangeLine(version: 3) }
        service.changeError = OceanContainerError.network(.api(APIErrorResponse(
            statusCode: 409,
            code: "CONTAINER_STATE_CHANGED",
            message: "冲突",
            fieldErrors: [:],
            requestId: nil
        )))
        var keys = KeySequence()
        var copies: [String] = []
        let model = makeModel(
            kind: .recipient,
            service: service,
            idGenerator: { keys.next() },
            clipboardWriter: { copy in
                copies.append(copy)
                return true
            }
        )
        await model.loadLatest()
        model.updateRecipientName("新客户")
        #expect(model.review())
        #expect(model.copyNotice())
        await model.save()
        let conflictKey = try #require(service.changeCalls.first?.requestKey)
        #expect(model.needsReload)
        #expect(!model.isPending)
        #expect(!model.canSave)
        #expect(model.errorMessage == OceanContainerChangeError.conflict.message)
        #expect(model.canClose)

        // 重新读取：回到第一步，清空核对/错误/意图，并生成新的幂等键。
        let updated = makeChangeLine(version: 4, recipientName: "他人新名字", recipientAddress: "他人地址")
        service.detailHandler = { _, _, _ in updated }
        await model.loadLatest()
        #expect(service.detailCalls.count == 2)
        #expect(model.step == 0)
        #expect(model.line?.version == 4)
        #expect(model.draft.recipientName == "他人新名字")
        #expect(model.needsReload == false)
        #expect(model.errorMessage == nil)
        #expect(model.intent == nil)

        model.updateRecipientName("再次修改")
        #expect(model.review())
        #expect(model.copyNotice())
        #expect(service.changeCalls.count == 1)
        service.changeError = nil
        service.changeHandler = { _, _, _, version, _ in
            #expect(version == 4)
            return OceanContainerChangeResult(
                line: makeChangeLine(version: 5, recipientName: "再次修改"),
                changeID: "change-2"
            )
        }
        await model.save()
        #expect(service.changeCalls.count == 2)
        #expect(service.changeCalls[1].requestKey != conflictKey)
        #expect(service.changeCalls[1].expectedVersion == 4)
        #expect(model.step == 3)
        model.close()
    }

    @Test
    func definiteSaveErrorUsesServerMessageAndAllowsRetry() async throws {
        let service = FakeOceanChangeService()
        service.detailHandler = { _, _, _ in makeChangeLine() }
        service.changeError = OceanContainerError.network(.api(APIErrorResponse(
            statusCode: 422,
            code: "VALIDATION_FAILED",
            message: "服务端字段校验失败",
            fieldErrors: [:],
            requestId: nil
        )))
        var copies: [String] = []
        let model = makeModel(
            kind: .cod,
            service: service,
            clipboardWriter: { copy in
                copies.append(copy)
                return true
            }
        )
        await model.loadLatest()
        model.updateCodAmount("300")
        #expect(model.review())
        #expect(model.copyNotice())
        await model.save()
        #expect(model.errorMessage == "服务端字段校验失败")
        #expect(!model.isPending)
        #expect(!model.needsReload)
        #expect(model.canSave)
        #expect(model.canClose)
        let firstKey = try #require(service.changeCalls.first?.requestKey)

        service.changeError = nil
        service.changeHandler = { _, _, _, _, _ in
            OceanContainerChangeResult(
                line: makeChangeLine(version: 4, codAmountTwd: "300.00"),
                changeID: "change-1"
            )
        }
        await model.save()
        #expect(service.changeCalls.count == 2)
        // 明确失败后可重试，幂等键保持同一次加载/编辑周期生成的值。
        #expect(service.changeCalls[1].requestKey == firstKey)
        #expect(service.changeCalls[1].expectedVersion == 3)
        #expect(model.step == 3)
        model.close()
    }

    @Test
    func undoStopsCountdownRetriesSameKeyOnUnknownAndClosesWithToast() async {
        let service = FakeOceanChangeService()
        let original = makeChangeLine(version: 3, codAmountTwd: "120.00")
        let saved = makeChangeLine(version: 4, codAmountTwd: "300.00")
        let undone = makeChangeLine(version: 5, codAmountTwd: "120.00")
        service.detailHandler = { _, _, _ in original }
        service.changeHandler = { _, _, _, _, _ in
            OceanContainerChangeResult(line: saved, changeID: "change-1")
        }
        service.undoError = OceanContainerError.network(.transport)
        var keys = KeySequence()
        var copies: [String] = []
        var closes: [(line: OceanContainerLine?, toast: String?)] = []
        let model = makeModel(
            kind: .cod,
            service: service,
            idGenerator: { keys.next() },
            clipboardWriter: { copy in
                copies.append(copy)
                return true
            },
            onClosed: { line, toast in closes.append((line, toast)) }
        )
        await model.loadLatest()
        model.updateCodAmount("300")
        #expect(model.review())
        #expect(model.copyNotice())
        await model.save()
        #expect(model.step == 3)
        #expect(model.countdown == 5)

        await model.undo()
        #expect(model.countdown == nil)
        #expect(model.isUndoPending)
        #expect(model.errorMessage == OceanContainerChangeError.undoUnknown.message)
        #expect(!model.canClose)
        #expect(model.canUndo)
        #expect(!model.handleCountdownTick())
        model.close()
        #expect(closes.isEmpty)
        #expect(service.undoCalls.count == 1)
        #expect(service.undoCalls[0].changeID == "change-1")
        #expect(service.undoCalls[0].expectedVersion == 4)

        // 未知结果重试复用同一撤销键与版本。
        await model.undo()
        #expect(service.undoCalls.count == 2)
        #expect(service.undoCalls[0].requestKey == service.undoCalls[1].requestKey)
        #expect(service.undoCalls[1].expectedVersion == 4)
        #expect(model.errorMessage == OceanContainerChangeError.undoUnknown.message)

        service.undoError = nil
        service.undoHandler = { _, _, _, _, version in
            #expect(version == 4)
            return OceanContainerChangeResult(line: undone, changeID: "change-2")
        }
        await model.undo()
        #expect(service.undoCalls.count == 3)
        #expect(service.undoCalls[2].requestKey == service.undoCalls[0].requestKey)
        #expect(model.result?.line == undone)
        #expect(model.isUndone)
        #expect(!model.isUndoPending)
        #expect(closes.count == 1)
        #expect(closes[0].line == undone)
        #expect(closes[0].toast == OceanContainerChangeLogic.undoneMessage)
        #expect(model.countdown == nil)
    }

    @Test
    func undoConflictPreventsRetryAndManualCloseReturnsSavedLine() async {
        let service = FakeOceanChangeService()
        let saved = makeChangeLine(version: 4, recipientName: "修改后")
        service.detailHandler = { _, _, _ in makeChangeLine(version: 3) }
        service.changeHandler = { _, _, _, _, _ in
            OceanContainerChangeResult(line: saved, changeID: "change-1")
        }
        service.undoError = OceanContainerError.network(.api(APIErrorResponse(
            statusCode: 409,
            code: "CONTAINER_CHANGE_ALREADY_UNDONE",
            message: "已撤销",
            fieldErrors: [:],
            requestId: nil
        )))
        var copies: [String] = []
        var closes: [(line: OceanContainerLine?, toast: String?)] = []
        let model = makeModel(
            kind: .recipient,
            service: service,
            clipboardWriter: { copy in
                copies.append(copy)
                return true
            },
            onClosed: { line, toast in closes.append((line, toast)) }
        )
        await model.loadLatest()
        model.updateRecipientName("修改后")
        #expect(model.review())
        #expect(model.copyNotice())
        await model.save()
        #expect(model.step == 3)
        await model.undo()
        #expect(model.undoConflict)
        #expect(!model.canUndo)
        #expect(!model.isUndoPending)
        #expect(model.errorMessage == OceanContainerChangeError.undoConflict.message)
        #expect(model.countdown == nil)
        #expect(model.canClose)
        #expect(!model.handleCountdownTick())
        // 冲突后不可再次撤销。
        await model.undo()
        #expect(service.undoCalls.count == 1)

        model.close()
        #expect(closes.count == 1)
        #expect(closes[0].line == saved)
        #expect(closes[0].toast == nil)
    }

    @Test
    func undoDefiniteFailureAllowsCloseAndRetainsFrozenUndoForRetry() async throws {
        let service = FakeOceanChangeService()
        let saved = makeChangeLine(version: 4)
        service.detailHandler = { _, _, _ in makeChangeLine(version: 3) }
        service.changeHandler = { _, _, _, _, _ in
            OceanContainerChangeResult(line: saved, changeID: "change-1")
        }
        service.undoError = OceanContainerError.network(.api(APIErrorResponse(
            statusCode: 422,
            code: "CONTAINER_CHANGE_NOTIFICATION_REQUIRED",
            message: "撤销校验失败",
            fieldErrors: [:],
            requestId: nil
        )))
        var copies: [String] = []
        var closes: [(line: OceanContainerLine?, toast: String?)] = []
        let model = makeModel(
            kind: .cod,
            service: service,
            clipboardWriter: { copy in
                copies.append(copy)
                return true
            },
            onClosed: { line, toast in closes.append((line, toast)) }
        )
        await model.loadLatest()
        model.updateCodAmount("300")
        #expect(model.review())
        #expect(model.copyNotice())
        await model.save()
        await model.undo()
        #expect(model.errorMessage == "撤销校验失败")
        #expect(!model.isUndoPending)
        #expect(!model.undoConflict)
        #expect(model.canUndo)
        #expect(model.canClose)
        #expect(model.countdown == nil)
        let firstKey = try #require(service.undoCalls.first?.requestKey)
        await model.undo()
        #expect(service.undoCalls.count == 2)
        #expect(service.undoCalls[1].requestKey == firstKey)
        model.close()
        #expect(closes.count == 1)
        #expect(closes[0].line == saved)
    }

    @Test
    func loadErrorRetryAndUnauthorizedHandling() async {
        let service = FakeOceanChangeService()
        service.detailError = OceanContainerError.network(.transport)
        var unauthorized = false
        let model = makeModel(
            kind: .recipient,
            service: service,
            onUnauthorized: { unauthorized = true }
        )
        await model.loadLatest()
        #expect(model.line == nil)
        #expect(!model.isLoading)
        #expect(model.loadErrorMessage == OceanContainerChangeError.loadFailed.message)
        #expect(model.canClose)

        service.detailError = OceanContainerError.network(.api(APIErrorResponse(
            statusCode: 404,
            code: "CONTAINER_LOADING_ITEM_NOT_FOUND",
            message: "装柜明细不存在或无权查看",
            fieldErrors: [:],
            requestId: nil
        )))
        await model.loadLatest()
        #expect(model.loadErrorMessage == "装柜明细不存在或无权查看")

        service.detailError = nil
        service.detailHandler = { _, _, _ in makeChangeLine() }
        await model.loadLatest()
        #expect(model.loadErrorMessage == nil)
        #expect(model.line != nil)
        #expect(!unauthorized)

        service.detailError = OceanContainerError.missingToken
        await model.loadLatest()
        #expect(unauthorized)
    }

    // MARK: - 夹具

    private func makeModel(
        kind: OceanContainerChangeKind,
        service: FakeOceanChangeService,
        idGenerator: @escaping () -> String = { UUID().uuidString.lowercased() },
        clipboardWriter: @escaping (String) -> Bool = { _ in true },
        onUnauthorized: @escaping @MainActor () -> Void = {},
        onClosed: @escaping @MainActor (OceanContainerLine?, String?) -> Void = { _, _ in }
    ) -> OceanContainerChangeModel {
        OceanContainerChangeModel(
            containerID: "c1",
            lineID: "line-1",
            containerName: "0917柜",
            kind: kind,
            service: service,
            onUnauthorized: onUnauthorized,
            countdownInterval: .seconds(3600),
            clipboardWriter: clipboardWriter,
            idGenerator: idGenerator,
            onClosed: onClosed
        )
    }
}

private final class KeySequence {
    private(set) var value = 0

    func next() -> String {
        value += 1
        return "key-\(value)"
    }
}

private func makeChangeLine(
    version: Int = 3,
    recipientName: String? = "客户",
    recipientPhone: String? = "123",
    recipientAddress: String? = "原地址",
    remark: String? = "原备注",
    codAmountTwd: String? = "120.00"
) -> OceanContainerLine {
    OceanContainerLine(
        id: "line-1",
        containerBatchID: "c1",
        lineNumber: 1,
        oceanShippingMarkText: "L-091726-01",
        goodsName: "货物",
        shippingMark: "货件唛头不可复制",
        shipmentNo: "SH/1",
        salesOrderID: "so-1",
        salesOrderNo: "SO/1",
        purchaseOrderID: "po-1",
        purchaseOrderNo: "PO/1",
        recipientName: recipientName,
        recipientPhone: recipientPhone,
        recipientAddress: recipientAddress,
        codAmountTwd: codAmountTwd,
        warehouseReceiptReference: "W1",
        packageCount: 1,
        packageUnit: "件",
        remark: remark,
        version: version,
        grossWeightKg: "10.00",
        lengthCm: "10",
        widthCm: "20",
        heightCm: "30",
        volumeCai: "1.00",
        shipmentID: "ship-1",
        isMine: true
    )
}

private final class FakeOceanChangeService: OceanContainersServing, @unchecked Sendable {
    var detailHandler: (String, String, OceanContainerDataScope) async throws -> OceanContainerLine = { _, _, _ in
        fatalError("detailHandler not configured")
    }
    var changeHandler: (String, String, String, Int, OceanContainerChangeIntent) async throws -> OceanContainerChangeResult = { _, _, _, _, _ in
        fatalError("changeHandler not configured")
    }
    var undoHandler: (String, String, String, String, Int) async throws -> OceanContainerChangeResult = { _, _, _, _, _ in
        fatalError("undoHandler not configured")
    }
    var detailError: Error?
    var changeError: Error?
    var undoError: Error?

    private(set) var detailCalls: [(containerID: String, lineID: String, scope: OceanContainerDataScope)] = []
    private(set) var changeCalls: [(
        containerID: String,
        lineID: String,
        requestKey: String,
        expectedVersion: Int,
        intent: OceanContainerChangeIntent
    )] = []
    private(set) var undoCalls: [(
        containerID: String,
        lineID: String,
        changeID: String,
        requestKey: String,
        expectedVersion: Int
    )] = []

    func list(mode: OceanContainerListMode, query: OceanContainerQuery) async throws -> OceanContainerPage {
        fatalError("list not used")
    }

    func items(
        containerID: String,
        page: Int,
        pageSize: Int,
        scope: OceanContainerDataScope
    ) async throws -> OceanContainerLinePage {
        fatalError("items not used")
    }

    func lineDetail(
        containerID: String,
        lineID: String,
        scope: OceanContainerDataScope
    ) async throws -> OceanContainerLine {
        detailCalls.append((containerID, lineID, scope))
        if let detailError { throw detailError }
        return try await detailHandler(containerID, lineID, scope)
    }

    func changeLine(
        containerID: String,
        lineID: String,
        requestKey: String,
        expectedVersion: Int,
        intent: OceanContainerChangeIntent
    ) async throws -> OceanContainerChangeResult {
        changeCalls.append((containerID, lineID, requestKey, expectedVersion, intent))
        if let changeError { throw changeError }
        return try await changeHandler(containerID, lineID, requestKey, expectedVersion, intent)
    }

    func undoLineChange(
        containerID: String,
        lineID: String,
        changeID: String,
        requestKey: String,
        expectedVersion: Int
    ) async throws -> OceanContainerChangeResult {
        undoCalls.append((containerID, lineID, changeID, requestKey, expectedVersion))
        if let undoError { throw undoError }
        return try await undoHandler(containerID, lineID, changeID, requestKey, expectedVersion)
    }
}
