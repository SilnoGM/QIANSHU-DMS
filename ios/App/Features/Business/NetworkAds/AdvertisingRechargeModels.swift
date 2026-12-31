import Foundation
import NetworkAds
import Observation
import UIKit

/// 广告户充值列表页模型：状态页签计数、搜索防抖、分页、复制信息与提交后刷新。
@MainActor
@Observable
final class AdvertisingRechargeListModel {
    let service: (any NetworkAdsServing)?
    let permissions: [String]
    let webBaseURL: URL?
    private let onUnauthorized: @MainActor () -> Void

    static let pageSize = NetworkAdsLogic.pageSize

    private(set) var items: [AdvertisingRecharge] = []
    private(set) var total = 0
    private(set) var page = 1
    private(set) var selectedFilter: AdvertisingRechargeFilter = .all
    private(set) var statusCounts: AdvertisingRechargeStatusCounts?
    private(set) var isLoading = false
    private(set) var isLoadingMore = false
    private(set) var isRefreshing = false
    private(set) var hasLoaded = false
    private(set) var errorMessage: String?
    private(set) var loadMoreErrorMessage: String?
    private(set) var noticeMessage: String?

    var draftKeyword: String = ""
    private(set) var keyword: String = ""

    private var listGeneration = 0
    @ObservationIgnored private var searchTask: Task<Void, Never>?
    @ObservationIgnored private var noticeTask: Task<Void, Never>?

    init(
        service: (any NetworkAdsServing)?,
        permissions: [String],
        webBaseURL: URL?,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.service = service
        self.permissions = permissions
        self.webBaseURL = webBaseURL
        self.onUnauthorized = onUnauthorized
    }

    /// 是否具备新增申请权限。
    var canCreate: Bool {
        permissions.contains("advertising-recharges:create")
    }

    /// 是否还有下一页。
    var hasMore: Bool {
        page * Self.pageSize < total
    }

    /// 状态页签标题。
    func tabTitle(for filter: AdvertisingRechargeFilter) -> String {
        guard let statusCounts else { return filter.title }
        return "\(filter.title) \(statusCounts.count(for: filter))"
    }

    /// 首次进入加载。
    func loadInitialIfNeeded() async {
        guard !hasLoaded else { return }
        hasLoaded = true
        await loadFirstPage(initial: true)
    }

