import Foundation
import OceanContainers
import Testing

@Suite("OceanContainerChangeLogic")
struct OceanContainerChangeLogicTests {
    @Test
    func normalizeRecipientTrimsNormalizesNewlinesAndValidatesControlAndLength() {
        let draft = OceanContainerChangeDraft(
            recipientName: " 新客户 ",
            recipientPhone: " ",
            recipientAddress: "台湾\r\n地址\r第二行",
            remark: "\n内容\n"
        )
        let normalized = OceanContainerChangeLogic.normalize(kind: .recipient, draft: draft)
        #expect(normalized == .success(.recipient(
            recipientName: "新客户",
            recipientPhone: nil,
            recipientAddress: "台湾\n地址\n第二行",
            remark: "内容"
        )))

        let emojiLimit = String(repeating: "😀", count: 128)
        #expect(OceanContainerChangeLogic.normalize(
            kind: .recipient,
            draft: OceanContainerChangeDraft(recipientName: emojiLimit)
        ) == .success(.recipient(
            recipientName: emojiLimit,
            recipientPhone: nil,
            recipientAddress: nil,
            remark: nil
        )))
        #expect(OceanContainerChangeLogic.normalize(
            kind: .recipient,
            draft: OceanContainerChangeDraft(recipientName: String(repeating: "😀", count: 129))
        ) == .failure(.textTooLong))
        #expect(OceanContainerChangeLogic.normalize(
            kind: .recipient,
            draft: OceanContainerChangeDraft(recipientName: "姓名\u{01}")
        ) == .failure(.invalidText))
        let allowed = OceanContainerChangeLogic.normalize(
            kind: .recipient,
            draft: OceanContainerChangeDraft(recipientAddress: "地址\n第二行\t门号")
        )
        #expect((try? allowed.get()) != nil)
        #expect(OceanContainerChangeLogic.normalize(
            kind: .recipient,
            draft: OceanContainerChangeDraft(remark: String(repeating: "記", count: 2001))
        ) == .failure(.textTooLong))
    }

    @Test
    func normalizeCodAmountStrictDecimalAndCancelZero() {
        #expect(OceanContainerChangeLogic.normalize(
            kind: .cod,
            draft: OceanContainerChangeDraft(codAmountTwd: "0")
        ) == .success(.cod(codAmountTwd: "0.00")))
        #expect(OceanContainerChangeLogic.normalize(
            kind: .cod,
            draft: OceanContainerChangeDraft(codAmountTwd: nil)
        ) == .success(.cod(codAmountTwd: nil)))
        #expect(OceanContainerChangeLogic.normalize(
            kind: .cod,
            draft: OceanContainerChangeDraft(codAmountTwd: "300")
        ) == .success(.cod(codAmountTwd: "300.00")))
        #expect(OceanContainerChangeLogic.normalize(
            kind: .cod,
            draft: OceanContainerChangeDraft(codAmountTwd: "300.5")
        ) == .success(.cod(codAmountTwd: "300.50")))
        let maxAmount = "9999999999999999999999999999.99"
        #expect(OceanContainerChangeLogic.normalize(
            kind: .cod,
            draft: OceanContainerChangeDraft(codAmountTwd: maxAmount)
        ) == .success(.cod(codAmountTwd: maxAmount)))
        for invalid in ["-1", "1.001", "1e2", " 2 ", "001", "1.", ".5", "10000000000000000000000000000"] {
            #expect(
                OceanContainerChangeLogic.normalize(
                    kind: .cod,
                    draft: OceanContainerChangeDraft(codAmountTwd: invalid)
                ) == .failure(.invalidAmount),
                "金额 \(invalid) 应被拒绝"
            )
        }
        #expect(OceanContainerChangeLogic.normalize(
            kind: .cancelCOD,
            draft: OceanContainerChangeDraft(codAmountTwd: "999")
        ) == .success(.cod(codAmountTwd: "0.00")))
    }

    @Test
    func diffIgnoresWhitespaceAndFormattingChangesAndKeepsZeroDistinctFromNil() {
        let line = makeChangeLine(
            recipientName: " 客户 ",
            recipientPhone: nil,
            recipientAddress: "原地址\r\n第二行",
            remark: "原备注",
            codAmountTwd: "0"
        )
        let draft = OceanContainerChangeDraft(
            recipientName: "客户",
            recipientPhone: "",
            recipientAddress: "原地址\n第二行",
            remark: " "
        )
        let intent = try! OceanContainerChangeLogic.normalize(kind: .recipient, draft: draft).get()
        #expect(OceanContainerChangeLogic.diff(line: line, intent: intent) == [
            OceanContainerChangeDiffRow(
                key: .remark,
                title: "备注",
                before: "原备注",
                after: nil
            ),
        ])
        let sameIntent = try! OceanContainerChangeLogic.normalize(
            kind: .recipient,
            draft: OceanContainerChangeDraft(
                recipientName: "客户",
                recipientPhone: "",
                recipientAddress: "原地址\n第二行",
                remark: "原备注"
            )
        ).get()
        #expect(OceanContainerChangeLogic.diff(line: line, intent: sameIntent).isEmpty)
        let changedIntent = try! OceanContainerChangeLogic.normalize(
            kind: .recipient,
            draft: OceanContainerChangeDraft(
                recipientName: " 新客户 ",
                recipientPhone: "",
                recipientAddress: "原地址\n第二行",
                remark: ""
            )
        ).get()
        #expect(OceanContainerChangeLogic.diff(line: line, intent: changedIntent) == [
            OceanContainerChangeDiffRow(key: .recipientName, title: "客户姓名", before: "客户", after: "新客户"),
            OceanContainerChangeDiffRow(key: .remark, title: "备注", before: "原备注", after: nil),
        ])

        #expect(OceanContainerChangeLogic.diff(
            line: line,
            intent: .cod(codAmountTwd: "0.00")
        ).isEmpty)
        #expect(OceanContainerChangeLogic.diff(
            line: line,
            intent: .cod(codAmountTwd: nil)
        ) == [OceanContainerChangeDiffRow(
            key: .codAmountTwd,
            title: "代收货款（TWD）",
            before: "0.00",
            after: nil
        )])
        let noCod = makeChangeLine(codAmountTwd: nil)
        #expect(OceanContainerChangeLogic.diff(
            line: noCod,
            intent: .cod(codAmountTwd: "0.00")
        ) == [OceanContainerChangeDiffRow(
            key: .codAmountTwd,
            title: "代收货款（TWD）",
            before: nil,
            after: "0.00"
        )])
    }

    @Test
    func changedFieldsUsesNormalizedDraftComparison() {
        let line = makeChangeLine(
            recipientName: " 客户 ",
            recipientPhone: nil,
            recipientAddress: "原地址\r\n第二行",
            remark: nil
        )
        let draft = OceanContainerChangeDraft(
            recipientName: "客户",
            recipientPhone: "",
            recipientAddress: "原地址\n第二行",
            remark: " "
        )
        #expect(OceanContainerChangeLogic.changedFields(line: line, draft: draft).isEmpty)
        var changed = draft
        changed.recipientName = " 新客户 "
        changed.recipientPhone = "123"
        #expect(OceanContainerChangeLogic.changedFields(line: line, draft: changed)
            == Set([.recipientName, .recipientPhone]))
    }

    @Test
    func copyRecipientTemplateOnlyChangedFieldsAndStripsAddressPrefix() {
        let line = makeChangeLine(
            recipientName: "客户",
            recipientPhone: "123",
            recipientAddress: "中国台湾台湾高雄市苓雅区中正一路100号",
            remark: "原备注",
            codAmountTwd: "120.00"
        )
        let nameOnly = OceanContainerChangeIntent.recipient(
            recipientName: "謝崑滄1",
            recipientPhone: "123",
            recipientAddress: "中国台湾台湾高雄市苓雅区中正一路100号",
            remark: "原备注"
        )
        #expect(OceanContainerChangeLogic.copyText(
            containerName: "0917柜",
            line: line,
            intent: nameOnly,
            kind: .recipient
        ) == "‼️【收件人信息修改】\n柜次：0917柜\n唛头：L-091726-01\n\n客户姓名改为：謝崑滄1")

        let addressAndRemark = OceanContainerChangeIntent.recipient(
            recipientName: "客户",
            recipientPhone: "123",
            recipientAddress: "中国台湾台湾高雄市苓雅区中正二路200号",
            remark: "第一行\n第二行"
        )
        #expect(OceanContainerChangeLogic.copyText(
            containerName: "0917柜",
            line: line,
            intent: addressAndRemark,
            kind: .recipient
        ) == "‼️【收件人信息修改】\n柜次：0917柜\n唛头：L-091726-01\n\n收件地址改为：台湾高雄市苓雅区中正二路200号\n备注改为：第一行\n第二行")

        let prefixOnly = OceanContainerChangeIntent.recipient(
            recipientName: "客户",
            recipientPhone: "123",
            recipientAddress: "台湾高雄市苓雅区中正一路100号",
            remark: "原备注"
        )
        #expect(OceanContainerChangeLogic.copyText(
            containerName: "0917柜",
            line: line,
            intent: prefixOnly,
            kind: .recipient
        ).hasSuffix("收件地址改为：台湾高雄市苓雅区中正一路100号"))

        let cleared = OceanContainerChangeDraft(
            recipientName: "客户",
            recipientPhone: "123",
            recipientAddress: "中国台湾台湾高雄市苓雅区中正一路100号",
            remark: ""
        )
        let clearedIntent = try! OceanContainerChangeLogic.normalize(kind: .recipient, draft: cleared).get()
        #expect(OceanContainerChangeLogic.copyText(
            containerName: "0917柜",
            line: line,
            intent: clearedIntent,
            kind: .recipient
        ).hasSuffix("\n\n备注改为：清空"))
    }

    @Test
    func copyCodTemplatesPreserveLargePrecisionAndDistinguishZeroFromCancel() {
        let line = makeChangeLine(codAmountTwd: "120.00")
        #expect(OceanContainerChangeLogic.copyText(
            containerName: "0917柜",
            line: line,
            intent: .cod(codAmountTwd: "300.00"),
            kind: .cod
        ) == "‼️【代收款修改】\n柜次：0917柜\n唛头：L-091726-01\n\n原代收：NT$ 120\n新代收改为：NT$ 300")
        #expect(OceanContainerChangeLogic.copyText(
            containerName: "0917柜",
            line: line,
            intent: .cod(codAmountTwd: "0.00"),
            kind: .cod
        ).hasSuffix("原代收：NT$ 120\n新代收改为：NT$ 0"))
        #expect(OceanContainerChangeLogic.copyText(
            containerName: "0917柜",
            line: line,
            intent: .cod(codAmountTwd: nil),
            kind: .cod
        ).hasSuffix("原代收：NT$ 120\n新代收改为：取消代收"))
        let noCod = makeChangeLine(codAmountTwd: nil)
        #expect(OceanContainerChangeLogic.copyText(
            containerName: "0917柜",
            line: noCod,
            intent: .cod(codAmountTwd: "9007199254740993.01"),
            kind: .cod
        ).hasSuffix("原代收：无代收\n新代收改为：NT$ 9007199254740993.01"))
        let maxLine = makeChangeLine(codAmountTwd: "9999999999999999999999999999.00")
        #expect(OceanContainerChangeLogic.copyText(
            containerName: "0917柜",
            line: maxLine,
            intent: .cod(codAmountTwd: "9999999999999999999999999999.99"),
            kind: .cod
        ).hasSuffix("原代收：NT$ 9999999999999999999999999999\n新代收改为：NT$ 9999999999999999999999999999.99"))

        #expect(OceanContainerChangeLogic.copyText(
            containerName: "0917柜",
            line: line,
            intent: .cod(codAmountTwd: "0.00"),
            kind: .cancelCOD
        ) == "‼️【代收款取消】\n柜次：0917柜\n唛头：L-091726-01\n\n原代收：NT$ 120，取消代收")
        #expect(OceanContainerChangeLogic.copyText(
            containerName: "0917柜",
            line: makeChangeLine(codAmountTwd: "120.50"),
            intent: .cod(codAmountTwd: "0.00"),
            kind: .cancelCOD
        ).hasSuffix("原代收：NT$ 120.50，取消代收"))
        #expect(OceanContainerChangeLogic.copyText(
            containerName: "0917柜",
            line: noCod,
            intent: .cod(codAmountTwd: "0.00"),
            kind: .cancelCOD
        ).hasSuffix("原代收：无代收，取消代收"))
    }

    @Test
    func errorMessagesMatchWebCopy() {
        #expect(OceanContainerChangeError.invalidAmount.message == "请输入非负金额，最多保留两位小数。")
        #expect(OceanContainerChangeError.invalidText.message == "收件人信息含有无效控制字符，请移除后重试。")
        #expect(OceanContainerChangeError.textTooLong.message == "收件人信息超出长度限制，请缩短后重试。")
        #expect(OceanContainerChangeError.unchanged.message == "尚未修改任何信息。")
        #expect(OceanContainerChangeError.alreadyNoCod.message == "当前代收金额已为 0，无需重复取消。")
        #expect(OceanContainerChangeError.copyFailed.message == "复制失败，请重试或检查剪贴板权限。")
        #expect(OceanContainerChangeError.loadFailed.message == "无法读取最新明细，请重试或确认该明细仍归属于本人。")
        #expect(OceanContainerChangeError.saveFailed.message == "修改保存失败，请重试。")
        #expect(OceanContainerChangeError.conflict.message == "明细已发生变化，请重新读取最新信息后核对并发送修改。")
        #expect(OceanContainerChangeError.unknownResult.message
            == "暂时无法确认更改是否成功，请再次点击“已发送，确认更改”核对结果。系统会重试同一次更改，确认结果前请保持此窗口。")
        #expect(OceanContainerChangeError.undoFailed.message == "撤销失败，请重试，或关闭后重新查看最新明细。")
        #expect(OceanContainerChangeError.undoConflict.message
            == "明细已被再次修改或本次更改已撤销，无法直接恢复，以免覆盖其他修改。请关闭后查看最新信息。")
        #expect(OceanContainerChangeError.undoUnknown.message
            == "暂时无法确认撤销是否成功，请再次点击“撤销更改”核对结果。确认结果前请保持此窗口。")
    }
}

private func makeChangeLine(
    recipientName: String? = "客户",
    recipientPhone: String? = "123",
    recipientAddress: String? = "原地址",
    remark: String? = "原备注",
    codAmountTwd: String? = "120.00"
) -> OceanContainerLine {
    OceanContainerLine(
        id: "line-1",
        containerBatchID: "container-1",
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
        version: 3,
        grossWeightKg: "10.00",
        lengthCm: "10",
        widthCm: "20",
        heightCm: "30",
        volumeCai: "1.00",
        shipmentID: "ship-1",
        isMine: true
    )
}
