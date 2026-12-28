import Foundation
import Networking
import Testing
@testable import SalesOrders

@Suite("SalesOrderPhase4Logic")
struct SalesOrderPhase4LogicTests {
    // MARK: - 夹具

    private func shipment(
        id: String,
        number: String = "SHP-1",
        loaded: Bool = false,
        pending: Bool = true
    ) -> SalesOrderTerminationShipment {
        SalesOrderTerminationShipment(
            id: id,
            shipmentNo: number,
            partNumber: 1,
            shippingMarkText: "MK-1",
            status: "ACTIVE",
            viewStatus: "待处理",
            loaded: loaded,
            pending: pending,
            releasable: loaded,
            blockedReason: nil,
            storageStatus: nil,
            ownerType: nil,
            deliveredAt: nil
        )
    }

    private func terminationContext(
        canTerminate: Bool = true,
        shipments: [SalesOrderTerminationShipment]
    ) -> SalesOrderTerminationContext {
        SalesOrderTerminationContext(
            orderID: "order-1",
            orderStatus: "CONFIRMED",
            fulfillmentStatus: "PREPARING",
            pendingReceiptCount: 0,
            pendingShipmentCount: shipments.filter(\.pending).count,
            processedShipmentCount: 0,
            allShipmentsProcessed: shipments.allSatisfy { !$0.pending },
            canTerminate: canTerminate,
            blockedReason: canTerminate ? nil : "存在在途收款申请",
            shipments: shipments
        )
    }

    private func part(
        id: String,
        status: String = "ACTIVE",
        shippedAt: Date? = nil,
        receivedAt: Date? = nil
    ) -> SalesOrderPurchasePart {
        SalesOrderPurchasePart(
            id: id,
            status: status,
            shipmentNo: "SHP-\(id)",
            partNumber: 1,
            shippingMarkText: "MK-\(id)",
            shippingMarkSuffix: nil,
            shippedAt: shippedAt,
            shippedByName: nil,
            shipmentRecordedAt: nil,
            shipmentRemark: nil,
            trackingNo: nil,
            destinationWarehouseValue: nil,
            warehouseReceivedAt: receivedAt,
            warehouseReceivedByName: nil,
            warehouseRecordedAt: nil,
            warehouseRemark: nil,
            items: []
        )
    }

    private func factoryContext(partsByOrder: [[SalesOrderPurchasePart]]) -> SalesOrderFactoryShipmentContext {
        let orders = partsByOrder.enumerated().map { index, parts in
            SalesOrderFactoryShipmentContextPurchaseOrder(
                id: "po-\(index)",
                orderNo: "PO-\(index)",
                orderDate: "2026-12-27",
                productMode: "CATALOG",
                supplierLabel: "供应商",
                supplierValue: "supplier-a",
                fulfillmentStatus: "PREPARING",
                version: index + 1,
                lineSummary: SalesOrderPurchaseLineSummary(lineCount: 1, totalQuantity: 1, previews: []),
                shippingMarkText: nil,
                parts: parts
            )
        }
        return SalesOrderFactoryShipmentContext(
            salesOrderID: "order-1",
            orderNo: "SO-1",
            customerName: "陈先生",
            fulfillmentStatus: .preparing,
            version: 4,
            purchaseOrders: orders,
            pendingShipmentCount: orders.count,
            shipmentSatisfiedCount: 0
        )
    }

    private func warehouseContext(partsByOrder: [[SalesOrderPurchasePart]]) -> SalesOrderWarehouseReceiptContext {
        let orders = partsByOrder.enumerated().map { index, parts in
            SalesOrderWarehouseReceiptContextPurchaseOrder(
                id: "po-\(index)",
                orderNo: "PO-\(index)",
                orderDate: "2026-12-27",
                supplierLabel: "供应商",
                fulfillmentStatus: "SHIPPED",
                version: index + 1,
                shippingMarkText: nil,
                lineSummary: SalesOrderPurchaseLineSummary(lineCount: 1, totalQuantity: 1, previews: []),
                receivedPartCount: 0,
                parts: parts
            )
        }
        return SalesOrderWarehouseReceiptContext(
            salesOrderID: "order-1",
            orderNo: "SO-1",
            customerName: "陈先生",
            fulfillmentStatus: .landTransit,
            version: 4,
            purchaseOrders: orders,
            pendingReceiptPartCount: orders.flatMap(\.parts).count
        )
    }

