import Auth
import DesignSystem
import MachineViewing
import SwiftUI
import UIKit

/// 看机预约列表页（运营工作台与采运工作台共用）。
///
/// 顶栏右上角固定「预约」按钮（需 `machine-viewings:create`）；内容依次为大标题与总数、
/// 状态 Tabs（带计数）、搜索与筛选、已选条件 chips、单列预约卡片与触底分页。
/// 卡片整体进入详情，右下角更多菜单按状态与 `machine-viewings:update` 权限给出操作；
/// 归属范围由服务端按 `data-scope:all` 判定，页面只消费接口结果。
struct MachineViewingListView: View {
    let session: AppSession
    let context: AuthContext

    @Environment(\.dismiss) private var dismiss
    @State private var model: MachineViewingListModel
    @State private var isFilterPresented = false
    @State private var activeSheet: MachineViewingActiveSheet?
    @State private var pendingAction: MachineViewingPendingAction?

    init(session: AppSession, context: AuthContext) {
        self.session = session
        self.context = context
        _model = State(initialValue: MachineViewingListModel(
            service: session.machineViewing,
            onUnauthorized: { @MainActor in
                session.handleSessionExpiry()
            }
        ))
    }

    private var canCreate: Bool {
        context.permissions.contains("machine-viewings:create")
    }

    private var canUpdate: Bool {
        context.permissions.contains("machine-viewings:update")
    }

