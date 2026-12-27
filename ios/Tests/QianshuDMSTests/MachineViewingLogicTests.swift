import Foundation
import MachineViewing
import Networking
import Testing

@Suite("看机预约领域逻辑")
struct MachineViewingLogicTests {
    /// 上海自然日年份推断与日期选项：早于今天顺延明年，闰日仍可选但校验拦截。
    @Test
    func shanghaiDateRules() {
        let now = shanghaiDate(year: 2026, month: 12, day: 27, hour: 10)
        #expect(MachineViewingLogic.resolveViewingYear(month: 12, day: 27, now: now) == 2026)
        #expect(MachineViewingLogic.resolveViewingYear(month: 12, day: 28, now: now) == 2026)
        #expect(MachineViewingLogic.resolveViewingYear(month: 12, day: 26, now: now) == 2027)
        #expect(MachineViewingLogic.resolveViewingYear(month: 1, day: 1, now: now) == 2027)
        #expect(MachineViewingLogic.daysInMonth(year: 2028, month: 2) == 29)
        #expect(MachineViewingLogic.daysInMonth(year: 2027, month: 2) == 28)

        let leapNow = shanghaiDate(year: 2027, month: 1, day: 1, hour: 9)
        let febDays = MachineViewingLogic.viewingDayOptions(month: 2, now: leapNow)
        #expect(febDays.last == 29)
        #expect(MachineViewingLogic.viewingDayOptions(month: 4, now: leapNow).last == 30)

        #expect(MachineViewingLogic.parseDateString("2026-12-28") == MachineViewingDateParts(year: 2026, month: 12, day: 28))
        #expect(MachineViewingLogic.parseDateString("2026-02-30") == nil)
        #expect(MachineViewingLogic.isToday(appointmentDate: "2026-12-27", now: now))
        #expect(!MachineViewingLogic.isToday(appointmentDate: "2026-12-28", now: now))

        var draft = MachineViewingLogic.createDraft(issuerPrefix: " 陈小明 ", now: now)
        draft.site = .newTaipeiLinkou
        draft.machineType = .miniTiller
        draft.day = 29
        draft.month = 2
        let errors = MachineViewingLogic.validate(draft: draft, editing: nil, now: shanghaiDate(year: 2027, month: 1, day: 1, hour: 9))
        // 2027 不是闰年，2 月 29 日被拦截；2026-02-29 不存在，故用 2027-01-01 对应 2027-02-29。
        #expect(errors[.appointmentTime] != nil)
    }

