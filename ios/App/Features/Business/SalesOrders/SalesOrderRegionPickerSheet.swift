import DesignSystem
import SalesOrders
import SwiftUI

/// 地区三级选择模型：按国家 → 省/州 → 城市逐级加载可选子项，失败可重试。
@MainActor
@Observable
final class SalesOrderRegionPickerModel {
    let service: (any SalesOrdersServing)?
    private let onUnauthorized: @MainActor () -> Void

    private(set) var selection: SalesOrderRegionSelection
    private(set) var activeLevel: SalesOrderRegionLevel = .countryRegion
    private(set) var options: [SalesOrderRegionOption] = []
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    private var generation = 0

    init(
        initial: SalesOrderRegionSelection,
        service: (any SalesOrdersServing)?,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.selection = initial
        self.service = service
        self.onUnauthorized = onUnauthorized
        self.activeLevel = Self.initialLevel(for: initial)
    }

    /// 当前层级父节点 ID。
    private var activeParentID: String? {
        switch activeLevel {
        case .countryRegion: nil
        case .provinceState: selection.countryID
        case .city: selection.provinceID
        }
    }

    /// 当前应展示的层级标题。
    var levelTitle: String {
        switch activeLevel {
        case .countryRegion: "选择国家/地区"
        case .provinceState: "选择省份/州"
        case .city: "选择城市"
        }
    }

    /// 首次加载当前层级子项。
    func loadActiveLevel() async {
        await loadOptions(parentID: activeParentID)
    }

    /// 切换到国家层级并加载根选项。
    func switchToCountry() async {
        activeLevel = .countryRegion
        await loadOptions(parentID: nil)
    }

    /// 切换到省/州层级并加载所选国家子项。
    func switchToProvince() async {
        guard let countryID = selection.countryID else { return }
        activeLevel = .provinceState
        await loadOptions(parentID: countryID)
    }

    /// 切换到城市层级并加载所选省/州子项。
    func switchToCity() async {
        guard let provinceID = selection.provinceID else { return }
        activeLevel = .city
        await loadOptions(parentID: provinceID)
    }

    /// 选择当前层级选项；国家/省/州选择后自动进入下一级。
    func select(_ option: SalesOrderRegionOption) async {
        switch activeLevel {
        case .countryRegion:
            selection.selectCountry(id: option.id, name: option.name)
            activeLevel = .provinceState
            await loadOptions(parentID: option.id)
        case .provinceState:
            selection.selectProvince(id: option.id, name: option.name)
            activeLevel = .city
            await loadOptions(parentID: option.id)
        case .city:
            selection.selectCity(id: option.id, name: option.name)
        }
    }

    /// 重新加载当前层级。
    func retry() async {
        await loadOptions(parentID: activeParentID)
    }

    private func loadOptions(parentID: String?) async {
        guard let service else {
            errorMessage = SalesOrderError.notConfigured.userMessage
            options = []
            return
        }
        generation += 1
        let currentGeneration = generation
        isLoading = true
        errorMessage = nil
        do {
            let response = try await service.regionOptions(parentID: parentID)
            guard currentGeneration == generation else { return }
            options = response.filter(\.isSelectable)
            isLoading = false
        }
        catch is CancellationError {
            return
        }
        catch {
            guard currentGeneration == generation else { return }
            isLoading = false
            if let salesOrderError = error as? SalesOrderError {
                if salesOrderError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                errorMessage = salesOrderError.userMessage
            }
            else {
                errorMessage = "地区选项加载失败，请重试"
            }
            options = []
        }
    }

    private static func initialLevel(
        for selection: SalesOrderRegionSelection
    ) -> SalesOrderRegionLevel {
        if selection.countryID == nil {
            return .countryRegion
        }
        if selection.provinceID == nil {
            return .provinceState
        }
        return .city
    }
}

