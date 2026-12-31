import Foundation
import NetworkAds
import Networking
import Testing
import UIKit
@testable import QianshuDMS

@Suite("StaticNodes / Leopard models")
@MainActor
struct StaticNodesAndLeopardModelTests {
    @Test
    func staticNodesLoadClockFiltersAndCredentialGuard() async {
        let service = FakeNetworkAdsServing()
        let serverNow = Date().addingTimeInterval(3_600)
        let active = networkAdsTestNode(id: "active", expiresAt: serverNow.addingTimeInterval(8 * 86_400))
        let soon = networkAdsTestNode(id: "soon", expiresAt: serverNow.addingTimeInterval(86_400))
        service.proxyNodesHandler = {
            ProxyNodeList(items: [active, soon], serverNow: serverNow, lastSyncedAt: nil)
        }
        let model = StaticNodesModel(
            service: service,
            permissions: ["proxy-node-renewals:create"],
            onUnauthorized: {}
        )
        #expect(model.canCreateRenewal)
        await model.loadInitialIfNeeded()
        #expect(service.proxyNodesCallCount == 1)
        #expect(model.nodes.map(\.id) == ["active", "soon"])
        #expect(abs(model.clockOffset - 3_600) < 5)
        let calibrated = model.currentNow(at: Date())
        #expect(abs(calibrated.timeIntervalSince(serverNow)) < 5)
        #expect(model.visibleNodes(at: serverNow).map(\.id) == ["active"])
        #expect(model.counts(at: serverNow)[.expiring] == 1)
        #expect(model.expiringCount(at: serverNow) == 1)
        model.selectedFilter = .all
        #expect(model.visibleNodes(at: serverNow).count == 2)

        let invalid = networkAdsTestNode(id: "bad", credentialUnavailable: true)
        model.copyConfig(invalid)
        #expect(model.noticeMessage == "凭据不可用，请重新维护或同步")
        await model.loadInitialIfNeeded()
        #expect(service.proxyNodesCallCount == 1)
        await model.retry()
        #expect(service.proxyNodesCallCount == 2)
    }

    @Test
    func staticNodesUnauthorizedAndError() async {
        let service = FakeNetworkAdsServing()
        service.proxyNodesHandler = {
            throw NetworkAdsError.network(.api(APIErrorResponse(statusCode: 401, code: "UNAUTHORIZED", message: "请登录", fieldErrors: [:])))
        }
        var unauthorized = 0
        let expired = StaticNodesModel(service: service, permissions: [], onUnauthorized: { unauthorized += 1 })
        await expired.loadInitialIfNeeded()
        #expect(unauthorized == 1)

        service.proxyNodesHandler = {
            throw NetworkAdsError.network(.transport)
        }
        let failed = StaticNodesModel(service: service, permissions: [], onUnauthorized: {})
        await failed.loadInitialIfNeeded()
        #expect(failed.nodes.isEmpty)
        #expect(failed.errorMessage == "网络异常，请检查后重试")
    }

    @Test
    func leopardAccountsLoadFiltersAndHandoffText() async {
        let service = FakeNetworkAdsServing()
        let healthy = networkAdsTestAdAccount(id: "healthy", availableBalance: "60.00")
        let low = networkAdsTestAdAccount(id: "low", availableBalance: "20.00", lowBalance: true)
        let frozen = networkAdsTestAdAccount(id: "frozen", freeze: 1)
        let accounts = [healthy, low, frozen]
        service.adAccountsHandler = { accounts }
        let model = LeopardAdAccountsModel(
            service: service,
            permissions: ["advertising-recharges:create"],
            onUnauthorized: {}
        )
        #expect(model.canCreateRecharge)
        await model.loadInitialIfNeeded()
        #expect(service.adAccountsCallCount == 1)
        #expect(model.accounts.count == 3)
        #expect(model.visibleAccounts.count == 3)
        #expect(model.counts(for: .low) == 1)
        #expect(model.counts(for: .frozen) == 1)
        model.selectedFilter = .low
        #expect(model.visibleAccounts.map(\.id) == ["low"])
        let paste = model.prepareRechargePasteText(low)
        #expect(paste == "YN-QS-02\n广告账户编号：2709967836064258")
    }

