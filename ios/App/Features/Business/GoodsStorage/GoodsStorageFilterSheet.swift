import DesignSystem
import ShipmentStorage
import SwiftUI

/// 货物寄仓筛选抽屉：位置范围（全部/内地/海外）与联动仓库单选。
///
/// 底部「重置」仅作用于抽屉草稿，「应用筛选」后回列表第 1 页并刷新计数；
/// 仓库词典按需加载，失败时仍可应用位置范围。
struct GoodsStorageFilterSheet: View {
    let model: GoodsStorageListModel

    @Environment(\.dismiss) private var dismiss
    @State private var draftScope: ShipmentStorageScopeFilter
    @State private var draftWarehouseValue: String?

    init(model: GoodsStorageListModel) {
        self.model = model
        _draftScope = State(initialValue: model.selectedScope)
        _draftWarehouseValue = State(initialValue: model.selectedWarehouseValue)
    }

    private var draftWarehouseTitle: String {
        guard let value = draftWarehouseValue else { return "全部仓库" }
        return options.first { $0.value == value }?.label ?? model.warehouseTitle(for: value)
    }

    private var conditionSummary: String {
        "当前条件：\(draftScope.title) · \(draftWarehouseTitle)"
    }

    private var options: [ShipmentStorageWarehouseOption] {
        var items = model.warehouseOptions(for: draftScope)
        if let selected = draftWarehouseValue, !items.contains(where: { $0.value == selected }) {
            items.append(ShipmentStorageWarehouseOption(
                value: selected,
                label: model.warehouseTitle(for: selected)
            ))
        }
        return items
    }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "筛选寄仓记录",
            subtitle: conditionSummary,
            maxContentHeight: 580,
            maxSheetHeight: 800
        ) {
            dismiss()
        } content: {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                dictionaryNotice
                SalesOrderFormSection(title: "位置范围", subtitle: "单选") {
                    ForEach(ShipmentStorageLogic.scopeFilters) { scope in
                        scopeRow(scope)
                    }
                }
                SalesOrderFormSection(title: "仓库", subtitle: "单选，随位置范围联动") {
                    warehouseRow(
                        value: nil,
                        title: "全部仓库"
                    )
                    if model.isLoadingDictionaries {
                        HStack(spacing: AppSpacing.sm) {
                            ProgressView()
                                .controlSize(.small)
                                .tint(AppColor.titanium)
                            Text("正在加载仓库选项…")
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.titanium)
                        }
                        .frame(minHeight: 44)
                    }
                    else {
                        ForEach(options) { option in
                            warehouseRow(
                                value: option.value,
                                title: option.label
                            )
                        }
                    }
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
            .padding(.bottom, AppSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
        } footer: {
            QsSheetFooter {
                QsSecondaryButton("重置", systemImage: "arrow.counterclockwise") {
                    draftScope = .all
                    draftWarehouseValue = nil
                }
            } trailing: {
                QsPrimaryButton("应用筛选") {
                    let scope = draftScope
                    let warehouse = draftWarehouseValue
                    dismiss()
                    Task { await model.applyFilters(scopeFilter: scope, warehouseValue: warehouse) }
                }
            }
        }
        .task {
            await model.loadDictionariesIfNeeded()
        }
    }

    @ViewBuilder
    private var dictionaryNotice: some View {
        if model.dictionaryErrorMessage != nil {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                SalesOrderFormNotice(
                    style: .warning,
                    message: "仓库选项加载失败：仍可按位置范围筛选，仓库仅显示全部仓库与已选值。"
                )
                QsSecondaryButton(
                    "重新加载仓库选项",
                    isLoading: model.isLoadingDictionaries
                ) {
                    Task { await model.retryDictionaries() }
                }
            }
        }
        else if !model.isLoadingDictionaries,
                model.warehouseDictionaries != nil,
                model.warehouseOptions(for: draftScope).isEmpty
        {
            SalesOrderFormNotice(
                style: .info,
                message: "当前位置范围暂无可用仓库，仅可筛选全部仓库。"
            )
        }
    }

    private func scopeRow(_ scope: ShipmentStorageScopeFilter) -> some View {
        let isSelected = draftScope == scope
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        return Button {
            guard draftScope != scope else { return }
            draftScope = scope
            // 与筛选语义一致：切换位置范围时仓库恢复为全部仓库。
            draftWarehouseValue = nil
        } label: {
            HStack(spacing: AppSpacing.sm) {
                Text(scope.title)
                    .font(isSelected ? AppTypography.secondary.weight(.semibold) : AppTypography.secondary)
                    .foregroundStyle(AppColor.ink)
                Spacer(minLength: AppSpacing.sm)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(isSelected ? AppColor.brand : AppColor.titanium2)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: AppControlSize.minimumTouchTarget, alignment: .leading)
            .background(isSelected ? AppColor.brandWash : AppColor.surface, in: shape)
            .overlay {
                shape.strokeBorder(isSelected ? AppColor.brandBorder : AppColor.hair, lineWidth: isSelected ? 1.25 : 0.75)
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(scope.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func warehouseRow(value: String?, title: String) -> some View {
        let isSelected = draftWarehouseValue == value
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        return Button {
            draftWarehouseValue = value
        } label: {
            HStack(spacing: AppSpacing.sm) {
                Text(title)
                    .font(isSelected ? AppTypography.secondary.weight(.semibold) : AppTypography.secondary)
                    .foregroundStyle(AppColor.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: AppSpacing.sm)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(isSelected ? AppColor.brand : AppColor.titanium2)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: AppControlSize.minimumTouchTarget, alignment: .leading)
            .background(isSelected ? AppColor.brandWash : AppColor.surface, in: shape)
            .overlay {
                shape.strokeBorder(isSelected ? AppColor.brandBorder : AppColor.hair, lineWidth: isSelected ? 1.25 : 0.75)
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
