import Foundation
import Networking

/// 看机预约表单字段（与 Web `MachineViewingField` 对齐，用于本地校验与服务端字段错误映射）。
public enum MachineViewingField: String, Hashable, Sendable {
    case site
    case machineType
    case appointmentTime
    case customerName
    case customerPhone
    case contactPerson
    case remark
    case photos
}

/// 列表/详情可执行的业务动作（顺序与 Web 行操作一致）。
public enum MachineViewingAction: String, Identifiable, Sendable, CaseIterable {
    case manualNotify
    case cancel
    case edit
    case feedback
    case editFeedback
    case detail

    public var id: String { rawValue }

    /// 菜单/按钮文案。
    public var title: String {
        switch self {
        case .manualNotify: "手动标记"
        case .cancel: "取消预约"
        case .edit: "编辑预约"
        case .feedback: "填写反馈"
        case .editFeedback: "修改反馈"
        case .detail: "查看详情"
        }
    }

    /// SF Symbol 名称。
    public var systemImage: String {
        switch self {
        case .manualNotify: "clipboard-check"
        case .cancel: "xmark.circle"
        case .edit: "pencil"
        case .feedback: "text.bubble"
        case .editFeedback: "pencil.line"
        case .detail: "eye"
        }
    }

    /// 是否危险操作（取消预约使用危险红）。
    public var isDestructive: Bool {
        self == .cancel
    }
}

/// 预约/编辑表单草稿。
public struct MachineViewingDraft: Equatable, Sendable {
    public var site: MachineViewingSite?
    public var machineType: MachineViewingMachineType?
    public var month: Int
    public var day: Int
    public var period: MachineViewingPeriod
    public var hour: Int?
    public var customerName: String
    public var customerPhone: String
    public var contactPerson: String
    public var remark: String
    public var photos: [MachineViewingDraftPhoto]

    public init(
        site: MachineViewingSite? = nil,
        machineType: MachineViewingMachineType? = nil,
        month: Int,
        day: Int,
        period: MachineViewingPeriod = .am,
        hour: Int? = nil,
        customerName: String = "",
        customerPhone: String = "",
        contactPerson: String = "",
        remark: String = "",
        photos: [MachineViewingDraftPhoto] = []
    ) {
        self.site = site
        self.machineType = machineType
        self.month = month
        self.day = day
        self.period = period
        self.hour = hour
        self.customerName = customerName
        self.customerPhone = customerPhone
        self.contactPerson = contactPerson
        self.remark = remark
        self.photos = photos
    }
}

/// 表单草稿中的照片项：新照片上传后持有 sourceMediaAssetID，编辑回填还带展示图 ID。
public struct MachineViewingDraftPhoto: Identifiable, Equatable, Sendable {
    public let id: String
    public let sourceMediaAssetID: String
    public var canTestRun: Bool
    public let mediaAssetID: String?

    public init(
        id: String = UUID().uuidString,
        sourceMediaAssetID: String,
        canTestRun: Bool = false,
        mediaAssetID: String? = nil
    ) {
        self.id = id
        self.sourceMediaAssetID = sourceMediaAssetID
        self.canTestRun = canTestRun
        self.mediaAssetID = mediaAssetID
    }
}

/// 上海自然日年月日。
public struct MachineViewingDateParts: Equatable, Sendable {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }
}

/// 预约列表筛选条件（草稿/已应用共用）。
public struct MachineViewingFilter: Equatable, Sendable {
    public var keyword: String
    public var status: MachineViewingStatusFilter
    public var site: MachineViewingSite?
    public var machineType: MachineViewingMachineType?
    /// 预约日期起（含），YYYY-MM-DD。
    public var dateFrom: String?
    /// 预约日期止（含），YYYY-MM-DD。
    public var dateTo: String?

    public init(
        keyword: String = "",
        status: MachineViewingStatusFilter = .all,
        site: MachineViewingSite? = nil,
        machineType: MachineViewingMachineType? = nil,
        dateFrom: String? = nil,
        dateTo: String? = nil
    ) {
        self.keyword = keyword
        self.status = status
        self.site = site
        self.machineType = machineType
        self.dateFrom = dateFrom
        self.dateTo = dateTo
    }

    /// 默认筛选：全部状态、无其他筛选。
    public static let defaults = MachineViewingFilter()