    /// 新建默认草稿取上海今天与出单人前缀；编辑保留原年份且照片按 sortOrder 回填。
    @Test
    func draftDefaultsAndEditBackfill() {
        let now = shanghaiDate(year: 2026, month: 12, day: 27, hour: 22)
        let draft = MachineViewingLogic.createDraft(issuerPrefix: " 陈小明 ", now: now)
        #expect(draft.month == 12)
        #expect(draft.day == 27)
        #expect(draft.period == .am)
        #expect(draft.hour == nil)
        #expect(draft.contactPerson == "陈小明")
        #expect(draft.site == nil)
        #expect(draft.machineType == nil)

        let photo2 = MachineViewingPhoto(
            id: "p2",
            sourceMediaAssetID: "src-2",
            mediaAssetID: "rend-2",
            canTestRun: true,
            sortOrder: 2
        )
        let photo1 = MachineViewingPhoto(
            id: "p1",
            sourceMediaAssetID: "src-1",
            mediaAssetID: "rend-1",
            canTestRun: false,
            sortOrder: 1
        )
        let record = makeViewing(
            status: .pendingAppointment,
            appointmentDate: "2027-01-05",
            photos: [photo2, photo1]
        )
        let edit = MachineViewingLogic.editDraft(record, now: now)
        #expect(edit.month == 1)
        #expect(edit.day == 5)
        #expect(edit.photos.map(\.id) == ["p1", "p2"])
        #expect(edit.photos.map(\.canTestRun) == [false, true])

        // 月/日未改保留原年份（即使早于今天也保留，由校验提示不能早于今天）。
        #expect(
            MachineViewingLogic.resolveEditDateString(
                originalDate: "2027-01-05",
                month: 1,
                day: 5,
                now: now
            ) == "2027-01-05"
        )
        // 改月/日才按今天重新推断年份。
        #expect(
            MachineViewingLogic.resolveEditDateString(
                originalDate: "2027-01-05",
                month: 12,
                day: 26,
                now: now
            ) == "2027-12-26"
        )
    }

    /// 表单校验：必填、长度、照片数量与编辑日期范围。
    @Test
    func draftValidation() {
        let now = shanghaiDate(year: 2026, month: 12, day: 27, hour: 10)
        var draft = MachineViewingDraft(month: 12, day: 28)
        var errors = MachineViewingLogic.validate(draft: draft, editing: nil, now: now)
        #expect(errors[.site] == "请选择看机地点")
        #expect(errors[.machineType] == "请选择看机机型")
        #expect(errors[.customerName] == "请填写客户姓名")
        #expect(errors[.contactPerson] == "请填写业务对接人")
        #expect(errors[.appointmentTime] == nil)

        draft.site = .newTaipeiLinkou
        draft.machineType = .miniTiller
        draft.customerName = String(repeating: "客", count: 129)
        draft.customerPhone = String(repeating: "1", count: 65)
        draft.contactPerson = String(repeating: "人", count: 65)
        draft.remark = String(repeating: "备", count: 101)
        draft.photos = (0..<4).map { _ in MachineViewingDraftPhoto(sourceMediaAssetID: UUID().uuidString) }
        errors = MachineViewingLogic.validate(draft: draft, editing: nil, now: now)
        #expect(errors[.customerName] == "客户姓名不能超过 128 个字符")
        #expect(errors[.customerPhone] == "客户电话不能超过 64 个字符")
        #expect(errors[.contactPerson] == "业务对接人不能超过 64 个字符")
        #expect(errors[.remark] == "备注不能超过 100 个字符")
        #expect(errors[.photos] == "照片最多上传 3 张")

        // 原记录已是过去日期且月/日未改：校验拦截今天之前的预约。
        let pastRecord = makeViewing(status: .pendingAppointment, appointmentDate: "2026-12-20")
        var pastDraft = MachineViewingLogic.editDraft(pastRecord, now: now)
        pastDraft.customerName = "陈先生"
        pastDraft.contactPerson = "陈小明"
        let pastErrors = MachineViewingLogic.validate(draft: pastDraft, editing: pastRecord, now: now)
        #expect(pastErrors[.appointmentTime] == "预约日期不能早于今天")
    }

    /// 创建/编辑请求映射与时间格式化。
    @Test
    func requestMappingAndFormatting() {
        let now = shanghaiDate(year: 2026, month: 12, day: 27, hour: 10)
        var draft = MachineViewingLogic.createDraft(issuerPrefix: "陈小明", now: now)
        draft.site = .taichungLongjing
        draft.machineType = .incinerator
        draft.month = 12
        draft.day = 28
        draft.period = .pm
        draft.hour = 3
        draft.customerName = " 陈先生 "
        draft.customerPhone = "  "
        draft.contactPerson = " 陈小明 "
        draft.remark = "  "
        draft.photos = [
            MachineViewingDraftPhoto(sourceMediaAssetID: "src-1", canTestRun: true),
        ]

        let create = MachineViewingLogic.toCreateRequest(draft: draft)
        #expect(create?.site == .taichungLongjing)
        #expect(create?.machineType == .incinerator)
        #expect(create?.appointmentMonth == 12)
        #expect(create?.appointmentDay == 28)
        #expect(create?.period == .pm)
        #expect(create?.hour == 3)
        #expect(create?.customerName == "陈先生")
        #expect(create?.customerPhone == nil)
        #expect(create?.contactPerson == "陈小明")
        #expect(create?.remark == nil)
        #expect(create?.photos == [MachineViewingPhotoInput(sourceMediaAssetID: "src-1", canTestRun: true)])

        let record = makeViewing(status: .pendingAppointment, appointmentDate: "2027-01-05")
        let editDraft = MachineViewingLogic.editDraft(record, now: now)
        let update = MachineViewingLogic.toUpdateRequest(draft: editDraft, original: record, now: now)
        #expect(update?.appointmentDate == "2027-01-05")

        #expect(MachineViewingLogic.previewTime(draft) == "12月28日 下午 3点")
        #expect(MachineViewingLogic.formatListTime(appointmentDate: "2026-12-28", period: .am, hour: 9) == "12月28日 上午 09:00")
        #expect(MachineViewingLogic.listTimeParts(appointmentDate: "2026-12-25", period: .am, hour: 10) == ("12月25日", "上午 10:00"))
        #expect(MachineViewingLogic.formatListTime(appointmentDate: "2026-12-28", period: .pm, hour: nil) == "12月28日 下午")
        #expect(MachineViewingLogic.formatFullTime(appointmentDate: "2026-12-28", period: .am, hour: 9) == "2026年12月28日 上午 09:00")
        #expect(MachineViewingLogic.formatShortDateTime(shanghaiDate(year: 2026, month: 12, day: 24, hour: 16) + 43 * 60) == "12-24 16:43")
    }

    /// 状态动作矩阵：按状态、是否今天与更新权限输出有序操作。
    @Test
    func actionMatrixMatchesWeb() {
        let now = shanghaiDate(year: 2026, month: 12, day: 27, hour: 10)
        let today = makeViewing(status: .pendingAppointment, appointmentDate: "2026-12-27")
        #expect(MachineViewingLogic.actions(for: today, canUpdate: true, now: now) == [.manualNotify, .cancel, .edit, .detail])

        let future = makeViewing(status: .pendingAppointment, appointmentDate: "2026-12-28")
        #expect(MachineViewingLogic.actions(for: future, canUpdate: true, now: now) == [.edit, .cancel, .detail])

        let appointed = makeViewing(status: .appointed, appointmentDate: "2026-12-28")
        #expect(MachineViewingLogic.actions(for: appointed, canUpdate: true, now: now) == [.feedback, .cancel, .edit, .detail])

        let feedback = makeViewing(status: .feedbackGiven, appointmentDate: "2026-12-28")
        #expect(MachineViewingLogic.actions(for: feedback, canUpdate: true, now: now) == [.editFeedback, .detail])

        let cancelled = makeViewing(status: .cancelled, appointmentDate: "2026-12-28")
        #expect(MachineViewingLogic.actions(for: cancelled, canUpdate: true, now: now) == [.detail])

        #expect(MachineViewingLogic.actions(for: today, canUpdate: false, now: now) == [.detail])
    }

    /// 列表/计数查询映射：关键字 trim、状态排除与筛选角标。
    @Test
    func filterQueryMapping() {
        let filter = MachineViewingFilter(
            keyword: "  陈先生 ",
            status: .appointed,
            site: .newTaipeiLinkou,
            machineType: .miniTiller,
            dateFrom: "2026-12-01",
            dateTo: "2026-12-31"
        )
        let query = MachineViewingListQuery(filter: filter, page: 2)
        #expect(query.keyword == "陈先生")
        #expect(query.status == .appointed)
        #expect(query.site == .newTaipeiLinkou)
        #expect(query.machineType == .miniTiller)
        #expect(query.dateFrom == "2026-12-01")
        #expect(query.dateTo == "2026-12-31")
        #expect(query.page == 2)
        #expect(query.pageSize == 20)
        #expect(filter.activeFilterCount == 4)

        let counts = MachineViewingCountsQuery(filter: filter)
        #expect(counts.keyword == "陈先生")
        #expect(counts.site == .newTaipeiLinkou)
        #expect(counts.machineType == .miniTiller)

        let emptyKeyword = MachineViewingFilter(keyword: "   ")
        #expect(MachineViewingListQuery(filter: emptyKeyword, page: 1).keyword == nil)
        #expect(MachineViewingFilter.defaults.activeFilterCount == 0)
        #expect(MachineViewingFilter(status: .appointed).activeFilterCount == 1)
    }

    /// 服务端字段错误按首条映射到表单字段，预约时间相关键统一归并。
    @Test
    func serverFieldErrorsMapToFormFields() {
        let error = MachineViewingError.network(.api(APIErrorResponse(
            statusCode: 422,
            code: "MACHINE_VIEWING_VALIDATION_FAILED",
            message: "校验失败",
            fieldErrors: [
                "appointmentMonth": ["预约月份无效", "第二条"],
                "customerName": ["客户姓名不能为空"],
                "unknown": ["忽略"],
            ],
            requestId: nil
        )))
        let fields = error.fieldErrors
        #expect(fields[.appointmentTime] == "预约月份无效")
        #expect(fields[.customerName] == "客户姓名不能为空")
        #expect(fields.count == 2)
    }
}

private func shanghaiDate(year: Int, month: Int, day: Int, hour: Int = 0) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
    return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)) ?? Date()
}

private func makeViewing(
    status: MachineViewingStatus,
    appointmentDate: String,
    photos: [MachineViewingPhoto] = []
) -> MachineViewing {
    MachineViewing(
        id: "mv-1",
        appointmentNo: "MV/20261227-0001",
        site: .newTaipeiLinkou,
        machineType: .miniTiller,
        appointmentDate: appointmentDate,
        period: .am,
        hour: nil,
        customerName: "陈先生",
        customerPhone: nil,
        contactPerson: "陈小明",
        remark: nil,
        photos: photos,
        status: status,
        feedback: nil,
        createdBy: MachineViewingPerson(id: "u1", name: "张三", avatarURL: nil),
        createdAt: shanghaiDate(year: 2026, month: 12, day: 27, hour: 9)
    )
}
