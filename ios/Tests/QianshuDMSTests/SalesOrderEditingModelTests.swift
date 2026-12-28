import Foundation
import Networking
import SalesOrders
import Testing
import UIKit
@testable import QianshuDMS

@Suite("销售订单开单/改单模型")
@MainActor
struct SalesOrderEditingModelTests {
    private let countryID = "11111111-1111-4111-8111-111111111111"
    private let provinceID = "22222222-2222-4222-8222-222222222222"
    private let cityID = "33333333-3333-4333-8333-333333333333"
    private let productID = "44444444-4444-4444-8444-444444444444"
    private let voucherID = "55555555-5555-4555-8555-555555555555"

    private func makeValidDraft() -> SalesOrderCreateDraft {
        var draft = SalesOrderCreateDraft(
            orderDate: SalesOrderEditingSupport.businessToday(),
            currency: .twd,
            customerName: "陈先生",
            customerPhone: "0912345678",
            region: SalesOrderRegionSelection(
                countryID: countryID,
                countryName: "中国台湾",
                provinceID: provinceID,
                provinceName: "台湾",
                cityID: cityID,
                cityName: "臺北市"
            ),
            addressDetail: "信义路1号",
            lines: [
                SalesOrderLineDraft(
                    id: "line-1",
                    lineType: .custom,
                    name: "测试产品",
                    actualUnitPriceAmount: "100.00",
                    quantity: "1"
                ),
            ],
            agreedTotalAmount: "100.00",
            depositDueAmount: "20.00",
            balanceDueAmount: "80.00",
            remark: "",
            voucher: SalesOrderVoucherDraft(
                mediaAssetID: voucherID,
                originalFilename: "voucher.jpg",
                mimeType: "image/jpeg",
                sizeBytes: "1024",
                timestamp: "20261227101530123"
            )
        )
        draft.customerFbName = ""
        draft.customerLineName = ""
        return draft
    }