    /// 去除首尾空白后的关键字。
    public var trimmedKeyword: String {
        keyword.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 已选筛选数量（状态 + 地点 + 机型 + 日期范围，不含关键字），用于筛选按钮角标。
    public var activeFilterCount: Int {
        var count = status == .all ? 0 : 1
        if site != nil { count += 1 }
        if machineType != nil { count += 1 }
        if dateFrom != nil || dateTo != nil { count += 1 }
        return count
    }

    /// 是否存在除关键字以外的筛选（含状态）。
    public var hasNonKeywordFilters: Bool {
        activeFilterCount > 0
    }

    /// 是否设置了任意筛选（含关键字）。
    public var hasAnyFilter: Bool {
        !trimmedKeyword.isEmpty || hasNonKeywordFilters
    }
}

/// 列表查询参数（已由筛选条件映射到接口字段）。
public struct MachineViewingListQuery: Equatable, Sendable {
    public let keyword: String?
    public let status: MachineViewingStatus?
    public let site: MachineViewingSite?
    public let machineType: MachineViewingMachineType?
    public let dateFrom: String?
    public let dateTo: String?
    public let page: Int
    public let pageSize: Int

    /// 列表默认每页条数（与 Web 一致）。
    public static let defaultPageSize = 20

    public init(
        filter: MachineViewingFilter = .defaults,
        page: Int,
        pageSize: Int = MachineViewingListQuery.defaultPageSize
    ) {
        let keyword = filter.trimmedKeyword
        self.keyword = keyword.isEmpty ? nil : keyword
        self.status = filter.status.apiStatus
        self.site = filter.site
        self.machineType = filter.machineType
        self.dateFrom = filter.dateFrom
        self.dateTo = filter.dateTo
        self.page = max(page, 1)
        self.pageSize = pageSize
    }
}

/// 状态计数查询参数：复用列表筛选但排除状态、分页。
public struct MachineViewingCountsQuery: Equatable, Sendable {
    public let keyword: String?
    public let site: MachineViewingSite?
    public let machineType: MachineViewingMachineType?
    public let dateFrom: String?
    public let dateTo: String?

    public init(filter: MachineViewingFilter = .defaults) {
        let keyword = filter.trimmedKeyword
        self.keyword = keyword.isEmpty ? nil : keyword
        self.site = filter.site
        self.machineType = filter.machineType
        self.dateFrom = filter.dateFrom
        self.dateTo = filter.dateTo
    }
}

/// 看机预约纯逻辑：上海日期、草稿、校验、格式化、状态动作与查询映射。
public enum MachineViewingLogic {
    private static let shanghaiTimeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
    private static let shortDateTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = shanghaiTimeZone
        formatter.dateFormat = "MM-dd HH:mm"
        return formatter
    }()

