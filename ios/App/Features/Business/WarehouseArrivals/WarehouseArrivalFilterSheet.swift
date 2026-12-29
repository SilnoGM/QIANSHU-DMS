import DesignSystem
import PurchaseShipments
import SwiftUI

/// 到仓货件仓库筛选抽屉：单选目的地仓库（含各仓库当前视图计数）。
///
/// 沿用业务筛选抽屉规范：底部 35% 重置仅作用于草稿，65% 应用后回到第 1 页刷新列表；
/// 仓库计数来自同一次状态计数接口的逐仓库分组，不受已选仓库影响。
struct WarehouseArrivalFilterSheet: View {
    let model: WarehouseArrivalsListModel

    @Environment(\.dismiss) private var dismiss
    @State private var selectedValue: String?

    init(model: WarehouseArrivalsListModel) {
        self.model = model
        _selectedValue = State(initialValue: model.selectedWarehouseValue)
    }

    private var conditionSummary: String {
        guard let selectedValue else { return "当前条件：全部仓库" }
        let title = model.warehouseOptions.first { $0.value == selectedValue }?.title
            ?? selectedValue
        return "当前条件：\(title)"
    }

    var body: some View {
        SalesOrderActionSheetScaffold(
            title: "筛选仓库",
            subtitle: conditionSummary,
            maxContentHeight: 480,
            maxSheetHeight: 720
        ) {
            dismiss()
        } content: {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                if model.warehouseDictionaryErrorMessage != nil {
                    SalesOrderFormNotice(
                        style: .warning,
                        message: "仓库选项加载失败，当前仅显示全部仓库与已选历史值，可关闭后重试。"
                    )
                }
                else if model.isWarehouseDictionaryMissing {
                    SalesOrderFormNotice(
                        style: .info,
                        message: "尚未配置目的地仓库字典，当前仅显示全部仓库与已选历史值。"
                    )
                }

                SalesOrderFormSection(title: "目的地仓库", subtitle: "单选") {
                    ForEach(model.warehouseOptions) { option in
                        optionRow(option)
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
                    selectedValue = nil
                }
            } trailing: {
                QsPrimaryButton("应用筛选") {
                    let next = selectedValue
                    dismiss()
                    Task { await model.selectWarehouse(next) }
                }
            }
        }
    }

    private func optionRow(_ option: ShipmentWarehouseOption) -> some View {
        let isSelected = selectedValue == option.value
        let shape = RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        return Button {
            selectedValue = option.value
        } label: {
            HStack(spacing: AppSpacing.sm) {
                Text(option.title)
                    .font(isSelected ? AppTypography.secondary.weight(.semibold) : AppTypography.secondary)
                    .foregroundStyle(AppColor.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: AppSpacing.sm)
                if let count = model.warehouseTabCount(for: option) {
                    Text("\(count)")
                        .font(AppTypography.caption.monospacedDigit())
                        .foregroundStyle(AppColor.titanium)
                        .lineLimit(1)
                }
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
        .accessibilityLabel(option.title)
        .accessibilityValue(model.warehouseTabCount(for: option).map { "\($0) 个货件" } ?? "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
