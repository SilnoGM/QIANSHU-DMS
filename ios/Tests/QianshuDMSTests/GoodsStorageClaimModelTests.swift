import Foundation
import Networking
@testable import SalesOrders
import ShipmentStorage
import Testing
@testable import QianshuDMS

@Suite("GoodsStorageClaimModel")
@MainActor
struct GoodsStorageClaimModelTests {
    @Test
    func loadOrdersFiltersOwnPendingAndExcludesOriginOrder() async {
        let sales = FakeSalesOrdersServing()
        let origin = salesOrderTestItem(id: "so-origin", orderNo: "SO/ORIGIN")
        let order = salesOrderTestItem(id: "order-1", orderNo: "SO/ORDER-1")
        sales.listHandler = { _ in
            SalesOrderPage(items: [origin, order], page: 1, pageSize: 100, total: 2)
        }
        let model = makeModel(sales: sales, storage: FakeGoodsStorageService())
        await model.loadOrdersIfNeeded()
        #expect(sales.listQueries.count == 1)
        let query = sales.listQueries[0]
        #expect(query.viewMode == .pending)
        #expect(query.statusSelection == .pending)
        #expect(query.issuerUserID == "u-2")
        #expect(query.page == 1)
        #expect(query.pageSize == 100)
        #expect(model.orders.map(\.id) == ["so-origin", "order-1"])
        #expect(model.orderOptions.map(\.id) == ["order-1"])
        #expect(model.orderSelectPlaceholder == "选择待采购的销售订单")
        #expect(model.selectedOrderDisplay == nil)
        await model.loadOrdersIfNeeded()
        #expect(sales.listQueries.count == 1)

        let emptySales = FakeSalesOrdersServing()
        emptySales.listHandler = { _ in SalesOrderPage(items: [], page: 1, pageSize: 100, total: 0) }
        let emptyModel = makeModel(sales: emptySales, storage: FakeGoodsStorageService())
        await emptyModel.loadOrdersIfNeeded()
        #expect(emptyModel.orderSelectPlaceholder == "暂无待采购订单")
        #expect(emptyModel.emptyOrderHint == "当前没有你本人负责且处于待采购阶段的销售订单。")
    }

