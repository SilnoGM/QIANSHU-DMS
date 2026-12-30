import Foundation
import ShipmentStorage
import Testing

@Suite("ShipmentStorageClaimLogic")
struct ShipmentStorageClaimLogicTests {
    @Test
    func mappingSplitsCatalogAcrossTargetLinesAndLeavesCustomUnmatched() {
        let allocations = [
            makeClaimProduct(lineID: "src-1", lineNumber: 1, lineType: .catalog, productID: "prod-1", name: "产品甲", quantity: 3),
            makeClaimProduct(
                lineID: "src-2",
                lineNumber: 2,
                lineType: .custom,
                normalizedNames: ["特制品"],
                name: "特制品",
                quantity: 2
            ),
        ]
        let targetLines = [
            makeTargetLine(id: "line-1", lineNumber: 1, lineType: .catalog, productID: "prod-1", name: "产品甲", quantity: 2),
            makeTargetLine(id: "line-2", lineNumber: 2, lineType: .catalog, productID: "prod-1", name: "产品甲别名", quantity: 2),
            makeTargetLine(id: "line-3", lineNumber: 3, lineType: .custom, productID: nil, name: "特制品", quantity: 1),
        ]
        let mapping = ShipmentStorageClaimLogic.buildClaimMapping(
            allocations: allocations,
            targetLines: targetLines
        )
        #expect(mapping.rows.map(\.targetLineID) == ["line-1", "line-2", "line-3"])
        #expect(mapping.rows.map(\.quantity) == [2, 1, 1])
        #expect(mapping.rows.allSatisfy { !$0.mismatch })
        #expect(mapping.totalQuantity == 5)
        #expect(mapping.mappedQuantity == 4)
        #expect(mapping.unmatched == [
            ShipmentStorageClaimMappingUnmatched(
                purchaseOrderLineID: "src-2",
                productName: "特制品",
                remaining: 1
            ),
        ])
        #expect(!mapping.complete)
        #expect(!mapping.requiresConfirmation)
        #expect(ShipmentStorageClaimLogic.manualTargetSources(allocations: allocations, mapping: mapping).map(\.lineID) == ["src-2"])
        #expect(ShipmentStorageClaimLogic.hasCustomTargetLine(targetLines))
        #expect(!ShipmentStorageClaimLogic.hasCustomTargetLine(Array(targetLines.prefix(2))))
    }

    @Test
    func manualCustomTargetRequiresOverrideConfirmationAndReason() {
        let allocations = [
            makeClaimProduct(
                lineID: "src-1",
                lineNumber: 1,
                lineType: .custom,
                normalizedNames: ["特制品"],
                name: "特制品",
                quantity: 2
            ),
        ]
        let targetLines = [
            makeTargetLine(id: "line-1", lineNumber: 1, lineType: .custom, productID: nil, name: "特制品", quantity: 1),
            makeTargetLine(id: "line-2", lineNumber: 2, lineType: .custom, productID: nil, name: "另名", quantity: 2),
        ]
        var mapping = ShipmentStorageClaimLogic.buildClaimMapping(
            allocations: allocations,
            targetLines: targetLines
        )
        #expect(mapping.rows.count == 1)
        #expect(mapping.rows[0].mismatch == false)
        #expect(mapping.unmatched.count == 1)
        #expect(
            ShipmentStorageClaimLogic.buildClaimLines(
                mapping: mapping,
                overrideConfirmed: false,
                overrideReason: ""
            ) == .failure(.mappingIncomplete)
        )

        mapping = ShipmentStorageClaimLogic.buildClaimMapping(
            allocations: allocations,
            targetLines: targetLines,
            manualTargets: ["src-1": "line-2"]
        )
        #expect(mapping.complete)
        #expect(mapping.requiresConfirmation)
        #expect(mapping.rows.count == 2)
        #expect(mapping.rows[1].targetLineID == "line-2")
        #expect(mapping.rows[1].mismatch)
        #expect(
            ShipmentStorageClaimLogic.buildClaimLines(
                mapping: mapping,
                overrideConfirmed: false,
                overrideReason: "同一产品"
            ) == .failure(.overrideReasonRequired)
        )
        #expect(
            ShipmentStorageClaimLogic.buildClaimLines(
                mapping: mapping,
                overrideConfirmed: true,
                overrideReason: "   "
            ) == .failure(.overrideReasonRequired)
        )
        #expect(
            ShipmentStorageClaimLogic.buildClaimLines(
                mapping: mapping,
                overrideConfirmed: true,
                overrideReason: String(repeating: "因", count: 501)
            ) == .failure(.overrideReasonTooLong)
        )
        let result = ShipmentStorageClaimLogic.buildClaimLines(
            mapping: mapping,
            overrideConfirmed: true,
            overrideReason: " 同一产品 "
        )
        let lines = try! result.get()
        #expect(lines.count == 2)
        #expect(lines[0].productMatchOverride == nil)
        #expect(lines[0].productMatchNote == nil)
        #expect(lines[1].productMatchOverride == true)
        #expect(lines[1].productMatchNote == "同一产品")
        #expect(lines[1].purchaseOrderLineID == "src-1")
        #expect(lines[1].salesOrderLineID == "line-2")
        #expect(lines[1].quantity == 1)
    }

    @Test
    func productNameNormalizationMatchesNFKCAndWhitespaceRules() {
        #expect(ShipmentStorageClaimLogic.normalizeClaimProductName("  ＡＢＣ　梯  ") == "abc 梯")
        #expect(ShipmentStorageClaimLogic.normalizeClaimProductName("A\t B\nC") == "a b c")
        #expect(ShipmentStorageClaimLogic.normalizeClaimProductName("   ") == "")
    }

    @Test
    func containerDraftsSyncPreserveCodAndBuildNormalizedChanges() {
        let items = [
            makeClaimContainerItem(id: "ci-1", version: 2, recipientName: "旧名", codAmountTwd: "100.00"),
            makeClaimContainerItem(id: "ci-2", version: 3, recipientName: nil, codAmountTwd: nil),
        ]
        var drafts = ShipmentStorageClaimLogic.defaultContainerDrafts(items: items)
        #expect(drafts["ci-1"]?.recipientName == "旧名")
        #expect(drafts["ci-1"]?.codAmountTwd == "100.00")
        #expect(drafts["ci-1"]?.codTouched == false)
        #expect(drafts["ci-2"]?.recipientName == "")

        drafts["ci-1"]?.codTouched = true
        drafts["ci-1"]?.codAmountTwd = "12.5"
        drafts = ShipmentStorageClaimLogic.syncContainerRecipients(
            drafts: drafts,
            items: items,
            recipientName: "陈先生",
            recipientPhone: "0912345678",
            recipientAddress: "新地址"
        )
        #expect(drafts["ci-1"]?.recipientName == "陈先生")
        #expect(drafts["ci-1"]?.recipientAddress == "新地址")
        #expect(drafts["ci-1"]?.codTouched == true)
        #expect(drafts["ci-1"]?.codAmountTwd == "12.5")
        #expect(drafts["ci-2"]?.recipientName == "陈先生")
        #expect(drafts["ci-2"]?.codTouched == false)
        #expect(ShipmentStorageClaimLogic.containerDraftsHaveRequiredRecipients(items: items, drafts: drafts))

        drafts["ci-1"]?.recipientName = "  新 客户  "
        drafts["ci-1"]?.recipientPhone = " 0912 "
        drafts["ci-1"]?.recipientAddress = " 地址\r\n第二行\t门号 "
        drafts["ci-2"]?.codTouched = true
        drafts["ci-2"]?.codAmountTwd = "0"
        let result = ShipmentStorageClaimLogic.buildContainerChanges(items: items, drafts: drafts)
        let changes = try! result.get()
        #expect(changes.count == 2)
        #expect(changes[0].loadingItemID == "ci-1")
        #expect(changes[0].expectedVersion == 2)
        #expect(changes[0].recipientName == "新 客户")
        #expect(changes[0].recipientPhone == "0912")
        #expect(changes[0].recipientAddress == "地址\n第二行\t门号")
        #expect(changes[0].codTouched == true)
        #expect(changes[0].codAmountTwd == "12.50")
        #expect(changes[1].codTouched == true)
        #expect(changes[1].codAmountTwd == "0.00")

        // 未编辑代收时不携带金额；清空并标记 touched 时结果为 nil。
        var untouched = ShipmentStorageClaimLogic.defaultContainerDrafts(items: [items[0]])
        untouched["ci-1"]?.recipientName = "新名"
        let untouchedChanges = try! ShipmentStorageClaimLogic.buildContainerChanges(
            items: [items[0]],
            drafts: untouched
        ).get()
        #expect(untouchedChanges[0].codTouched == false)
        #expect(untouchedChanges[0].codAmountTwd == nil)
        untouched["ci-1"]?.codTouched = true
        untouched["ci-1"]?.codAmountTwd = nil
        let clearedChanges = try! ShipmentStorageClaimLogic.buildContainerChanges(
            items: [items[0]],
            drafts: untouched
        ).get()
        #expect(clearedChanges[0].codTouched == true)
        #expect(clearedChanges[0].codAmountTwd == nil)

        // 无装柜明细返回空数组。
        #expect(ShipmentStorageClaimLogic.buildContainerChanges(items: [], drafts: [:]) == .success([]))
    }

    @Test
    func containerDraftValidationErrors() {
        let item = makeClaimContainerItem(id: "ci-1", version: 1, recipientName: "名", codAmountTwd: "100.00")
        var drafts = ShipmentStorageClaimLogic.defaultContainerDrafts(items: [item])
        #expect(
            ShipmentStorageClaimLogic.buildContainerChanges(items: [item], drafts: [:])
                == .failure(.recipientRequired)
        )
        drafts["ci-1"]?.recipientName = "  "
        #expect(
            ShipmentStorageClaimLogic.buildContainerChanges(items: [item], drafts: drafts)
                == .failure(.recipientRequired)
        )
        #expect(!ShipmentStorageClaimLogic.containerDraftsHaveRequiredRecipients(items: [item], drafts: drafts))
        drafts["ci-1"]?.recipientName = "姓\u{01}"
        #expect(
            ShipmentStorageClaimLogic.buildContainerChanges(items: [item], drafts: drafts)
                == .failure(.invalidRecipientText)
        )
        drafts["ci-1"]?.recipientName = String(repeating: "a", count: 129)
        #expect(
            ShipmentStorageClaimLogic.buildContainerChanges(items: [item], drafts: drafts)
                == .failure(.recipientTooLong)
        )
        drafts["ci-1"]?.recipientName = "名"
        drafts["ci-1"]?.recipientAddress = String(repeating: "a", count: 2001)
        #expect(
            ShipmentStorageClaimLogic.buildContainerChanges(items: [item], drafts: drafts)
                == .failure(.recipientTooLong)
        )
        drafts["ci-1"]?.recipientAddress = "地址"
        for invalid in ["-1", "1.001", "1e2", "001"] {
            drafts["ci-1"]?.codTouched = true
            drafts["ci-1"]?.codAmountTwd = invalid
            #expect(
                ShipmentStorageClaimLogic.buildContainerChanges(items: [item], drafts: drafts)
                    == .failure(.invalidCodAmount),
                "代收金额 \(invalid) 应被拒绝"
            )
        }
    }

    @Test
    func permissionsEligibilityAndWithdrawRules() {
        let permissions = [ShipmentStorageClaimLogic.claimRequestPermission]
        let pending = ShipmentStorageClaimRequestSummary(
            id: "req-1",
            applicant: ShipmentStoragePerson(id: "u-1", displayName: "申请人", avatarURL: nil),
            targetSalesOrderNo: "SO/2",
            createdAt: Date(timeIntervalSince1970: 1_800_000_000)
        )
        let inStorage = makeClaimRecord(status: .inStorage)
        let claimed = makeClaimRecord(status: .claimed)
        let locked = makeClaimRecord(status: .inStorage, claimRequest: pending)

        #expect(ShipmentStorageClaimLogic.claimApplyDisabledReason(record: inStorage, permissions: []) == "无申请调货权限")
        #expect(ShipmentStorageClaimLogic.claimApplyDisabledReason(record: inStorage, permissions: permissions) == nil)
        #expect(ShipmentStorageClaimLogic.claimApplyDisabledReason(record: claimed, permissions: permissions)
            == "当前状态为「已调货」，不能申请调货")
        #expect(ShipmentStorageClaimLogic.claimApplyDisabledReason(record: locked, permissions: permissions)
            == "调货申请中，已锁定")

        #expect(ShipmentStorageClaimLogic.canWithdrawClaim(record: locked, permissions: permissions, currentUserID: "u-1"))
        #expect(!ShipmentStorageClaimLogic.canWithdrawClaim(record: locked, permissions: permissions, currentUserID: "u-2"))
        #expect(!ShipmentStorageClaimLogic.canWithdrawClaim(record: locked, permissions: [], currentUserID: "u-1"))
        #expect(!ShipmentStorageClaimLogic.canWithdrawClaim(record: locked, permissions: permissions, currentUserID: ""))
        #expect(!ShipmentStorageClaimLogic.canWithdrawClaim(record: inStorage, permissions: permissions, currentUserID: "u-1"))
    }
}

