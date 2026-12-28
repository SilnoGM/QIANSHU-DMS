import Foundation
import Networking
import Testing
@testable import SalesOrders

@Suite("SalesOrdersEditingLogic")
struct SalesOrdersEditingLogicTests {
    private let countryID = "11111111-1111-4111-8111-111111111111"
    private let provinceID = "22222222-2222-4222-8222-222222222222"
    private let cityID = "33333333-3333-4333-8333-333333333333"
    private let productID = "44444444-4444-4444-8444-444444444444"
    private let voucherID = "55555555-5555-4555-8555-555555555555"
    private let taiwanRegion = SalesOrderRegionSelection(
        countryID: "11111111-1111-4111-8111-111111111111",
        countryName: "中国台湾",
        provinceID: "22222222-2222-4222-8222-222222222222",
        provinceName: "台湾",
        cityID: "33333333-3333-4333-8333-333333333333",
        cityName: "臺北市"
    )

    private func validDraft() -> SalesOrderCreateDraft {
        SalesOrderCreateDraft(
            orderDate: "2026-12-27",
            currency: .twd,
            customerName: "陈先生",
            customerPhone: "0912345678",
            customerFbName: "Chen",
            customerLineName: "",
            region: taiwanRegion,
            addressDetail: "信义路 一段 1 号",
            lines: [
                SalesOrderLineDraft(
                    id: "line-new-1",
                    lineType: .catalog,
                    productID: productID,
                    productNo: "P0001",
                    name: "破碎机",
                    description: "",
                    standardUnitPriceAmount: "2000.00",
                    actualUnitPriceAmount: "1900",
                    quantity: "2",
                    supplierValue: "供应商A"
                ),
            ],
            agreedTotalAmount: "3800",
            depositDueAmount: "800.00",
            balanceDueAmount: "3000",
            remark: "  尽快发货  ",
            isReplacementParts: false,
            voucher: SalesOrderVoucherDraft(
                mediaAssetID: voucherID,
                originalFilename: "voucher.jpg",
                mimeType: "image/jpeg",
                sizeBytes: "1024",
                timestamp: "20261227101530123"
            )
        )
    }

    @Test
    func amountArithmeticHandlesLargeExactValues() {
        #expect(SalesOrderEditingSupport.canonicalAmount("0") == "0.00")
        #expect(SalesOrderEditingSupport.canonicalAmount("12.5") == "12.50")
        #expect(SalesOrderEditingSupport.canonicalAmount("001") == nil)
        #expect(SalesOrderEditingSupport.canonicalAmount("-1") == nil)
        #expect(SalesOrderEditingSupport.canonicalAmount("1.234") == nil)
        #expect(SalesOrderEditingSupport.canonicalAmount("") == nil)

        let maxString = "99999999999999999999999999.99"
        let amount = SalesOrderAmount(maxString)!
        #expect(amount.canonicalString == maxString)
        let doubled = amount + amount
        #expect(doubled.canonicalString == "199999999999999999999999999.98")
        let delta = doubled - amount
        #expect(delta.canonicalString == maxString)
        #expect((SalesOrderAmount("12.50")! * 3).canonicalString == "37.50")
        #expect((SalesOrderAmount("12.50")! - SalesOrderAmount("20.00")!).canonicalString == "-7.50")
        #expect((SalesOrderAmount("100.00")! - SalesOrderAmount("100.00")!).canonicalString == "0.00")
        #expect(SalesOrderEditingSupport.trimTrailingDecimalZeros("100.00") == "100")
        #expect(SalesOrderEditingSupport.trimTrailingDecimalZeros("12.50") == "12.5")
        #expect(SalesOrderEditingSupport.trimTrailingDecimalZeros("0.00") == "0")
    }

