import Foundation
import PurchaseShipments
import Testing
@testable import QianshuDMS

@Suite("PackagingCostLogic")
struct PackagingCostLogicTests {
    // MARK: - 入口与上下文

    @Test
    func woodenWarehouseWhitelistAndActionGating() {
        #expect(PackagingCostLogic.isWoodenPackingWarehouse("SLH.SZ.BA.SJJD.HSNP.B5"))
        #expect(PackagingCostLogic.isWoodenPackingWarehouse("SLH.SZ.BA.SJ.BRDWLY.17-21"))
        #expect(!PackagingCostLogic.isWoodenPackingWarehouse("YJ.594540.DGHM.ZTBHCG.B.DXM"))
        #expect(!PackagingCostLogic.isWoodenPackingWarehouse("WH-1"))
        #expect(!PackagingCostLogic.isWoodenPackingWarehouse(nil))

        let item = makeActionShipmentItem()
        #expect(PackagingCostLogic.canShowPackagingAction(
            row: item,
            view: .warehouseReceived,
            permissions: ["packaging-costs:create"]
        ))
        #expect(!PackagingCostLogic.canShowPackagingAction(
            row: item,
            view: .warehouseReceived,
            permissions: []
        ))
        #expect(!PackagingCostLogic.canShowPackagingAction(
            row: item,
            view: .shipped,
            permissions: ["packaging-costs:create"]
        ))
        let shipped = makeActionShipmentItem(viewStatus: .shipped)
        #expect(!PackagingCostLogic.canShowPackagingAction(
            row: shipped,
            view: .warehouseReceived,
            permissions: ["packaging-costs:create"]
        ))
        let otherWarehouse = makeActionShipmentItem(destinationWarehouseValue: "WH-1")
        #expect(!PackagingCostLogic.canShowPackagingAction(
            row: otherWarehouse,
            view: .warehouseReceived,
            permissions: ["packaging-costs:create"]
        ))
        let branda = makeActionShipmentItem(destinationWarehouseValue: "SLH.SZ.BA.SJ.BRDWLY.17-21")
        #expect(PackagingCostLogic.canShowPackagingAction(
            row: branda,
            view: .warehouseReceived,
            permissions: ["packaging-costs:create"]
        ))
    }

    @Test
    func contextEligibilityAndUnavailableMessages() {
        let owner = PackagingPerson(id: "u1", name: "张三", avatarURL: "")
        let eligible = makePackagingContext(owner: owner, eligible: true, reason: nil)
        #expect(PackagingCostLogic.canCreate(in: eligible))
        #expect(PackagingCostLogic.unavailableMessage(for: eligible) == nil)

        let noSales = makePackagingContext(owner: nil, eligible: false, reason: .noSalesSource)
        #expect(!PackagingCostLogic.canCreate(in: noSales))
        #expect(PackagingCostLogic.unavailableMessage(for: noSales) == "无销售来源")

        let invalid = makePackagingContext(owner: owner, eligible: false, reason: .invalidShipment)
        #expect(PackagingCostLogic.unavailableMessage(for: invalid) == "货件状态已变更，当前无法提报包装费用。")

        let missingOwner = makePackagingContext(owner: nil, eligible: true, reason: nil)
        #expect(!PackagingCostLogic.canCreate(in: missingOwner))
        #expect(PackagingCostLogic.unavailableMessage(for: missingOwner) == "归属人未记录，暂不可提报")
    }

    @Test
    func amountEditEligibility() {
        #expect(PackagingCostLogic.canEditAmount(record: makePackagingSummary(status: .pendingPayment, version: 1)))
        #expect(!PackagingCostLogic.canEditAmount(record: makePackagingSummary(status: .pendingPayment, version: 0)))
        #expect(!PackagingCostLogic.canEditAmount(record: makePackagingSummary(status: .paid, version: 1)))
        #expect(!PackagingCostLogic.canEditAmount(record: makePackagingSummary(status: .cancelled, version: 2)))
    }

    // MARK: - 金额与备注

    @Test
    func moneyNormalizationMatchesStrictRules() {
        #expect(PackagingCostLogic.normalizePositiveMoney("12") == "12.00")
        #expect(PackagingCostLogic.normalizePositiveMoney("12.5") == "12.50")
        #expect(PackagingCostLogic.normalizePositiveMoney(" 0.01 ") == "0.01")
        #expect(PackagingCostLogic.normalizePositiveMoney("99999999999999999999999999.99")
            == "99999999999999999999999999.99")
        #expect(PackagingCostLogic.normalizePositiveMoney("") == nil)
        #expect(PackagingCostLogic.normalizePositiveMoney("0") == nil)
        #expect(PackagingCostLogic.normalizePositiveMoney("0.00") == nil)
        #expect(PackagingCostLogic.normalizePositiveMoney("-1") == nil)
        #expect(PackagingCostLogic.normalizePositiveMoney("01") == nil)
        #expect(PackagingCostLogic.normalizePositiveMoney("1.234") == nil)
        #expect(PackagingCostLogic.normalizePositiveMoney("1.") == nil)
        #expect(PackagingCostLogic.normalizePositiveMoney(".5") == nil)
        #expect(PackagingCostLogic.normalizePositiveMoney("1,000") == nil)
        #expect(PackagingCostLogic.normalizePositiveMoney("abc") == nil)
        #expect(PackagingCostLogic.normalizePositiveMoney("100000000000000000000000000") == nil)
        #expect(PackagingCostLogic.normalizePositiveMoney("1e3") == nil)
        #expect(PackagingCostLogic.formatAmount("3680.00") == "3680.00")
        #expect(PackagingCostLogic.displayAmount(record: makePackagingSummary(amount: "3680")) == "CNY 3680.00")
        #expect(PackagingCostLogic.isRemarkValid(String(repeating: "字", count: 500)))
        #expect(!PackagingCostLogic.isRemarkValid(String(repeating: "字", count: 501)))
    }

    @Test
    func imageValidationMatchesWebPolicy() {
        #expect(PackagingCostLogic.validateImage(fileName: "a.jpg", mimeType: "image/jpeg", byteCount: 10) == nil)
        #expect(PackagingCostLogic.validateImage(fileName: "a.JPEG", mimeType: "IMAGE/JPEG", byteCount: 10) == nil)
        #expect(PackagingCostLogic.validateImage(fileName: "a.png", mimeType: "image/png", byteCount: 10) == nil)
        #expect(PackagingCostLogic.validateImage(fileName: "a.webp", mimeType: "image/webp", byteCount: 10) == nil)
        #expect(PackagingCostLogic.validateImage(fileName: "a.png", mimeType: "image/jpeg", byteCount: 10) == .invalidImageType)
        #expect(PackagingCostLogic.validateImage(fileName: "a.gif", mimeType: "image/gif", byteCount: 10) == .invalidImageType)
        #expect(PackagingCostLogic.validateImage(fileName: "a.jpg", mimeType: "image/jpeg", byteCount: 0) == .invalidImageType)
        #expect(PackagingCostLogic.validateImage(
            fileName: "a.jpg",
            mimeType: "image/jpeg",
            byteCount: 10 * 1024 * 1024 + 1
        ) == .imageTooLarge)
    }

    // MARK: - 包装类型与收款资料

    @Test
    func packagingTypeOptionsMarkDisabled() {
        let options = PackagingCostLogic.packagingTypeOptions(from: [
            PackagingTypeOption(value: "WOODEN_FRAME", label: "打木架", isEnabled: true),
            PackagingTypeOption(value: "WOODEN_BOX", label: "打木箱", isEnabled: false),
        ])
        #expect(options.map(\.label) == ["打木架", "打木箱（已停用）"])
        #expect(options[0].isEnabled)
        #expect(!options[1].isEnabled)
    }

    @Test
    func vendorProfileReadiness() {
        let base = PackagingPaymentProfile(vendor: "CHENGXIN", vendorName: "沙井·诚信木箱", version: 1, accounts: [])
        #expect(!PackagingCostLogic.vendorProfileIsReady(nil))
        #expect(!PackagingCostLogic.vendorProfileIsReady(base))
        let withQR = PackagingPaymentProfile(
            vendor: "CHENGXIN",
            vendorName: "沙井·诚信木箱",
            version: 1,
            accounts: [
                PackagingRecipientAccount(
                    id: "a1",
                    paymentMethod: .alipay,
                    recipientName: "张三",
                    qrMediaAssetID: "media-1",
                    qrContentURL: nil
                ),
            ]
        )
        #expect(PackagingCostLogic.vendorProfileIsReady(withQR))
        let missingQR = PackagingPaymentProfile(
            vendor: "CHENGXIN",
            vendorName: "沙井·诚信木箱",
            version: 1,
            accounts: [
                PackagingRecipientAccount(
                    id: "a1",
                    paymentMethod: .wechat,
                    recipientName: "张三",
                    qrMediaAssetID: "",
                    qrContentURL: nil
                ),
            ]
        )
        #expect(!PackagingCostLogic.vendorProfileIsReady(missingQR))
    }

    @Test
    func recipientValidationAndNormalization() {
        let empty = [
            PackagingRecipientEditorInput(paymentMethod: .alipay, isEnabled: false, recipientName: "", qrMediaAssetID: nil),
            PackagingRecipientEditorInput(paymentMethod: .wechat, isEnabled: false, recipientName: "", qrMediaAssetID: nil),
        ]
        #expect(PackagingCostLogic.validateRecipients(empty) == .required)

        let missingName = [
            PackagingRecipientEditorInput(paymentMethod: .alipay, isEnabled: true, recipientName: "  ", qrMediaAssetID: "qr-1"),
            PackagingRecipientEditorInput(paymentMethod: .wechat, isEnabled: false, recipientName: "", qrMediaAssetID: nil),
        ]
        #expect(PackagingCostLogic.validateRecipients(missingName) == .recipientName)

        let missingQR = [
            PackagingRecipientEditorInput(paymentMethod: .alipay, isEnabled: true, recipientName: "张三", qrMediaAssetID: nil),
            PackagingRecipientEditorInput(paymentMethod: .wechat, isEnabled: false, recipientName: "", qrMediaAssetID: nil),
        ]
        #expect(PackagingCostLogic.validateRecipients(missingQR) == .qrRequired)

        let tooLong = [
            PackagingRecipientEditorInput(
                paymentMethod: .alipay,
                isEnabled: true,
                recipientName: String(repeating: "名", count: 129),
                qrMediaAssetID: "qr-1"
            ),
        ]
        #expect(PackagingCostLogic.validateRecipients(tooLong) == .recipientName)

        let valid = [
            PackagingRecipientEditorInput(paymentMethod: .wechat, isEnabled: true, recipientName: " 李四 ", qrMediaAssetID: " qr-2 "),
            PackagingRecipientEditorInput(paymentMethod: .alipay, isEnabled: true, recipientName: " 张三 ", qrMediaAssetID: " qr-1 "),
            PackagingRecipientEditorInput(paymentMethod: .wechat, isEnabled: false, recipientName: "忽略", qrMediaAssetID: nil),
        ]
        #expect(PackagingCostLogic.validateRecipients(valid) == nil)
        let normalized = PackagingCostLogic.normalizedRecipients(valid)
        #expect(normalized.count == 2)
        #expect(normalized[0].paymentMethod == .alipay)
        #expect(normalized[0].recipientName == "张三")
        #expect(normalized[0].qrMediaAssetID == "qr-1")
        #expect(normalized[1].paymentMethod == .wechat)
        #expect(normalized[1].recipientName == "李四")
        #expect(normalized[1].qrMediaAssetID == "qr-2")
    }

    // MARK: - 付款文案

    @Test
    func paymentLinkAndCopyTextMatchWeb() throws {
        let staging = URL(string: "https://dms-test.qianshu.ltd/")!
        #expect(PackagingCostLogic.buildPaymentLink(webBaseURL: staging, requestID: "req-1")
            == "https://dms-test.qianshu.ltd/#/qs-finance/realtime-payments/packaging-payments/req-1/payment")

        let withPath = URL(string: "https://example.com/dms/")!
        #expect(PackagingCostLogic.buildPaymentLink(webBaseURL: withPath, requestID: "req-2")
            == "https://example.com/dms/#/qs-finance/realtime-payments/packaging-payments/req-2/payment")

        let withPort = URL(string: "http://127.0.0.1:9000")!
        #expect(PackagingCostLogic.buildPaymentLink(webBaseURL: withPort, requestID: "req-3")
            == "http://127.0.0.1:9000/#/qs-finance/realtime-payments/packaging-payments/req-3/payment")

        #expect(PackagingCostLogic.buildPaymentLink(webBaseURL: URL(string: "ftp://example.com"), requestID: "req-1") == nil)
        #expect(PackagingCostLogic.buildPaymentLink(webBaseURL: staging, requestID: "") == nil)

        let chengxin = PackagingCreatedRequest(
            id: "req-1",
            shipmentID: "part-1",
            shipmentNo: "SH/1",
            shippingMarkText: "MK-1",
            purchaseOrderNo: "PO/1",
            salesOrderNo: "SO/1",
            packagingTypeName: "打木架",
            packagingVendor: .chengxin,
            amount: "3680.00",
            currencyCode: "CNY",
            status: .pendingPayment,
            version: 1
        )
        let text = try #require(PackagingCostLogic.buildPaymentText(request: chengxin, webBaseURL: staging))
        #expect(text == """
        【打木架/木箱付款申请】
        货件唛头：MK-1
        包装厂商：沙井·诚信木箱
        本次申请支付 [打木架]费用：3680.00 元。
        付款链接： https://dms-test.qianshu.ltd/#/qs-finance/realtime-payments/packaging-payments/req-1/payment
        """)

        let other = PackagingCreatedRequest(
            id: "req-1",
            shipmentID: "part-1",
            shipmentNo: "SH/1",
            shippingMarkText: "MK-1",
            purchaseOrderNo: "PO/1",
            salesOrderNo: "SO/1",
            packagingTypeName: "打木箱",
            packagingVendor: .other,
            amount: "100.5",
            currencyCode: "CNY",
            status: .pendingPayment,
            version: 1
        )
        let otherText = try #require(PackagingCostLogic.buildPaymentText(request: other, webBaseURL: staging))
        #expect(otherText.contains("包装厂商：其他"))
        #expect(otherText.contains("本次申请支付 [打木箱]费用：100.50 元。"))
        #expect(PackagingCostLogic.buildPaymentText(request: chengxin, webBaseURL: nil) == nil)
    }
}

private func makePackagingContext(
    owner: PackagingPerson?,
    eligible: Bool,
    reason: PackagingUnavailableReason?
) -> PackagingCostShipmentContext {
    PackagingCostShipmentContext(
        shipmentID: "part-1",
        shipmentNo: "SH/1",
        shippingMarkText: "MK-1",
        purchaseOrderNo: "PO/1",
        salesOrderNo: "SO/1",
        owner: owner,
        existingRequests: [],
        eligible: eligible,
        unavailableReason: reason
    )
}

private func makePackagingSummary(
    id: String = "req-1",
    status: PackagingRequestStatus = .pendingPayment,
    version: Int = 1,
    amount: String = "3680.00"
) -> PackagingRequestSummary {
    PackagingRequestSummary(
        id: id,
        version: version,
        packagingTypeName: "打木架",
        packagingVendor: .chengxin,
        amount: amount,
        currencyCode: "CNY",
        status: status,
        submittedBy: PackagingPerson(id: "u1", name: "张三", avatarURL: ""),
        submittedAt: Date(timeIntervalSince1970: 1_800_000_000),
        paidBy: nil,
        paidAt: nil,
        remark: nil
    )
}