    private func sourceLine(
        id: String = "line-1",
        lineType: SalesOrderLineType = .catalog,
        productID: String? = "44444444-4444-4444-8444-444444444444",
        name: String = "破碎机",
        remaining: Int = 2
    ) -> SalesOrderPurchaseSourceLine {
        SalesOrderPurchaseSourceLine(
            id: id,
            lineNumber: 1,
            lineType: lineType,
            productID: productID,
            productNo: "P001",
            productName: name,
            description: "原描述",
            quantity: 3,
            purchasedQuantity: 3 - remaining,
            claimedQuantity: 0,
            remainingQuantity: remaining
        )
    }

    private func correctionContext(canApply: Bool = true, blockers: [SalesOrderPhase4Blocker] = []) -> SalesOrderCorrectionContext {
        SalesOrderCorrectionContext(
            salesOrderID: "order-1",
            salesOrderNo: "SO/20261227-0001",
            orderStatus: "CONFIRMED",
            fulfillmentStatus: "PREPARING",
            version: 7,
            signed: false,
            deliveryReceipts: [],
            salesPaymentCount: 0,
            salesPaidAmount: "0.00",
            settlementCount: 0,
            purchaseOrders: [
                SalesOrderCorrectionPurchaseOrder(
                    id: "po-1",
                    orderNo: "PO-1",
                    orderStatus: "CONFIRMED",
                    fulfillmentStatus: "ORDERED",
                    paymentStatus: "UNPAID",
                    version: 3
                ),
            ],
            payments: [],
            totalPaymentAmount: "0.00",
            packagingCosts: [],
            containerItems: [],
            preservedReconciliations: [],
            blockers: blockers,
            canApply: canApply
        )
    }

    // MARK: - 入口资格