private func makeClaimProduct(
    lineID: String,
    lineNumber: Int,
    lineType: ShipmentStorageLineType,
    productID: String? = nil,
    normalizedNames: [String] = [],
    name: String,
    quantity: Int
) -> ShipmentStorageProductPreview {
    ShipmentStorageProductPreview(
        lineID: lineID,
        lineNumber: lineNumber,
        lineType: lineType,
        productID: productID,
        productNo: nil,
        productName: name,
        productDescription: nil,
        sourceSalesProductName: nil,
        normalizedNames: normalizedNames,
        quantity: quantity,
        mainImage: nil
    )
}

private func makeTargetLine(
    id: String,
    lineNumber: Int,
    lineType: ShipmentStorageLineType,
    productID: String?,
    name: String,
    quantity: Int
) -> ShipmentStorageTargetLine {
    ShipmentStorageTargetLine(
        id: id,
        lineNumber: lineNumber,
        lineType: lineType,
        productID: productID,
        productName: name,
        description: nil,
        quantity: quantity
    )
}

private func makeClaimContainerItem(
    id: String,
    version: Int,
    recipientName: String?,
    codAmountTwd: String?
) -> ShipmentStorageContainerItem {
    ShipmentStorageContainerItem(
        id: id,
        version: version,
        lineNumber: 1,
        oceanShippingMarkText: "J-1",
        goodsName: "货品",
        packageCount: 1,
        packageUnit: "箱",
        grossWeightKg: "10.00",
        lengthCm: "10",
        widthCm: "20",
        heightCm: "30",
        volumeCai: "1.00",
        chargeableVolumeCai: 1,
        reportedVolumeCai: nil,
        recipientName: recipientName,
        recipientPhone: recipientName == nil ? nil : "0900",
        recipientAddress: recipientName == nil ? nil : "地址",
        codAmountTwd: codAmountTwd,
        warehouseReceiptReference: nil,
        remark: nil,
        containerBatch: ShipmentStorageContainerBatch(
            id: "batch-1",
            containerBatchNo: "CTN/1",
            containerBatchName: "柜一",
            loadingDate: "2026-12-22"
        )
    )
}

private func makeClaimRecord(
    status: ShipmentStorageStatus,
    claimRequest: ShipmentStorageClaimRequestSummary? = nil
) -> ShipmentStorageRecord {
    ShipmentStorageRecord(
        id: "rec-1",
        shipmentID: "ship-1",
        status: status,
        locationScope: .mainland,
        warehouseValue: "WH-1",
        warehouseLabel: "仓库",
        shipmentNo: "PKG/1",
        shippingMarkText: "MARK-1",
        containerMarks: [],
        lineSummary: ShipmentStorageLineSummary(lineCount: 0, totalQuantity: 0, previews: []),
        originPurchaseOrderNo: "PO/1",
        originPurchaseCreator: nil,
        originSalesOrderNo: "SO/1",
        originIssuer: nil,
        originCustomerName: "客户",
        originSalesOrderID: "so-origin",
        originIssuerUserID: "u-1",
        cost: ShipmentStorageCost(purchaseCostCny: "100.00", packagingCostCny: "0.00", totalCostCny: "100.00"),
        claimRequest: claimRequest,
        createdAt: Date(timeIntervalSince1970: 1_800_000_000)
    )
}