    @Test
    func leopardAccountsUnauthorized() async {
        let service = FakeNetworkAdsServing()
        service.adAccountsHandler = {
            throw NetworkAdsError.network(.api(APIErrorResponse(statusCode: 401, code: "UNAUTHORIZED", message: "请登录", fieldErrors: [:])))
        }
        var unauthorized = 0
        let model = LeopardAdAccountsModel(service: service, permissions: [], onUnauthorized: { unauthorized += 1 })
        await model.loadInitialIfNeeded()
        #expect(unauthorized == 1)
        #expect(model.errorMessage == nil || model.errorMessage == "登录已失效，请重新登录")
    }
}

@Suite("ProxyNodeRenewal models")
@MainActor
struct ProxyNodeRenewalModelTests {
    private func page(
        items: [ProxyNodeRenewal],
        page: Int = 1,
        total: Int? = nil,
        counts: [ProxyNodeRenewalStatus: Int] = [.pending: 1, .completed: 2]
    ) -> ProxyNodeRenewalPage {
        ProxyNodeRenewalPage(
            items: items,
            page: page,
            pageSize: 20,
            total: total ?? items.count,
            statusCounts: ProxyNodeRenewalStatusCounts(counts: counts)
        )
    }

    @Test
    func listLoadsCountsSearchAndPagination() async {
        let service = FakeNetworkAdsServing()
        let first = networkAdsTestRenewal(id: "r-1")
        let second = networkAdsTestRenewal(id: "r-2", status: .completed)
        service.renewalsHandler = { query in
            if query.page == 1 {
                return self.page(items: [first], total: 25)
            }
            return self.page(items: [second], page: 2, total: 25)
        }
        let model = ProxyNodeRenewalListModel(
            service: service,
            permissions: ["proxy-node-renewals:create"],
            webBaseURL: nil,
            onUnauthorized: {}
        )
        #expect(model.canCreate)
        await model.loadInitialIfNeeded()
        #expect(service.renewalQueries.first == ProxyNodeRenewalQuery(page: 1, pageSize: 20, statusFilter: .all, keyword: nil))
        #expect(model.tabTitle(for: .all) == "全部 3")
        #expect(model.tabTitle(for: .pending) == "待付款 1")
        #expect(model.hasMore)
        await model.loadMoreIfNeeded(currentItem: first)
        #expect(service.renewalQueries.last?.page == 2)
        #expect(model.items.map(\.id) == ["r-1", "r-2"])

        model.updateKeyword("SR/1")
        try? await Task.sleep(for: .milliseconds(360))
        #expect(model.keyword == "SR/1")
        #expect(service.renewalQueries.last?.keyword == "SR/1")
        #expect(service.renewalQueries.last?.page == 1)
        model.updateKeyword("")
        try? await Task.sleep(for: .milliseconds(80))
        #expect(model.keyword == "")
        #expect(service.renewalQueries.last?.keyword == nil)

        await model.selectFilter(.completed)
        #expect(model.selectedFilter == .completed)
        #expect(service.renewalQueries.last?.statusFilter == .completed)
        await model.handleSubmitted(message: "续费申请已提交")
        #expect(model.selectedFilter == .all)
        #expect(model.page == 1)
        #expect(model.noticeMessage == "续费申请已提交")
        #expect(model.copyInfo(first) == false)
        #expect(model.noticeMessage == "当前环境未配置 Web 地址，无法复制续费信息")
    }

    @Test
    func detailRefreshesAndWithdrawsWithPermission() async {
        let service = FakeNetworkAdsServing()
        let initial = networkAdsTestRenewal(id: "r-1", version: 2, status: .pending)
        let withdrawn = networkAdsTestRenewal(id: "r-1", version: 3, status: .withdrawn)
        var detail = initial
        service.renewalDetailHandler = { _ in detail }
        service.withdrawRenewalHandler = { _, _ in
            detail = withdrawn
            return ProxyNodeRenewalMutationResult(id: "r-1", version: 3, renewalNo: initial.renewalNo, status: .withdrawn)
        }
        let model = ProxyNodeRenewalDetailModel(
            record: initial,
            service: service,
            permissions: ["proxy-node-renewals:create"],
            onUnauthorized: {}
        )
        #expect(model.canWithdraw)
        await model.load()
        #expect(service.renewalDetailIDs.count == 1)
        #expect(model.detail?.status == .pending)
        let ok = await model.withdraw()
        #expect(ok)
        #expect(service.withdrawRenewalCalls.first?.id == "r-1")
        #expect(service.withdrawRenewalCalls.first?.expectedVersion == 2)
        #expect(model.displayRecord.status == .withdrawn)
        #expect(model.actionNotice == "续费申请已撤回")
        #expect(!model.canWithdraw)

        let readOnly = ProxyNodeRenewalDetailModel(
            record: initial,
            service: service,
            permissions: ["proxy-node-renewals:read-self"],
            onUnauthorized: {}
        )
        #expect(!readOnly.canWithdraw)
    }

