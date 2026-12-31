import Foundation
import NetworkAds
import Testing
@testable import QianshuDMS

@Suite("NetworkAdsLogic")
struct NetworkAdsLogicTests {
    private let now = networkAdsDate("2026-12-01T08:00:00.000Z")

    @Test
    func proxyNodeStatusThresholdsFiltersAndCountdown() {
        let nodes = [
            networkAdsTestNode(id: "active", expiresAt: now.addingTimeInterval(8 * 86_400)),
            networkAdsTestNode(id: "soon", expiresAt: now.addingTimeInterval(7 * 86_400)),
            networkAdsTestNode(id: "critical", expiresAt: now.addingTimeInterval(86_400)),
            networkAdsTestNode(id: "expired", expiresAt: now.addingTimeInterval(-10)),
        ]
        #expect(NetworkAdsLogic.resolveProxyNodeStatus(expiresAt: nodes[0].expiresAt, now: now) == .active)
        #expect(NetworkAdsLogic.resolveProxyNodeStatus(expiresAt: nodes[1].expiresAt, now: now) == .expiringSoon)
        #expect(NetworkAdsLogic.resolveProxyNodeStatus(expiresAt: nodes[2].expiresAt, now: now) == .expiringCritical)
        #expect(NetworkAdsLogic.resolveProxyNodeStatus(expiresAt: nodes[3].expiresAt, now: now) == .expired)
        #expect(NetworkAdsLogic.filterProxyNodes(nodes, filter: .active, now: now).map(\.id) == ["active"])
        #expect(NetworkAdsLogic.filterProxyNodes(nodes, filter: .expiring, now: now).map(\.id) == ["soon", "critical"])
        #expect(NetworkAdsLogic.filterProxyNodes(nodes, filter: .expiring2d, now: now).map(\.id) == ["critical"])
        #expect(NetworkAdsLogic.filterProxyNodes(nodes, filter: .expired, now: now).map(\.id) == ["expired"])
        #expect(NetworkAdsLogic.filterProxyNodes(nodes, filter: .all, now: now).count == 4)
        let counts = NetworkAdsLogic.proxyNodeCounts(nodes, now: now)
        #expect(counts[.active] == 1)
        #expect(counts[.expiring] == 2)
        #expect(counts[.expiring2d] == 1)
        #expect(counts[.expired] == 1)
        #expect(counts[.all] == 4)

        #expect(NetworkAdsLogic.formatCountdown(
            expiresAt: now.addingTimeInterval(86_400 + 3_661),
            now: now
        ) == "剩余 1 天 01:01:01")
        #expect(NetworkAdsLogic.formatCountdown(
            expiresAt: now.addingTimeInterval(-3_661),
            now: now
        ) == "已过期 0 天 01:01:01")
    }

    @Test
    func proxyNodeLabelsCopyTextAndRenewDisabling() {
        let manual = networkAdsTestNode(
            source: .manual,
            countryCode: "TW",
            countryName: "台湾 · 台北",
            password: "pw",
            credentialURI: nil
        )
        #expect(NetworkAdsLogic.proxyNodeCountryLabel(manual) == "台湾 · 台北")
        #expect(NetworkAdsLogic.proxyNodeTypeMeta(manual) == "静态住宅 · IPv4")
        #expect(NetworkAdsLogic.proxyNodeCopyText(manual) == "socks5://203.0.113.10:1080:user:pw")

        let ipfoxy = networkAdsTestNode(countryName: "台湾", credentialURI: "vless://token")
        #expect(NetworkAdsLogic.proxyNodeCountryLabel(ipfoxy) == "TW-中国台湾")
        #expect(NetworkAdsLogic.proxyNodeCopyText(ipfoxy) == "vless://token")

        let unavailable = networkAdsTestNode(credentialUnavailable: true)
        #expect(NetworkAdsLogic.proxyNodeCopyText(unavailable) == nil)
        #expect(!NetworkAdsLogic.isProxyNodeCredentialAvailable(unavailable))

        let missing = networkAdsTestNode(vendorMissing: true)
        #expect(NetworkAdsLogic.proxyNodeRenewDisabledReason(missing) == "供应商侧已不可见，暂不能续费")
        let expired = networkAdsTestNode(status: .expired)
        #expect(NetworkAdsLogic.proxyNodeRenewDisabledReason(expired) == "节点已过期，不能提交续费")
        #expect(NetworkAdsLogic.proxyNodeRenewDisabledReason(networkAdsTestNode()) == nil)
    }

    @Test
    func adAccountRiskRulesAndFormatting() {
        let healthy = networkAdsTestAdAccount(id: "healthy", availableBalance: "60.00", sustainableDays: 10)
        #expect(NetworkAdsLogic.adAccountBalanceTier(healthy) == .healthy)
        #expect(NetworkAdsLogic.adAccountAlertLabel(healthy) == nil)
        let warning = networkAdsTestAdAccount(id: "warning", availableBalance: "40.00", sustainableDays: 2, lowBalance: true)
        #expect(NetworkAdsLogic.adAccountBalanceTier(warning) == .warning)
        let danger = networkAdsTestAdAccount(availableBalance: "20.00", sustainableDays: 1, lowBalance: true)
        #expect(NetworkAdsLogic.adAccountBalanceTier(danger) == .danger)
        #expect(NetworkAdsLogic.adAccountAlertLabel(danger) == "余额预警")
        let exhausted = networkAdsTestAdAccount(availableBalance: "-1.00", sustainableDays: 0)
        #expect(NetworkAdsLogic.isAdAccountExhausted(exhausted))
        #expect(NetworkAdsLogic.adAccountAlertLabel(exhausted) == "已耗尽")
        let unknown = networkAdsTestAdAccount(availableBalance: nil, sustainableDays: nil)
        #expect(NetworkAdsLogic.adAccountBalanceTier(unknown) == .unknown)
        #expect(NetworkAdsLogic.adAccountUSDText(nil) == "$—")
        #expect(NetworkAdsLogic.adAccountDaysTone(0) == .danger)
        #expect(NetworkAdsLogic.adAccountDaysTone(3) == .warning)
        #expect(NetworkAdsLogic.adAccountDaysTone(nil) == .neutral)

        let partial = networkAdsTestAdAccount(spendCap: "1000.00", amountSpent: "400.00")
        #expect(NetworkAdsLogic.adAccountSpendPercent(partial) == 40)
        let noCap = networkAdsTestAdAccount(spendCap: "0.00", amountSpent: "100.00")
        #expect(NetworkAdsLogic.adAccountSpendPercent(noCap) == 0)
        let overCap = networkAdsTestAdAccount(spendCap: "100.00", amountSpent: "180.00")
        #expect(NetworkAdsLogic.adAccountSpendPercent(overCap) == 100)

        let accounts = [
            healthy,
            warning,
            networkAdsTestAdAccount(id: "frozen", freeze: 1),
        ]
        #expect(NetworkAdsLogic.filterAdAccounts(accounts, filter: .all).count == 3)
        #expect(NetworkAdsLogic.filterAdAccounts(accounts, filter: .low).map(\.id) == ["warning"])
        #expect(NetworkAdsLogic.filterAdAccounts(accounts, filter: .frozen).map(\.id) == ["frozen"])
        #expect(NetworkAdsLogic.adAccountCopyText(networkAdsTestAdAccount()) == "YN-QS-02\n广告账户编号：2709967836064258")
    }

    @Test
    func copyLinksAmountsAndPaginationQueries() {
        let renewal = networkAdsTestRenewal()
        let base = URL(string: "https://dms-test.qianshu.ltd")!
        let text = NetworkAdsLogic.buildRenewalCopyText(renewal, webBaseURL: base)
        #expect(text == """
        【静态续费】
        节点：203.0.113.10:1080（TW-台湾）
        节点来源：IPFoxy
        申请单号：SR/20261201-0001
        静态续费链接：https://dms-test.qianshu.ltd/#/qs-finance/realtime-payments/proxy-node-renewals/renewal-1
        """)
        #expect(NetworkAdsLogic.buildRenewalCopyText(renewal, webBaseURL: nil) == nil)

        let recharge = networkAdsTestRecharge()
        let rechargeText = NetworkAdsLogic.buildRechargeCopyText(recharge, webBaseURL: base)
        #expect(rechargeText == """
        【广告户充值】
        广告账户名称：YN-QS-02
        广告账户编号：2709967836064258
        广告账户充值链接：https://dms-test.qianshu.ltd/#/qs-finance/realtime-payments/advertising-recharges/recharge-1
        """)
        #expect(NetworkAdsLogic.formatRechargeAmount("1234.50", currency: .cny) == "CNY 1,234.50")
        #expect(NetworkAdsLogic.formatRechargeAmount("500.00", currency: .usd) == "USD 500.00")
        #expect(NetworkAdsLogic.formatRenewalCostCNY("3680.00") == "CNY 3,680.00")
        #expect(NetworkAdsLogic.formatDateTime("2026-12-01T08:05:00.000Z") == "2026-12-01 16:05")

        let q = NetworkAdsLogic.makeRenewalQuery(page: 2, filter: .pending, keyword: "  SO/1  ")
        #expect(q.page == 2)
        #expect(q.pageSize == 20)
        #expect(q.statusFilter == .pending)
        #expect(q.keyword == "SO/1")
        #expect(NetworkAdsLogic.makeRenewalQuery(page: 1, filter: .all, keyword: "   ").keyword == nil)
        #expect(NetworkAdsLogic.canWithdrawRenewal(.pendingPaymentCode))
        #expect(NetworkAdsLogic.canWithdrawRenewal(.pending))
        #expect(!NetworkAdsLogic.canWithdrawRenewal(.completed))
        #expect(NetworkAdsLogic.canWithdrawRecharge(.pending))
        #expect(!NetworkAdsLogic.canWithdrawRecharge(.pendingPaymentCode))
    }
}

@Suite("NetworkAdsFormLogic")
struct NetworkAdsFormLogicTests {
    @Test
    func pasteParsesNameAndLabeledNumber() {
        let result = NetworkAdsFormLogic.parsePaste("  YN-QS-02 \n廣告帳號編號：2709967836064258 ")
        #expect(result.adAccountName == "YN-QS-02")
        #expect(result.adAccountNo == "2709967836064258")
        #expect(!result.conflictingNumbers)
        #expect(NetworkAdsFormLogic.pasteStatus(for: result) == .success)
    }

    @Test
    func pasteNumberOnlyNameOnlyAndConflict() {
        let numberOnly = NetworkAdsFormLogic.parsePaste("编号：2709967836064258")
        #expect(numberOnly.adAccountName == nil)
        #expect(numberOnly.adAccountNo == "2709967836064258")
        #expect(NetworkAdsFormLogic.pasteStatus(for: numberOnly) == .numberOnly)

        let nameOnly = NetworkAdsFormLogic.parsePaste("YN-QS-02")
        #expect(nameOnly.adAccountName == "YN-QS-02")
        #expect(nameOnly.adAccountNo == nil)
        #expect(NetworkAdsFormLogic.pasteStatus(for: nameOnly) == .nameOnly)

        let conflict = NetworkAdsFormLogic.parsePaste("1234567890\n广告账户编号：2709967836064258")
        #expect(conflict.adAccountName == "1234567890")
        #expect(conflict.adAccountNo == "2709967836064258")
        #expect(conflict.conflictingNumbers)

        let failed = NetworkAdsFormLogic.parsePaste("广告账户信息\n账户编号：")
        #expect(failed.adAccountName == nil)
        #expect(failed.adAccountNo == nil)
        #expect(NetworkAdsFormLogic.pasteStatus(for: failed) == .failed)

        let normalized = NetworkAdsFormLogic.parsePaste("\u{FEFF}ＹＮ-QS-02\r\n编号：１２３４５６")
        #expect(normalized.adAccountName == "YN-QS-02")
        #expect(normalized.adAccountNo == "123456")
    }

    @Test
    func missingFieldsAndAmountNormalization() {
        let missing = NetworkAdsFormLogic.missingFields(
            accountType: .personal,
            adAccountName: " ",
            adAccountNo: "",
            rechargeAmount: "",
            paymentQrMediaAssetID: nil
        )
        #expect(missing == [.adAccountName, .adAccountNo, .rechargeAmount, .paymentQr])
        let nonPersonal = NetworkAdsFormLogic.missingFields(
            accountType: .nonPersonal,
            adAccountName: "A",
            adAccountNo: "123456",
            rechargeAmount: "10",
            paymentQrMediaAssetID: nil
        )
        #expect(nonPersonal.isEmpty)
        #expect(NetworkAdsFormLogic.normalizePositiveAmount("12.5") == "12.50")
        #expect(NetworkAdsFormLogic.normalizePositiveAmount("0.01") == "0.01")
        #expect(NetworkAdsFormLogic.normalizePositiveAmount("0") == nil)
        #expect(NetworkAdsFormLogic.normalizePositiveAmount("0.00") == nil)
        #expect(NetworkAdsFormLogic.normalizePositiveAmount("1.234") == nil)
        #expect(NetworkAdsFormLogic.normalizePositiveAmount("-1") == nil)
        #expect(NetworkAdsFormLogic.normalizePositiveAmount("01") == nil)
    }

    @Test
    func imageMimeDetection() {
        #expect(NetworkAdsFormLogic.detectImageMimeType(Data([0xFF, 0xD8, 0xFF, 0xE0])) == "image/jpeg")
        #expect(NetworkAdsFormLogic.detectImageMimeType(Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) == "image/png")
        #expect(NetworkAdsFormLogic.detectImageMimeType(Data("RIFF0000WEBP".utf8)) == "image/webp")
        #expect(NetworkAdsFormLogic.detectImageMimeType(Data("GIF89a".utf8)) == nil)
        #expect(NetworkAdsFormLogic.uploadFileName(for: "image/png").hasSuffix(".png"))
    }
}