    /// 下拉/顶栏刷新。
    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        await loadFirstPage(initial: items.isEmpty)
        isRefreshing = false
    }

    /// 重试首屏。
    func retryInitial() async {
        await loadFirstPage(initial: items.isEmpty)
    }

    /// 重试加载更多。
    func retryLoadMore() async {
        await loadNextPage()
    }

    /// 切换状态页签并重新加载第一页。
    func selectFilter(_ filter: AdvertisingRechargeFilter) async {
        guard selectedFilter != filter else { return }
        selectedFilter = filter
        page = 1
        await loadFirstPage(initial: false)
    }

    /// 输入搜索词：300ms 防抖，清空立即请求。
    func updateKeyword(_ value: String) {
        draftKeyword = value
        searchTask?.cancel()
        if value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !keyword.isEmpty {
            keyword = ""
            page = 1
            searchTask = Task { @MainActor [weak self] in
                await self?.loadFirstPage(initial: false)
            }
            return
        }
        searchTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            await self?.applyKeyword(value)
        }
    }

    /// 回车立即搜索。
    func submitKeyword() async {
        searchTask?.cancel()
        await applyKeyword(draftKeyword)
    }

    /// 触底加载下一页。
    func loadMoreIfNeeded(currentItem: AdvertisingRecharge) async {
        guard currentItem.id == items.last?.id, hasMore, !isLoading, !isLoadingMore else { return }
        await loadNextPage()
    }

    /// 新增申请成功后：重置筛选并刷新列表，显示提示。
    func handleSubmitted(message: String) async {
        showNotice(message)
        if selectedFilter != .all || page != 1 {
            selectedFilter = .all
            page = 1
        }
        await loadFirstPage(initial: false)
    }

    /// 详情撤回成功后静默刷新列表。
    func reloadAfterMutation() async {
        await loadFirstPage(initial: false)
    }

    /// 复制给财务的充值信息。
    @discardableResult
    func copyInfo(_ record: AdvertisingRecharge) -> Bool {
        guard let text = NetworkAdsLogic.buildRechargeCopyText(record, webBaseURL: webBaseURL) else {
            showNotice("当前环境未配置 Web 地址，无法复制充值信息")
            return false
        }
        UIPasteboard.general.string = text
        guard UIPasteboard.general.string == text else {
            showNotice("复制失败，请手动选择文本复制")
            return false
        }
        UIAccessibility.post(notification: .announcement, argument: "充值信息已复制")
        showNotice("充值信息已复制")
        return true
    }

    /// 提示消息。
    func showNotice(_ message: String) {
        noticeTask?.cancel()
        noticeMessage = message
        noticeTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            if self?.noticeMessage == message { self?.noticeMessage = nil }
        }
    }

    /// 页面消失时取消提示计时。
    func cancelNoticeTimer() {
        noticeTask?.cancel()
    }

    private func applyKeyword(_ value: String) async {
        let normalized = String(value.unicodeScalars.prefix(NetworkAdsLogic.keywordMaxLength))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard normalized != keyword else { return }
        keyword = normalized
        page = 1
        await loadFirstPage(initial: false)
    }

    private func loadFirstPage(initial: Bool) async {
        listGeneration += 1
        let generation = listGeneration
        isLoading = true
        errorMessage = nil
        loadMoreErrorMessage = nil
        do {
            guard let service else {
                errorMessage = "网络与广告服务暂不可用，请稍后重试"
                if generation == listGeneration { isLoading = false }
                return
            }
            let query = NetworkAdsLogic.makeRechargeQuery(page: 1, filter: selectedFilter, keyword: keyword)
            let response = try await service.advertisingRecharges(query: query)
            guard generation == listGeneration else { return }
            items = response.items
            total = response.total
            page = response.page
            statusCounts = response.statusCounts
            errorMessage = nil
        }
        catch is CancellationError {
            if generation == listGeneration { isLoading = false }
            return
        }
        catch let error as NetworkAdsError {
            guard generation == listGeneration else { return }
            if error.isUnauthorized {
                onUnauthorized()
                isLoading = false
                return
            }
            errorMessage = error.userMessage.isEmpty ? "加载广告充值申请失败" : error.userMessage
        }
        catch {
            guard generation == listGeneration else { return }
            errorMessage = "加载广告充值申请失败"
        }
        if generation == listGeneration {
            isLoading = false
        }
    }

    private func loadNextPage() async {
        guard !isLoading, !isLoadingMore, hasMore else { return }
        isLoadingMore = true
        loadMoreErrorMessage = nil
        let generation = listGeneration
        let nextPage = page + 1
        do {
            guard let service else {
                loadMoreErrorMessage = "网络与广告服务暂不可用，请稍后重试"
                isLoadingMore = false
                return
            }
            let query = NetworkAdsLogic.makeRechargeQuery(page: nextPage, filter: selectedFilter, keyword: keyword)
            let response = try await service.advertisingRecharges(query: query)
            guard generation == listGeneration else {
                isLoadingMore = false
                return
            }
            items.append(contentsOf: response.items.filter { item in !items.contains { $0.id == item.id } })
            total = response.total
            page = response.page
            statusCounts = response.statusCounts
        }
        catch is CancellationError {
            isLoadingMore = false
            return
        }
        catch let error as NetworkAdsError {
            if error.isUnauthorized {
                onUnauthorized()
                isLoadingMore = false
                return
            }
            loadMoreErrorMessage = error.userMessage.isEmpty ? "加载更多失败，请重试" : error.userMessage
        }
        catch {
            loadMoreErrorMessage = "加载更多失败，请重试"
        }
        isLoadingMore = false
    }
}

/// 广告充值详情抽屉模型：每次打开刷新最新记录与版本，仅待付款状态允许撤回。
@MainActor
@Observable
final class AdvertisingRechargeDetailModel {
    let record: AdvertisingRecharge
    let service: (any NetworkAdsServing)?
    let permissions: [String]
    private let onUnauthorized: @MainActor () -> Void

    private(set) var detail: AdvertisingRecharge?
    private(set) var isLoading = false
    private(set) var isWithdrawing = false
    private(set) var errorMessage: String?
    private(set) var actionNotice: String?
    private(set) var actionError: String?
    /// 撤回成功后即使详情刷新失败也不再显示撤回按钮，避免重复提交。
    private var withdrewLocally = false

    init(
        record: AdvertisingRecharge,
        service: (any NetworkAdsServing)?,
        permissions: [String],
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.record = record
        self.service = service
        self.permissions = permissions
        self.onUnauthorized = onUnauthorized
    }

    /// 当前展示记录。
    var displayRecord: AdvertisingRecharge {
        detail ?? record
    }

    /// 是否允许撤回：需具备创建权限、未本地撤回且状态为待付款。
    var canWithdraw: Bool {
        permissions.contains("advertising-recharges:create")
            && !withdrewLocally
            && NetworkAdsLogic.canWithdrawRecharge(displayRecord.status)
    }

