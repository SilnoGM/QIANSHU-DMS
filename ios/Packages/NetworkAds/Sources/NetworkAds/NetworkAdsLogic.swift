import Foundation

/// 网络与广告纯逻辑：筛选/倒计时/状态阈值/金额格式化/复制文案与 Web 链接。
public enum NetworkAdsLogic {
    public static let pageSize = 20
    public static let keywordMaxLength = 128
    public static let balanceCautionUSD = 50
    private static let dayMilliseconds: TimeInterval = 86_400
    private static let expiringWindow: TimeInterval = 7 * 86_400
    private static let criticalWindow: TimeInterval = 86_400
    private static let twoDayWindow: TimeInterval = 2 * 86_400

    // MARK: - 查询条件

    /// 规范化搜索关键词：去首尾空白，空串返回 nil，最多 128 个 Unicode 标量。
    public static func normalizedKeyword(_ raw: String) -> String? {
        let trimmed = String(raw.unicodeScalars.prefix(keywordMaxLength))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    public static func makeRenewalQuery(
        page: Int,
        filter: ProxyNodeRenewalFilter,
        keyword: String
    ) -> ProxyNodeRenewalQuery {
        ProxyNodeRenewalQuery(
            page: page,
            pageSize: pageSize,
            statusFilter: filter,
            keyword: normalizedKeyword(keyword)
        )
    }

    public static func makeRechargeQuery(
        page: Int,
        filter: AdvertisingRechargeFilter,
        keyword: String
    ) -> AdvertisingRechargeQuery {
        AdvertisingRechargeQuery(
            page: page,
            pageSize: pageSize,
            statusFilter: filter,
            keyword: normalizedKeyword(keyword)
        )
    }

    // MARK: - 日期与文本

    /// 完整日期时间 `yyyy-MM-dd HH:mm`（Asia/Shanghai）。
    public static func formatDateTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Asia/Shanghai")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from: date)
    }