    @Test
    func entryEligibilityHonorsPermissionsAndStatuses() {
        let confirmed = salesOrderTestDetail(
            orderStatus: .confirmed,
            fulfillmentStatus: .preparing,
            paymentStatus: .partiallyPaid
        )
        #expect(SalesOrderPhase4Logic.canTerminate(
            detail: confirmed,
            permissions: [SalesOrderPhase4Logic.updateOrderPermission]
        ))
        #expect(!SalesOrderPhase4Logic.canTerminate(detail: confirmed, permissions: []))

        let signed = salesOrderTestDetail(
            orderStatus: .confirmed,
            fulfillmentStatus: .signed,
            paymentStatus: .partiallyPaid
        )
        #expect(!SalesOrderPhase4Logic.canTerminate(
            detail: signed,
            permissions: [SalesOrderPhase4Logic.updateOrderPermission]
        ))

        let terminated = salesOrderTestDetail(orderStatus: .terminated, fulfillmentStatus: .pending)
        #expect(SalesOrderPhase4Logic.canReverseTermination(
            detail: terminated,
            permissions: [SalesOrderPhase4Logic.reverseTerminationPermission]
        ))
        #expect(!SalesOrderPhase4Logic.canReverseTermination(detail: confirmed, permissions: [SalesOrderPhase4Logic.reverseTerminationPermission]))

        let legacyPayment = SalesOrderPayment(
            id: "payment-1",
            origin: .legacy,
            paymentType: .deposit,
            amount: "100.00",
            receivedAt: Date(timeIntervalSince1970: 1_800_000_000),
            paymentMethod: "现金",
            remark: "",
            createdBy: SalesOrderPerson(id: "u1", name: "张三", avatarURL: ""),
            createdAt: Date(timeIntervalSince1970: 1_800_000_000),
            voidedAt: nil,
            voidedBy: nil,
            voidReason: "",
            voucher: nil
        )
        #expect(SalesOrderPhase4Logic.canVoidPayment(legacyPayment, permissions: [SalesOrderPhase4Logic.voidReceiptPermission]))
        #expect(!SalesOrderPhase4Logic.canVoidPayment(legacyPayment, permissions: []))
        let reviewedPayment = SalesOrderPayment(
            id: "payment-2",
            origin: .reviewed,
            paymentType: .deposit,
            amount: "100.00",
            receivedAt: Date(timeIntervalSince1970: 1_800_000_000),
            paymentMethod: "现金",
            remark: "",
            createdBy: SalesOrderPerson(id: "u1", name: "张三", avatarURL: ""),
            createdAt: Date(timeIntervalSince1970: 1_800_000_000),
            voidedAt: nil,
            voidedBy: nil,
            voidReason: "",
            voucher: nil
        )
        #expect(!SalesOrderPhase4Logic.canVoidPayment(reviewedPayment, permissions: [SalesOrderPhase4Logic.voidReceiptPermission]))

        let shipmentPerms = [
            SalesOrderPhase4Logic.updateOrderPermission,
            SalesOrderPhase4Logic.updatePurchasePermission,
            SalesOrderPhase4Logic.readPurchasePermission,
        ]
        let preparing = salesOrderTestDetail(orderStatus: .confirmed, fulfillmentStatus: .preparing)
        let landTransit = salesOrderTestDetail(orderStatus: .confirmed, fulfillmentStatus: .landTransit)
        #expect(SalesOrderPhase4Logic.canFactoryShipment(detail: preparing, permissions: shipmentPerms))
        #expect(!SalesOrderPhase4Logic.canFactoryShipment(detail: preparing, permissions: Array(shipmentPerms.dropLast())))
        #expect(SalesOrderPhase4Logic.canWarehouseReceipt(detail: landTransit, permissions: shipmentPerms))
        #expect(!SalesOrderPhase4Logic.canWarehouseReceipt(detail: preparing, permissions: shipmentPerms))

        let pending = salesOrderTestDetail(orderStatus: .confirmed, fulfillmentStatus: .pending)
        #expect(SalesOrderPhase4Logic.canCreatePurchase(
            detail: pending,
            permissions: [SalesOrderPhase4Logic.createPurchasePermission]
        ))
        #expect(SalesOrderPhase4Logic.canCorrectPurchase(
            detail: confirmed,
            permissions: [
                SalesOrderPhase4Logic.correctPurchasePermission,
                SalesOrderPhase4Logic.paymentPurchasePermission,
            ]
        ))
        #expect(!SalesOrderPhase4Logic.canCorrectPurchase(detail: signed, permissions: [SalesOrderPhase4Logic.correctPurchasePermission]))

        let completed = salesOrderTestDetail(orderStatus: .completed, fulfillmentStatus: .signed)
        #expect(SalesOrderPhase4Logic.canViewCloseout(detail: completed, permissions: [SalesOrderPhase4Logic.viewCloseoutPermission]))
        #expect(!SalesOrderPhase4Logic.canViewCloseout(detail: confirmed, permissions: [SalesOrderPhase4Logic.viewCloseoutPermission]))
    }

    // MARK: - 终止与撤销

    @Test
    func terminationValidatesAllPendingShipmentsAndLoadedWarehouse() throws {
        let context = terminationContext(shipments: [
            shipment(id: "s1", loaded: true),
            shipment(id: "s2", loaded: false),
            shipment(id: "s3", pending: false),
        ])
        #expect(context.pendingShipments.map(\.id) == ["s1", "s2"])
        #expect(context.hasLoadedPendingShipment)
        #expect(SalesOrderPhase4Logic.defaultLoadGroupHandling(for: context) == .revoke)

        #expect(SalesOrderPhase4Logic.validateTermination(
            context: context,
            reason: "客户取消",
            shipmentIDs: ["s1"],
            overseasWarehouseValue: "RF_TZ",
            loadGroupHandling: .revoke
        ) != nil)
        #expect(SalesOrderPhase4Logic.validateTermination(
            context: context,
            reason: "客户取消",
            shipmentIDs: ["s1", "s2"],
            overseasWarehouseValue: nil,
            loadGroupHandling: .revoke
        ) != nil)
        #expect(SalesOrderPhase4Logic.validateTermination(
            context: context,
            reason: "客户取消",
            shipmentIDs: ["s1", "s2"],
            overseasWarehouseValue: "RF_TZ",
            loadGroupHandling: nil
        ) != nil)
        #expect(SalesOrderPhase4Logic.validateTermination(
            context: context,
            reason: "客户取消",
            shipmentIDs: ["s1", "s2"],
            overseasWarehouseValue: "RF_TZ",
            loadGroupHandling: .keep
        ) == nil)

        let submission = try SalesOrderPhase4Logic.makeTerminationSubmission(
            context: context,
            reason: "  客户取消  ",
            overseasWarehouseValue: " RF_TZ ",
            loadGroupHandling: .keep
        )
        #expect(submission.reason == "客户取消")
        #expect(submission.shipmentIDs == ["s1", "s2"])
        #expect(submission.overseasWarehouseValue == "RF_TZ")
        #expect(submission.loadGroupHandling == .keep)

        let noPending = terminationContext(shipments: [shipment(id: "s3", pending: false)])
        #expect(!noPending.hasLoadedPendingShipment)
        #expect(SalesOrderPhase4Logic.defaultLoadGroupHandling(for: noPending) == nil)
        let noPendingSubmission = try SalesOrderPhase4Logic.makeTerminationSubmission(
            context: noPending,
            reason: "无货件终止"
        )
        #expect(noPendingSubmission.shipmentIDs.isEmpty)
        #expect(noPendingSubmission.overseasWarehouseValue == nil)
        #expect(noPendingSubmission.loadGroupHandling == nil)

        let blocked = terminationContext(canTerminate: false, shipments: [])
        #expect(SalesOrderPhase4Logic.validateTermination(
            context: blocked,
            reason: "x",
            shipmentIDs: [],
            overseasWarehouseValue: nil,
            loadGroupHandling: nil
        )?.contains("在途收款申请") == true)
        #expect(SalesOrderPhase4Logic.validateTermination(
            context: context,
            reason: String(repeating: "a", count: 501),
            shipmentIDs: ["s1", "s2"],
            overseasWarehouseValue: "RF_TZ",
            loadGroupHandling: .revoke
        ) != nil)
    }

    @Test
    func reversalRequiresExactOrderNoAndRecords() throws {
        let context = SalesOrderTerminationReversalContext(
            orderID: "order-1",
            orderNo: "SO/20261227-0001",
            orderStatus: "TERMINATED",
            fulfillmentStatus: "PENDING",
            version: 9,
            canApply: true,
            blockers: [],
            storageRecords: [
                SalesOrderTerminationReversalStorageRecord(
                    id: "storage-1",
                    shipmentID: "s1",
                    shipmentNo: "SHP-1",
                    shippingMarkText: nil,
                    locationScope: "OVERSEAS",
                    warehouseValue: "RF_TZ",
                    warehouseLabel: "瑞锋-台中仓",
                    status: "RESERVED",
                    costCNY: "12.00"
                ),
            ],
            totalCostCNY: "12.00"
        )
        #expect(SalesOrderPhase4Logic.validateTerminationReversal(
            context: context,
            confirmOrderNo: "so/20261227-0001",
            reason: "误终止"
        ) != nil)
        #expect(SalesOrderPhase4Logic.validateTerminationReversal(
            context: context,
            confirmOrderNo: " SO/20261227-0001 ",
            reason: "误终止"
        ) == nil)
        #expect(SalesOrderPhase4Logic.validateTerminationReversal(
            context: context,
            confirmOrderNo: "SO/20261227-0001",
            reason: "  "
        ) != nil)
        let submission = try SalesOrderPhase4Logic.makeTerminationReversalSubmission(
            context: context,
            confirmOrderNo: " SO/20261227-0001 ",
            reason: " 误终止 "
        )
        #expect(submission.expectedVersion == 9)
        #expect(submission.confirmOrderNo == "SO/20261227-0001")
        #expect(submission.reason == "误终止")
        #expect(submission.storageRecordIDs == ["storage-1"])

        let blocked = SalesOrderTerminationReversalContext(
            orderID: "order-1",
            orderNo: "SO/20261227-0001",
            orderStatus: "TERMINATED",
            fulfillmentStatus: "PENDING",
            version: 9,
            canApply: false,
            blockers: [SalesOrderPhase4Blocker(code: "X", message: "存在未处理单据", targetType: nil, targetID: nil)],
            storageRecords: [],
            totalCostCNY: "0.00"
        )
        #expect(SalesOrderPhase4Logic.validateTerminationReversal(
            context: blocked,
            confirmOrderNo: "SO/20261227-0001",
            reason: "误终止"
        )?.contains("未处理单据") == true)
    }

    // MARK: - 工厂发货与入仓

    @Test
    func factoryShipmentBuildsTargetsAndValidatesDestinationsAndTracking() throws {
        let one = factoryContext(partsByOrder: [[part(id: "p1")]])
        #expect(SalesOrderPhase4Logic.defaultFactoryShipmentSelection(context: one) == ["p1"])

        let two = factoryContext(partsByOrder: [
            [part(id: "p1"), part(id: "p2", shippedAt: Date(timeIntervalSince1970: 100))],
            [part(id: "p3")],
        ])
        #expect(SalesOrderPhase4Logic.defaultFactoryShipmentSelection(context: two).isEmpty)
        #expect(two.eligibleParts.map(\.id) == ["p1", "p3"])

        let submission = try SalesOrderPhase4Logic.makeFactoryShipmentSubmission(
            context: two,
            selectedPartIDs: ["p1", "p3"],
            destinations: ["p1": " WH-1 ", "p3": "WH-2"],
            trackingNumbers: ["p1": "  SF123  ", "p3": "   "],
            mode: .allPending,
            reason: "  工厂直发  "
        )
        #expect(submission.mode == .allPending)
        #expect(submission.targets.count == 2)
        #expect(submission.targets[0].purchaseOrderID == "po-0")
        #expect(submission.targets[0].expectedVersion == 1)
        #expect(submission.targets[0].selectedParts.first?.destinationWarehouseValue == "WH-1")
        #expect(submission.targets[0].selectedParts.first?.trackingNo == "SF123")
        #expect(submission.targets[1].selectedParts.first?.trackingNo == nil)
        #expect(submission.reason == "工厂直发")

        #expect(throws: SalesOrderPhase4ValidationError.self) {
            _ = try SalesOrderPhase4Logic.makeFactoryShipmentSubmission(
                context: two,
                selectedPartIDs: ["p1"],
                destinations: ["p1": "WH-1"],
                trackingNumbers: [:],
                mode: .allPending,
                reason: ""
            )
        }
        #expect(throws: SalesOrderPhase4ValidationError.self) {
            _ = try SalesOrderPhase4Logic.makeFactoryShipmentSubmission(
                context: two,
                selectedPartIDs: ["p1"],
                destinations: [:],
                trackingNumbers: [:],
                mode: .selected,
                reason: ""
            )
        }
        #expect(throws: SalesOrderPhase4ValidationError.self) {
            _ = try SalesOrderPhase4Logic.makeFactoryShipmentSubmission(
                context: two,
                selectedPartIDs: ["p2"],
                destinations: ["p2": "WH-1"],
                trackingNumbers: [:],
                mode: .selected,
                reason: ""
            )
        }
        #expect(throws: SalesOrderPhase4ValidationError.self) {
            _ = try SalesOrderPhase4Logic.makeFactoryShipmentSubmission(
                context: two,
                selectedPartIDs: ["p1"],
                destinations: ["p1": "WH-1"],
                trackingNumbers: ["p1": "SF\n123"],
                mode: .selected,
                reason: ""
            )
        }
        #expect(throws: SalesOrderPhase4ValidationError.self) {
            _ = try SalesOrderPhase4Logic.makeFactoryShipmentSubmission(
                context: two,
                selectedPartIDs: ["p1"],
                destinations: ["p1": "WH-1"],
                trackingNumbers: ["p1": String(repeating: "A", count: 101)],
                mode: .selected,
                reason: ""
            )
        }
    }

    @Test
    func warehouseReceiptValidatesSelectionAndTimes() throws {
        let shippedAt = Date(timeIntervalSince1970: 1_800_000_000)
        let context = warehouseContext(partsByOrder: [
            [part(id: "p1", shippedAt: shippedAt)],
            [part(id: "p2", shippedAt: shippedAt.addingTimeInterval(60))],
        ])
        #expect(SalesOrderPhase4Logic.defaultWarehouseReceiptSelection(context: context).isEmpty)
        let single = warehouseContext(partsByOrder: [[part(id: "p1", shippedAt: shippedAt)]])
        #expect(SalesOrderPhase4Logic.defaultWarehouseReceiptSelection(context: single) == ["p1"])

        let now = shippedAt.addingTimeInterval(300)
        let submission = try SalesOrderPhase4Logic.makeWarehouseReceiptSubmission(
            context: context,
            selectedPartIDs: ["p1", "p2"],
            receivedAt: now,
            remark: " 已到仓 ",
            now: now
        )
        #expect(submission.targets.count == 2)
        #expect(submission.targets[0].partIDs == ["p1"])
        #expect(submission.receivedAt == now)
        #expect(submission.remark == "已到仓")

        let omitTime = try SalesOrderPhase4Logic.makeWarehouseReceiptSubmission(
            context: context,
            selectedPartIDs: ["p2"],
            receivedAt: nil,
            remark: "",
            now: now
        )
        #expect(omitTime.receivedAt == nil)
        #expect(omitTime.targets.first?.partIDs == ["p2"])

        #expect(throws: SalesOrderPhase4ValidationError.self) {
            _ = try SalesOrderPhase4Logic.makeWarehouseReceiptSubmission(
                context: context,
                selectedPartIDs: ["p1"],
                receivedAt: now.addingTimeInterval(10),
                remark: "",
                now: now
            )
        }
        #expect(throws: SalesOrderPhase4ValidationError.self) {
            _ = try SalesOrderPhase4Logic.makeWarehouseReceiptSubmission(
                context: context,
                selectedPartIDs: ["p2"],
                receivedAt: shippedAt.addingTimeInterval(30),
                remark: "",
                now: now
            )
        }
        #expect(throws: SalesOrderPhase4ValidationError.self) {
            _ = try SalesOrderPhase4Logic.makeWarehouseReceiptSubmission(
                context: context,
                selectedPartIDs: [],
                receivedAt: nil,
                remark: "",
                now: now
            )
        }
    }

    // MARK: - 新增采购

    @Test
    func purchaseOrderBuildsTotalsPartsAndStrictModeFields() throws {
        let qrID = "55555555-5555-4555-8555-555555555555"
        let partKey = "11111111-1111-4111-8111-111111111111"
        let token = String(repeating: "a", count: 64)
        let line = sourceLine(id: "line-1", remaining: 3)
        let base = try SalesOrderPhase4Logic.makePurchaseOrderSubmission(
            salesOrderID: "order-1",
            productMode: .catalog,
            supplierValue: " 供应商A ",
            customSupplierName: "",
            paymentAccounts: [],
            orderDate: "2026-12-27",
            resolutionToken: token,
            lines: [
                SalesOrderNewPurchaseLineBuildInput(
                    sourceLine: line,
                    name: "ignored",
                    description: " 采购备注 ",
                    price: "12.5",
                    quantity: "2"
                ),
            ],
            depositDueAmount: "10",
            remark: "  整单备注 ",
            partKey: partKey,
            now: date("2026-12-27")
        )
        #expect(base.productMode == .catalog)
        #expect(base.supplierValue == "供应商A")
        #expect(base.customSupplierName == nil)
        #expect(base.paymentAccounts.isEmpty)
        #expect(base.purchaseTotalAmount == "25.00")
        #expect(base.depositDueAmount == "10.00")
        #expect(base.balanceDueAmount == "15.00")
        #expect(base.lines.first?.lineType == .catalog)
        #expect(base.lines.first?.productID == line.productID)
        #expect(base.lines.first?.name == nil)
        #expect(base.lines.first?.referencePurchaseUnitPriceAmount == nil)
        #expect(base.lines.first?.description == "采购备注")
        #expect(base.parts.count == 1)
        #expect(base.parts.first?.key == partKey)
        #expect(base.parts.first?.items.map(\.lineNumber) == [1])
        #expect(base.parts.first?.items.map(\.quantity) == [2])
        #expect(base.remark == "整单备注")

        let customLine = sourceLine(id: "line-2", lineType: .custom, productID: nil, name: "旧名", remaining: 1)
        let custom = try SalesOrderPhase4Logic.makePurchaseOrderSubmission(
            salesOrderID: "order-1",
            productMode: .custom,
            supplierValue: "ignored",
            customSupplierName: " 临时工厂 ",
            paymentAccounts: [
                SalesOrderPaymentRecipientAccountSubmission(
                    paymentMethod: .alipay,
                    recipientName: " 张三 ",
                    qrMediaAssetID: qrID
                ),
            ],
            orderDate: "2026-12-27",
            resolutionToken: token,
            lines: [
                SalesOrderNewPurchaseLineBuildInput(
                    sourceLine: customLine,
                    name: " 新名称 ",
                    description: "",
                    price: "7",
                    quantity: "1"
                ),
            ],
            depositDueAmount: "0",
            remark: "",
            partKey: partKey,
            now: date("2026-12-27")
        )
        #expect(custom.supplierValue == nil)
        #expect(custom.customSupplierName == "临时工厂")
        #expect(custom.lines.first?.name == "新名称")
        #expect(custom.lines.first?.productID == nil)
        #expect(custom.lines.first?.referencePurchaseUnitPriceAmount == "7.00")
        #expect(custom.lines.first?.actualPurchaseUnitPriceAmount == "7.00")
        #expect(custom.paymentAccounts.first?.recipientName == "张三")
        #expect(custom.purchaseTotalAmount == "7.00")
        #expect(custom.balanceDueAmount == "7.00")
        #expect(custom.remark == nil)
    }

    @Test
    func purchaseOrderRejectsInvalidSupplierAccountsLinesAndAmounts() {
        let partKey = "11111111-1111-4111-8111-111111111111"
        let token = String(repeating: "a", count: 64)
        let line = sourceLine()
        let validInput = SalesOrderNewPurchaseLineBuildInput(
            sourceLine: line,
            name: "",
            description: "",
            price: "10",
            quantity: "1"
        )

        func expectFailure(
            productMode: SalesOrderPurchaseProductMode = .catalog,
            supplierValue: String = "supplier",
            customSupplierName: String = "",
            accounts: [SalesOrderPaymentRecipientAccountSubmission] = [],
            orderDate: String = "2026-12-27",
            resolution: String? = token,
            lines: [SalesOrderNewPurchaseLineBuildInput]? = nil,
            deposit: String = "0",
            partKey: String = partKey,
            now: Date = date("2026-12-27")
        ) {
            #expect(throws: SalesOrderPhase4ValidationError.self) {
                _ = try SalesOrderPhase4Logic.makePurchaseOrderSubmission(
                    salesOrderID: "order-1",
                    productMode: productMode,
                    supplierValue: supplierValue,
                    customSupplierName: customSupplierName,
                    paymentAccounts: accounts,
                    orderDate: orderDate,
                    resolutionToken: resolution,
                    lines: lines ?? [validInput],
                    depositDueAmount: deposit,
                    remark: "",
                    partKey: partKey,
                    now: now
                )
            }
        }

        expectFailure(supplierValue: "")
        expectFailure(resolution: nil)
        expectFailure(resolution: String(repeating: "A", count: 64))
        expectFailure(orderDate: "2026-12-28")
        expectFailure(lines: [])
        expectFailure(lines: [SalesOrderNewPurchaseLineBuildInput(sourceLine: line, name: "", description: "", price: "abc", quantity: "1")])
        expectFailure(lines: [SalesOrderNewPurchaseLineBuildInput(sourceLine: sourceLine(remaining: 1), name: "", description: "", price: "10", quantity: "2")])
        expectFailure(lines: [SalesOrderNewPurchaseLineBuildInput(sourceLine: line, name: "", description: "", price: "10", quantity: "0")])
        expectFailure(deposit: "11")
        expectFailure(partKey: "not-a-uuid")
        expectFailure(productMode: .custom, customSupplierName: "", lines: [SalesOrderNewPurchaseLineBuildInput(sourceLine: sourceLine(lineType: .custom, productID: nil), name: "x", description: "", price: "1", quantity: "1")])
        expectFailure(
            productMode: .custom,
            customSupplierName: "临时工厂",
            accounts: [],
            lines: [SalesOrderNewPurchaseLineBuildInput(sourceLine: sourceLine(lineType: .custom, productID: nil), name: "x", description: "", price: "1", quantity: "1")]
        )

        let qrID = "55555555-5555-4555-8555-555555555555"
        let badAccounts: [[SalesOrderPaymentRecipientAccountSubmission]] = [
            [
                SalesOrderPaymentRecipientAccountSubmission(
                    paymentMethod: .alipay,
                    recipientName: "张三"
                ),
            ],
            [
                SalesOrderPaymentRecipientAccountSubmission(paymentMethod: .alipay, recipientName: "张三", qrMediaAssetID: qrID),
                SalesOrderPaymentRecipientAccountSubmission(paymentMethod: .alipay, recipientName: "李四", qrMediaAssetID: qrID),
            ],
            [
                SalesOrderPaymentRecipientAccountSubmission(
                    paymentMethod: .bankTransfer,
                    recipientName: "张三",
                    bankName: "某银行",
                    bankAccount: ""
                ),
            ],
            [
                SalesOrderPaymentRecipientAccountSubmission(
                    paymentMethod: .alipay,
                    recipientName: "",
                    qrMediaAssetID: qrID
                ),
            ],
        ]
        for accounts in badAccounts {
            expectFailure(
                productMode: .custom,
                customSupplierName: "临时工厂",
                accounts: accounts,
                lines: [SalesOrderNewPurchaseLineBuildInput(sourceLine: sourceLine(lineType: .custom, productID: nil), name: "x", description: "", price: "1", quantity: "1")]
            )
        }
    }

    // MARK: - 纠正与筛选

    @Test
    func correctionRequiresExactOrderNoReasonAndVersions() throws {
        let context = correctionContext()
        #expect(SalesOrderPhase4Logic.validatePurchaseCorrection(
            context: context,
            confirmOrderNo: "SO/20261227-0001",
            reason: "误建采购"
        ) == nil)
        #expect(SalesOrderPhase4Logic.validatePurchaseCorrection(
            context: context,
            confirmOrderNo: "SO-OTHER",
            reason: "误建采购"
        ) != nil)
        #expect(SalesOrderPhase4Logic.validatePurchaseCorrection(
            context: context,
            confirmOrderNo: "SO/20261227-0001",
            reason: ""
        ) != nil)
        let submission = try SalesOrderPhase4Logic.makePurchaseCorrectionSubmission(
            context: context,
            confirmOrderNo: " SO/20261227-0001 ",
            reason: " 误建采购 "
        )
        #expect(submission.input.salesOrderID == "order-1")
        #expect(submission.input.expectedSalesOrderVersion == 7)
        #expect(submission.input.purchaseOrders.first?.purchaseOrderID == "po-1")
        #expect(submission.input.purchaseOrders.first?.expectedVersion == 3)
        #expect(submission.input.reason == "误建采购")
        #expect(submission.input.confirmOrderNo == "SO/20261227-0001")

        let blocked = correctionContext(canApply: false, blockers: [
            SalesOrderPhase4Blocker(code: "X", message: "存在已完成装柜", targetType: "SALES_ORDER", targetID: "order-1"),
        ])
        #expect(SalesOrderPhase4Logic.validatePurchaseCorrection(
            context: blocked,
            confirmOrderNo: "SO/20261227-0001",
            reason: "误建采购"
        )?.contains("已完成装柜") == true)
    }

    @Test
    func fundChangeFiltersHideCategoriesAndCloseoutDiscrepancyDetectsMismatch() {
        let counts: [SalesOrderFundChangeCategory: Int] = [
            .receipt: 2,
            .purchase: 1,
            .invoiceCost: 0,
        ]
        let filters = SalesOrderPhase4Logic.fundChangeCategoryFilters(
            categoryCounts: counts,
            hiddenCategories: [.storage]
        )
        #expect(filters.first == .all)
        #expect(filters.contains(.receipt))
        #expect(filters.contains(.purchase))
        #expect(!filters.contains(.storage))
        #expect(!filters.contains(.invoiceCost))
    }

    private func date(_ string: String) -> Date {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Asia/Shanghai")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.date(from: "\(string) 12:00") ?? Date()
    }
}