    /// 打开详情时刷新最新状态。
    func load() async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        do {
            guard let service else {
                errorMessage = "网络与广告服务暂不可用，请稍后重试"
                isLoading = false
                return
            }
            detail = try await service.advertisingRechargeDetail(id: record.id)
            errorMessage = nil
        }
        catch is CancellationError {
            isLoading = false
            return
        }
        catch let error as NetworkAdsError {
            if error.isUnauthorized {
                onUnauthorized()
                isLoading = false
                return
            }
            errorMessage = error.userMessage.isEmpty ? "加载广告充值申请详情失败" : error.userMessage
        }
        catch {
            errorMessage = "加载广告充值申请详情失败"
        }
        isLoading = false
    }

    /// 撤回当前充值申请；成功后刷新详情并返回 true。
    func withdraw() async -> Bool {
        guard canWithdraw, !isWithdrawing else { return false }
        guard let service else {
            actionError = "网络与广告服务暂不可用，请稍后重试"
            return false
        }
        isWithdrawing = true
        actionError = nil
        actionNotice = nil
        let current = displayRecord
        do {
            _ = try await service.withdrawAdvertisingRecharge(id: current.id, expectedVersion: current.version)
            withdrewLocally = true
            detail = try? await service.advertisingRechargeDetail(id: current.id)
            actionNotice = "充值申请已撤回"
            isWithdrawing = false
            return true
        }
        catch is CancellationError {
            isWithdrawing = false
            return false
        }
        catch let error as NetworkAdsError {
            if error.isUnauthorized {
                onUnauthorized()
                isWithdrawing = false
                return false
            }
            actionError = error.userMessage.isEmpty ? "撤回广告充值申请失败" : error.userMessage
            if error.isConflict || error.isNotFound {
                if let refreshed = try? await service.advertisingRechargeDetail(id: current.id) {
                    detail = refreshed
                }
            }
        }
        catch {
            actionError = "撤回广告充值申请失败"
        }
        isWithdrawing = false
        return false
    }
}

/// 新增广告充值弹窗模型：粘贴识别、表单校验、收款码上传、幂等请求冻结与重试确认。
@MainActor
@Observable
final class AdvertisingRechargeCreateModel {
    let service: (any NetworkAdsServing)?
    private let onUnauthorized: @MainActor () -> Void

    private(set) var accountType: AdvertisingAccountType = .personal
    private(set) var adAccountName = ""
    private(set) var adAccountNo = ""
    private(set) var rechargeAmount = ""
    private(set) var rechargeCurrency: AdvertisingCurrency = .cny
    private(set) var remark = ""
    private(set) var pasteText = ""
    private(set) var pasteResult: AdvertisingRechargePasteResult?
    private(set) var pasteStatus: NetworkAdsFormLogic.PasteStatus = .idle
    private(set) var attempted = false

    private(set) var qrMediaAssetID: String?
    private(set) var qrPreviewImage: UIImage?
    private(set) var qrFileName: String?
    private(set) var isUploadingQR = false
    private(set) var qrUploadError: String?

    private(set) var isSubmitting = false
    private(set) var isOutcomeUnknown = false
    private(set) var errorMessage: String?
    private(set) var completionMessage: String?

    private var frozenInput: AdvertisingRechargeCreateInput?
    private var frozenRequestKey: String?

    init(
        service: (any NetworkAdsServing)?,
        initialPasteText: String?,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.service = service
        self.onUnauthorized = onUnauthorized
        if let initialPasteText {
            let trimmed = initialPasteText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty, trimmed.count <= NetworkAdsFormLogic.pasteMaxLength {
                pasteText = trimmed
                applyPastedText()
            }
        }
    }

    /// 弹窗是否允许关闭（上传、提交中或结果未知时锁定）。
    var canClose: Bool {
        !isSubmitting && !isOutcomeUnknown && !isUploadingQR
    }

    /// 表单是否锁定。
    var isFormLocked: Bool {
        isSubmitting || isOutcomeUnknown || isUploadingQR
    }

    /// 提交按钮标题。
    var submitButtonTitle: String {
        isOutcomeUnknown ? "重试确认" : "提交申请"
    }

    /// 缺失字段（仅点击过提交后用于展示错误）。
    var missingFields: [NetworkAdsFormLogic.RequiredField] {
        NetworkAdsFormLogic.missingFields(
            accountType: accountType,
            adAccountName: adAccountName,
            adAccountNo: adAccountNo,
            rechargeAmount: rechargeAmount,
            paymentQrMediaAssetID: qrMediaAssetID
        )
    }