    var body: some View {
        ZStack {
            AirBackground()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: AppSpacing.md) {
                    titleSection
                    statusTabs

                    if let countsError = model.statusCountsErrorMessage {
                        countsErrorBanner(countsError)
                    }

                    searchRow

                    if !filterChips.isEmpty {
                        activeFilterRow
                    }

                    contentSection
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.sm)
                .padding(.bottom, AppSpacing.xxl)
            }
            .scrollIndicators(.hidden)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .refreshable {
                await model.refresh()
            }
        }
        .safeAreaBar(edge: .top, spacing: 0) {
            topBar
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .qsEnablesInteractivePopGesture()
        .task {
            await model.loadInitialIfNeeded()
        }
        .sheet(isPresented: $isFilterPresented) {
            MachineViewingFilterSheet(model: model)
        }
        .sheet(item: $activeSheet, onDismiss: handleSheetDismiss) { sheet in
            sheetContent(for: sheet)
        }
    }

    // MARK: - 顶栏与标题

    /// 顶栏：左侧返回玻璃圆，右上角固定「预约」品牌胶囊（无 create 权限隐藏）。
    private var topBar: some View {
        HStack(spacing: AppSpacing.sm) {
            QsGlassIconButton(
                systemImage: "chevron.left",
                accessibilityLabel: "返回"
            ) {
                dismiss()
            }

            Spacer(minLength: 0)

            if canCreate {
                Button {
                    activeSheet = .form(nil)
                } label: {
                    HStack(spacing: AppSpacing.xs) {
                        Image(systemName: "plus")
                            .font(.system(size: 13, weight: .semibold))
                        Text("预约")
                            .font(AppTypography.secondaryButton)
                    }
                    .foregroundStyle(AppColor.onBrand)
                    .padding(.horizontal, AppSpacing.lg)
                    .frame(height: 44)
                    .background(AppColor.brand, in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("预约看机")
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.vertical, AppSpacing.sm)
    }

    private var titleSection: some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            Text("看机预约")
                .font(AppTypography.largeTitle)
                .foregroundStyle(AppColor.ink)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 0)

            if model.hasLoaded {
                Text("共 \(model.total) 条")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                    .monospacedDigit()
            }
        }
    }

    private var statusTabs: some View {
        QsSegmentedTabs(
            options: statusTabOptions,
            selection: Binding(
                get: { model.filters.status },
                set: { newValue in
                    Task {
                        await model.selectStatus(newValue)
                    }
                }
            ),
            layout: .scrollable
        )
    }

    private var statusTabOptions: [QsSegmentedTabOption<MachineViewingStatusFilter>] {
        MachineViewingStatusFilter.allCases.map { filter in
            let title: String
            if let counts = model.statusCounts {
                title = "\(filter.title) \(counts.count(for: filter))"
            }
            else {
                title = filter.title
            }
            return QsSegmentedTabOption(title: title, value: filter)
        }
    }

    private func countsErrorBanner(_ message: String) -> some View {
        HStack(spacing: AppSpacing.sm) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.destructive)
                .accessibilityHidden(true)

            Text(message)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.ink)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)

            Button("重试") {
                Task {
                    await model.retryStatusCounts()
                }
            }
            .font(AppTypography.caption.weight(.semibold))
            .foregroundStyle(AppColor.destructive)
            .frame(minHeight: AppControlSize.minimumTouchTarget)
            .buttonStyle(.plain)
        }
        .padding(.horizontal, AppSpacing.md)
        .padding(.vertical, AppSpacing.xs)
        .background(
            AppColor.destructiveWash,
            in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                .strokeBorder(AppColor.destructiveBorder, lineWidth: 0.75)
        }
    }

    // MARK: - 搜索与筛选

    private var searchRow: some View {
        HStack(spacing: AppSpacing.sm) {
            QsSearchField(
                "搜索预约编号、客户或对接人",
                text: Binding(
                    get: { model.draftKeyword },
                    set: { model.updateKeyword($0) }
                ),
                onSubmit: {
                    Task {
                        await model.submitKeyword()
                    }
                }
            )

            filterButton
        }
    }

    private var filterButton: some View {
        ZStack(alignment: .topTrailing) {
            QsGlassIconButton(
                systemImage: "slider.horizontal.3",
                accessibilityLabel: "筛选预约"
            ) {
                isFilterPresented = true
            }

            if model.filters.activeFilterCount > 0 {
                Text("\(model.filters.activeFilterCount)")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(AppColor.onDestructive)
                    .frame(minWidth: 16, minHeight: 16)
                    .background(AppColor.destructive, in: Capsule())
                    .offset(x: 4, y: -4)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityValue(
            model.filters.activeFilterCount > 0
                ? "已选 \(model.filters.activeFilterCount) 个筛选"
                : ""
        )
    }

    private var activeFilterRow: some View {
        ScrollView(.horizontal) {
            HStack(spacing: AppSpacing.sm) {
                ForEach(filterChips) { chip in
                    Button {
                        chip.action()
                    } label: {
                        HStack(spacing: AppSpacing.xs) {
                            Text(chip.title)
                                .font(AppTypography.caption.weight(.medium))
                                .foregroundStyle(AppColor.ink)
                                .lineLimit(1)
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(AppColor.titanium)
                                .accessibilityHidden(true)
                        }
                        .padding(.horizontal, AppSpacing.md)
                        .frame(minHeight: AppControlSize.minimumTouchTarget)
                        .background(AppColor.surface, in: Capsule())
                        .overlay {
                            Capsule()
                                .strokeBorder(AppColor.hair, lineWidth: 0.75)
                        }
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("移除筛选 \(chip.title)")
                }
            }
            .padding(.vertical, AppSpacing.xs)
        }
        .scrollIndicators(.hidden)
    }

    private var filterChips: [MachineViewingFilterChip] {
        var chips: [MachineViewingFilterChip] = []
        let filters = model.filters
        if let site = filters.site {
            chips.append(MachineViewingFilterChip(id: "site", title: "地点：\(site.title)") {
                Task {
                    await model.removeSiteFilter()
                }
            })
        }
        if let machineType = filters.machineType {
            chips.append(MachineViewingFilterChip(id: "machineType", title: "机型：\(machineType.title)") {
                Task {
                    await model.removeMachineTypeFilter()
                }
            })
        }
        if let dateTitle = dateRangeChipTitle(from: filters.dateFrom, to: filters.dateTo) {
            chips.append(MachineViewingFilterChip(id: "date", title: "日期：\(dateTitle)") {
                Task {
                    await model.removeDateRangeFilter()
                }
            })
        }
        return chips
    }

    private func dateRangeChipTitle(from: String?, to: String?) -> String? {
        func short(_ value: String) -> String {
            guard let parts = MachineViewingLogic.parseDateString(value) else {
                return value
            }
            return "\(parts.month)/\(parts.day)"
        }
        switch (from, to) {
        case let (from?, to?):
            return "\(short(from))–\(short(to))"
        case let (from?, nil):
            return "\(short(from)) 起"
        case let (nil, to?):
            return "至 \(short(to))"
        default:
            return nil
        }
    }

    // MARK: - 列表内容

    @ViewBuilder
    private var contentSection: some View {
        if !model.hasLoaded || (model.isInitialLoading && model.items.isEmpty) {
            QsLoadingView("正在加载看机预约…")
                .frame(maxWidth: .infinity)
                .padding(.top, AppSpacing.xxl)
        }
        else if model.items.isEmpty, let error = model.errorMessage {
            QsEmptyState(
                title: "预约列表加载失败",
                message: error,
                systemImage: "exclamationmark.triangle",
                actionTitle: "重试",
                action: {
                    Task {
                        await model.retryInitial()
                    }
                }
            )
            .padding(.top, AppSpacing.xl)
        }
        else if model.items.isEmpty {
            emptyState
        }
        else {
            if let error = model.errorMessage {
                QsErrorBanner(error, onRetry: {
                    Task {
                        await model.retryInitial()
                    }
                })
            }

            LazyVStack(spacing: AppSpacing.sm) {
                ForEach(model.items) { viewing in
                    let actions = MachineViewingLogic.actions(
                        for: viewing,
                        canUpdate: canUpdate,
                        now: Date()
                    )
                    MachineViewingCard(
                        viewing: viewing,
                        actions: actions,
                        onOpen: {
                            activeSheet = .detail(viewing)
                        },
                        onAction: { action in
                            present(action: action, for: viewing)
                        }
                    )
                    .task {
                        await model.loadMoreIfNeeded(currentItem: viewing)
                    }
                }

                listFooter
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: AppSpacing.md) {
            QsEmptyState(
                title: "还没有看机预约",
                message: model.filters.hasAnyFilter
                    ? "试试调整关键词、筛选条件或状态"
                    : (canCreate ? "点击右上角「预约」登记客户到访意向" : "当前没有预约记录"),
                systemImage: "calendar"
            )

            if model.filters.hasAnyFilter {
                Button("重置筛选") {
                    Task {
                        await model.resetAllFilters()
                    }
                }
                .font(AppTypography.secondary.weight(.semibold))
                .foregroundStyle(AppColor.brand)
                .frame(minWidth: 120, minHeight: AppControlSize.minimumTouchTarget)
                .contentShape(Rectangle())
                .buttonStyle(.plain)
            }
        }
        .padding(.top, AppSpacing.xl)
    }

    @ViewBuilder
    private var listFooter: some View {
        if model.isLoadingMore {
            HStack(spacing: AppSpacing.sm) {
                ProgressView()
                    .controlSize(.small)
                    .tint(AppColor.titanium)
                Text("加载更多…")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, AppSpacing.md)
        }
        else if let message = model.loadMoreErrorMessage {
            QsErrorBanner(message, onRetry: {
                Task {
                    await model.retryLoadMore()
                }
            })
        }
        else if !model.hasMore {
            Text("已经加载全部预约")
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.titanium2Text)
                .frame(maxWidth: .infinity)
                .padding(.vertical, AppSpacing.md)
        }
    }

    // MARK: - Sheet 调度

    @ViewBuilder
    private func sheetContent(for sheet: MachineViewingActiveSheet) -> some View {
        switch sheet {
        case .detail(let viewing):
            MachineViewingDetailSheet(
                viewing: viewing,
                canUpdate: canUpdate,
                photoStore: session.machineViewingPhotos
            ) { action in
                // 详情内操作：等详情 Sheet 收起后再呈现下一步 Sheet，避免同层级 Sheet 冲突。
                pendingAction = MachineViewingPendingAction(viewing: viewing, action: action)
                activeSheet = nil
            }

        case .form(let editing):
            MachineViewingFormSheet(
                session: session,
                context: context,
                editing: editing
            ) { saved, isNew in
                Task {
                    if isNew {
                        await model.handleCreated(saved)
                    }
                    else {
                        await model.handleUpdated(saved)
                    }
                }
            }

        case .feedback(let viewing):
            MachineViewingFeedbackSheet(
                viewing: viewing,
                service: session.machineViewing,
                onUnauthorized: {
                    session.handleSessionExpiry()
                }
            ) { updated in
                Task {
                    await model.handleUpdated(updated)
                }
            }

        case .cancel(let viewing):
            MachineViewingCancelSheet(
                viewing: viewing,
                service: session.machineViewing,
                onUnauthorized: {
                    session.handleSessionExpiry()
                }
            ) { updated in
                Task {
                    await model.handleUpdated(updated)
                }
            }

        case .manual(let viewing):
            MachineViewingManualNotifySheet(
                viewing: viewing,
                service: session.machineViewing,
                onUnauthorized: {
                    session.handleSessionExpiry()
                }
            ) { updated in
                Task {
                    await model.handleUpdated(updated)
                }
            }
        }
    }

    private func present(action: MachineViewingAction, for viewing: MachineViewing) {
        switch action {
        case .detail:
            activeSheet = .detail(viewing)
        case .edit:
            activeSheet = .form(viewing)
        case .feedback, .editFeedback:
            activeSheet = .feedback(viewing)
        case .cancel:
            activeSheet = .cancel(viewing)
        case .manualNotify:
            activeSheet = .manual(viewing)
        }
    }

    private func handleSheetDismiss() {
        guard let pending = pendingAction else {
            return
        }
        pendingAction = nil
        Task { @MainActor in
            // 给系统 Sheet 收起动画留出时间，再呈现下一个 Sheet。
            try? await Task.sleep(for: .milliseconds(320))
            guard !Task.isCancelled else {
                return
            }
            present(action: pending.action, for: pending.viewing)
        }
    }
}

// MARK: - 卡片与辅助类型

/// 列表卡片：编号可复制、状态标签、预约时间/地点/机型、客户与对接人、反馈摘要与更多菜单。
private struct MachineViewingCard: View {
    let viewing: MachineViewing
    let actions: [MachineViewingAction]
    let onOpen: () -> Void
    let onAction: (MachineViewingAction) -> Void

    @State private var copiedNo = false
    @State private var copyTask: Task<Void, Never>?

    private var feedbackText: String? {
        guard let feedback = viewing.feedback else {
            return nil
        }
        let trimmed = feedback.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    var body: some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                HStack(alignment: .center, spacing: AppSpacing.sm) {
                    Button {
                        copyAppointmentNo()
                    } label: {
                        HStack(spacing: AppSpacing.xs) {
                            Text(viewing.appointmentNo)
                                .font(AppTypography.captionData.weight(.semibold))
                                .foregroundStyle(AppColor.ink)
                                .lineLimit(1)
                            Image(systemName: copiedNo ? "checkmark" : "doc.on.doc")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(copiedNo ? AppColor.brand : AppColor.titanium)
                        }
                        .frame(minHeight: 32)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(
                        copiedNo
                            ? "已复制预约编号 \(viewing.appointmentNo)"
                            : "复制预约编号 \(viewing.appointmentNo)"
                    )

                    Spacer(minLength: 0)

                    QsStatusTag(viewing.status.title, tone: statusTone(viewing.status))
                }

                Button(action: onOpen) {
                    VStack(alignment: .leading, spacing: AppSpacing.sm) {
                        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                            Text(MachineViewingLogic.formatListTime(
                                appointmentDate: viewing.appointmentDate,
                                period: viewing.period,
                                hour: viewing.hour
                            ))
                            .font(AppTypography.accountName)
                            .foregroundStyle(AppColor.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)

                            Spacer(minLength: 0)

                            Text("\(viewing.site.title) · \(viewing.machineType.title)")
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.titanium)
                                .lineLimit(1)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: AppSpacing.sm) {
                                Text(viewing.customerName)
                                    .font(AppTypography.secondary.weight(.medium))
                                    .foregroundStyle(AppColor.ink)
                                    .lineLimit(1)

                                if let phone = viewing.customerPhone, !phone.isEmpty {
                                    Text(phone)
                                        .font(AppTypography.caption.monospacedDigit())
                                        .foregroundStyle(AppColor.titanium)
                                        .lineLimit(1)
                                }
                                else {
                                    Text("未填写电话")
                                        .font(AppTypography.caption)
                                        .foregroundStyle(AppColor.titanium2Text)
                                }
                            }

                            Text("对接人：\(viewing.contactPerson)")
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.titanium)
                                .lineLimit(1)
                        }

                        if let feedbackText {
                            HStack(alignment: .top, spacing: AppSpacing.xs) {
                                Image(systemName: "text.bubble")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(AppColor.titanium2Text)
                                    .padding(.top, 1)
                                    .accessibilityHidden(true)

                                Text(feedbackText)
                                    .font(AppTypography.caption)
                                    .foregroundStyle(AppColor.titanium)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                            }
                            .padding(.horizontal, AppSpacing.sm)
                            .padding(.vertical, 6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                AppColor.tile.opacity(0.7),
                                in: RoundedRectangle(cornerRadius: AppRadius.small, style: .continuous)
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    "查看 \(viewing.appointmentNo) 详情，\(viewing.status.title)，\(viewing.customerName)"
                )

                Rectangle()
                    .fill(AppColor.hair)
                    .frame(height: 0.5)

                HStack(spacing: AppSpacing.xs) {
                    Image(systemName: "person.crop.circle")
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(AppColor.titanium2)
                        .accessibilityHidden(true)

                    Text(viewing.createdBy.name)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .lineLimit(1)

                    Text("·")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                        .accessibilityHidden(true)

                    Text(MachineViewingLogic.formatDateTime(viewing.createdAt))
                        .font(AppTypography.caption.monospacedDigit())
                        .foregroundStyle(AppColor.titanium2Text)
                        .lineLimit(1)

                    Spacer(minLength: 0)

                    if !actions.isEmpty {
                        Menu {
                            ForEach(actions) { action in
                                if action.isDestructive {
                                    Button(role: .destructive) {
                                        onAction(action)
                                    } label: {
                                        Label(action.title, systemImage: action.systemImage)
                                    }
                                }
                                else {
                                    Button {
                                        onAction(action)
                                    } label: {
                                        Label(action.title, systemImage: action.systemImage)
                                    }
                                }
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(AppColor.titanium)
                                .frame(
                                    width: AppControlSize.minimumTouchTarget,
                                    height: AppControlSize.minimumTouchTarget
                                )
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(viewing.appointmentNo) 更多操作")
                    }
                }
            }
        }
        .onDisappear {
            copyTask?.cancel()
        }
    }

    private func copyAppointmentNo() {
        UIPasteboard.general.string = viewing.appointmentNo
        UIAccessibility.post(notification: .announcement, argument: "已复制预约编号")
        withAnimation(.easeInOut(duration: 0.15)) {
            copiedNo = true
        }
        copyTask?.cancel()
        copyTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else {
                return
            }
            withAnimation(.easeInOut(duration: 0.15)) {
                copiedNo = false
            }
        }
    }

    private func statusTone(_ status: MachineViewingStatus) -> QsStatusTagTone {
        switch status {
        case .pendingAppointment: .warning
        case .appointed: .info
        case .feedbackGiven: .success
        case .cancelled: .neutral
        }
    }
}

private struct MachineViewingFilterChip: Identifiable {
    let id: String
    let title: String
    let action: () -> Void
}

private struct MachineViewingPendingAction {
    let viewing: MachineViewing
    let action: MachineViewingAction
}

private enum MachineViewingActiveSheet: Identifiable {
    case detail(MachineViewing)
    case form(MachineViewing?)
    case feedback(MachineViewing)
    case cancel(MachineViewing)
    case manual(MachineViewing)

    var id: String {
        switch self {
        case .detail(let viewing): "detail-\(viewing.id)"
        case .form(let editing): "form-\(editing?.id ?? "new")"
        case .feedback(let viewing): "feedback-\(viewing.id)"
        case .cancel(let viewing): "cancel-\(viewing.id)"
        case .manual(let viewing): "manual-\(viewing.id)"
        }
    }
}