    @Test
    func selectOrderLoadsDetailSyncsRecipientsAndResetsOverrides() async {
        let previews = [makeClaimPreview(lineID: "src-1", lineType: .catalog, productID: "prod-1", name: "产品甲", quantity: 2)]
        let items = [
            makeClaimItem(id: "ci-1", version: 2, codAmountTwd: "100.00"),
            makeClaimItem(id: "ci-2", version: 3, codAmountTwd: nil),
        ]
        let detail = makeClaimDetail(previews: previews, items: items)
        let sales = FakeSalesOrdersServing()
        let orderOne = makeOrderDetail(
            id: "order-1",
            orderNo: "SO/1",
            customerName: "陈先生",
            lines: [makeOrderLine(id: "line-1", lineNumber: 1, lineType: .catalog, productID: "prod-1", name: "产品甲", quantity: 2)]
        )
        let orderTwo = makeOrderDetail(
            id: "order-2",
            orderNo: "SO/2",
            customerName: "李女士",
            lines: [makeOrderLine(id: "line-2", lineNumber: 1, lineType: .catalog, productID: "prod-1", name: "产品甲", quantity: 2)]
        )
        sales.detailHandler = { id in id == "order-1" ? orderOne : orderTwo }
        let model = makeModel(sales: sales, storage: FakeGoodsStorageService(), detail: detail)
        await model.loadOrdersIfNeeded()
        model.setManualTarget(sourceID: "src-1", targetLineID: "line-x")
        model.setOverrideConfirmed(true)
        model.updateOverrideReason("原因")

        await model.selectOrder(id: "order-1")
        #expect(sales.detailIDs == ["order-1"])
        #expect(model.selectedOrderID == "order-1")
        #expect(model.selectedOrder?.id == "order-1")
        #expect(model.selectedOrderDisplay == "SO/1 · 陈先生")
        #expect(model.drafts["ci-1"]?.recipientName == "陈先生")
        #expect(model.drafts["ci-1"]?.recipientPhone == "0912345678")
        #expect(model.drafts["ci-1"]?.recipientAddress == "广东省深圳市南山区测试路 1 号")
        #expect(model.drafts["ci-1"]?.codAmountTwd == "100.00")
        #expect(model.drafts["ci-1"]?.codTouched == false)
        #expect(model.drafts["ci-2"]?.recipientName == "陈先生")
        #expect(model.manualTargets.isEmpty)
        #expect(!model.overrideConfirmed)
        #expect(model.overrideReason.isEmpty)
        #expect(model.mapping.complete)

        await model.selectOrder(id: "order-1")
        #expect(sales.detailIDs.count == 1)

        await model.selectOrder(id: "order-2")
        #expect(sales.detailIDs == ["order-1", "order-2"])
        #expect(model.drafts["ci-1"]?.recipientName == "李女士")
        #expect(model.selectedOrderDisplay == "SO/2 · 李女士")

        // 详情加载失败与重试。
        sales.detailHandler = { _ in
            throw SalesOrderError.network(.api(APIErrorResponse(
                statusCode: 404,
                code: "SALES_ORDER_NOT_FOUND",
                message: "目标销售订单不存在",
                fieldErrors: [:],
                requestId: nil
            )))
        }
        await model.selectOrder(id: "order-3")
        #expect(model.selectedOrder == nil)
        #expect(model.orderDetailErrorMessage == "目标销售订单不存在")
        sales.detailHandler = { id in
            makeOrderDetail(
                id: id,
                orderNo: "SO/3",
                customerName: "王先生",
                lines: [makeOrderLine(id: "line-3", lineNumber: 1, lineType: .catalog, productID: "prod-1", name: "产品甲", quantity: 2)]
            )
        }
        await model.retrySelectedOrder()
        #expect(model.orderDetailErrorMessage == nil)
        #expect(model.selectedOrder?.id == "order-3")
        #expect(model.drafts["ci-1"]?.recipientName == "王先生")
    }