    @Test
    func detailWithdrawConflictShowsServerMessageAndRefreshes() async {
        let service = FakeNetworkAdsServing()
        let initial = networkAdsTestRenewal(id: "r-1", version: 1, status: .pending)
        service.withdrawRenewalHandler = { _, _ in
            throw NetworkAdsError.network(.api(APIErrorResponse(
                statusCode: 409,
                code: "PROXY_NODE_RENEWAL_STATE_CHANGED",
                message: "静态续费申请已被其他人处理，请刷新后重试",
                fieldErrors: [:]
            )))
        }
        service.renewalDetailHandler = { _ in networkAdsTestRenewal(id: "r-1", version: 2, status: .completed) }
        let model = ProxyNodeRenewalDetailModel(
            record: initial,
            service: service,
            permissions: ["proxy-node-renewals:create"],
            onUnauthorized: {}
        )
        let ok = await model.withdraw()
        #expect(!ok)
        #expect(model.actionError == "静态续费申请已被其他人处理，请刷新后重试")
        #expect(model.displayRecord.status == .completed)
        #expect(service.renewalDetailIDs.count == 1)
    }

    @Test
    func createModelValidatesSelectionAndFreezesUnknownResult() async {
        let service = FakeNetworkAdsServing()
        let node = networkAdsTestEligibleNode()
        service.eligibleNodesHandler = { [node] }
        var call = 0
        service.createRenewalHandler = { _, _ in
            call += 1
            if call == 1 {
                throw NetworkAdsError.network(.transport)
            }
            if call == 2 {
                throw NetworkAdsError.network(.api(APIErrorResponse(
                    statusCode: 409,
                    code: "PROXY_NODE_RENEWAL_ALREADY_ACTIVE",
                    message: "该节点已有进行中的续费申请，请先完成或撤回后再提交",
                    fieldErrors: [:]
                )))
            }
            return ProxyNodeRenewalMutationResult(id: "r-new", version: 1, renewalNo: "SR/NEW", status: .pending)
        }
        let model = ProxyNodeRenewalCreateModel(service: service, initialNodeID: node.id, onUnauthorized: {})
        await model.loadNodes()
        #expect(model.selectedNodeID == node.id)
        #expect(model.submitButtonTitle == "提交申请")
        await model.submit()
        #expect(model.isOutcomeUnknown)
        #expect(!model.canClose)
        #expect(model.submitButtonTitle == "重试确认")
        #expect(model.errorMessage == "暂时无法确认续费申请是否已提交，请再次点击“重试确认”核对结果。系统会重试同一次申请。")
        let firstKey = service.createRenewalCalls[0].requestKey
        await model.submit()
        #expect(service.createRenewalCalls.count == 2)
        #expect(service.createRenewalCalls[1].requestKey == firstKey)
        #expect(service.createRenewalCalls[1].proxyNodeID == node.id)
        #expect(!model.isOutcomeUnknown)
        #expect(model.errorMessage == "该节点已有进行中的续费申请，请先完成或撤回后再提交")
        await model.submit()
        #expect(service.createRenewalCalls.count == 3)
        #expect(service.createRenewalCalls[2].requestKey != firstKey)
        #expect(model.completionMessage == "续费申请已提交")

        let missing = ProxyNodeRenewalCreateModel(service: service, initialNodeID: nil, onUnauthorized: {})
        await missing.submit()
        #expect(missing.localError == "还需填写：续费节点")
        #expect(service.createRenewalCalls.count == 3)
    }
}