    private static let dateTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = shanghaiTimeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter
    }()

    private static let dateOnlyFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = shanghaiTimeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static var shanghaiCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = shanghaiTimeZone
        return calendar
    }

    // MARK: - 日期

    /// 业务时区（Asia/Shanghai）自然日年月日。
    public static func shanghaiDateParts(at date: Date) -> MachineViewingDateParts {
        let components = shanghaiCalendar.dateComponents([.year, .month, .day], from: date)
        return MachineViewingDateParts(
            year: components.year ?? 1970,
            month: components.month ?? 1,
            day: components.day ?? 1
        )
    }

    /// 某年某月天数。
    public static func daysInMonth(year: Int, month: Int) -> Int {
        guard month >= 1, month <= 12, let date = shanghaiCalendar.date(from: DateComponents(year: year, month: month, day: 1)),
              let range = shanghaiCalendar.range(of: .day, in: .month, for: date)
        else {
            return 0
        }
        return range.count
    }

    /// 创建口径：月/日早于上海今天则顺延下一年，同日保留当前年。
    public static func resolveViewingYear(month: Int, day: Int, now: Date) -> Int {
        let today = shanghaiDateParts(at: now)
        return month * 100 + day < today.month * 100 + today.day ? today.year + 1 : today.year
    }

    /// 「日」可选项：取当年与次年该月天数的较大值，保证闰日仍可选（合法性由校验拦截）。
    public static func viewingDayOptions(month: Int, now: Date) -> [Int] {
        let year = shanghaiDateParts(at: now).year
        let days = max(daysInMonth(year: year, month: month), daysInMonth(year: year + 1, month: month))
        return Array(1...max(days, 1))
    }

    /// 格式化 YYYY-MM-DD。
    public static func dateString(year: Int, month: Int, day: Int) -> String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    /// 解析 YYYY-MM-DD；格式非法或日期不存在返回 nil。
    public static func parseDateString(_ value: String) -> MachineViewingDateParts? {
        let parts = value.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3,
              parts[0].count == 4,
              parts[1].count == 2,
              parts[2].count == 2,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2]),
              month >= 1, month <= 12,
              day >= 1, day <= daysInMonth(year: year, month: month)
        else {
            return nil
        }
        return MachineViewingDateParts(year: year, month: month, day: day)
    }

    /// 将日期选择器日期格式化为上海自然日 YYYY-MM-DD。
    public static func dateOnlyString(from date: Date) -> String {
        dateOnlyFormatter.string(from: date)
    }

    /// 日期字符串转 Date（上海自然日中午 12 点，供 DatePicker 使用避免跨时区偏移）。
    public static func date(fromDateString value: String) -> Date? {
        guard let parts = parseDateString(value) else {
            return nil
        }
        return shanghaiCalendar.date(from: DateComponents(
            year: parts.year,
            month: parts.month,
            day: parts.day,
            hour: 12
        ))
    }

    /// 当前上海自然日 YYYY-MM-DD。
    public static func todayString(now: Date) -> String {
        let parts = shanghaiDateParts(at: now)
        return dateString(year: parts.year, month: parts.month, day: parts.day)
    }

    /// 预约日期是否为上海今天。
    public static func isToday(appointmentDate: String, now: Date) -> Bool {
        appointmentDate == todayString(now: now)
    }

    /// 编辑口径日期：月/日未改保留原年份；改过才按「早于今天顺延明年」重新推断。
    public static func resolveEditDateString(
        originalDate: String,
        month: Int,
        day: Int,
        now: Date
    ) -> String {
        if let original = parseDateString(originalDate),
           original.month == month,
           original.day == day {
            return originalDate
        }
        let year = resolveViewingYear(month: month, day: day, now: now)
        return dateString(year: year, month: month, day: day)
    }

    // MARK: - 草稿

    /// 新建默认草稿：上海今天 + 上午 + 不指定小时 + 出单人前缀。
    public static func createDraft(issuerPrefix: String?, now: Date) -> MachineViewingDraft {
        let today = shanghaiDateParts(at: now)
        let contact = issuerPrefix?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return MachineViewingDraft(
            site: nil,
            machineType: nil,
            month: today.month,
            day: today.day,
            period: .am,
            hour: nil,
            customerName: "",
            customerPhone: "",
            contactPerson: contact,
            remark: "",
            photos: []
        )
    }

    /// 编辑草稿：回填记录字段与已排序照片。
    public static func editDraft(_ record: MachineViewing, now: Date) -> MachineViewingDraft {
        let parts = parseDateString(record.appointmentDate) ?? shanghaiDateParts(at: now)
        return MachineViewingDraft(
            site: record.site,
            machineType: record.machineType,
            month: parts.month,
            day: parts.day,
            period: record.period,
            hour: record.hour,
            customerName: record.customerName,
            customerPhone: record.customerPhone ?? "",
            contactPerson: record.contactPerson,
            remark: record.remark ?? "",
            photos: record.photos
                .sorted { $0.sortOrder < $1.sortOrder }
                .map { photo in
                    MachineViewingDraftPhoto(
                        id: photo.id,
                        sourceMediaAssetID: photo.sourceMediaAssetID,
                        canTestRun: photo.canTestRun,
                        mediaAssetID: photo.mediaAssetID
                    )
                }
        )
    }

    // MARK: - 校验

    /// 校验草稿并返回字段错误文案；`editing` 为 nil 表示新建。
    public static func validate(
        draft: MachineViewingDraft,
        editing record: MachineViewing?,
        now: Date
    ) -> [MachineViewingField: String] {
        var errors: [MachineViewingField: String] = [:]

        if draft.site == nil {
            errors[.site] = "请选择看机地点"
        }
        if draft.machineType == nil {
            errors[.machineType] = "请选择看机机型"
        }

        let today = shanghaiDateParts(at: now)
        if draft.month < 1 || draft.month > 12 || draft.day < 1 || draft.day > 31 {
            errors[.appointmentTime] = "预约日期不存在，请重新选择"
        }
        else if let record {
            let dateText = resolveEditDateString(
                originalDate: record.appointmentDate,
                month: draft.month,
                day: draft.day,
                now: now
            )
            if let parts = parseDateString(dateText) {
                let dateUtc = utcDay(parts)
                let todayUtc = utcDay(MachineViewingDateParts(year: today.year, month: today.month, day: today.day))
                if dateUtc < todayUtc {
                    errors[.appointmentTime] = "预约日期不能早于今天"
                }
                else if parts.year != today.year && parts.year != today.year + 1 {
                    errors[.appointmentTime] = "预约日期只能选择今年或明年"
                }
            }
            else {
                errors[.appointmentTime] = "预约日期不存在，请重新选择"
            }
        }
        else {
            let year = resolveViewingYear(month: draft.month, day: draft.day, now: now)
            if draft.day > daysInMonth(year: year, month: draft.month) {
                errors[.appointmentTime] = "预约日期不存在，请重新选择"
            }
        }

        let customerName = draft.customerName.trimmingCharacters(in: .whitespacesAndNewlines)
        if customerName.isEmpty {
            errors[.customerName] = "请填写客户姓名"
        }
        else if customerName.unicodeScalars.count > MachineViewingLimits.customerNameMaxLength {
            errors[.customerName] = "客户姓名不能超过 \(MachineViewingLimits.customerNameMaxLength) 个字符"
        }

        let customerPhone = draft.customerPhone.trimmingCharacters(in: .whitespacesAndNewlines)
        if customerPhone.unicodeScalars.count > MachineViewingLimits.customerPhoneMaxLength {
            errors[.customerPhone] = "客户电话不能超过 \(MachineViewingLimits.customerPhoneMaxLength) 个字符"
        }

        let contactPerson = draft.contactPerson.trimmingCharacters(in: .whitespacesAndNewlines)
        if contactPerson.isEmpty {
            errors[.contactPerson] = "请填写业务对接人"
        }
        else if contactPerson.unicodeScalars.count > MachineViewingLimits.contactPersonMaxLength {
            errors[.contactPerson] = "业务对接人不能超过 \(MachineViewingLimits.contactPersonMaxLength) 个字符"
        }

        let remark = draft.remark.trimmingCharacters(in: .whitespacesAndNewlines)
        if remark.unicodeScalars.count > MachineViewingLimits.remarkMaxLength {
            errors[.remark] = "备注不能超过 \(MachineViewingLimits.remarkMaxLength) 个字符"
        }

        if draft.photos.count > MachineViewingLimits.photoMaxCount {
            errors[.photos] = "照片最多上传 \(MachineViewingLimits.photoMaxCount) 张"
        }
        return errors
    }

    // MARK: - 请求映射

    /// 草稿 → 创建请求；缺失必填地点/机型时返回 nil。
    public static func toCreateRequest(draft: MachineViewingDraft) -> MachineViewingCreateRequest? {
        guard
            let site = draft.site,
            let machineType = draft.machineType,
            let networkSite = networkSite(site),
            let networkMachineType = networkMachineType(machineType)
        else {
            return nil
        }
        return MachineViewingCreateRequest(
            site: networkSite,
            machineType: networkMachineType,
            appointmentMonth: draft.month,
            appointmentDay: draft.day,
            period: networkPeriod(draft.period),
            hour: draft.hour,
            customerName: draft.customerName.trimmingCharacters(in: .whitespacesAndNewlines),
            customerPhone: normalizedText(draft.customerPhone),
            contactPerson: draft.contactPerson.trimmingCharacters(in: .whitespacesAndNewlines),
            remark: normalizedText(draft.remark),
            photos: networkPhotos(draft.photos)
        )
    }

    /// 草稿 → 编辑请求；日期保留原年份规则与 Web 一致。
    public static func toUpdateRequest(
        draft: MachineViewingDraft,
        original: MachineViewing,
        now: Date
    ) -> MachineViewingUpdateRequest? {
        guard
            let site = draft.site,
            let machineType = draft.machineType,
            let networkSite = networkSite(site),
            let networkMachineType = networkMachineType(machineType)
        else {
            return nil
        }
        let appointmentDate = resolveEditDateString(
            originalDate: original.appointmentDate,
            month: draft.month,
            day: draft.day,
            now: now
        )
        return MachineViewingUpdateRequest(
            site: networkSite,
            machineType: networkMachineType,
            appointmentDate: appointmentDate,
            period: networkPeriod(draft.period),
            hour: draft.hour,
            customerName: draft.customerName.trimmingCharacters(in: .whitespacesAndNewlines),
            customerPhone: normalizedText(draft.customerPhone),
            contactPerson: draft.contactPerson.trimmingCharacters(in: .whitespacesAndNewlines),
            remark: normalizedText(draft.remark),
            photos: networkPhotos(draft.photos)
        )
    }

    // MARK: - 展示格式化

    /// 草稿预约时间预览，如「12月28日 上午 9点」/「12月28日 上午」。
    public static func previewTime(_ draft: MachineViewingDraft) -> String {
        previewTime(month: draft.month, day: draft.day, period: draft.period, hour: draft.hour)
    }

    /// 预约时间预览。
    public static func previewTime(
        month: Int,
        day: Int,
        period: MachineViewingPeriod,
        hour: Int?
    ) -> String {
        let hourText = hour.map { " \($0)点" } ?? ""
        return "\(month)月\(day)日 \(period.title)\(hourText)"
    }

    /// 列表时间拆分为日期与时段/时刻两部分：`("12月25日", "上午 10:00")` / `("12月24日", "下午")`。
    public static func listTimeParts(
        appointmentDate: String,
        period: MachineViewingPeriod,
        hour: Int?
    ) -> (date: String, time: String) {
        guard let parts = parseDateString(appointmentDate) else {
            return (appointmentDate, "")
        }
        let hourText = hour.map { String(format: " %02d:00", $0) } ?? ""
        return (
            date: "\(parts.month)月\(parts.day)日",
            time: period.title + hourText
        )
    }

    /// 列表展示时间：`M月D日 上午/下午 [HH:00]`。
    public static func formatListTime(
        appointmentDate: String,
        period: MachineViewingPeriod,
        hour: Int?
    ) -> String {
        let parts = listTimeParts(appointmentDate: appointmentDate, period: period, hour: hour)
        guard !parts.time.isEmpty else {
            return parts.date
        }
        return "\(parts.date) \(parts.time)"
    }

    /// 详情展示时间：`YYYY年M月D日 上午/下午 [HH:00]`。
    public static func formatFullTime(
        appointmentDate: String,
        period: MachineViewingPeriod,
        hour: Int?
    ) -> String {
        guard let parts = parseDateString(appointmentDate) else {
            return appointmentDate
        }
        let hourText = hour.map { String(format: " %02d:00", $0) } ?? ""
        return "\(parts.year)年\(parts.month)月\(parts.day)日 \(period.title)\(hourText)"
    }

    /// 提交/更新时间展示：`yyyy-MM-dd HH:mm`（Asia/Shanghai）。
    public static func formatDateTime(_ date: Date) -> String {
        dateTimeFormatter.string(from: date)
    }

    /// 列表底部审计栏时间：`MM-dd HH:mm`（Asia/Shanghai），省略年份压缩行高。
    public static func formatShortDateTime(_ date: Date) -> String {
        shortDateTimeFormatter.string(from: date)
    }

    // MARK: - 状态动作

    /// 按状态与权限返回有序动作，顺序与 Web 行操作一致，详情永远最后。
    public static func actions(
        for viewing: MachineViewing,
        canUpdate: Bool,
        now: Date
    ) -> [MachineViewingAction] {
        var actions: [MachineViewingAction] = []
        if canUpdate {
            switch viewing.status {
            case .pendingAppointment:
                if isToday(appointmentDate: viewing.appointmentDate, now: now) {
                    actions.append(.manualNotify)
                    actions.append(.cancel)
                    actions.append(.edit)
                }
                else {
                    actions.append(.edit)
                    actions.append(.cancel)
                }
            case .appointed:
                actions.append(.feedback)
                actions.append(.cancel)
                actions.append(.edit)
            case .feedbackGiven:
                actions.append(.editFeedback)
            case .cancelled:
                break
            }
        }
        actions.append(.detail)
        return actions
    }

    // MARK: - 私有

    private static func utcDay(_ parts: MachineViewingDateParts) -> Int {
        parts.year * 10_000 + parts.month * 100 + parts.day
    }

    private static func normalizedText(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func networkPhotos(_ photos: [MachineViewingDraftPhoto]) -> [MachineViewingPhotoInput] {
        photos.map { MachineViewingPhotoInput(sourceMediaAssetID: $0.sourceMediaAssetID, canTestRun: $0.canTestRun) }
    }

    private static func networkSite(_ site: MachineViewingSite) -> MachineViewingSiteValue? {
        MachineViewingSiteValue(rawValue: site.rawValue)
    }

    private static func networkMachineType(_ type: MachineViewingMachineType) -> MachineViewingMachineTypeValue? {
        MachineViewingMachineTypeValue(rawValue: type.rawValue)
    }

    private static func networkPeriod(_ period: MachineViewingPeriod) -> MachineViewingPeriodValue {
        period == .am ? .am : .pm
    }
}