    private func makeJpegData() throws -> Data {
        let size = CGSize(width: 2, height: 2)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { context in
            UIColor.systemBlue.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
        return try #require(image.jpegData(compressionQuality: 0.8))
    }

    @Test
    func createModelLoadsMetadataAndDefaultRegion() async {
        let fake = FakeSalesOrdersServing()
        fake.currencyCatalogHandler = {
            [
                SalesOrderCurrencyCatalogItem(code: "TWD", name: "新台币", symbol: "NT$", minorUnit: 2, isEnabled: true, sortOrder: 1),
                SalesOrderCurrencyCatalogItem(code: "MYR", name: "马币", symbol: "RM", minorUnit: 2, isEnabled: false, sortOrder: 2),
            ]
        }
        fake.regionOptionsHandler = { parentID in
            switch parentID {
            case nil:
                return [SalesOrderRegionOption(
                    id: "country-tc",
                    parentID: nil,
                    code: "TW",
                    name: "中国台湾",
                    englishName: "Taiwan",
                    level: .countryRegion,
                    isEnabled: true,
                    isEffectiveEnabled: true,
                    hasChildren: true
                )]
            case "country-tc":
                return [SalesOrderRegionOption(
                    id: "province-tw",
                    parentID: "country-tc",
                    code: "TW-TW",
                    name: "台湾",
                    englishName: "",
                    level: .provinceState,
                    isEnabled: true,
                    isEffectiveEnabled: true,
                    hasChildren: true
                )]
            default:
                return []
            }
        }
        var createdOrder: SalesOrderDetail?
        let model = SalesOrderCreateModel(
            currency: .twd,
            userDisplayName: "张三",
            service: fake,
            onUnauthorized: {},
            onCreated: { createdOrder = $0 }
        )
        #expect(!model.hasMeaningfulContent)
        await model.loadMetadataIfNeeded()
        #expect(model.enabledCurrencies == [.twd])
        #expect(model.metadataErrorMessage == nil)
        #expect(model.issuerDisplayName == "张三")
        #expect(model.draft.region.countryID == "country-tc")
        #expect(model.draft.region.provinceID == "province-tw")
        #expect(model.draft.region.cityID == nil)
        #expect(!model.hasMeaningfulContent)

        model.next()
        #expect(model.step == .base)
        #expect(model.fieldErrors[.orderDate] != nil)
        #expect(model.noticeMessage == "请先完成并修正当前步骤的必填资料")

        model.draft.orderDate = SalesOrderEditingSupport.businessToday()
        model.next()
        #expect(model.step == .customer)
        #expect(model.fieldErrors[.orderDate] == nil)
        #expect(createdOrder == nil)
    }

    @Test
    func createModelCashOnDeliveryPromptAndReviewFlow() async throws {
        let fake = FakeSalesOrdersServing()
        fake.currencyCatalogHandler = {
            [SalesOrderCurrencyCatalogItem(code: "TWD", name: "新台币", symbol: "NT$", minorUnit: 2, isEnabled: true, sortOrder: 1)]
        }
        fake.uploadTemporaryDocumentHandler = { purpose, _, _, mimeType in
            SalesOrderTemporaryDocument(
                mediaAssetID: "55555555-5555-4555-8555-555555555555",
                mimeType: mimeType,
                sizeBytes: "1024",
                originalFilename: "voucher.jpg"
            )
        }
        fake.createOrderHandler = { _, _ in salesOrderTestDetail() }
        var created: SalesOrderDetail?
        let model = SalesOrderCreateModel(
            currency: .twd,
            userDisplayName: "张三",
            service: fake,
            onUnauthorized: {},
            onCreated: { created = $0 }
        )
        var draft = makeValidDraft()
        draft.depositDueAmount = "0"
        draft.balanceDueAmount = "100.00"
        draft.voucher = nil
        model.draft = draft
        await model.loadMetadataIfNeeded()
        model.enterReview()
        #expect(!model.isReviewing)
        #expect(model.step == .documents)

        // 上传凭证。
        await model.uploadVoucher(data: try makeJpegData())
        #expect(model.draft.voucher?.mediaAssetID == voucherID)
        #expect(fake.uploadCalls.last?.0 == .issuanceVoucher)
        #expect(model.voucherTitle.contains("-出单凭证-"))

        model.returnToEdit()
        model.previousStep()
        #expect(model.step == .productsSales)
        model.next()
        #expect(model.isCashOnDeliveryPromptPresented)
        #expect(model.step == .productsSales)
        model.rejectCashOnDelivery()
        #expect(model.noticeMessage == "不是货到付款定金不可以为0")
        model.next()
        #expect(model.isCashOnDeliveryPromptPresented)
        model.confirmCashOnDelivery()
        #expect(model.step == .documents)

        model.next()
        #expect(model.isReviewing)
        model.requestSubmitConfirmation()
        #expect(model.isSubmitConfirmationPresented)
        await model.confirmSubmit()
        #expect(model.createdOrder?.id == "order-1")
        #expect(created?.orderNo == "SO/20261227-0001")
        #expect(fake.createOrderCalls.count == 1)
        #expect(fake.createOrderCalls.first?.0.count == 36)
        #expect(fake.createOrderCalls.first?.1.depositDueAmount == "0.00")
        #expect(fake.createOrderCalls.first?.1.voucherMediaAssetID == voucherID)
    }

    @Test
    func createModelKeepsIdempotencyKeyAndSnapshotWhenOutcomeUnknown() async {
        let fake = FakeSalesOrdersServing()
        var attempt = 0
        fake.createOrderHandler = { _, _ in
            attempt += 1
            if attempt == 1 {
                throw SalesOrderError.network(.transport)
            }
            return salesOrderTestDetail()
        }
        let model = SalesOrderCreateModel(
            currency: .twd,
            userDisplayName: "张三",
            service: fake,
            onUnauthorized: {},
            onCreated: { _ in }
        )
        model.draft = makeValidDraft()
        model.enterReview()
        #expect(model.isReviewing)
        model.requestSubmitConfirmation()
        await model.confirmSubmit()

        #expect(model.isOutcomeUnknown)
        #expect(model.isLockedForUnknownResult)
        #expect(!model.canEdit)
        #expect(model.createdOrder == nil)
        #expect(model.errorMessage?.contains("结果暂时无法确认") == true)
        #expect(fake.createOrderCalls.count == 1)
        let firstKey = fake.createOrderCalls[0].0
        let firstInput = fake.createOrderCalls[0].1

        await model.retryUnknownSubmission()
        #expect(!model.isOutcomeUnknown)
        #expect(model.createdOrder != nil)
        #expect(fake.createOrderCalls.count == 2)
        #expect(fake.createOrderCalls[1].0 == firstKey)
        #expect(fake.createOrderCalls[1].1 == firstInput)
    }

    @Test
    func createModelMapsServerErrorsAndJumpsToEarliestStep() async {
        let fake = FakeSalesOrdersServing()
        fake.createOrderHandler = { _, _ in
            throw SalesOrderError.network(.api(APIErrorResponse(
                statusCode: 422,
                code: "VALIDATION_FAILED",
                message: "提交失败",
                fieldErrors: [
                    "customer.phone": ["电话无效"],
                    "lines.0.quantity": ["数量无效"],
                ],
                requestId: "req-1"
            )))
        }
        let model = SalesOrderCreateModel(
            currency: .twd,
            userDisplayName: "张三",
            service: fake,
            onUnauthorized: {},
            onCreated: { _ in }
        )
        model.draft = makeValidDraft()
        model.enterReview()
        model.requestSubmitConfirmation()
        await model.confirmSubmit()

        #expect(!model.isReviewing)
        #expect(model.step == .customer)
        #expect(model.fieldErrors[.customerPhone] == "电话无效")
        #expect(model.fieldErrors[.line(index: 0, field: .quantity)] == "数量无效")
        #expect(model.errorMessage == "提交失败")
        #expect(!model.isOutcomeUnknown)
    }

    @Test
    func createModelAbandonUnknownResetsForm() async {
        let fake = FakeSalesOrdersServing()
        fake.createOrderHandler = { _, _ in
            throw SalesOrderError.network(.decoding)
        }
        let model = SalesOrderCreateModel(
            currency: .twd,
            userDisplayName: "张三",
            service: fake,
            onUnauthorized: {},
            onCreated: { _ in }
        )
        model.draft = makeValidDraft()
        model.enterReview()
        model.requestSubmitConfirmation()
        await model.confirmSubmit()
        #expect(model.isOutcomeUnknown)

        await model.abandonUnknownSubmission()
        #expect(!model.isOutcomeUnknown)
        #expect(model.createdOrder == nil)
        #expect(model.step == .base)
        #expect(model.hasMeaningfulContent == false)
        #expect(model.noticeMessage?.contains("表单已重置") == true)
    }

    @Test
    func editModelLoadsContextSavesInfoAndHandlesConflict() async throws {
        let fake = FakeSalesOrdersServing()
        fake.editContextHandler = { id in salesOrderTestEditContext(id: id) }
        fake.updateInfoHandler = { id, input in
            salesOrderTestEditContext(id: id, version: input.expectedVersion + 1)
        }
        var changedCount = 0
        let model = SalesOrderEditModel(
            orderID: "order-1",
            service: fake,
            onUnauthorized: {},
            onOrderChanged: { changedCount += 1 }
        )
        await model.loadIfNeeded()
        #expect(model.context?.version == 4)
        #expect(model.infoDraft?.name == "陈先生")
        #expect(!model.canSaveInfo)
        #expect(!model.hasUnsavedChanges)

        var draft = try #require(model.infoDraft)
        draft.phone = "0988888888"
        draft.reason = "客户更正电话"
        model.infoDraft = draft
        #expect(model.canSaveInfo)
        #expect(model.hasUnsavedChanges)

        await model.saveInfo()
        #expect(changedCount == 1)
        #expect(model.context?.version == 5)
        #expect(model.infoSuccessMessage == "订单信息已保存")
        #expect(model.infoDraft?.reason == "")
        let input = fake.infoUpdateCalls.first?.1
        #expect(input?.expectedVersion == 4)
        #expect(input?.customer.phone == "0988888888")
        #expect(input?.reason == "客户更正电话")
        #expect(input?.remark == "尽快发货")

        // 409 版本冲突。
        fake.updateInfoHandler = { _, _ in
            throw SalesOrderError.network(.api(APIErrorResponse(
                statusCode: 409,
                code: "SALES_ORDER_EDIT_VERSION_CONFLICT",
                message: "订单已被修改",
                requestId: "req-2"
            )))
        }
        draft = try #require(model.infoDraft)
        draft.phone = "0977777777"
        draft.reason = "再次修改"
        model.infoDraft = draft
        await model.saveInfo()
        #expect(model.infoConflictMessage != nil)
        #expect(model.infoErrorMessage == "订单已被修改")
        #expect(changedCount == 1)
    }

    @Test
    func editModelProductTabEligibilityAndSaveWithDepositConfirmation() async throws {
        let baseContext = salesOrderTestEditContext(id: "order-1")
        let baseProductContext = salesOrderTestProductEditContext(orderID: "order-1")
        let updatedProductContext = SalesOrderProductEditContext(
            order: SalesOrderProductEditOrder(
                id: "order-1",
                orderNo: "SO/20261227-0001",
                customerName: "陈先生",
                currency: .twd,
                orderStatus: .confirmed,
                fulfillmentStatus: .preparing,
                paymentStatus: .partiallyPaid,
                version: 5
            ),
            amounts: SalesOrderProductEditAmounts(
                lineSubtotalAmount: "300.00",
                agreedTotalAmount: "400.00",
                depositDueAmount: "400.00",
                balanceDueAmount: "0.00",
                paidAmount: "500.00",
                outstandingAmount: "0.00"
            ),
            existingLines: [
                SalesOrderProductEditLine(
                    id: "line-1",
                    lineNumber: 1,
                    lineType: .catalog,
                    productID: "product-1",
                    productNo: "P0001",
                    productName: "破碎机",
                    supplierValue: "供应商A",
                    description: nil,
                    standardUnitPriceAmount: "2000.00",
                    actualUnitPriceAmount: "300.00",
                    quantity: 1,
                    lineTotalAmount: "300.00",
                    activePurchasedQuantity: 0,
                    canDecrease: true,
                    mainImage: nil
                ),
            ],
            availableLineCapacity: 99
        )
        let fake = FakeSalesOrdersServing()
        fake.editContextHandler = { id in salesOrderTestEditContext(id: id) }
        var productContextCalls = 0
        fake.productEditContextHandler = { _ in
            productContextCalls += 1
            return productContextCalls == 1 ? baseProductContext : updatedProductContext
        }
        fake.updateProductsHandler = { _, input in
            SalesOrderProductsUpdateResult(
                salesOrderID: "order-1",
                previousVersion: input.expectedVersion,
                version: input.expectedVersion + 1,
                addedLineIDs: [],
                updatedLineIDs: ["line-1"],
                removedLineIDs: [],
                amountDelta: "-1600.00",
                fulfillmentStatus: .preparing,
                paymentStatus: .partiallyPaid,
                depositReduced: true,
                amounts: updatedProductContext.amounts
            )
        }
        var changedCount = 0
        let model = SalesOrderEditModel(
            orderID: "order-1",
            service: fake,
            onUnauthorized: {},
            onOrderChanged: { changedCount += 1 }
        )
        await model.loadIfNeeded()
        #expect(model.productUnavailableReason == nil)
        await model.selectTab(.products)
        #expect(model.tab == .products)
        #expect(model.productContext?.order.version == 4)
        #expect(productContextCalls == 1)

        model.updateProductLine(id: "line-1", field: .actualUnitPriceAmount, value: "300")
        let preview = try #require(model.productPreview)
        #expect(preview.requiresDepositReduction)
        #expect(preview.agreedTotalAmount == "400.00")
        #expect(preview.depositDueAmount == "400.00")

        // 数量低于已采购数量会给出错误（先模拟有采购锁定的上下文较复杂，这里验证删除/修改与确认提交）。
        model.requestProductSave()
        let prompt = try #require(model.productSavePrompt)
        #expect(prompt.confirmTitle == "确认调整定金并保存")
        #expect(prompt.input.confirmDepositReduction)
        #expect(prompt.input.existingLines[0].desiredQuantity == 1)
        #expect(prompt.input.existingLines[0].actualUnitPriceAmount == "300.00")
        await model.confirmProductSave()
        #expect(model.productSavePrompt == nil)
        #expect(model.productSuccessMessage == "销售订单产品已更新")
        #expect(changedCount == 1)
        #expect(model.context?.version == 5)
        #expect(model.productContext?.order.version == 5)
        #expect(model.productContext?.amounts.agreedTotalAmount == "400.00")
        #expect(productContextCalls == 2)
        #expect(fake.productsUpdateCalls.first?.1.expectedVersion == 4)
        #expect(fake.productsUpdateCalls.first?.1.confirmDepositReduction == true)

        // 订单进入海运后产品页签不可用。
        fake.editContextHandler = { id in
            salesOrderTestEditContext(id: id, fulfillmentStatus: .seaTransit)
        }
        let seaModel = SalesOrderEditModel(
            orderID: "order-1",
            service: fake,
            onUnauthorized: {},
            onOrderChanged: {}
        )
        await seaModel.loadIfNeeded()
        #expect(seaModel.productUnavailableReason == "订单已进入海运或已签收，不能修改产品")
        await seaModel.selectTab(.products)
        #expect(seaModel.productContext == nil)
    }

    @Test
    func editModelMapsProductConflictAndValidationErrors() async {
        let baseContext = salesOrderTestEditContext(id: "order-1")
        let baseProductContext = salesOrderTestProductEditContext(orderID: "order-1")
        let fake = FakeSalesOrdersServing()
        fake.editContextHandler = { _ in baseContext }
        fake.productEditContextHandler = { _ in baseProductContext }
        fake.updateProductsHandler = { _, _ in
            throw SalesOrderError.network(.api(APIErrorResponse(
                statusCode: 409,
                code: "SALES_ORDER_PRODUCT_EDIT_VERSION_CONFLICT",
                message: "版本已变化",
                requestId: "req-3"
            )))
        }
        let model = SalesOrderEditModel(
            orderID: "order-1",
            service: fake,
            onUnauthorized: {},
            onOrderChanged: {}
        )
        await model.loadIfNeeded()
        await model.selectTab(.products)
        model.updateProductLine(id: "line-1", field: .actualUnitPriceAmount, value: "1800")
        model.requestProductSave()
        await model.confirmProductSave()
        #expect(model.productConflictMessage != nil)
        #expect(model.productErrorMessage == "版本已变化")
    }

    @Test
    func productPickerSendsCategoryAndProductHeadFilters() async {
        let fake = FakeSalesOrdersServing()
        fake.supplierOptionsHandler = {
            [SalesOrderSupplierOption(value: "supplier-a", label: "供应商A", isEnabled: true)]
        }
        fake.productOptionsHandler = { query in
            SalesOrderProductOptionPage(
                items: [],
                categories: [
                    SalesOrderProductOptionCategory(
                        name: "焚烧炉",
                        count: 2,
                        productHeads: [
                            SalesOrderProductOptionHead(name: "单相", count: 1),
                            SalesOrderProductOptionHead(name: "三相", count: 1),
                        ]
                    ),
                ],
                unclassifiedCount: 0,
                page: query.page,
                pageSize: query.pageSize,
                total: 0
            )
        }
        let model = SalesOrderProductPickerModel(
            context: .create(currency: .twd),
            service: fake,
            onUnauthorized: {}
        )
        await model.loadIfNeeded()
        #expect(model.selectedSupplier?.value == "supplier-a")
        #expect(model.categories.first?.name == "焚烧炉")
        #expect(model.availableProductHeads.isEmpty)
        #expect(fake.productOptionsQueries.last?.productHeadName == nil)

        await model.selectCategory(.category("焚烧炉"))
        #expect(fake.productOptionsQueries.last?.categoryName == "焚烧炉")
        #expect(fake.productOptionsQueries.last?.productHeadName == nil)
        #expect(model.availableProductHeads.map(\.name) == ["单相", "三相"])

        await model.selectProductHead("单相")
        #expect(model.selectedProductHeadName == "单相")
        #expect(fake.productOptionsQueries.last?.categoryName == "焚烧炉")
        #expect(fake.productOptionsQueries.last?.productHeadName == "单相")

        // 切换分类会清除二级产品头并回到第 1 页。
        await model.selectCategory(.category("风机"))
        #expect(model.selectedProductHeadName == nil)
        #expect(fake.productOptionsQueries.last?.categoryName == "风机")
        #expect(fake.productOptionsQueries.last?.productHeadName == nil)
    }

    @Test
    func editModelReloadProductContextPreservesLegalDraft() async throws {
        let baseContext = salesOrderTestEditContext(id: "order-1")
        let baseProductContext = salesOrderTestProductEditContext(orderID: "order-1")
        let newProductContext = SalesOrderProductEditContext(
            order: SalesOrderProductEditOrder(
                id: "order-1",
                orderNo: "SO/20261227-0001",
                customerName: "陈先生",
                currency: .twd,
                orderStatus: .confirmed,
                fulfillmentStatus: .preparing,
                paymentStatus: .partiallyPaid,
                version: 6
            ),
            amounts: baseProductContext.amounts,
            existingLines: baseProductContext.existingLines,
            availableLineCapacity: 99
        )
        let fake = FakeSalesOrdersServing()
        fake.editContextHandler = { _ in baseContext }
        var calls = 0
        fake.productEditContextHandler = { _ in
            calls += 1
            return calls == 1 ? baseProductContext : newProductContext
        }
        let model = SalesOrderEditModel(
            orderID: "order-1",
            service: fake,
            onUnauthorized: {},
            onOrderChanged: {}
        )
        await model.loadIfNeeded()
        await model.selectTab(.products)
        model.updateProductLine(id: "line-1", field: .actualUnitPriceAmount, value: "1800")
        model.addCustomLine()
        let customID = try #require(model.productDraft.lines.last?.id)
        model.updateProductLine(id: customID, field: .name, value: "临时配件")

        await model.reloadProductContext()
        #expect(model.productContext?.order.version == 6)
        #expect(model.productDraft.lines.count == 2)
        #expect(model.productDraft.lines.first?.id == "line-1")
        #expect(model.productDraft.lines.first?.actualUnitPriceAmount == "1800")
        #expect(model.productDraft.lines.last?.name == "临时配件")
        #expect(model.productDraft.lines.last?.existingLineID == nil)
    }

    @Test
    func imageStoreCachesProductOptionImagesByScope() async throws {
        let store = SalesOrderImageStore()
        let counter = ImageCallCounter()
        let imageData = try makeJpegData()
        store.configureOptionLoaders(
            create: { _, _, _ in
                counter.value += 1
                return imageData
            },
            edit: { _, _, _ in
                counter.value += 10
                return imageData
            }
        )
        let createImage = await store.loadOptionImage(
            scope: .create(currency: .twd),
            productID: "product-1",
            mediaID: "media-1"
        )
        #expect(createImage != nil)
        #expect(counter.value == 1)
        let cached = await store.loadOptionImage(
            scope: .create(currency: .twd),
            productID: "product-1",
            mediaID: "media-1"
        )
        #expect(cached != nil)
        #expect(counter.value == 1)

        let editImage = await store.loadOptionImage(
            scope: .edit(orderID: "order-1"),
            productID: "product-1",
            mediaID: "media-1"
        )
        #expect(editImage != nil)
        #expect(counter.value == 11)

        store.clear()
        #expect(store.optionImage(
            scope: .create(currency: .twd),
            productID: "product-1",
            mediaID: "media-1"
        ) == nil)
        #expect(store.optionImage(
            scope: .edit(orderID: "order-1"),
            productID: "product-1",
            mediaID: "media-1"
        ) == nil)
    }
}

private final class ImageCallCounter: @unchecked Sendable {
    var value = 0
}