@Suite("AdvertisingRecharge models")
@MainActor
struct AdvertisingRechargeModelTests {
    private func page(
        items: [AdvertisingRecharge],
        page: Int = 1,
        total: Int? = nil,
        counts: [AdvertisingRechargeStatus: Int] = [.pending: 1, .paid: 2]
    ) -> AdvertisingRechargePage {
        AdvertisingRechargePage(
            items: items,
            page: page,
            pageSize: 20,
            total: total ?? items.count,
            statusCounts: AdvertisingRechargeStatusCounts(counts: counts)
        )
    }

    @Test
    func rechargeListLoadsCountsSearchAndPagination() async {
        let service = FakeNetworkAdsServing()
        let first = networkAdsTestRecharge(id: "a-1")
        let second = networkAdsTestRecharge(id: "a-2", status: .paid)
        service.rechargesHandler = { query in
            if query.page == 1 { return self.page(items: [first], total: 25) }
            return self.page(items: [second], page: 2, total: 25)
        }
        let model = AdvertisingRechargeListModel(
            service: service,
            permissions: ["advertising-recharges:create"],
            webBaseURL: nil,
            onUnauthorized: {}
        )
        await model.loadInitialIfNeeded()
        #expect(service.rechargeQueries.first == AdvertisingRechargeQuery(page: 1, pageSize: 20, statusFilter: .all, keyword: nil))
        #expect(model.tabTitle(for: .all) == "全部 3")
        #expect(model.tabTitle(for: .pending) == "待付款 1")
        await model.loadMoreIfNeeded(currentItem: first)
        #expect(service.rechargeQueries.last?.page == 2)
        #expect(model.items.map(\.id) == ["a-1", "a-2"])
        model.updateKeyword("AR/1")
        try? await Task.sleep(for: .milliseconds(360))
        #expect(service.rechargeQueries.last?.keyword == "AR/1")
        model.updateKeyword("")
        try? await Task.sleep(for: .milliseconds(80))
        #expect(service.rechargeQueries.last?.keyword == nil)
        await model.handleSubmitted(message: "充值申请已提交")
        #expect(model.selectedFilter == .all)
        #expect(model.noticeMessage == "充值申请已提交")
        #expect(model.copyInfo(first) == false)
        #expect(model.noticeMessage == "当前环境未配置 Web 地址，无法复制充值信息")
    }

    @Test
    func rechargeDetailWithdrawsOnlyWhenPending() async {
        let service = FakeNetworkAdsServing()
        let pending = networkAdsTestRecharge(id: "a-1", version: 4, status: .pending)
        let withdrawn = networkAdsTestRecharge(id: "a-1", version: 5, status: .withdrawn)
        var detail = pending
        service.rechargeDetailHandler = { _ in detail }
        service.withdrawRechargeHandler = { _, _ in
            detail = withdrawn
            return AdvertisingRechargeMutationResult(id: "a-1", version: 5, rechargeNo: pending.rechargeNo, status: .withdrawn)
        }
        let model = AdvertisingRechargeDetailModel(
            record: pending,
            service: service,
            permissions: ["advertising-recharges:create"],
            onUnauthorized: {}
        )
        #expect(model.canWithdraw)
        await model.load()
        #expect(service.rechargeDetailIDs == ["a-1"])
        let ok = await model.withdraw()
        #expect(ok)
        #expect(service.withdrawRechargeCalls.first?.expectedVersion == 4)
        #expect(model.displayRecord.status == .withdrawn)
        #expect(model.actionNotice == "充值申请已撤回")
        #expect(!model.canWithdraw)

        let pendingPaymentCode = networkAdsTestRecharge(id: "a-2", status: .pendingPaymentCode)
        let notAllowed = AdvertisingRechargeDetailModel(
            record: pendingPaymentCode,
            service: service,
            permissions: ["advertising-recharges:create"],
            onUnauthorized: {}
        )
        #expect(!notAllowed.canWithdraw)
        let readOnly = AdvertisingRechargeDetailModel(
            record: pending,
            service: service,
            permissions: ["advertising-recharges:read-self"],
            onUnauthorized: {}
        )
        #expect(!readOnly.canWithdraw)
    }