    /// 日期 `yyyy-MM-dd`（Asia/Shanghai）。
    public static func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Asia/Shanghai")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    /// 短日期时间 `MM-dd HH:mm`（Asia/Shanghai）。
    public static func formatShortDateTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Asia/Shanghai")
        formatter.dateFormat = "MM-dd HH:mm"
        return formatter.string(from: date)
    }

    /// ISO 字符串格式化为上海时间 `yyyy-MM-dd HH:mm`；空值或非法值返回 `—`。
    public static func formatDateTime(_ raw: String?) -> String {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return "—"
        }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let date = formatter.date(from: raw) ?? {
            let fallback = ISO8601DateFormatter()
            fallback.formatOptions = [.withInternetDateTime]
            return fallback.date(from: raw)
        }()
        guard let date else { return "—" }
        return formatDateTime(date)
    }

    /// 文本展示：去空白为空返回 `—`。
    public static func displayText(_ value: String?) -> String {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
            return "—"
        }
        return value
    }

    // MARK: - 金额

    /// 解析十进制金额字符串（POSIX 小数点）。
    public static func parseDecimal(_ raw: String?) -> Decimal? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        return Decimal(string: raw, locale: Locale(identifier: "en_US_POSIX"))
    }

    /// 带币种代码的两位小数金额（千分位，对齐 iOS 现有金额风格）。
    public static func formatCodeAmount(_ raw: String?, currency: String) -> String {
        guard let value = parseDecimal(raw) else { return "—" }
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = true
        formatter.groupingSeparator = ","
        formatter.decimalSeparator = "."
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        formatter.roundingMode = .halfUp
        let text = formatter.string(from: NSDecimalNumber(decimal: abs(value))) ?? "\(value)"
        let sign = value < 0 ? "-" : ""
        return "\(sign)\(currency) \(text)"
    }

    /// 广告充值金额展示：现有风格 `CNY 1,234.56` / `USD 1,234.56`。
    public static func formatRechargeAmount(_ amount: String, currency: AdvertisingCurrency) -> String {
        formatCodeAmount(amount, currency: currency.rawValue)
    }

    /// 静态续费付款金额展示（CNY）。
    public static func formatRenewalCostCNY(_ amount: String) -> String {
        formatCodeAmount(amount, currency: "CNY")
    }

    // MARK: - 静态代理

    /// 服务端到期分档（>7 天正常；≤1 天紧急；≤7 天即将到期；≤0 已过期）。
    public static func resolveProxyNodeStatus(expiresAt: Date, now: Date) -> ProxyNodeStatus {
        let remaining = expiresAt.timeIntervalSince(now)
        if remaining <= 0 { return .expired }
        if remaining <= criticalWindow { return .expiringCritical }
        if remaining <= expiringWindow { return .expiringSoon }
        return .active
    }

    /// 倒计时文案：未过期秒数向上取整，过期秒数向下取整；天不补零，时分秒两位。
    public static func formatCountdown(expiresAt: Date, now: Date) -> String {
        let remaining = expiresAt.timeIntervalSince(now)
        let expired = remaining <= 0
        let totalSeconds = expired ? Int(floor(-remaining)) : Int(ceil(remaining))
        let days = totalSeconds / 86_400
        let hours = (totalSeconds % 86_400) / 3_600
        let minutes = (totalSeconds % 3_600) / 60
        let seconds = totalSeconds % 60
        let time = String(format: "%02d:%02d:%02d", hours, minutes, seconds)
        return "\(expired ? "已过期" : "剩余") \(days) 天 \(time)"
    }

    /// 按状态筛选静态节点。
    public static func filterProxyNodes(
        _ nodes: [ProxyNode],
        filter: ProxyNodeFilter,
        now: Date
    ) -> [ProxyNode] {
        nodes.filter { node in
            let status = resolveProxyNodeStatus(expiresAt: node.expiresAt, now: now)
            switch filter {
            case .all:
                return true
            case .active:
                return status == .active
            case .expiring:
                return status == .expiringSoon || status == .expiringCritical
            case .expiring2d:
                let remaining = node.expiresAt.timeIntervalSince(now)
                return remaining > 0 && remaining <= twoDayWindow
            case .expired:
                return status == .expired
            }
        }
    }

    /// 静态节点各筛选数量。
    public static func proxyNodeCounts(_ nodes: [ProxyNode], now: Date) -> [ProxyNodeFilter: Int] {
        var counts: [ProxyNodeFilter: Int] = [:]
        for filter in ProxyNodeFilter.allCases {
            counts[filter] = filterProxyNodes(nodes, filter: filter, now: now).count
        }
        return counts
    }

    /// 静态节点地区标签：手动节点优先使用录入地区名；TW/HK 映射中文名。
    public static func proxyNodeCountryLabel(_ node: ProxyNode) -> String {
        let name = (node.countryName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if node.source == .manual, !name.isEmpty {
            return name
        }
        let code = (node.countryCode ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let overrides: [String: String] = ["TW": "中国台湾", "HK": "中国香港"]
        let label = overrides[code] ?? name
        if !code.isEmpty, !label.isEmpty { return "\(code)-\(label)" }
        if !code.isEmpty { return code }
        if !label.isEmpty { return label }
        return "—"
    }

    /// 节点类型与 IP 版本（`静态住宅 · IPv4`）。
    public static func proxyNodeTypeMeta(_ node: ProxyNode) -> String {
        "\(node.ipType.title) · \(node.ipVersion)"
    }

    /// 出口 IP 行：与 host 相同或为空时不展示。
    public static func proxyNodePublicIPLabel(_ node: ProxyNode) -> String? {
        let ip = (node.publicIP ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !ip.isEmpty, ip != node.host else { return nil }
        return "出口 IP \(ip)"
    }

    /// 凭据是否可用（解密失败或凭据为空时不可复制）。
    public static func isProxyNodeCredentialAvailable(_ node: ProxyNode) -> Bool {
        guard !node.credentialUnavailable else { return false }
        let uri = (node.credentialURI ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return !uri.isEmpty || !(node.password ?? "").isEmpty
    }

    /// 复制完整节点配置文本；优先专用链接，否则 `protocol://host:port:username:password`。
    public static func proxyNodeCopyText(_ node: ProxyNode) -> String? {
        guard isProxyNodeCredentialAvailable(node) else { return nil }
        let uri = (node.credentialURI ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !uri.isEmpty { return uri }
        return "\(node.proto.lowercased())://\(node.host):\(node.port):\(node.username ?? ""):\(node.password ?? "")"
    }

    /// 卡片续费按钮禁用原因（对齐 Web）。
    public static func proxyNodeRenewDisabledReason(_ node: ProxyNode) -> String? {
        if node.vendorMissing { return "供应商侧已不可见，暂不能续费" }
        if node.status == .expired { return "节点已过期，不能提交续费" }
        return nil
    }

    /// 静态节点 7 天内到期提示条标题。
    public static func expiringAlertTitle(count: Int) -> String {
        "\(count) 个节点将在 7 天内到期"
    }

    // MARK: - 猎豹广告户

    /// 广告账户可用余额数值。
    public static func availableBalanceValue(_ account: AdAccount) -> Decimal? {
        parseDecimal(account.availableBalance)
    }

    /// 是否已耗尽（余额 ≤ 0 或可持续天数为 0）。
    public static func isAdAccountExhausted(_ account: AdAccount) -> Bool {
        if let balance = availableBalanceValue(account), balance <= 0 {
            return true
        }
        return account.sustainableDays == 0
    }

    /// 广告账户卡片告警标签：耗尽优先于余额预警。
    public static func adAccountAlertLabel(_ account: AdAccount) -> String? {
        if isAdAccountExhausted(account) { return "已耗尽" }
        if account.lowBalance { return "余额预警" }
        return nil
    }

    /// 余额档位（>50 健康；30~50 预警；< 服务端阈值危险；无值为未知）。
    public static func adAccountBalanceTier(_ account: AdAccount) -> AdAccountBalanceTier {
        guard let balance = availableBalanceValue(account) else { return .unknown }
        if balance < Decimal(account.balanceAlertThreshold) { return .danger }
        if balance <= Decimal(balanceCautionUSD) { return .warning }
        return .healthy
    }

    /// 已花费/限额百分比（0–100，四舍五入；上限 ≤0 为 0）。
    public static func adAccountSpendPercent(_ account: AdAccount) -> Int {
        guard let cap = parseDecimal(account.spendCap), cap > 0,
              let spent = parseDecimal(account.amountSpent)
        else {
            return 0
        }
        let ratio = spent / cap * 100
        let value = NSDecimalNumber(decimal: ratio).doubleValue
        guard value.isFinite else { return 0 }
        return min(100, max(0, Int(value.rounded())))
    }

    /// 余额展示：`$值`，空值 `$—`。
    public static func adAccountUSDText(_ raw: String?) -> String {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return "$—"
        }
        return "$\(raw)"
    }

    /// 日限额展示：空值 `—`。
    public static func adAccountDailyLimitText(_ raw: String?) -> String {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return "—"
        }
        return "$\(raw)"
    }

    /// 预计可用天数展示。
    public static func adAccountDaysText(_ days: Int?) -> String {
        guard let days else { return "—" }
        return "\(days) 天"
    }

    /// 预计可用天数颜色语义。
    public static func adAccountDaysTone(_ days: Int?) -> NetworkAdsTone {
        guard let days else { return .neutral }
        if days <= 0 { return .danger }
        if days <= 3 { return .warning }
        return .neutral
    }

    /// 按筛选过滤广告账户。
    public static func filterAdAccounts(_ accounts: [AdAccount], filter: AdAccountFilter) -> [AdAccount] {
        switch filter {
        case .all: accounts
        case .low: accounts.filter(\.lowBalance)
        case .exhausted: accounts.filter { isAdAccountExhausted($0) }
        case .frozen: accounts.filter { $0.freeze == 1 }
        }
    }

    /// 广告账户各筛选数量。
    public static func adAccountCounts(_ accounts: [AdAccount]) -> [AdAccountFilter: Int] {
        var counts: [AdAccountFilter: Int] = [:]
        for filter in AdAccountFilter.allCases {
            counts[filter] = filterAdAccounts(accounts, filter: filter).count
        }
        return counts
    }

    /// 复制到剪贴板的广告账户信息（两行：户名 + 编号）。
    public static func adAccountCopyText(_ account: AdAccount) -> String {
        "\(account.accountName)\n广告账户编号：\(account.accountID)"
    }

    // MARK: - 静态续费 / 广告充值公共

    /// 节点地址 `host:port`。
    public static func proxyNodeRenewalNodeAddress(_ node: ProxyNodeRenewalNode) -> String {
        "\(node.host):\(node.port)"
    }

    /// 续费节点地区标签（code 与 name 同时存在时 `code-name`）。
    public static func proxyNodeRenewalCountryLabel(_ node: ProxyNodeRenewalNode) -> String {
        let code = (node.countryCode ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let name = (node.countryName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !code.isEmpty, !name.isEmpty { return "\(code)-\(name)" }
        if !code.isEmpty { return code }
        if !name.isEmpty { return name }
        return "—"
    }

    /// 续费节点类型标签。
    public static func proxyNodeRenewalTypeLabel(_ node: ProxyNodeRenewalNode) -> String {
        ProxyNodeIPType(rawValue: node.ipType)?.title ?? node.ipType
    }

    /// 可续费节点地区标签。
    public static func eligibleNodeCountryLabel(_ node: EligibleProxyNode) -> String {
        let code = (node.countryCode ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let name = (node.countryName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !code.isEmpty, !name.isEmpty { return "\(code)-\(name)" }
        if !code.isEmpty { return code }
        if !name.isEmpty { return name }
        return "—"
    }

    /// 可续费节点选项文案（`host:port · 地区 · 来源 · 到期 yyyy-MM-dd HH:mm`）。
    public static func eligibleNodeOptionLabel(_ node: EligibleProxyNode) -> String {
        "\(node.host):\(node.port) · \(eligibleNodeCountryLabel(node)) · \(node.source.title) · 到期 \(formatDateTime(node.expiresAt))"
    }

    /// 可续费节点类型标签。
    public static func eligibleNodeTypeLabel(_ node: EligibleProxyNode) -> String {
        ProxyNodeIPType(rawValue: node.ipType)?.title ?? node.ipType
    }

    /// 是否允许撤回静态续费。
    public static func canWithdrawRenewal(_ status: ProxyNodeRenewalStatus) -> Bool {
        status == .pendingPaymentCode || status == .pending
    }

    /// 是否允许撤回广告充值（仅待付款）。
    public static func canWithdrawRecharge(_ status: AdvertisingRechargeStatus) -> Bool {
        status == .pending
    }

    /// 广告充值详情是否展示收款码（个人户）。
    public static func showsRechargePaymentQR(_ type: AdvertisingAccountType) -> Bool {
        type == .personal
    }

    /// 构造环境校验通过的 Web 深链：
    /// 仅接受 `http/https` 与非空 host，保留部署路径并拼接 hash 路由。
    public static func buildWebDetailLink(webBaseURL: URL?, hashPath: String, recordID: String) -> String? {
        guard let baseURL = webBaseURL,
              let scheme = baseURL.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = baseURL.host,
              !host.isEmpty,
              !recordID.isEmpty
        else {
            return nil
        }
        var components = URLComponents()
        components.scheme = scheme
        components.host = host
        components.port = baseURL.port
        var path = baseURL.path
        while path.hasSuffix("/") {
            path.removeLast()
        }
        components.path = path
        guard let baseString = components.string, !baseString.isEmpty else { return nil }
        let encoded = recordID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? recordID
        return "\(baseString)/#/\(hashPath)/\(encoded)"
    }

    /// 静态续费详情 Web 链接。
    public static func buildRenewalLink(webBaseURL: URL?, recordID: String) -> String? {
        buildWebDetailLink(
            webBaseURL: webBaseURL,
            hashPath: "qs-finance/realtime-payments/proxy-node-renewals",
            recordID: recordID
        )
    }

    /// 广告充值详情 Web 链接。
    public static func buildRechargeLink(webBaseURL: URL?, recordID: String) -> String? {
        buildWebDetailLink(
            webBaseURL: webBaseURL,
            hashPath: "qs-finance/realtime-payments/advertising-recharges",
            recordID: recordID
        )
    }

    /// 静态续费复制文案（与 Web 三行/四行格式逐字一致）；缺少合法 Web 地址时返回 nil。
    public static func buildRenewalCopyText(_ record: ProxyNodeRenewal, webBaseURL: URL?) -> String? {
        guard let link = buildRenewalLink(webBaseURL: webBaseURL, recordID: record.id) else {
            return nil
        }
        return [
            "【静态续费】",
            "节点：\(record.node.host):\(record.node.port)（\(proxyNodeRenewalCountryLabel(record.node))）",
            "节点来源：\(record.node.source.title)",
            "申请单号：\(record.renewalNo)",
            "静态续费链接：\(link)",
        ].joined(separator: "\n")
    }

    /// 广告充值复制文案（与 Web 三行格式逐字一致）；缺少合法 Web 地址时返回 nil。
    public static func buildRechargeCopyText(_ record: AdvertisingRecharge, webBaseURL: URL?) -> String? {
        guard let link = buildRechargeLink(webBaseURL: webBaseURL, recordID: record.id) else {
            return nil
        }
        return [
            "【广告户充值】",
            "广告账户名称：\(record.adAccountName)",
            "广告账户编号：\(record.adAccountNo)",
            "广告账户充值链接：\(link)",
        ].joined(separator: "\n")
    }
}

/// 广告账户余额档位。
public enum AdAccountBalanceTier: Sendable, Equatable {
    case healthy
    case warning
    case danger
    case unknown
}