/// 地区三级选择抽屉：路径胶囊可回改上级，选中城市后立即回填。
struct SalesOrderRegionPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model: SalesOrderRegionPickerModel
    private let onSelect: (SalesOrderRegionSelection) -> Void

    init(
        initial: SalesOrderRegionSelection,
        service: (any SalesOrdersServing)?,
        onUnauthorized: @escaping @MainActor () -> Void,
        onSelect: @escaping (SalesOrderRegionSelection) -> Void
    ) {
        _model = State(initialValue: SalesOrderRegionPickerModel(
            initial: initial,
            service: service,
            onUnauthorized: onUnauthorized
        ))
        self.onSelect = onSelect
    }

    var body: some View {
        ZStack {
            AirBackground()

            VStack(spacing: 0) {
                QsSheetGrabber()

                QsSheetHeader(
                    title: "选择地区",
                    subtitle: model.selection.displayText.isEmpty
                        ? "请选择完整的三级地区"
                        : model.selection.displayText
                ) {
                    dismiss()
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: AppSpacing.md) {
                        pathRow
                        levelHeader
                        content
                    }
                    .padding(.horizontal, AppSpacing.pageHorizontal)
                    .padding(.top, AppSpacing.sm)
                    .padding(.bottom, AppSpacing.xl)
                }
                .scrollIndicators(.hidden)
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .task {
            await model.loadActiveLevel()
        }
    }

    @ViewBuilder
    private var pathRow: some View {
        if !model.selection.displayText.isEmpty {
            ScrollView(.horizontal) {
                HStack(spacing: AppSpacing.sm) {
                    if !model.selection.countryName.isEmpty {
                        pathChip(
                            title: model.selection.countryName,
                            isActive: model.activeLevel == .countryRegion
                        ) {
                            Task { await model.switchToCountry() }
                        }
                    }
                    if !model.selection.provinceName.isEmpty {
                        pathChip(
                            title: model.selection.provinceName,
                            isActive: model.activeLevel == .provinceState
                        ) {
                            Task { await model.switchToProvince() }
                        }
                    }
                    if !model.selection.cityName.isEmpty {
                        pathChip(
                            title: model.selection.cityName,
                            isActive: model.activeLevel == .city
                        ) {
                            Task { await model.switchToCity() }
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func pathChip(title: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(AppTypography.caption.weight(.medium))
                .foregroundStyle(isActive ? AppColor.brand : AppColor.ink)
                .padding(.horizontal, AppSpacing.md)
                .frame(minHeight: AppControlSize.minimumTouchTarget)
                .background(
                    isActive ? AppColor.brandWash : AppColor.surface,
                    in: Capsule()
                )
                .overlay {
                    Capsule()
                        .strokeBorder(
                            isActive ? AppColor.brandBorder : AppColor.hair,
                            lineWidth: 1
                        )
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("重新选择\(title)")
    }

    private var levelHeader: some View {
        Text(model.levelTitle)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(AppColor.titanium)
            .padding(.horizontal, 12)
    }

    @ViewBuilder
    private var content: some View {
        if model.isLoading {
            QsLoadingView("正在加载地区…")
                .frame(maxWidth: .infinity)
                .padding(.top, AppSpacing.xl)
        }
        else if let errorMessage = model.errorMessage {
            QsErrorBanner(errorMessage, onRetry: {
                Task { await model.retry() }
            })
        }
        else if model.options.isEmpty {
            QsEmptyState(
                title: "暂无可选地区",
                message: "当前层级没有可用选项，请返回上级重新选择",
                systemImage: "map"
            )
            .padding(.top, AppSpacing.xl)
        }
        else {
            QsContentCard(padding: 0, cornerRadius: 16) {
                VStack(spacing: 0) {
                    ForEach(Array(model.options.enumerated()), id: \.element.id) { index, option in
                        optionRow(option)
                        if index < model.options.count - 1 {
                            Divider()
                                .overlay(AppColor.hair)
                                .padding(.leading, AppSpacing.md)
                        }
                    }
                }
            }
        }
    }

    private func optionRow(_ option: SalesOrderRegionOption) -> some View {
        let isSelected = selectedID() == option.id
        return Button {
            let isCity = model.activeLevel == .city
            Task {
                await model.select(option)
                if isCity {
                    onSelect(model.selection)
                    dismiss()
                }
            }
        } label: {
            HStack(spacing: AppSpacing.sm) {
                Text(option.name)
                    .font(AppTypography.body)
                    .foregroundStyle(AppColor.ink)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(AppColor.brand)
                        .accessibilityHidden(true)
                }
                else if option.hasChildren {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(AppColor.titanium2Text)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, AppSpacing.md)
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(option.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func selectedID() -> String? {
        switch model.activeLevel {
        case .countryRegion: model.selection.countryID
        case .provinceState: model.selection.provinceID
        case .city: model.selection.cityID
        }
    }
}