    @Test
    func manualCustomMappingRequiresConfirmationAndSubmitsFrozenSnapshot() async {
        let previews = [
            makeClaimPreview(
                lineID: "src-1",
                lineType: .custom,
                normalizedNames: ["旧名"],
                name: "旧名",
                quantity: 1
            ),
        ]
        let items = [makeClaimItem(id: "ci-1", version: 2, codAmountTwd: "100.00")]
        let detail = makeClaimDetail(previews: previews, items: items)
        let sales = FakeSalesOrdersServing()
        let order = makeOrderDetail(
            id: "order-1",
            orderNo: "SO/1",
            customerName: "陈先生",
            lines: [makeOrderLine(id: "line-custom", lineNumber: 1, lineType: .custom, productID: nil, name: "新名", quantity: 1)]
        )
        sales.detailHandler = { _ in order }
        let storage = FakeGoodsStorageService()
        var keyCounter = 0
        let model = makeModel(
            sales: sales,
            storage: storage,
            detail: detail,
            idGenerator: {
                keyCounter += 1
                return "key-\(keyCounter)"
            }
        )
        await model.loadOrdersIfNeeded()
        await model.selectOrder(id: "order-1")
        #expect(model.manualTargetSources.map(\.lineID) == ["src-1"])
        #expect(model.hasCustomTargetLines)
        #expect(!model.mapping.complete)
        #expect(!model.canSubmit)
        #expect(model.mapping.unmatched.count == 1)
        #expect(model.mapping.requiresConfirmation == false)

        model.setManualTarget(sourceID: "src-1", targetLineID: "line-custom")
        #expect(model.mapping.complete)
        #expect(model.mapping.requiresConfirmation)
        #expect(model.mapping.rows.first?.mismatch == true)
        #expect(!model.canSubmit)
        model.setOverrideConfirmed(true)
        #expect(!model.canSubmit)
        model.updateOverrideReason(" 同一产品 ")
        #expect(model.canSubmit)

        // 修改装柜草稿会清除跨产品确认状态与原因。
        model.updateRecipientName(itemID: "ci-1", value: "新收件人")
        #expect(!model.overrideConfirmed)
        #expect(model.overrideReason.isEmpty)
        #expect(!model.canSubmit)
        model.setOverrideConfirmed(true)
        model.updateOverrideReason("同一产品")
        model.updateCodAmount(itemID: "ci-1", value: "12.5")
        #expect(!model.overrideConfirmed)
        #expect(!model.canSubmit)
        model.setOverrideConfirmed(true)
        model.updateOverrideReason(" 同一产品 ")
        #expect(model.canSubmit)

        storage.createClaimHandler = { _, _ in }
        await model.submit()
        #expect(model.completionMessage == "调货申请已提交")
        #expect(storage.claimCreations.count == 1)
        let creation = storage.claimCreations[0]
        #expect(creation.storageRecordID == "rec-1")
        let submission = creation.submission
        #expect(submission.salesOrderID == "order-1")
        #expect(submission.requestKey == "key-1")
        #expect(submission.lines == [
            ShipmentStorageClaimLinePayload(
                purchaseOrderLineID: "src-1",
                salesOrderLineID: "line-custom",
                quantity: 1,
                productMatchOverride: true,
                productMatchNote: "同一产品"
            ),
        ])
        #expect(submission.containerChanges.count == 1)
        #expect(submission.containerChanges[0].loadingItemID == "ci-1")
        #expect(submission.containerChanges[0].expectedVersion == 2)
        #expect(submission.containerChanges[0].recipientName == "新收件人")
        #expect(submission.containerChanges[0].recipientPhone == "0912345678")
        #expect(submission.containerChanges[0].codTouched == true)
        #expect(submission.containerChanges[0].codAmountTwd == "12.50")
        #expect(model.isFormLocked == false)
        #expect(model.canClose)
    }

    @Test
    func mappingIncompleteAndInvalidDraftsBlockOrReportErrors() async {
        let previews = [
            makeClaimPreview(
                lineID: "src-1",
                lineType: .custom,
                normalizedNames: ["旧名"],
                name: "旧名",
                quantity: 1
            ),
        ]
        let items = [makeClaimItem(id: "ci-1", version: 2, codAmountTwd: "100.00")]
        let detail = makeClaimDetail(previews: previews, items: items)
        let sales = FakeSalesOrdersServing()
        let order = makeOrderDetail(
            id: "order-1",
            orderNo: "SO/1",
            customerName: "陈先生",
            lines: [makeOrderLine(id: "line-catalog", lineNumber: 1, lineType: .catalog, productID: "prod-9", name: "目录产品", quantity: 1)]
        )
        sales.detailHandler = { _ in order }
        let storage = FakeGoodsStorageService()
        let model = makeModel(sales: sales, storage: storage, detail: detail)
        await model.loadOrdersIfNeeded()
        await model.selectOrder(id: "order-1")
        #expect(model.manualTargetSources.map(\.lineID) == ["src-1"])
        #expect(!model.hasCustomTargetLines)
        #expect(model.missingCustomTargetMessage.contains("旧名"))
        #expect(model.missingCustomTargetMessage.contains("无法映射到目录产品行"))
        #expect(model.unmatchedToDisplay.isEmpty)
        #expect(!model.mapping.complete)
        #expect(!model.canSubmit)
        await model.submit()
        #expect(storage.claimCreations.isEmpty)
        #expect(model.errorMessage == nil)

        // 使用可映射的目录产品重新校验草稿错误。
        let catalogDetail = makeClaimDetail(
            previews: [
                makeClaimPreview(
                    lineID: "src-1",
                    lineType: .catalog,
                    productID: "prod-9",
                    name: "目录产品",
                    quantity: 1
                ),
            ],
            items: items
        )
        let validModel = makeModel(sales: sales, storage: storage, detail: catalogDetail)
        await validModel.loadOrdersIfNeeded()
        await validModel.selectOrder(id: "order-1")
        #expect(validModel.mapping.complete)
        #expect(validModel.canSubmit)
        validModel.updateCodAmount(itemID: "ci-1", value: "abc")
        #expect(validModel.canSubmit)
        await validModel.submit()
        #expect(validModel.errorMessage == "请输入非负金额，最多保留两位小数。")
        #expect(storage.claimCreations.isEmpty)

        validModel.updateCodAmount(itemID: "ci-1", value: "12")
        validModel.updateRecipientName(itemID: "ci-1", value: "姓\u{01}")
        await validModel.submit()
        #expect(validModel.errorMessage == "收件人信息含有无效控制字符，请移除后重试。")

        validModel.updateRecipientName(itemID: "ci-1", value: String(repeating: "a", count: 129))
        await validModel.submit()
        #expect(validModel.errorMessage == "收件人信息超出长度限制，请缩短后重试。")

        validModel.updateRecipientName(itemID: "ci-1", value: "陈先生")
        await validModel.submit()
        #expect(storage.claimCreations.count == 1)
        #expect(validModel.completionMessage == "调货申请已提交")
    }

    @Test
    func unknownResultFreezesSubmissionAndBlocksEditsThenRetriesSameKey() async {
        let detail = makeClaimDetail(
            previews: [
                makeClaimPreview(
                    lineID: "src-1",
                    lineType: .catalog,
                    productID: "prod-9",
                    name: "目录产品",
                    quantity: 1
                ),
            ],
            items: [makeClaimItem(id: "ci-1", version: 2, codAmountTwd: "100.00")]
        )
        let sales = FakeSalesOrdersServing()
        let order = makeOrderDetail(
            id: "order-1",
            orderNo: "SO/1",
            customerName: "陈先生",
            lines: [makeOrderLine(id: "line-1", lineNumber: 1, lineType: .catalog, productID: "prod-9", name: "目录产品", quantity: 1)]
        )
        sales.detailHandler = { _ in order }
        let storage = FakeGoodsStorageService()
        storage.createClaimError = ShipmentStorageError.network(.transport)
        var keyCounter = 0
        let model = makeModel(
            sales: sales,
            storage: storage,
            detail: detail,
            idGenerator: {
                keyCounter += 1
                return "key-\(keyCounter)"
            }
        )
        await model.loadOrdersIfNeeded()
        await model.selectOrder(id: "order-1")
        await model.submit()
        #expect(model.isOutcomeUnknown)
        #expect(model.completionMessage == nil)
        #expect(!model.canClose)
        #expect(model.isFormLocked)
        #expect(model.canSubmit)
        #expect(model.submitButtonTitle == "重试确认")
        #expect(model.errorMessage == "暂时无法确认调货申请是否已提交，请再次点击“重试确认”核对结果。系统会重试同一次申请。")
        #expect(storage.claimCreations.count == 1)
        let first = storage.claimCreations[0].submission

        // 等待核对期间禁止编辑与切换订单。
        model.updateRecipientName(itemID: "ci-1", value: "被忽略")
        #expect(model.drafts["ci-1"]?.recipientName == "陈先生")
        await model.selectOrder(id: "order-1")
        #expect(sales.detailIDs.count == 1)

        storage.createClaimError = nil
        await model.submit()
        #expect(storage.claimCreations.count == 2)
        #expect(storage.claimCreations[1].submission == first)
        #expect(storage.claimCreations[1].submission.requestKey == "key-1")
        #expect(keyCounter == 1)
        #expect(model.completionMessage == "调货申请已提交")
        #expect(!model.isOutcomeUnknown)
        #expect(model.canClose)

        // 明确失败释放冻结、允许修改并换新键重提。
        let definiteStorage = FakeGoodsStorageService()
        definiteStorage.createClaimError = ShipmentStorageError.network(.api(APIErrorResponse(
            statusCode: 422,
            code: "SHIPMENT_STORAGE_CLAIM_RECIPIENT_REQUIRED",
            message: "收件人姓名格式无效",
            fieldErrors: [:],
            requestId: nil
        )))
        var definiteKeyCounter = 0
        let definiteModel = makeModel(
            sales: sales,
            storage: definiteStorage,
            detail: detail,
            idGenerator: {
                definiteKeyCounter += 1
                return "key-\(definiteKeyCounter)"
            }
        )
        await definiteModel.loadOrdersIfNeeded()
        await definiteModel.selectOrder(id: "order-1")
        await definiteModel.submit()
        #expect(definiteModel.errorMessage == "收件人姓名格式无效")
        #expect(!definiteModel.isOutcomeUnknown)
        #expect(definiteModel.canClose)
        #expect(definiteModel.canSubmit)
        definiteStorage.createClaimError = nil
        definiteModel.updateRecipientName(itemID: "ci-1", value: "新收件人")
        await definiteModel.submit()
        #expect(definiteStorage.claimCreations.count == 2)
        #expect(definiteStorage.claimCreations[0].submission.requestKey == "key-1")
        #expect(definiteStorage.claimCreations[1].submission.requestKey == "key-2")
        #expect(definiteStorage.claimCreations[1].submission.containerChanges[0].recipientName == "新收件人")
        #expect(definiteModel.completionMessage == "调货申请已提交")
    }

    @Test
    func orderErrorsUnauthorizedAndMissingServices() async {
        let detail = makeClaimDetail(previews: [], items: [])
        let sales = FakeSalesOrdersServing()
        sales.listHandler = { _ in
            throw SalesOrderError.network(.api(APIErrorResponse(
                statusCode: 422,
                code: "VALIDATION_FAILED",
                message: "订单查询失败",
                fieldErrors: [:],
                requestId: nil
            )))
        }
        let model = makeModel(sales: sales, storage: FakeGoodsStorageService(), detail: detail)
        await model.loadOrdersIfNeeded()
        #expect(model.ordersErrorMessage == "订单查询失败")
        sales.listHandler = { _ in SalesOrderPage(items: [], page: 1, pageSize: 100, total: 0) }
        await model.retryOrders()
        #expect(model.ordersErrorMessage == nil)

        var expired = false
        let unauthorizedSales = FakeSalesOrdersServing()
        unauthorizedSales.listHandler = { _ in throw SalesOrderError.missingToken }
        let unauthorizedModel = makeModel(
            sales: unauthorizedSales,
            storage: FakeGoodsStorageService(),
            detail: detail,
            onUnauthorized: { expired = true }
        )
        await unauthorizedModel.loadOrdersIfNeeded()
        #expect(expired)

        let missingServices = GoodsStorageClaimModel(
            detail: detail,
            storageService: nil,
            salesOrderService: nil,
            currentUserID: "u-2",
            onUnauthorized: {}
        )
        await missingServices.loadOrdersIfNeeded()
        #expect(missingServices.ordersErrorMessage == "销售订单服务暂不可用，请稍后重试")
        let storageMissing = GoodsStorageClaimModel(
            detail: detail,
            storageService: nil,
            salesOrderService: sales,
            currentUserID: "u-2",
            onUnauthorized: {}
        )
        await storageMissing.loadOrdersIfNeeded()
        await storageMissing.selectOrder(id: "order-1")
        // 无行可映射时不能提交；错误服务路径由直接 submit 校验保护的路径覆盖。
        #expect(!storageMissing.canSubmit)
    }

    // MARK: - 夹具

    private func makeModel(
        sales: FakeSalesOrdersServing,
        storage: FakeGoodsStorageService,
        detail: ShipmentStorageDetail? = nil,
        idGenerator: @escaping () -> String = { UUID().uuidString.lowercased() },
        onUnauthorized: @escaping @MainActor () -> Void = {}
    ) -> GoodsStorageClaimModel {
        GoodsStorageClaimModel(
            detail: detail ?? makeClaimDetail(previews: [], items: []),
            storageService: storage,
            salesOrderService: sales,
            currentUserID: "u-2",
            onUnauthorized: onUnauthorized,
            idGenerator: idGenerator
        )
    }

    private func makeClaimDetail(
        previews: [ShipmentStorageProductPreview],
        items: [ShipmentStorageContainerItem]
    ) -> ShipmentStorageDetail {
        let record = ShipmentStorageRecord(
            id: "rec-1",
            shipmentID: "ship-1",
            status: .inStorage,
            locationScope: .mainland,
            warehouseValue: "WH-1",
            warehouseLabel: "仓库",
            shipmentNo: "PKG/1",
            shippingMarkText: "MARK-1",
            containerMarks: [],
            lineSummary: ShipmentStorageLineSummary(
                lineCount: previews.count,
                totalQuantity: previews.reduce(0) { $0 + $1.quantity },
                previews: previews
            ),
            originPurchaseOrderNo: "PO/1",
            originPurchaseCreator: nil,
            originSalesOrderNo: "SO/ORIGIN",
            originIssuer: nil,
            originCustomerName: "原客户",
            originSalesOrderID: "so-origin",
            originIssuerUserID: "u-1",
            cost: ShipmentStorageCost(
                purchaseCostCny: "1600.00",
                packagingCostCny: "30.00",
                totalCostCny: "1630.00"
            ),
            claimRequest: nil,
            createdAt: Date(timeIntervalSince1970: 1_800_000_000)
        )
        return ShipmentStorageDetail(
            record: record,
            containerLoadingItems: items,
            locationEvents: [],
            costTransfers: []
        )
    }

    private func makeClaimPreview(
        lineID: String,
        lineType: ShipmentStorageLineType,
        productID: String? = nil,
        normalizedNames: [String] = [],
        name: String,
        quantity: Int
    ) -> ShipmentStorageProductPreview {
        ShipmentStorageProductPreview(
            lineID: lineID,
            lineNumber: 1,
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

    private func makeClaimItem(
        id: String,
        version: Int,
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
            recipientName: "旧名",
            recipientPhone: "0900",
            recipientAddress: "旧地址",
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

    private func makeOrderLine(
        id: String,
        lineNumber: Int,
        lineType: SalesOrderLineType,
        productID: String?,
        name: String,
        quantity: Int
    ) -> SalesOrderLine {
        SalesOrderLine(
            id: id,
            lineNumber: lineNumber,
            lineType: lineType,
            productID: productID,
            productNo: "P-1",
            productName: name,
            attributes: [],
            description: "",
            standardUnitPriceAmount: "100.00",
            actualUnitPriceAmount: "100.00",
            quantity: quantity,
            lineTotalAmount: "100.00"
        )
    }

    private func makeOrderDetail(
        id: String,
        orderNo: String,
        customerName: String,
        lines: [SalesOrderLine]
    ) -> SalesOrderDetail {
        SalesOrderDetail(
            id: id,
            orderNo: orderNo,
            orderDate: "2026-12-27",
            issuer: SalesOrderPerson(id: "u-1", name: "张三", avatarURL: ""),
            currency: .twd,
            customer: SalesOrderCustomer(
                name: customerName,
                phone: "0912345678",
                fbName: "",
                lineName: "",
                countryRegionName: "中国",
                provinceStateName: "广东省",
                cityName: "深圳市",
                addressDetail: "测试路 1 号",
                fullAddress: "广东省深圳市南山区测试路 1 号"
            ),
            amounts: SalesOrderAmounts(
                lineSubtotalAmount: "1900.00",
                agreedTotalAmount: "2000.00",
                depositDueAmount: "500.00",
                balanceDueAmount: "1500.00",
                receivedAmount: "500.00",
                outstandingAmount: "1500.00"
            ),
            orderStatus: .confirmed,
            fulfillmentStatus: .pending,
            paymentStatus: .unpaid,
            completionHold: nil,
            remark: "",
            isReplacementParts: false,
            version: 1,
            lines: lines,
            payments: [],
            documents: [],
            statusHistory: [],
            amountRevisions: [],
            createdAt: Date(timeIntervalSince1970: 1_800_000_000),
            updatedAt: Date(timeIntervalSince1970: 1_800_000_600)
        )
    }
}