    /// 金额格式错误（非必填缺失）。
    private(set) var amountFormatError: String?
    /// 底部错误提示汇总。
    var footerMessage: String? {
        if let errorMessage { return errorMessage }
        if let amountFormatError { return amountFormatError }
        if attempted, !missingFields.isEmpty {
            return "还需填写：\(missingFields.map(\.title).joined(separator: "、"))"
        }
        return nil
    }

    /// 粘贴提示文案（对齐 Web）。
    var pasteMessage: String {
        switch pasteStatus {
        case .success:
            let name = pasteResult?.adAccountName ?? ""
            let no = pasteResult?.adAccountNo ?? ""
            return "已识别：名称 \(name) · 编号 \(no)"
        case .numberOnly:
            return "已识别编号 \(pasteResult?.adAccountNo ?? "")；未识别到名称，请手动填写"
        case .nameOnly:
            return "已识别名称 \(pasteResult?.adAccountName ?? "")；未识别到编号，请手动填写"
        case .failed:
            return "未识别到广告账户信息，请按示例格式粘贴"
        case .idle:
            return "支持「名称 + 编号」两行格式，或只有编号"
        }
    }

    /// 粘贴冲突提示。
    var pasteConflict: Bool {
        pasteResult?.conflictingNumbers == true
    }

    // MARK: - 字段变更

    func setAccountType(_ type: AdvertisingAccountType) {
        guard !isFormLocked else { return }
        accountType = type
        rechargeCurrency = AdvertisingCurrency.defaultCurrency(for: type)
        clearErrors()
    }

    func setCurrency(_ currency: AdvertisingCurrency) {
        guard !isFormLocked else { return }
        rechargeCurrency = currency
        clearErrors()
    }

    func setAdAccountName(_ value: String) {
        guard !isFormLocked else { return }
        adAccountName = NetworkAdsFormLogic.limitText(value, maxLength: NetworkAdsFormLogic.accountTextMaxLength)
        clearErrors()
    }

    func setAdAccountNo(_ value: String) {
        guard !isFormLocked else { return }
        adAccountNo = NetworkAdsFormLogic.limitText(value, maxLength: NetworkAdsFormLogic.accountTextMaxLength)
        clearErrors()
    }

    func setAmount(_ value: String) {
        guard !isFormLocked else { return }
        rechargeAmount = String(value.unicodeScalars.prefix(32))
        clearErrors()
    }

    func setRemark(_ value: String) {
        guard !isFormLocked else { return }
        remark = NetworkAdsFormLogic.limitText(value, maxLength: NetworkAdsFormLogic.remarkMaxLength)
    }

    func setPasteText(_ value: String) {
        guard !isFormLocked else { return }
        pasteText = NetworkAdsFormLogic.limitText(value, maxLength: NetworkAdsFormLogic.pasteMaxLength)
        pasteResult = nil
        pasteStatus = .idle
    }

    /// 识别粘贴文本；未识别到的字段不覆盖已填值。
    func applyPastedText() {
        guard !isFormLocked else { return }
        let trimmed = pasteText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let result = NetworkAdsFormLogic.parsePaste(pasteText)
        if let name = result.adAccountName {
            adAccountName = NetworkAdsFormLogic.limitText(name, maxLength: NetworkAdsFormLogic.accountTextMaxLength)
        }
        if let no = result.adAccountNo {
            adAccountNo = NetworkAdsFormLogic.limitText(no, maxLength: NetworkAdsFormLogic.accountTextMaxLength)
        }
        pasteResult = result
        pasteStatus = NetworkAdsFormLogic.pasteStatus(for: result)
        clearErrors()
    }

    /// 仅清空粘贴框与识别状态，不回滚已填账户字段。
    func clearPastedText() {
        guard !isFormLocked else { return }
        pasteText = ""
        pasteResult = nil
        pasteStatus = .idle
    }

    // MARK: - 收款码上传