    @Test
    func createModelPasteCurrencyValidationAndUpload() async {
        let service = FakeNetworkAdsServing()
        let model = AdvertisingRechargeCreateModel(
            service: service,
            initialPasteText: "YN-QS-02\n广告账户编号：2709967836064258",
            onUnauthorized: {}
        )
        #expect(model.adAccountName == "YN-QS-02")
        #expect(model.adAccountNo == "2709967836064258")
        #expect(model.pasteStatus == .success)
        #expect(model.accountType == .personal)
        #expect(model.rechargeCurrency == .cny)
        model.setAccountType(.nonPersonal)
        #expect(model.rechargeCurrency == .usd)
        model.setAccountType(.personal)
        #expect(model.rechargeCurrency == .cny)

        await model.submit()
        #expect(model.attempted)
        #expect(model.missingFields.contains(.rechargeAmount))
        #expect(model.missingFields.contains(.paymentQr))
        #expect(service.createRechargeCalls.isEmpty)

        model.setAmount("0")
        await model.submit()
        #expect(model.amountFormatError == "充值金额必须大于 0，且最多两位小数")
        #expect(service.createRechargeCalls.isEmpty)
        model.setAmount("12.5")
        #expect(model.amountFormatError == nil)

        let invalidData = Data("GIF89a".utf8)
        await model.uploadQR(data: invalidData)
        #expect(model.qrUploadError == "广告充值只支持 jpg、png 或 webp 图片")
        #expect(model.qrMediaAssetID == nil)

        let png = Self.pngData()
        await model.uploadQR(data: png)
        #expect(model.qrUploadError == nil)
        #expect(model.qrMediaAssetID == "media-new")
        #expect(service.uploadQRCalls.first?.mimeType == "image/png")
        #expect(model.qrPreviewImage != nil)
    }

    @Test
    func createModelSubmitFreezesUnknownAndClearsOnDefiniteFailure() async {
        let service = FakeNetworkAdsServing()
        let model = AdvertisingRechargeCreateModel(service: service, initialPasteText: nil, onUnauthorized: {})
        model.setAdAccountName(" YN-QS-02 ")
        model.setAdAccountNo(" 2709967836064258 ")
        model.setAmount("12.5")
        model.setRemark("   ")
        let png = Self.pngData()
        await model.uploadQR(data: png)
        var call = 0
        service.createRechargeHandler = { _, _ in
            call += 1
            if call == 1 { throw NetworkAdsError.network(.transport) }
            if call == 2 {
                throw NetworkAdsError.network(.api(APIErrorResponse(
                    statusCode: 409,
                    code: "ADVERTISING_RECHARGE_ACCOUNT_UNAVAILABLE",
                    message: "当前用户还没有可参与分摊的资金账户或分成比例，请联系财务开户",
                    fieldErrors: [:]
                )))
            }
            return AdvertisingRechargeMutationResult(id: "a-new", version: 1, rechargeNo: "AR/NEW", status: .pending)
        }
        await model.submit()
        #expect(model.isOutcomeUnknown)
        #expect(!model.canClose)
        #expect(model.submitButtonTitle == "重试确认")
        #expect(model.errorMessage == "暂时无法确认充值申请是否已提交，请再次点击“重试确认”核对结果。系统会重试同一次申请。")
        #expect(service.createRechargeCalls.count == 1)
        let first = service.createRechargeCalls[0]
        #expect(first.input.adAccountName == "YN-QS-02")
        #expect(first.input.adAccountNo == "2709967836064258")
        #expect(first.input.rechargeAmount == "12.50")
        #expect(first.input.remark == nil)
        #expect(first.input.paymentQrMediaAssetID == "media-new")
        await model.submit()
        #expect(service.createRechargeCalls.count == 2)
        #expect(service.createRechargeCalls[1].requestKey == first.requestKey)
        #expect(!model.isOutcomeUnknown)
        #expect(model.errorMessage == "当前用户还没有可参与分摊的资金账户或分成比例，请联系财务开户")
        await model.submit()
        #expect(service.createRechargeCalls.count == 3)
        #expect(service.createRechargeCalls[2].requestKey != first.requestKey)
        #expect(model.completionMessage == "充值申请已提交")

        // 非个人户即使之前上传过二维码，提交时也不携带该字段。
        let nonPersonal = AdvertisingRechargeCreateModel(service: service, initialPasteText: nil, onUnauthorized: {})
        nonPersonal.setAccountType(.nonPersonal)
        nonPersonal.setAdAccountName("A")
        nonPersonal.setAdAccountNo("123456")
        nonPersonal.setAmount("10")
        await nonPersonal.submit()
        #expect(service.createRechargeCalls.last?.input.accountType == .nonPersonal)
        #expect(service.createRechargeCalls.last?.input.paymentQrMediaAssetID == nil)
        #expect(service.createRechargeCalls.last?.input.rechargeCurrency == .usd)
    }