    @Test
    func orderDateMustBeRealAndNotFuture() {
        let today = SalesOrderEditingSupport.businessToday()
        #expect(SalesOrderEditingSupport.isValidOrderDate(today))
        #expect(!SalesOrderEditingSupport.isValidOrderDate("2026-02-30"))
        #expect(!SalesOrderEditingSupport.isValidOrderDate("2099-01-01"))
        #expect(!SalesOrderEditingSupport.isValidOrderDate("2026/12/27"))
        #expect(SalesOrderEditingSupport.isValidOrderDate("2026-12-27", today: "2026-12-27"))
    }

    @Test
    func addressDuplicateValidationMatchesRegionVariantsAndTaiwanFold() {
        let taipei = SalesOrderRegionSelection(
            countryID: countryID,
            countryName: "中国台湾",
            provinceID: provinceID,
            provinceName: "台湾",
            cityID: cityID,
            cityName: "臺北市"
        )
        #expect(SalesOrderAddressValidator.normalizedAddressDetail(" 台北市 信义路　一段\t1号 ") == "台北市信义路一段1号")
        #expect(SalesOrderAddressValidator.containsSelectedRegion(
            addressDetail: "台北市信义路一段",
            region: taipei
        ))
        #expect(SalesOrderAddressValidator.containsSelectedRegion(
            addressDetail: "台湾台北市信义路一段",
            region: taipei
        ))
        #expect(!SalesOrderAddressValidator.containsSelectedRegion(
            addressDetail: "信义路一段",
            region: taipei
        ))

        let hsinchuCounty = SalesOrderRegionSelection(
            countryID: countryID,
            countryName: "中國台灣",
            provinceID: provinceID,
            provinceName: "台灣",
            cityID: cityID,
            cityName: "新竹縣"
        )
        // 新竹县简称 + 不同行政后缀（市）不算重复。
        #expect(!SalesOrderAddressValidator.containsSelectedRegion(
            addressDetail: "台湾新竹市东区",
            region: hsinchuCounty
        ))
        #expect(SalesOrderAddressValidator.containsSelectedRegion(
            addressDetail: "台湾新竹县竹北市",
            region: hsinchuCounty
        ))
        #expect(SalesOrderAddressValidator.containsSelectedRegion(
            addressDetail: "新竹县竹北市",
            region: hsinchuCounty
        ))

        let malaysia = SalesOrderRegionSelection(
            countryID: countryID,
            countryName: "马来西亚",
            provinceID: provinceID,
            provinceName: "雪兰莪",
            cityID: cityID,
            cityName: "八打灵再也"
        )
        #expect(SalesOrderAddressValidator.containsSelectedRegion(
            addressDetail: "雪兰莪八打灵再也 SS2",
            region: malaysia
        ))
        #expect(!SalesOrderAddressValidator.containsSelectedRegion(
            addressDetail: "吉隆坡市中心",
            region: malaysia
        ))
    }

    @Test
    func createValidationReportsEmptyFieldsAndStepErrors() {
        let empty = SalesOrderCreateDraft()
        let errors = SalesOrderCreateLogic.validate(draft: empty)
        #expect(errors[.orderDate] != nil)
        #expect(errors[.customerName] != nil)
        #expect(errors[.customerPhone] != nil)
        #expect(errors[.region] != nil)
        #expect(errors[.addressDetail] != nil)
        #expect(errors[.lines] != nil)
        #expect(errors[.agreedTotalAmount] != nil)
        #expect(errors[.depositDueAmount] != nil)
        #expect(errors[.balanceDueAmount] != nil)
        #expect(errors[.issuanceVoucher] != nil)
        #expect(SalesOrderCreateLogic.earliestErrorStep(errors) == .base)

        let stepBaseOnly = SalesOrderCreateLogic.validateStep(.base, draft: empty)
        #expect(stepBaseOnly.keys.allSatisfy { $0.step == .base })
        #expect(stepBaseOnly[.orderDate] != nil)
    }

    @Test
    func createValidationEnforcesAmountEquationsAndLineFields() {
        var draft = validDraft()
        draft.lines[0].actualUnitPriceAmount = "1900.00"
        draft.agreedTotalAmount = "3800.00"
        draft.depositDueAmount = "800.00"
        draft.balanceDueAmount = "3000.01"
        let balanceErrors = SalesOrderCreateLogic.validate(draft: draft)
        #expect(balanceErrors[.balanceDueAmount] == "定金与尾款之和必须等于销售总价")

        draft.balanceDueAmount = "3000.00"
        draft.agreedTotalAmount = "3700.00"
        let agreedErrors = SalesOrderCreateLogic.validate(draft: draft)
        #expect(agreedErrors[.agreedTotalAmount] == "手填销售总价必须与产品明细汇总一致")

        draft.agreedTotalAmount = "3800.00"
        draft.lines[0].quantity = "0"
        draft.lines[0].actualUnitPriceAmount = "1.234"
        let lineErrors = SalesOrderCreateLogic.validate(draft: draft)
        #expect(lineErrors[.line(index: 0, field: .quantity)] != nil)
        #expect(lineErrors[.line(index: 0, field: .actualUnitPriceAmount)] != nil)

        draft = validDraft()
        draft.orderDate = "2099-01-01"
        draft.remark = String(repeating: "备", count: 1001)
        let baseErrors = SalesOrderCreateLogic.validate(draft: draft)
        #expect(baseErrors[.orderDate] == "出单日期只能选择今天或历史日期")
        #expect(baseErrors[.remark] != nil)

        draft = validDraft()
        draft.addressDetail = "台北市信义路一段"
        let addressErrors = SalesOrderCreateLogic.validate(draft: draft)
        #expect(addressErrors[.addressDetail] == "详细地址请勿重复填写已选地区")
    }

    @Test
    func createBuildProducesNormalizedPayloadAndExplicitNulls() throws {
        var draft = validDraft()
        draft.orderDate = SalesOrderEditingSupport.businessToday()
        draft.customerFbName = " Chen "
        draft.customerLineName = "   "
        draft.remark = "   "
        draft.lines.append(SalesOrderLineDraft(
            id: "line-new-2",
            lineType: .custom,
            name: " 临时产品 ",
            description: "  加急  ",
            actualUnitPriceAmount: "0",
            quantity: "1"
        ))
        draft.agreedTotalAmount = "3800"
        draft.depositDueAmount = "0"
        draft.balanceDueAmount = "3800"
        draft.isReplacementParts = true

        let result = SalesOrderCreateLogic.buildCreateInput(from: draft)
        guard case .success(let input) = result else {
            Issue.record("应构建成功，实际为 \(result)")
            return
        }
        #expect(input.orderDate == draft.orderDate)
        #expect(input.currency == .twd)
        #expect(input.customer.name == "陈先生")
        #expect(input.customer.fbName == "Chen")
        #expect(input.customer.lineName == nil)
        #expect(input.customer.addressDetail == "信义路一段1号")
        #expect(input.lines.count == 2)
        #expect(input.lines[0].lineType == .catalog)
        #expect(input.lines[0].productID == productID)
        #expect(input.lines[0].name == nil)
        #expect(input.lines[0].description == nil)
        #expect(input.lines[0].actualUnitPriceAmount == "1900.00")
        #expect(input.lines[0].quantity == 2)
        #expect(input.lines[1].lineType == .custom)
        #expect(input.lines[1].productID == nil)
        #expect(input.lines[1].name == "临时产品")
        #expect(input.lines[1].description == "加急")
        #expect(input.agreedTotalAmount == "3800.00")
        #expect(input.depositDueAmount == "0.00")
        #expect(input.balanceDueAmount == "3800.00")
        #expect(input.voucherMediaAssetID == voucherID)
        #expect(input.remark == nil)
        #expect(input.isReplacementParts)
        #expect(SalesOrderCreateLogic.linesSubtotalAmount(lines: draft.lines)?.canonicalString == "3800.00")

        var invalid = validDraft()
        invalid.voucher = SalesOrderVoucherDraft(
            mediaAssetID: "not-a-uuid",
            originalFilename: "v",
            mimeType: "image/jpeg",
            sizeBytes: "1",
            timestamp: ""
        )
        invalid.orderDate = SalesOrderEditingSupport.businessToday()
        if case .success = SalesOrderCreateLogic.buildCreateInput(from: invalid) {
            Issue.record("非法凭证 ID 不应构建成功")
        }
    }

    @Test
    func createServerErrorsMapToFieldsAndRuleCodes() {
        let mapped = SalesOrderCreateLogic.mapServerFieldErrors([
            "lines.1.quantity": ["数量必须为正整数"],
            "customer.cityId": ["地区不可用"],
            "issuanceVoucher.mediaAssetId": ["凭证不可用"],
            "unknown.path": ["未知错误"],
        ])
        #expect(mapped[.line(index: 1, field: .quantity)] == "数量必须为正整数")
        #expect(mapped[.region] == "地区不可用")
        #expect(mapped[.issuanceVoucher] == "凭证不可用")
        #expect(mapped.keys.count == 3)
        #expect(SalesOrderCreateLogic.mapServerCode(
            "ADDRESS_DETAIL_CONTAINS_SELECTED_REGION",
            message: ""
        ) == .addressDetail)
        #expect(SalesOrderCreateLogic.mapServerCode(
            "SALES_ORDER_TOTAL_MISMATCH",
            message: ""
        ) == .agreedTotalAmount)
        #expect(SalesOrderCreateLogic.mapServerCode("UNKNOWN", message: "") == nil)
    }

    @Test
    func documentTitleUsesCustomerNameTimestampAndCapsLength() {
        let timestamp = SalesOrderEditingSupport.documentTitleTimestamp(
            Date(timeIntervalSince1970: 1_800_000_000)
        )
        #expect(timestamp.count == 17)
        #expect(SalesOrderEditingSupport.documentTitle(customerName: "林耀昇", timestamp: timestamp)
            == "林耀昇-出单凭证-\(timestamp)")
        #expect(SalesOrderEditingSupport.documentTitle(customerName: "  ", timestamp: timestamp)
            == "未填写客户-出单凭证-\(timestamp)")
        let longName = String(repeating: "客", count: 200)
        let title = SalesOrderEditingSupport.documentTitle(customerName: longName, timestamp: timestamp)
        #expect(SalesOrderEditingSupport.codePointCount(title) == 128)
        #expect(title.hasSuffix("-出单凭证-\(timestamp)"))
    }

    @Test
    func infoEditValidationPayloadAndChanges() {
        let context = salesOrderTestEditContext()
        var draft = SalesOrderInfoEditDraft(context: context)
        #expect(!SalesOrderEditLogic.hasInfoChanges(context: context, draft: draft))
        #expect(!SalesOrderEditLogic.validateInfo(draft).isEmpty)

        draft.reason = "  客户更正电话 "
        draft.phone = " 0988888888 "
        draft.remark = "   "
        #expect(SalesOrderEditLogic.hasInfoChanges(context: context, draft: draft))
        let result = SalesOrderEditLogic.buildInfoUpdate(context: context, draft: draft)
        guard case .success(let input) = result else {
            Issue.record("应构建成功，实际为 \(result)")
            return
        }
        #expect(input.expectedVersion == context.version)
        #expect(input.reason == "客户更正电话")
        #expect(input.customer.phone == "0988888888")
        #expect(input.customer.fbName == "Chen")
        #expect(input.customer.lineName == nil)
        #expect(input.remark == nil)
        #expect(input.customer.countryRegionID == "region-country")

        draft.region.cityID = nil
        let errors = SalesOrderEditLogic.validateInfo(draft)
        #expect(errors[.region] == "请选择完整的三级地区")

        let mapped = SalesOrderEditLogic.mapInfoServerFieldErrors([
            "customer.addressDetail": ["地址不能重复填写地区"],
            "reason": ["原因无效"],
        ])
        #expect(mapped[.addressDetail] == "地址不能重复填写地区")
        #expect(mapped[.reason] == "原因无效")
        #expect(SalesOrderEditLogic.mapInfoServerCode(
            "ADDRESS_DETAIL_CONTAINS_SELECTED_REGION",
            message: ""
        )[.addressDetail] != nil)
    }

    @Test
    func productEditPreviewHandlesDeltaAndDepositReduction() {
        let context = salesOrderTestProductEditContext()
        var draft = SalesOrderEditLogic.productEditDraft(context: context)
        #expect(draft.lines.count == 1)
        #expect(draft.lines[0].actualUnitPriceAmount == "1900")

        if case .success(let preview) = SalesOrderEditLogic.previewProductEdit(context: context, draft: draft) {
            #expect(preview.amountDelta == "0.00")
            #expect(preview.agreedTotalAmount == "2000.00")
            #expect(preview.requiresDepositReduction == false)
            #expect(preview.totalLineCount == 1)
        }
        else {
            Issue.record("未改动的草稿应预览成功")
        }

        draft.lines[0].actualUnitPriceAmount = "1500"
        if case .success(let preview) = SalesOrderEditLogic.previewProductEdit(context: context, draft: draft) {
            #expect(preview.lineSubtotalAmount == "1500.00")
            #expect(preview.amountDelta == "-400.00")
            #expect(preview.agreedTotalAmount == "1600.00")
            #expect(preview.depositDueAmount == "500.00")
            #expect(preview.balanceDueAmount == "1100.00")
            #expect(preview.outstandingAmount == "1100.00")
            #expect(preview.requiresDepositReduction == false)
            #expect(preview.changedLineCount == 1)
        }
        else {
            Issue.record("改价预览应成功")
        }

        draft.lines[0].actualUnitPriceAmount = "400"
        if case .success(let preview) = SalesOrderEditLogic.previewProductEdit(context: context, draft: draft) {
            #expect(preview.agreedTotalAmount == "500.00")
            #expect(preview.depositDueAmount == "500.00")
            #expect(preview.requiresDepositReduction == false)
        }

        draft.lines[0].actualUnitPriceAmount = "300"
        if case .success(let preview) = SalesOrderEditLogic.previewProductEdit(context: context, draft: draft) {
            #expect(preview.agreedTotalAmount == "400.00")
            #expect(preview.depositDueAmount == "400.00")
            #expect(preview.balanceDueAmount == "0.00")
            #expect(preview.requiresDepositReduction == true)
            #expect(preview.depositReductionAmount == "100.00")
        }
        else {
            Issue.record("触发定金减少的预览应成功")
        }

        draft.lines[0].quantity = "0"
        let quantityErrors = SalesOrderEditLogic.validateProductDraft(context: context, draft: draft)
        #expect(quantityErrors[.line(index: 0, field: .quantity)] != nil)

        draft = SalesOrderEditLogic.productEditDraft(context: context)
        draft.lines[0].quantity = "2"
        if case .success(let preview) = SalesOrderEditLogic.previewProductEdit(context: context, draft: draft) {
            #expect(preview.agreedTotalAmount == "3900.00")
            #expect(preview.requiresDepositReduction == false)
        }
        else {
            Issue.record("加量预览应成功")
        }
    }

    @Test
    func productEditBuildUsesDesiredQuantityZeroAndLocksPurchasedLines() {
        let context = salesOrderTestProductEditContext()
        var draft = SalesOrderEditLogic.productEditDraft(context: context)
        draft.reason = "客户调整产品"
        // 删除未采购既有行。
        draft.lines.removeAll()
        let emptyResult = SalesOrderEditLogic.buildProductsUpdate(
            context: context,
            draft: draft,
            confirmDepositReduction: false
        )
        if case .success = emptyResult {
            Issue.record("仅剩 0 行不应构建成功")
        }

        var lockedContext = context
        lockedContext = SalesOrderProductEditContext(
            order: context.order,
            amounts: context.amounts,
            existingLines: [
                SalesOrderProductEditLine(
                    id: "line-1",
                    lineNumber: 1,
                    lineType: .catalog,
                    productID: productID,
                    productNo: "P0001",
                    productName: "破碎机",
                    supplierValue: "供应商A",
                    description: nil,
                    standardUnitPriceAmount: "2000.00",
                    actualUnitPriceAmount: "1900.00",
                    quantity: 2,
                    lineTotalAmount: "3800.00",
                    activePurchasedQuantity: 1,
                    canDecrease: true,
                    mainImage: nil
                ),
            ],
            availableLineCapacity: 99
        )
        var lockedDraft = SalesOrderEditLogic.productEditDraft(context: lockedContext)
        lockedDraft.lines.removeAll()
        // 用另一条新行替代，仍必须报告有效采购行被删除。
        lockedDraft.lines.append(SalesOrderLineDraft.customNew(actualUnitPriceAmount: "100", quantity: 1))
        lockedDraft.lines[0].name = "替代产品"
        let lockedErrors = SalesOrderEditLogic.validateProductDraft(context: lockedContext, draft: lockedDraft)
        #expect(lockedErrors[.lines] == "存在有效采购单的产品不能删除")

        lockedDraft = SalesOrderEditLogic.productEditDraft(context: lockedContext)
        lockedDraft.lines[0].quantity = "0"
        let belowPurchased = SalesOrderEditLogic.validateProductDraft(context: lockedContext, draft: lockedDraft)
        #expect(belowPurchased[.line(index: 0, field: .quantity)]?.contains("已采购数量 1") == true)

        lockedDraft = SalesOrderEditLogic.productEditDraft(context: lockedContext)
        lockedDraft.lines[0].quantity = "3"
        lockedDraft.lines.append(SalesOrderLineDraft.customNew(actualUnitPriceAmount: "100", quantity: 1))
        lockedDraft.lines[1].name = "新配件"
        if case .success(let preview) = SalesOrderEditLogic.previewProductEdit(
            context: lockedContext,
            draft: lockedDraft
        ) {
            #expect(preview.agreedTotalAmount == "5900.00")
        }
        else {
            Issue.record("有效加量与新增行应预览成功")
        }
        if case .success(let payload) = SalesOrderEditLogic.buildProductsUpdate(
            context: lockedContext,
            draft: lockedDraft,
            confirmDepositReduction: false
        ) {
            #expect(payload.existingLines.count == 1)
            #expect(payload.existingLines[0].desiredQuantity == 3)
            #expect(payload.newLines.count == 1)
            #expect(payload.newLines[0].lineType == .custom)
            #expect(payload.newLines[0].name == "新配件")
            #expect(payload.confirmDepositReduction == false)
        }
        else {
            Issue.record("产品改单应构建成功")
        }

        let mismatch = SalesOrderEditLogic.buildProductsUpdate(
            context: context,
            draft: SalesOrderEditLogic.productEditDraft(context: context),
            confirmDepositReduction: true
        )
        if case .failure(let errors) = mismatch {
            #expect(errors[.lines] == "定金调整确认状态已变化，请重新核对")
        }
        else {
            Issue.record("确认标记不一致应失败")
        }

        // 未采购既有行删除时以 desiredQuantity: 0 提交。
        var deleteDraft = SalesOrderEditLogic.productEditDraft(context: context)
        deleteDraft.lines = [SalesOrderLineDraft.customNew(actualUnitPriceAmount: "100", quantity: 1)]
        deleteDraft.lines[0].name = "替代产品"
        if case .success(let payload) = SalesOrderEditLogic.buildProductsUpdate(
            context: context,
            draft: deleteDraft,
            confirmDepositReduction: true
        ) {
            #expect(payload.confirmDepositReduction == true)
            #expect(payload.existingLines[0].desiredQuantity == 0)
            #expect(payload.existingLines[0].actualUnitPriceAmount == "1900.00")
            #expect(payload.newLines.count == 1)
        }
        else {
            Issue.record("删除未采购行应构建成功")
        }
    }

    @Test
    func productEditServerErrorsMapExistingAndNewLineIndices() {
        let context = salesOrderTestProductEditContext()
        var draft = SalesOrderEditLogic.productEditDraft(context: context)
        draft.lines.append(SalesOrderLineDraft.customNew(actualUnitPriceAmount: "100", quantity: 1))
        draft.lines[1].name = "新配件"
        let mapped = SalesOrderEditLogic.mapProductServerFieldErrors(
            [
                "existingLines.0.actualUnitPriceAmount": ["价格无效"],
                "newLines.0.quantity": ["数量无效"],
                "reason": ["原因无效"],
            ],
            draft: draft,
            context: context
        )
        #expect(mapped[.line(index: 0, field: .actualUnitPriceAmount)] == "价格无效")
        #expect(mapped[.line(index: 1, field: .quantity)] == "数量无效")
        #expect(mapped[.reason] == "原因无效")
    }

    @Test
    func reconcileKeepsEditedAndNewLinesWhileRestoringLockedRemovedLines() {
        let order = SalesOrderProductEditOrder(
            id: "order-1",
            orderNo: "SO/20261227-0001",
            customerName: "陈先生",
            currency: .twd,
            orderStatus: .confirmed,
            fulfillmentStatus: .preparing,
            paymentStatus: .partiallyPaid,
            version: 4
        )
        let amounts = SalesOrderProductEditAmounts(
            lineSubtotalAmount: "1900.00",
            agreedTotalAmount: "2000.00",
            depositDueAmount: "500.00",
            balanceDueAmount: "1500.00",
            paidAmount: "500.00",
            outstandingAmount: "1500.00"
        )
        func makeLine(
            id: String,
            name: String,
            price: String = "1900.00",
            quantity: Int = 1,
            active: Int = 0,
            canDecrease: Bool = true
        ) -> SalesOrderProductEditLine {
            SalesOrderProductEditLine(
                id: id,
                lineNumber: 1,
                lineType: .catalog,
                productID: "product-\(id)",
                productNo: "P-\(id)",
                productName: name,
                supplierValue: "供应商A",
                description: nil,
                standardUnitPriceAmount: "2000.00",
                actualUnitPriceAmount: price,
                quantity: quantity,
                lineTotalAmount: price,
                activePurchasedQuantity: active,
                canDecrease: canDecrease,
                mainImage: nil
            )
        }
        let previousContext = SalesOrderProductEditContext(
            order: order,
            amounts: amounts,
            existingLines: [
                makeLine(id: "line-1", name: "破碎机"),
                makeLine(id: "line-2", name: "旧配件"),
                makeLine(id: "line-3", name: "已采购件"),
                makeLine(id: "line-5", name: "保留行"),
            ],
            availableLineCapacity: 96
        )
        let newOrder = SalesOrderProductEditOrder(
            id: order.id,
            orderNo: order.orderNo,
            customerName: order.customerName,
            currency: order.currency,
            orderStatus: order.orderStatus,
            fulfillmentStatus: order.fulfillmentStatus,
            paymentStatus: order.paymentStatus,
            version: 5
        )
        let newContext = SalesOrderProductEditContext(
            order: newOrder,
            amounts: amounts,
            existingLines: [
                makeLine(id: "line-1", name: "破碎机Plus", active: 3, canDecrease: false),
                makeLine(id: "line-2", name: "旧配件"),
                makeLine(id: "line-3", name: "已采购件", quantity: 2, active: 2, canDecrease: false),
                makeLine(id: "line-4", name: "服务端新增行"),
                makeLine(id: "line-5", name: "保留行"),
            ],
            availableLineCapacity: 95
        )

        var draft = SalesOrderEditLogic.productEditDraft(context: previousContext)
        draft.reason = "客户调整"
        if let index = draft.lines.firstIndex(where: { $0.id == "line-1" }) {
            draft.lines[index].name = "自定义名称"
            draft.lines[index].description = "新备注"
            draft.lines[index].actualUnitPriceAmount = "1500"
            draft.lines[index].quantity = "2"
        }
        if let index = draft.lines.firstIndex(where: { $0.id == "line-5" }) {
            draft.lines[index].actualUnitPriceAmount = "1800"
            draft.lines[index].quantity = "5"
        }
        // 用户删除了 line-2（未采购）与 line-3（刷新后出现有效采购）。
        draft.lines.removeAll { $0.id == "line-2" || $0.id == "line-3" }
        var newCustom = SalesOrderLineDraft.customNew(actualUnitPriceAmount: "100", quantity: 1)
        newCustom.name = "新配件"
        draft.lines.append(newCustom)

        let reconciled = SalesOrderEditLogic.reconcileProductDraft(
            newContext: newContext,
            previousContext: previousContext,
            previousDraft: draft
        )
        #expect(reconciled.reason == "客户调整")
        let ids = reconciled.lines.map(\.id)
        #expect(ids == ["line-1", "line-3", "line-4", "line-5", newCustom.id])
        #expect(!ids.contains("line-2"))

        let line1 = reconciled.lines[0]
        #expect(line1.name == "自定义名称")
        #expect(line1.description == "新备注")
        #expect(line1.actualUnitPriceAmount == "1500")
        #expect(line1.quantity == "3") // 低于最新已采购数量 3，抬到下限
        #expect(line1.activePurchasedQuantity == 3)
        #expect(line1.canDecrease == false)
        #expect(line1.productNo == "P-line-1")

        let restoredLine3 = reconciled.lines[1]
        #expect(restoredLine3.existingLineID == "line-3")
        #expect(restoredLine3.activePurchasedQuantity == 2)
        #expect(restoredLine3.quantity == "2")

        let addedLine4 = reconciled.lines[2]
        #expect(addedLine4.existingLineID == "line-4")
        #expect(addedLine4.name == "服务端新增行")

        let line5 = reconciled.lines[3]
        #expect(line5.actualUnitPriceAmount == "1800")
        #expect(line5.quantity == "5")

        let customLine = reconciled.lines[4]
        #expect(customLine.existingLineID == nil)
        #expect(customLine.name == "新配件")
    }

    @Test
    func permissionsAndProductEditEligibility() {
        #expect(SalesOrderEditingSupport.canCreateOrder(permissions: [
            "sales-orders:create", "sales-orders:document",
        ]))
        #expect(!SalesOrderEditingSupport.canCreateOrder(permissions: ["sales-orders:create"]))
        #expect(SalesOrderEditingSupport.canEditOrder(permissions: ["sales-orders:update"]))
        #expect(!SalesOrderEditingSupport.canEditOrder(permissions: []))
        #expect(SalesOrderEditingSupport.productEditUnavailableReason(
            orderStatus: .confirmed,
            fulfillmentStatus: .warehouseArrived
        ) == nil)
        #expect(SalesOrderEditingSupport.productEditUnavailableReason(
            orderStatus: .confirmed,
            fulfillmentStatus: .seaTransit
        ) == "订单已进入海运或已签收，不能修改产品")
        #expect(SalesOrderEditingSupport.productEditUnavailableReason(
            orderStatus: .cancelled,
            fulfillmentStatus: .pending
        ) == "只有已确认订单可以修改产品")
    }
}
