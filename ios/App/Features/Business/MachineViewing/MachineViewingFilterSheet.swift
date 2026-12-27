import DesignSystem
import MachineViewing
import SwiftUI

/// 看机预约筛选 Sheet：看机地点、看机机型与预约日期范围。
///
/// 复用产品筛选的自适应底部抽屉规范：顶部 QsSheetGrabber、内容可滚动、
/// 底部 35% 重置 + 65% 应用筛选；草稿仅在点击应用后生效并回到第 1 页。
struct MachineViewingFilterSheet: View {
    let model: MachineViewingListModel

    @Environment(\.dismiss) private var dismiss
    @State private var status: MachineViewingStatusFilter
    @State private var site: MachineViewingSite?
    @State private var machineType: MachineViewingMachineType?
    @State private var dateFrom: Date?
    @State private var dateTo: Date?
    @State private var dateError: String?

    init(model: MachineViewingListModel) {
        self.model = model
        let filters = model.filters
        _status = State(initialValue: filters.status)
        _site = State(initialValue: filters.site)
        _machineType = State(initialValue: filters.machineType)
        _dateFrom = State(initialValue: filters.dateFrom.flatMap(MachineViewingLogic.date(fromDateString:)))
        _dateTo = State(initialValue: filters.dateTo.flatMap(MachineViewingLogic.date(fromDateString:)))
    }

    var body: some View {
        MachineViewingAdaptiveSheet(maxContentHeight: 520, maxSheetHeight: 760) {
            VStack(alignment: .leading, spacing: AppSpacing.xl) {
                MachineViewingSheetHeader(title: "筛选预约") {
                    dismiss()
                }

                section("预约状态") {
                    VStack(alignment: .leading, spacing: AppSpacing.sm) {
                        QsFlowLayout(spacing: AppSpacing.sm) {
                            ForEach(MachineViewingStatusFilter.allCases) { filter in
                                ProductSelectableChip(
                                    title: statusOptionTitle(filter),
                                    isSelected: status == filter
                                ) {
                                    status = filter
                                }
                            }
                        }

                        if let countsError = model.statusCountsErrorMessage {
                            HStack(spacing: AppSpacing.xs) {
                                Text(countsError)
                                    .font(AppTypography.caption)
                                    .foregroundStyle(AppColor.destructive)
                                    .lineLimit(2)
                                Spacer(minLength: 0)
                                Button("重试") {
                                    Task {
                                        await model.retryStatusCounts()
                                    }
                                }
                                .font(AppTypography.caption.weight(.semibold))
                                .foregroundStyle(AppColor.brand)
                                .frame(minHeight: AppControlSize.minimumTouchTarget)
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                section("看机地点") {
                    QsFlowLayout(spacing: AppSpacing.sm) {
                        ProductSelectableChip(title: "全部", isSelected: site == nil) {
                            site = nil
                        }
                        ForEach(MachineViewingSite.allCases) { option in
                            ProductSelectableChip(title: option.title, isSelected: site == option) {
                                site = option
                            }
                        }
                    }
                }

                section("看机机型") {
                    QsFlowLayout(spacing: AppSpacing.sm) {
                        ProductSelectableChip(title: "全部", isSelected: machineType == nil) {
                            machineType = nil
                        }
                        ForEach(MachineViewingMachineType.allCases) { option in
                            ProductSelectableChip(title: option.title, isSelected: machineType == option) {
                                machineType = option
                            }
                        }
                    }
                }

                section("预约日期") {
                    VStack(alignment: .leading, spacing: AppSpacing.sm) {
                        VStack(spacing: 0) {
                            dateRow("开始日期", date: $dateFrom)
                            hairline
                            dateRow("结束日期", date: $dateTo)
                        }
                        .padding(.horizontal, AppSpacing.md)
                        .background(
                            AppColor.surface,
                            in: RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous)
                                .strokeBorder(AppColor.hair, lineWidth: 0.75)
                        }

                        if let dateError {
                            QsInlineError(dateError)
                        }
                    }
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
            .padding(.bottom, AppSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
        } footer: {
            MachineViewingCompactFooter {
                QsSecondaryButton("重置", systemImage: "arrow.counterclockwise") {
                    resetDraft()
                }
            } trailing: {
                QsPrimaryButton("应用筛选") {
                    apply()
                }
            }
        }
    }

    private func section<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text(title)
                .font(AppTypography.secondary.weight(.semibold))
                .foregroundStyle(AppColor.ink)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func dateRow(_ title: String, date: Binding<Date?>) -> some View {
        HStack(spacing: AppSpacing.sm) {
            Text(title)
                .font(AppTypography.secondary)
                .foregroundStyle(AppColor.ink)

            Spacer(minLength: 0)

            if let value = date.wrappedValue {
                DatePicker(
                    "",
                    selection: Binding(
                        get: { value },
                        set: { newValue in
                            date.wrappedValue = newValue
                            dateError = nil
                        }
                    ),
                    displayedComponents: .date
                )
                .labelsHidden()
                .datePickerStyle(.compact)
                .environment(\.locale, Locale(identifier: "zh_CN"))

                Button {
                    date.wrappedValue = nil
                    dateError = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 17))
                        .foregroundStyle(AppColor.titanium2)
                        .frame(
                            width: AppControlSize.minimumTouchTarget,
                            height: AppControlSize.minimumTouchTarget
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("清除\(title)")
            }
            else {
                Button {
                    date.wrappedValue = defaultDate()
                    dateError = nil
                } label: {
                    Text("不限")
                        .font(AppTypography.secondary.weight(.medium))
                        .foregroundStyle(AppColor.brand)
                        .padding(.horizontal, AppSpacing.sm)
                        .frame(minHeight: AppControlSize.minimumTouchTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("选择\(title)")
            }
        }
        .frame(minHeight: 48)
    }

    private var hairline: some View {
        Rectangle()
            .fill(AppColor.hair)
            .frame(height: 0.5)
    }

    private func defaultDate() -> Date {
        let today = MachineViewingLogic.todayString(now: Date())
        return MachineViewingLogic.date(fromDateString: today) ?? Date()
    }

    private func statusOptionTitle(_ filter: MachineViewingStatusFilter) -> String {
        guard let counts = model.statusCounts else {
            return filter.title
        }
        return "\(filter.title) \(counts.count(for: filter))"
    }

    private func resetDraft() {
        status = .all
        site = nil
        machineType = nil
        dateFrom = nil
        dateTo = nil
        dateError = nil
    }

    private func apply() {
        if let dateFrom, let dateTo {
            let from = MachineViewingLogic.dateOnlyString(from: dateFrom)
            let to = MachineViewingLogic.dateOnlyString(from: dateTo)
            if from > to {
                dateError = "开始日期不能晚于结束日期"
                return
            }
        }
        dateError = nil
        let fromString = dateFrom.map(MachineViewingLogic.dateOnlyString(from:))
        let toString = dateTo.map(MachineViewingLogic.dateOnlyString(from:))
        let nextStatus = status
        let nextSite = site
        let nextMachineType = machineType
        Task {
            await model.applyFilters(
                status: nextStatus,
                site: nextSite,
                machineType: nextMachineType,
                dateFrom: fromString,
                dateTo: toString
            )
            dismiss()
        }
    }
}