    @Test
    func createModelUnconfiguredServiceDoesNotFreeze() async {
        let model = AdvertisingRechargeCreateModel(service: nil, initialPasteText: nil, onUnauthorized: {})
        model.setAdAccountName("A")
        model.setAdAccountNo("123456")
        model.setAmount("10")
        let png = Self.pngData()
        await model.uploadQR(data: png)
        #expect(model.qrUploadError == "网络与广告服务暂不可用，请稍后重试")
        model.setAccountType(.nonPersonal)
        await model.submit()
        #expect(model.errorMessage == "网络与广告服务暂不可用，请稍后重试")
        #expect(!model.isOutcomeUnknown)
        #expect(model.canClose)
    }

    private static func pngData() -> Data {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1))
        return renderer.pngData { context in
            UIColor.green.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
        }
    }
}

@Suite("NetworkAdsImageStore")
@MainActor
struct NetworkAdsImageStoreTests {
    @Test
    func cachesByKindAndRetriesFailures() async {
        let store = NetworkAdsImageStore()
        let png = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1)).pngData { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        let recorder = NetworkAdsImageLoaderRecorder()
        store.configure { kind, id in
            try recorder.load(kind: kind, id: id, data: png)
        }
        #expect(await store.loadImage(kind: .proxyNodeRenewalQR, requestID: "r-1", mediaAssetID: "m-1") != nil)
        #expect(store.image(kind: .proxyNodeRenewalQR, requestID: "r-1", mediaAssetID: "m-1") != nil)
        #expect(store.image(kind: .proxyNodeRenewalProof, requestID: "r-1", mediaAssetID: "m-1") == nil)
        _ = await store.loadImage(kind: .proxyNodeRenewalQR, requestID: "r-1", mediaAssetID: "m-1")
        #expect(recorder.calls.count == 1)

        recorder.shouldFail = true
        #expect(await store.loadImage(kind: .advertisingRechargeProof, requestID: "a-1", mediaAssetID: "m-2") == nil)
        #expect(store.didFail(kind: .advertisingRechargeProof, requestID: "a-1", mediaAssetID: "m-2"))
        _ = await store.loadImage(kind: .advertisingRechargeProof, requestID: "a-1", mediaAssetID: "m-2")
        #expect(recorder.calls.count == 2)
        recorder.shouldFail = false
        #expect(await store.retryLoadImage(kind: .advertisingRechargeProof, requestID: "a-1", mediaAssetID: "m-2") != nil)
        #expect(!store.didFail(kind: .advertisingRechargeProof, requestID: "a-1", mediaAssetID: "m-2"))
        store.clear()
        #expect(store.image(kind: .proxyNodeRenewalQR, requestID: "r-1", mediaAssetID: "m-1") == nil)
    }
}

private final class NetworkAdsImageLoaderRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [(NetworkAdsImageKind, String)] = []
    private var fail = false

    var calls: [(NetworkAdsImageKind, String)] {
        lock.lock()
        defer { lock.unlock() }
        return recorded
    }

    var shouldFail: Bool {
        get {
            lock.lock()
            defer { lock.unlock() }
            return fail
        }
        set {
            lock.lock()
            fail = newValue
            lock.unlock()
        }
    }

    func load(kind: NetworkAdsImageKind, id: String, data: Data) throws -> Data {
        lock.lock()
        recorded.append((kind, id))
        let shouldFail = fail
        lock.unlock()
        if shouldFail { throw NetworkAdsError.network(.transport) }
        return data
    }
}