    /// 上传收款码图片：客户端先校验 JPEG/PNG/WebP 与 ≤10 MiB，再调用上传接口。
    func uploadQR(data: Data) async {
        guard !isFormLocked else { return }
        guard let mime = NetworkAdsFormLogic.detectImageMimeType(data) else {
            qrUploadError = "广告充值只支持 jpg、png 或 webp 图片"
            return
        }
        guard data.count <= NetworkAdsWriteLimits.maxUploadBytes else {
            qrUploadError = "图片大小不能超过 10 MiB"
            return
        }
        guard let service else {
            qrUploadError = "网络与广告服务暂不可用，请稍后重试"
            return
        }
        resetQR()
        qrUploadError = nil
        isUploadingQR = true
        do {
            let response = try await service.uploadAdvertisingRechargeQR(
                data: data,
                fileName: NetworkAdsFormLogic.uploadFileName(for: mime),
                mimeType: mime
            )
            qrMediaAssetID = response.mediaAssetID
            qrFileName = NetworkAdsFormLogic.uploadFileName(for: mime)
            qrPreviewImage = UIImage(data: data)
            clearErrors()
        }
        catch is CancellationError {
            isUploadingQR = false
            return
        }
        catch let error as NetworkAdsError {
            if error.isUnauthorized {
                onUnauthorized()
                isUploadingQR = false
                return
            }
            qrUploadError = error.userMessage.isEmpty ? "图片上传失败，请稍后重试" : error.userMessage
        }
        catch {
            qrUploadError = "图片上传失败，请稍后重试"
        }
        isUploadingQR = false
    }

    /// 移除已上传/预览的收款码。
    func removeQR() {
        guard !isFormLocked else { return }
        resetQR()
        qrUploadError = nil
        clearErrors()
    }

    // MARK: - 提交

    /// 提交（或未知结果后重试同一冻结请求）。
    func submit() async {
        guard !isSubmitting, !isUploadingQR else { return }
        let frozen: (input: AdvertisingRechargeCreateInput, key: String)
        if let frozenInput, let frozenRequestKey {
            frozen = (frozenInput, frozenRequestKey)
        }
        else {
            attempted = true
            amountFormatError = nil
                errorMessage = nil
            let missing = missingFields
            let normalizedAmount: String?
            if rechargeAmount.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                normalizedAmount = nil
            }
            else {
                normalizedAmount = NetworkAdsFormLogic.normalizePositiveAmount(rechargeAmount)
                if normalizedAmount == nil {
                    amountFormatError = "充值金额必须大于 0，且最多两位小数"
                }
            }
            guard missing.isEmpty, let normalizedAmount else { return }
            let normalizedName = adAccountName.trimmingCharacters(in: .whitespacesAndNewlines)
            let normalizedNo = adAccountNo.trimmingCharacters(in: .whitespacesAndNewlines)
            let normalizedRemark = remark.trimmingCharacters(in: .whitespacesAndNewlines)
            let input = AdvertisingRechargeCreateInput(
                accountType: accountType,
                adAccountName: normalizedName,
                adAccountNo: normalizedNo,
                rechargeAmount: normalizedAmount,
                rechargeCurrency: rechargeCurrency,
                paymentQrMediaAssetID: accountType == .personal ? qrMediaAssetID : nil,
                remark: normalizedRemark.isEmpty ? nil : normalizedRemark
            )
            let key = UUID().uuidString.lowercased()
            frozenInput = input
            frozenRequestKey = key
            frozen = (input, key)
        }
        guard let service else {
            frozenInput = nil
            frozenRequestKey = nil
            isOutcomeUnknown = false
            errorMessage = "网络与广告服务暂不可用，请稍后重试"
            return
        }
        isSubmitting = true
        errorMessage = nil
        do {
            _ = try await service.createAdvertisingRecharge(input: frozen.input, requestKey: frozen.key)
            frozenInput = nil
            frozenRequestKey = nil
            isSubmitting = false
            isOutcomeUnknown = false
            completionMessage = "充值申请已提交"
        }
        catch is CancellationError {
            isSubmitting = false
        }
        catch {
            isSubmitting = false
            if let adsError = error as? NetworkAdsError {
                if adsError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                if adsError.isOutcomeUnknown {
                    isOutcomeUnknown = true
                    errorMessage = "暂时无法确认充值申请是否已提交，请再次点击“重试确认”核对结果。系统会重试同一次申请。"
                    return
                }
                frozenInput = nil
                frozenRequestKey = nil
                isOutcomeUnknown = false
                errorMessage = adsError.userMessage.isEmpty ? "提交广告充值申请失败" : adsError.userMessage
                return
            }
            frozenInput = nil
            frozenRequestKey = nil
            isOutcomeUnknown = false
            errorMessage = "提交广告充值申请失败"
        }
    }

    private func resetQR() {
        qrMediaAssetID = nil
        qrPreviewImage = nil
        qrFileName = nil
    }

    private func clearErrors() {
        attemptDerivedErrorsClear()
    }

    private func attemptDerivedErrorsClear() {
        amountFormatError = nil
        errorMessage = nil
    }
}

/// 上传限制常量（与服务端 10 MiB 对齐）。
enum NetworkAdsWriteLimits {
    static let maxUploadBytes = 10 * 1024 * 1024
}
